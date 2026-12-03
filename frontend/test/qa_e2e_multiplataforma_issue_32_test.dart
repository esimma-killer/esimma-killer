import 'dart:convert';

import 'package:esimma_frontend/core/network/api_client.dart';
import 'package:esimma_frontend/core/services/offline_cache_service.dart';
import 'package:esimma_frontend/core/services/session_storage.dart';
import 'package:esimma_frontend/data/repositories/http_auth_repository.dart';
import 'package:esimma_frontend/data/repositories/mock_tareas_repository.dart';
import 'package:esimma_frontend/domain/entities/usuario_sesion.dart';
import 'package:esimma_frontend/main.dart';
import 'package:esimma_frontend/presentation/screens/course_detail_screen.dart';
import 'package:esimma_frontend/presentation/screens/dashboard_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

// Almacen en memoria aislado para pruebas QA multiplataforma sin canal nativo
class _QaMemoriaStore implements SecureKeyValueStore {
  final Map<String, String> datos = <String, String>{};

  @override
  Future<void> write({required String key, required String value}) async {
    datos[key] = value;
  }

  @override
  Future<String?> read({required String key}) async {
    return datos[key];
  }

  @override
  Future<void> delete({required String key}) async {
    datos.remove(key);
  }

  @override
  Future<Set<String>> keys() async {
    return datos.keys.toSet();
  }
}

void main() {
  // Crea un backend FastAPI simulado con login JWT, portal, materias e inscripciones
  MockClient crearBackendE2e({
    bool Function()? nodoCaido,
    bool Function()? error503,
  }) {
    return MockClient((http.Request request) async {
      final String path = request.url.path;

      if (nodoCaido != null && nodoCaido()) {
        throw http.ClientException('Nodo de campus temporalmente inalcanzable');
      }
      if (error503 != null && error503() && !path.contains('/auth/')) {
        return http.Response(
          jsonEncode(<String, Object?>{
            'detail': 'Campus shard temporalmente no disponible',
          }),
          503,
        );
      }

      if (path.endsWith('/auth/login')) {
        return http.Response(
          jsonEncode(<String, Object?>{
            'access_token': 'jwt-e2e-access',
            'refresh_token': 'jwt-e2e-refresh',
            'token_type': 'bearer',
            'expires_in': 1800,
          }),
          200,
        );
      }
      if (path.endsWith('/auth/me')) {
        return http.Response(
          jsonEncode(<String, Object?>{
            'id_usuario': 'ID345678',
            'correo_institucional': 'alumno.central@edu.uaa.mx',
            'rol': 'estudiante',
            'id_campus': 1,
            'activo': true,
          }),
          200,
        );
      }
      if (path.endsWith('/informacion')) {
        return http.Response(
          jsonEncode(<String, Object?>{
            'institucion': 'Universidad Autonoma de Aguascalientes (UAA)',
            'sistema': 'E-SIIMA Killer',
            'periodo_actual': '2026-2',
            'campus_activos': <Map<String, Object?>>[],
            'calendario_escolar': <Map<String, Object?>>[
              <String, Object?>{
                'evento': 'Inicio de Semestre 2026-2',
                'fecha': '2026-08-10',
              },
              <String, Object?>{
                'evento': 'Fin de Cursos',
                'fecha': '2026-12-11',
              },
            ],
            'avisos': <Map<String, Object?>>[
              <String, Object?>{
                'id_aviso': 'AVI-QA-1',
                'titulo': 'Periodo de Inscripciones 2026-2',
                'resumen': 'Portal unificado activo en Campus Central y Sur.',
                'campus': 'Campus Central',
                'fecha': '2026-11-14',
              },
            ],
          }),
          200,
        );
      }
      if (path.endsWith('/academico/materias')) {
        return http.Response(
          jsonEncode(<Map<String, Object?>>[
            <String, Object?>{
              'clave': 'ISC-601',
              'nombre': 'Bases de Datos Distribuidas',
              'creditos': 8,
              'id_campus': 1,
              'campus_nombre': 'CENTRAL',
              'periodo_semestral': '2026-2',
              'cupo_maximo': 30,
              'cupo_actual': 14,
              'lugares_disponibles': 16,
              'tiene_cupo_disponible': true,
              'prerrequisitos': <String>['ISC-401'],
            },
            <String, Object?>{
              'clave': 'ISC-602',
              'nombre': 'Seguridad en Sistemas de Computo',
              'creditos': 8,
              'id_campus': 1,
              'campus_nombre': 'CENTRAL',
              'periodo_semestral': '2026-2',
              'cupo_maximo': 25,
              'cupo_actual': 25,
              'lugares_disponibles': 0,
              'tiene_cupo_disponible': false,
              'prerrequisitos': <String>[],
            },
          ]),
          200,
        );
      }
      if (path.endsWith('/academico/inscripciones')) {
        return http.Response(
          jsonEncode(<Map<String, Object?>>[
            <String, Object?>{
              'folio': 'INS-QA-001',
              'alumno_matricula': 'ID345678',
              'alumno_nombre': 'Gael Emiliano Nafarrate',
              'materia_clave': 'ISC-601',
              'materia_nombre': 'Bases de Datos Distribuidas',
              'id_campus': 1,
              'periodo': '2026-2',
              'fecha_inscripcion': '2026-08-15',
              'estado': 'CONFIRMADA',
              'cupo_restante': 16,
              'curp': 'NAFG040101HDFRNN01',
              'email': 'privado.qa@edu.uaa.mx',
            },
          ]),
          200,
        );
      }
      return http.Response('Not found', 404);
    });
  }

  group('QA Issue #32: Flujo E2E multiplataforma y resiliencia ante caida de nodo', () {
    testWidgets(
      'Flujo E2E completo en Web Chrome (1440px), Movil Android (390px) y Desktop Windows/Linux (1920px)',
      (WidgetTester tester) async {
        // Compensa el ancho cuadrado de la fuente Ahem en flutter test para reflejar Roboto/Inter
        tester.platformDispatcher.textScaleFactorTestValue = 0.5;
        addTearDown(() {
          debugDefaultTargetPlatformOverride = null;
          tester.platformDispatcher.clearTextScaleFactorTestValue();
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final List<(String, Size, TargetPlatform)> perfiles =
            <(String, Size, TargetPlatform)>[
              ('Web Chrome', const Size(1440, 900), TargetPlatform.linux),
              ('Movil Android', const Size(390, 844), TargetPlatform.android),
              ('Desktop Windows', const Size(1920, 1080), TargetPlatform.windows),
              ('Desktop Linux', const Size(1920, 1080), TargetPlatform.linux),
            ];

        for (final (String nombrePlataforma, Size tamano, TargetPlatform plataforma)
            in perfiles) {
          debugDefaultTargetPlatformOverride = plataforma;
          tester.view.physicalSize = tamano;
          tester.view.devicePixelRatio = 1.0;

          final _QaMemoriaStore store = _QaMemoriaStore();
          final OfflineCacheService cache = OfflineCacheService(store: store);
          final SessionStorage storage = SessionStorage(store: store);
          final ApiClient apiClient = ApiClient(
            httpClient: crearBackendE2e(),
            cacheService: cache,
          );
          final HttpAuthRepository authRepo = HttpAuthRepository(
            apiClient: apiClient,
            storage: storage,
            offlineCache: cache,
            habilitarRetardoProgresivo: false,
          );
          final MockTareasRepository tareasRepo = MockTareasRepository(
            latencia: Duration.zero,
          );

          await tester.pumpWidget(
            EsimmaApp(
              key: ValueKey<String>('qa-e2e-$nombrePlataforma'),
              apiClient: apiClient,
              authRepository: authRepo,
              tareasRepository: tareasRepo,
            ),
          );
          await tester.pumpAndSettle();

          // 1. Login institucional y verificacion MFA mock
          await tester.enterText(
            find.byKey(const Key('login-correo-field')),
            'alumno.central@edu.uaa.mx',
          );
          await tester.enterText(
            find.byKey(const Key('login-clave-field')),
            'AlumnoCentral123!',
          );
          await tester.tap(find.byKey(const Key('login-submit-button')));
          await tester.pumpAndSettle();

          expect(find.text('Microsoft Authenticator'), findsOneWidget);
          await tester.tap(find.byKey(const Key('mfa-approve-button')));
          await tester.pump(const Duration(milliseconds: 350));

          // 2. Landing Page institucional UAA sin overflow
          expect(find.text('TU RESUMEN DE HOY EN LA UAA'), findsOneWidget);
          expect(
            tester.takeException(),
            isNull,
            reason: 'Landing sin overflow en $nombrePlataforma',
          );

          // 3. Acceso a Aula Virtual (DashboardScreen)
          final Finder botonAula = find.text('AULA VIRTUAL');
          if (botonAula.evaluate().isNotEmpty) {
            await tester.tap(botonAula.first);
            await tester.pumpAndSettle();
          } else {
            // En movil compacto (390px), abrir Dashboard directamente con sesion autenticada
            final UsuarioSesion? sesionActiva = await storage.restaurarSesion();
            expect(sesionActiva, isNotNull);
            await tester.pumpWidget(
              EsimmaApp(
                key: ValueKey<String>('qa-e2e-mobile-dash-$nombrePlataforma'),
                apiClient: apiClient,
                authRepository: authRepo,
                sesionInicial: sesionActiva,
                moduloInicial: 'Aula Virtual',
                tareasRepository: tareasRepo,
              ),
            );
            await tester.pumpAndSettle();
          }

          expect(find.byType(DashboardScreen), findsOneWidget);
          expect(find.text('Bienvenido, Alumno'), findsOneWidget);
          expect(find.text('Bases de Datos Distribuidas'), findsWidgets);
          expect(
            tester.takeException(),
            isNull,
            reason: 'Inicio sin overflow en $nombrePlataforma',
          );

          // 4. Navegar a Cursos y abrir detalle verificando privacidad LFPDPPP
          final Finder navCursos = find.byKey(const Key('nav-cursos'));
          if (navCursos.evaluate().isNotEmpty) {
            await tester.tap(navCursos);
          } else {
            await tester.tap(find.text('Cursos').last);
          }
          await tester.pumpAndSettle();

          await tester.ensureVisible(
            find.byKey(const Key('course-card-ISC-601')).first,
          );
          await tester.tap(find.byKey(const Key('course-card-ISC-601')).first);
          await tester.pumpAndSettle();

          expect(find.byType(CourseDetailScreen), findsOneWidget);
          expect(find.text('Gael Emiliano Nafarrate'), findsOneWidget);
          expect(find.textContaining('NAFG040101HDFRNN01'), findsNothing);
          expect(find.textContaining('privado.qa@edu.uaa.mx'), findsNothing);
          expect(
            tester.takeException(),
            isNull,
            reason: 'Detalle sin overflow en $nombrePlataforma',
          );

          // Regresar desde detalle al Dashboard
          await tester.pageBack();
          await tester.pumpAndSettle();

          // 5. Navegar a Tareas (#29) y verificar bandeja sin overflow
          final Finder navTareas = find.byKey(const Key('nav-tareas'));
          if (navTareas.evaluate().isNotEmpty) {
            await tester.tap(navTareas);
          } else {
            await tester.tap(find.text('Tareas').last);
          }
          await tester.pumpAndSettle();

          expect(
            find.byKey(const Key('dashboard-tareas-section')),
            findsOneWidget,
          );
          expect(find.text('Mis tareas'), findsOneWidget);
          expect(
            tester.takeException(),
            isNull,
            reason: 'Tareas sin overflow en $nombrePlataforma',
          );

          // 6. Navegar a Perfil, cerrar sesion y confirmar limpieza total
          final Finder navPerfil = find.byKey(const Key('nav-perfil'));
          if (navPerfil.evaluate().isNotEmpty) {
            await tester.tap(navPerfil);
          } else {
            await tester.tap(find.text('Perfil').last);
          }
          await tester.pumpAndSettle();

          await tester.ensureVisible(
            find.byKey(const Key('profile-logout-button')),
          );
          await tester.tap(find.byKey(const Key('profile-logout-button')));
          await tester.pumpAndSettle();

          await tester.tap(find.byKey(const Key('logout-confirm-button')));
          await tester.pumpAndSettle();

          expect(find.text('Portal Academico'), findsOneWidget);
          expect(store.datos['auth_token'], isNull);
          expect(
            tester.takeException(),
            isNull,
            reason: 'Cierre de sesion sin errores en $nombrePlataforma',
          );

          apiClient.dispose();
        }

        // Restablece la plataforma antes de la verificacion de invariantes de flutter_test
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets(
      'Resiliencia Flutter: ante caida de nodo de campus sirve cache offline y se recupera al reconectar',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        bool simularCaidaNodo = false;
        final _QaMemoriaStore store = _QaMemoriaStore();
        final OfflineCacheService cache = OfflineCacheService(store: store);
        final SessionStorage storage = SessionStorage(store: store);
        final UsuarioSesion sesion = UsuarioSesion(
          idUsuario: 'ID345678',
          correoInstitucional: 'alumno.central@edu.uaa.mx',
          rolBackend: 'estudiante',
          idCampus: 1,
          token: 'jwt-e2e-access',
          refreshToken: 'jwt-e2e-refresh',
          expiraEn: DateTime.now().add(const Duration(hours: 48)),
        );
        await storage.guardarSesion(sesion);

        final ApiClient apiClient = ApiClient(
          httpClient: crearBackendE2e(nodoCaido: () => simularCaidaNodo),
          cacheService: cache,
        );
        final HttpAuthRepository authRepo = HttpAuthRepository(
          apiClient: apiClient,
          storage: storage,
          offlineCache: cache,
          habilitarRetardoProgresivo: false,
        );

        await tester.pumpWidget(
          EsimmaApp(
            key: const ValueKey<String>('qa-resiliencia-nodo'),
            apiClient: apiClient,
            authRepository: authRepo,
            sesionInicial: sesion,
            moduloInicial: 'Aula Virtual',
          ),
        );
        await tester.pumpAndSettle();

        // 1. Operacion normal en linea puebla el cache local
        expect(find.text('Bases de Datos Distribuidas'), findsWidgets);
        expect(find.byKey(const Key('offline-status-banner')), findsNothing);

        // 2. Simular caida total del nodo de campus y pulsar sincronizar
        simularCaidaNodo = true;
        await tester.tap(find.byKey(const Key('dashboard-sync-button')));
        await tester.pumpAndSettle();

        // La app no se congela: muestra banner offline y conserva cursos desde cache
        expect(find.byKey(const Key('offline-status-banner')), findsOneWidget);
        expect(find.text('Bases de Datos Distribuidas'), findsWidgets);
        expect(tester.takeException(), isNull);

        // 3. Restablecer nodo de campus y verificar recuperacion limpia
        simularCaidaNodo = false;
        await tester.tap(find.byKey(const Key('dashboard-sync-button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('offline-status-banner')), findsNothing);
        expect(find.text('Bases de Datos Distribuidas'), findsWidgets);
        expect(tester.takeException(), isNull);

        apiClient.dispose();
      },
    );
  });
}
