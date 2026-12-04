import 'dart:async';
import 'dart:convert';

import 'package:esimma_frontend/core/network/api_client.dart';
import 'package:esimma_frontend/core/services/offline_cache_service.dart';
import 'package:esimma_frontend/core/services/session_storage.dart';
import 'package:esimma_frontend/core/theme/app_colors.dart';
import 'package:esimma_frontend/core/theme/app_theme.dart';
import 'package:esimma_frontend/data/repositories/api_portal_repository.dart';
import 'package:esimma_frontend/data/repositories/http_auth_repository.dart';
import 'package:esimma_frontend/data/repositories/mock_tareas_repository.dart';
import 'package:esimma_frontend/data/repositories/tareas_repository.dart';
import 'package:esimma_frontend/domain/entities/usuario_sesion.dart';
import 'package:esimma_frontend/main.dart';
import 'package:esimma_frontend/presentation/screens/course_detail_screen.dart';
import 'package:esimma_frontend/presentation/screens/dashboard_screen.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

// Almacen en memoria para aislar sesion y cache offline en pruebas de widgets
class _MemoriaStore implements SecureKeyValueStore {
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
  // Sesion vigente de alumno en Campus Central para pruebas del Dashboard
  UsuarioSesion crearSesionAlumno({
    String correo = 'al345678@edu.uaa.mx',
    String rol = 'estudiante',
    int? idCampus = 1,
    String nombre = 'Gael Emiliano Nafarrate',
  }) {
    return UsuarioSesion(
      idUsuario: 'ID345678',
      correoInstitucional: correo,
      rolBackend: rol,
      idCampus: idCampus,
      token: 'jwt-access-valido',
      refreshToken: 'jwt-refresh-valido',
      expiraEn: DateTime.now().add(const Duration(hours: 48)),
      nombreCompleto: nombre,
    );
  }

  // Payload realista del backend FastAPI para materias, inscripciones e informacion
  List<Map<String, Object?>> materiasJsonDemo() {
    return <Map<String, Object?>>[
      <String, Object?>{
        'clave': 'ISC-601',
        'nombre': 'Sistemas Distribuidos',
        'creditos': 8,
        'id_campus': 1,
        'campus_nombre': 'Campus Central',
        'periodo_semestral': '2026-2',
        'cupo_maximo': 30,
        'cupo_actual': 18,
        'lugares_disponibles': 12,
        'tiene_cupo_disponible': true,
        'prerrequisitos': <String>['ISC-401', 'ISC-502'],
      },
      <String, Object?>{
        'clave': 'ISC-602',
        'nombre': 'Bases de Datos Avanzadas',
        'creditos': 8,
        'id_campus': 1,
        'campus_nombre': 'Campus Central',
        'periodo_semestral': '2026-2',
        'cupo_maximo': 30,
        'cupo_actual': 30,
        'lugares_disponibles': 0,
        'tiene_cupo_disponible': false,
        'prerrequisitos': <String>[],
      },
      <String, Object?>{
        'clave': 'ISC-603',
        'nombre': 'Seguridad Informatica',
        'creditos': 6,
        'id_campus': 1,
        'campus_nombre': 'Campus Central',
        'periodo_semestral': '2026-2',
        'cupo_maximo': 25,
        'cupo_actual': 15,
        'lugares_disponibles': 10,
        'tiene_cupo_disponible': true,
        'prerrequisitos': <String>['ISC-501'],
      },
    ];
  }

  List<Map<String, Object?>> inscripcionesJsonDemo() {
    return <Map<String, Object?>>[
      <String, Object?>{
        'folio': 'INS-2026-001',
        'alumno_matricula': 'ID345678',
        'alumno_nombre': 'Gael Emiliano Nefarole',
        'materia_clave': 'ISC-601',
        'materia_nombre': 'Sistemas Distribuidos',
        'id_campus': 1,
        'periodo': '2026-2',
        'fecha_inscripcion': '2026-08-12',
        'estado': 'CONFIRMADA',
        'cupo_restante': 12,
        // Campos sensibles que nunca deben renderizarse aunque llegaran en payload
        'curp': 'NEFG040101HDFRNN09',
        'email': 'privado.sensible@edu.uaa.mx',
      },
      <String, Object?>{
        'folio': 'INS-2026-002',
        'alumno_matricula': 'ID654321',
        'alumno_nombre': 'Angel Azael Fajardo',
        'materia_clave': 'ISC-601',
        'materia_nombre': 'Sistemas Distribuidos',
        'id_campus': 1,
        'periodo': '2026-2',
        'fecha_inscripcion': '2026-08-12',
        'estado': 'CONFIRMADA',
        'cupo_restante': 11,
      },
    ];
  }

  Map<String, Object?> informacionJsonDemo() {
    return <String, Object?>{
      'institucion': 'Universidad Autonoma de Aguascalientes (UAA)',
      'sistema': 'E-SIIMA Killer',
      'periodo_actual': '2026-2',
      'campus_activos': <Map<String, Object?>>[],
      'calendario_escolar': <Map<String, Object?>>[
        <String, Object?>{
          'evento': 'Inicio de Semestre 2026-2',
          'fecha': '2026-08-10',
        },
        <String, Object?>{'evento': 'Fin de Cursos', 'fecha': '2026-12-11'},
      ],
      'avisos': <Map<String, Object?>>[
        <String, Object?>{
          'id_aviso': 'AVI-1',
          'titulo': 'Periodo de Inscripciones 2026-2',
          'resumen':
              'El portal unificado se encuentra abierto para Campus Central.',
          'id_campus': 1,
          'fecha_publicacion': '2026-11-14',
        },
        <String, Object?>{
          'id_aviso': 'AVI-2',
          'titulo': 'Mantenimiento programado de red',
          'resumen': 'Ventana de mantenimiento el domingo de 02:00 a 04:00.',
          'id_campus': 1,
          'fecha_publicacion': '2026-11-15',
        },
      ],
    };
  }

  // Crea un MockClient completo para simular /materias, /inscripciones, /informacion y /health
  MockClient crearMockApi({
    List<Map<String, Object?>>? materias,
    List<Map<String, Object?>>? inscripciones,
    Map<String, Object?>? informacion,
    bool Function()? servidorDisponible,
    int? forzarErrorMaterias,
    Future<void> Function()? esperarAntesDeResponder,
  }) {
    return MockClient((http.Request request) async {
      if (esperarAntesDeResponder != null) {
        await esperarAntesDeResponder();
      }
      if (servidorDisponible != null && !servidorDisponible()) {
        throw http.ClientException('Sin red');
      }
      if (request.url.path.endsWith('/health')) {
        return http.Response(
          jsonEncode(<String, Object?>{'status': 'ok'}),
          200,
        );
      }
      if (request.url.path.endsWith('/academico/materias')) {
        if (forzarErrorMaterias != null) {
          return http.Response(
            jsonEncode(<String, Object?>{
              'detail': 'Error simulado HTTP $forzarErrorMaterias',
            }),
            forzarErrorMaterias,
          );
        }
        return http.Response(jsonEncode(materias ?? materiasJsonDemo()), 200);
      }
      if (request.url.path.endsWith('/academico/inscripciones')) {
        return http.Response(
          jsonEncode(inscripciones ?? inscripcionesJsonDemo()),
          200,
        );
      }
      if (request.url.path.endsWith('/informacion')) {
        return http.Response(
          jsonEncode(informacion ?? informacionJsonDemo()),
          200,
        );
      }
      if (request.url.path.endsWith('/academico/tareas') ||
          request.url.path.endsWith('/academico/entregas') ||
          request.url.path.endsWith('/academico/calificaciones') ||
          request.url.path.endsWith('/academico/horarios') ||
          request.url.path.endsWith('/pagos')) {
        return http.Response(jsonEncode(<Object?>[]), 200);
      }
      if (request.url.path.endsWith('/analitica/metricas')) {
        return http.Response(
          jsonEncode(<String, Object?>{
            'puntualidad_entregas': <Object?>[],
            'carga_academica_materias': <Object?>[],
            'auditoria_e_incidencias': <String, Object?>{},
          }),
          200,
        );
      }
      return http.Response('Not found', 404);
    });
  }

  // Envuelve DashboardScreen en MaterialApp con tema claro u oscuro
  Widget envolverDashboard({
    required ApiClient apiClient,
    Key? dashboardKey,
    UsuarioSesion? sesion,
    bool isDarkMode = false,
    VoidCallback? onToggleTheme,
    VoidCallback? onCerrarSesion,
    VoidCallback? onAbrirPortalPublico,
    Future<void> Function(String nombre)? onCambiarNombre,
    DashboardSection seccionInicial = DashboardSection.inicio,
    bool menuLateralColapsadoInicial = false,
    TareasRepository? tareasRepository,
  }) {
    return MaterialApp(
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: isDarkMode ? ThemeMode.dark : ThemeMode.light,
      home: DashboardScreen(
        key: dashboardKey,
        sesion: sesion ?? crearSesionAlumno(),
        apiPortalRepository: ApiPortalRepository(apiClient),
        modoOfflineListenable: apiClient.modoOfflineNotifier,
        isDarkMode: isDarkMode,
        onToggleTheme: onToggleTheme ?? () {},
        onCerrarSesion: onCerrarSesion ?? () {},
        onAbrirPortalPublico: onAbrirPortalPublico,
        onCambiarNombre: onCambiarNombre,
        seccionInicial: seccionInicial,
        menuLateralColapsadoInicial: menuLateralColapsadoInicial,
        tareasRepository: tareasRepository,
      ),
    );
  }

  group('DashboardScreen: navegacion, estados, cursos, detalle y participantes', () {
    testWidgets(
      'Muestra estado de carga inicial, carga datos reales y navega entre Inicio, Cursos y Perfil',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final Completer<void> liberarCarga = Completer<void>();
        final ApiClient apiClient = ApiClient(
          httpClient: crearMockApi(
            esperarAntesDeResponder: () => liberarCarga.future,
          ),
          cacheService: OfflineCacheService(store: _MemoriaStore()),
          tokenProvider: () async => 'jwt-valido',
          campusIdProvider: () async => 1,
        );

        await tester.pumpWidget(envolverDashboard(apiClient: apiClient));
        await tester.pump();

        // Verifica estado de carga inicial
        expect(
          find.byKey(const Key('section-loading-placeholder')),
          findsWidgets,
        );

        liberarCarga.complete();
        await tester.pumpAndSettle();

        // Verifica datos reales en Inicio sin metricas falsas
        expect(
          find.text('Bienvenido, Gael Emiliano Nafarrate'),
          findsOneWidget,
        );
        expect(
          tester.getTopLeft(find.text('MIS CURSOS')).dy,
          lessThan(tester.getTopLeft(find.text('AVISOS Y COMUNICADOS')).dy),
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('summary-inscripciones-value')),
              )
              .data,
          '1',
        );
        expect(find.text('Periodo de Inscripciones 2026-2'), findsOneWidget);
        expect(
          find.byKey(const Key('sidebar-calendar-toggle')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('sidebar-calendar-toggle')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('sidebar-calendar-panel')), findsOneWidget);
        expect(find.text('Fin de Cursos'), findsOneWidget);
        expect(find.text('En linea'), findsNothing);
        expect(find.textContaining('API REST'), findsNothing);
        expect(find.textContaining('Tareas pendientes'), findsWidgets);
        expect(find.textContaining('Promedio'), findsWidgets);

        // Navega a Cursos y valida busqueda + filtro Con cupo + Limpiar filtros
        await tester.tap(find.byKey(const Key('nav-cursos')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('course-card-ISC-601')), findsWidgets);
        expect(find.byKey(const Key('course-card-ISC-602')), findsWidgets);

        await tester.tap(find.byKey(const Key('filter-con-cupo')));
        await tester.pumpAndSettle();
        expect(find.text('Mostrando 2 de 3 materias'), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('courses-search-field')),
          'MATERIA-INEXISTENTE',
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('courses-empty-filter-state')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('courses-clear-filters-button')));
        await tester.pumpAndSettle();
        expect(find.text('Mostrando 3 de 3 materias'), findsOneWidget);

        // Navega a Perfil y verifica que solo exista un toggle de tema en header y un boton de cierre en Perfil
        await tester.tap(find.byKey(const Key('nav-perfil')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('dashboard-theme-toggle')), findsOneWidget);
        expect(find.byKey(const Key('profile-logout-button')), findsOneWidget);
        expect(find.text('Campus Central'), findsWidgets);

        apiClient.dispose();
      },
    );

    testWidgets(
      'Al tocar una tarjeta de curso abre CourseDetailScreen y oculta CURP y correo en participantes',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final ApiClient apiClient = ApiClient(
          httpClient: crearMockApi(),
          cacheService: OfflineCacheService(store: _MemoriaStore()),
          tokenProvider: () async => 'jwt-valido',
          campusIdProvider: () async => 1,
        );

        await tester.pumpWidget(
          envolverDashboard(
            apiClient: apiClient,
            seccionInicial: DashboardSection.cursos,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('course-card-ISC-601')).last);
        await tester.pumpAndSettle();

        expect(find.byType(CourseDetailScreen), findsOneWidget);
        expect(find.byKey(const Key('course-detail-title')), findsOneWidget);
        expect(find.text('ISC-401'), findsOneWidget);
        expect(find.text('ISC-502'), findsOneWidget);

        // Estado honesto de docente y companeros sin CURP ni correo
        expect(
          find.text('Docente no disponible en el contrato actual'),
          findsOneWidget,
        );
        expect(find.text('Gael Emiliano Nefarole'), findsOneWidget);
        expect(find.text('Matricula: ID345678'), findsOneWidget);
        expect(find.text('Angel Azael Fajardo'), findsOneWidget);
        expect(find.text('Matricula: ID654321'), findsOneWidget);
        expect(
          find.byKey(const Key('participant-current-badge')),
          findsOneWidget,
        );
        expect(find.text('Tu'), findsOneWidget);
        expect(find.textContaining('NEFG040101HDFRNN09'), findsNothing);
        expect(
          find.textContaining('privado.sensible@edu.uaa.mx'),
          findsNothing,
        );

        apiClient.dispose();
      },
    );

    testWidgets(
      'Muestra estado vacio en Cursos cuando la API devuelve lista vacia',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1024, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final ApiClient apiClient = ApiClient(
          httpClient: crearMockApi(
            materias: <Map<String, Object?>>[],
            inscripciones: <Map<String, Object?>>[],
          ),
          cacheService: OfflineCacheService(store: _MemoriaStore()),
          tokenProvider: () async => 'jwt-valido',
          campusIdProvider: () async => 1,
        );

        await tester.pumpWidget(
          envolverDashboard(
            apiClient: apiClient,
            seccionInicial: DashboardSection.cursos,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('courses-empty-state')), findsOneWidget);
        expect(find.text('Sin materias disponibles'), findsOneWidget);
        expect(find.byKey(const Key('courses-retry-button')), findsOneWidget);

        apiClient.dispose();
      },
    );

    testWidgets(
      'Errores HTTP 403, 404 y 500 disparan el aviso global sin congelar la app',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1024, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        for (final int statusCode in <int>[403, 404, 500]) {
          final _MemoriaStore store = _MemoriaStore();
          final ApiClient apiClient = ApiClient(
            httpClient: crearMockApi(forzarErrorMaterias: statusCode),
            cacheService: OfflineCacheService(store: store),
          );
          final HttpAuthRepository authRepo = HttpAuthRepository(
            apiClient: apiClient,
            storage: SessionStorage(store: store),
            habilitarRetardoProgresivo: false,
          );

          await tester.pumpWidget(
            EsimmaApp(
              key: ValueKey<String>('error-$statusCode'),
              apiClient: apiClient,
              authRepository: authRepo,
              sesionInicial: crearSesionAlumno(),
              moduloInicial: 'Aula Virtual',
            ),
          );
          await tester.pumpAndSettle();

          expect(
            find.byKey(const Key('global-http-error-snackbar')),
            findsOneWidget,
          );
          expect(find.text('Error simulado HTTP $statusCode'), findsWidgets);
          expect(tester.takeException(), isNull);
          apiClient.dispose();
        }
      },
    );

    testWidgets(
      'Sin red sirve datos guardados con chip Datos guardados y sin cache muestra estado vacio sin congelar',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1200, 860);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        // Escenario 1: primero en linea, luego pierde red y sirve desde cache
        bool online = true;
        final _MemoriaStore storeConCache = _MemoriaStore();
        final ApiClient apiClientCache = ApiClient(
          httpClient: crearMockApi(servidorDisponible: () => online),
          cacheService: OfflineCacheService(store: storeConCache),
          tokenProvider: () async => 'jwt-valido',
          campusIdProvider: () async => 1,
        );

        await tester.pumpWidget(
          envolverDashboard(
            apiClient: apiClientCache,
            seccionInicial: DashboardSection.cursos,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('courses-cache-chip')), findsNothing);

        online = false;
        await tester.pump(const Duration(seconds: 21));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('courses-cache-chip')), findsOneWidget);
        expect(find.text('Datos guardados'), findsWidgets);
        expect(find.byKey(const Key('course-card-ISC-601')), findsWidgets);
        apiClientCache.dispose();

        // Escenario 2: sin red y sin cache previo muestra estado vacio sin congelar
        final ApiClient apiClientSinCache = ApiClient(
          httpClient: crearMockApi(servidorDisponible: () => false),
          cacheService: OfflineCacheService(store: _MemoriaStore()),
          tokenProvider: () async => 'jwt-valido',
          campusIdProvider: () async => 1,
        );

        await tester.pumpWidget(
          envolverDashboard(
            apiClient: apiClientSinCache,
            dashboardKey: const ValueKey<String>('sin-cache'),
            seccionInicial: DashboardSection.cursos,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('courses-empty-state')), findsOneWidget);
        expect(tester.takeException(), isNull);
        apiClientSinCache.dispose();
      },
    );

    testWidgets(
      'Sin desbordamiento en 360, 768, 1024, 1440, 1920 y 2560 px en Inicio, Cursos, Tareas, Perfil y Detalle',
      (WidgetTester tester) async {
        const List<double> anchos = <double>[360, 768, 1024, 1440, 1920, 2560];
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        for (final double ancho in anchos) {
          tester.view.physicalSize = Size(ancho, 900);
          tester.view.devicePixelRatio = 1.0;

          final ApiClient apiClient = ApiClient(
            httpClient: crearMockApi(),
            cacheService: OfflineCacheService(store: _MemoriaStore()),
            tokenProvider: () async => 'jwt-valido',
            campusIdProvider: () async => 1,
          );

          await tester.pumpWidget(
            envolverDashboard(
              apiClient: apiClient,
              onAbrirPortalPublico: () {},
              tareasRepository: MockTareasRepository(latencia: Duration.zero),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'Inicio en $ancho px');

          if (ancho < 700) {
            expect(
              find.byKey(const Key('dashboard-bottom-nav')),
              findsOneWidget,
            );
            await tester.tap(
              find.descendant(
                of: find.byKey(const Key('dashboard-bottom-nav')),
                matching: find.text('Cursos'),
              ),
            );
          } else if (ancho < 1024) {
            expect(
              find.byKey(const Key('dashboard-menu-button')),
              findsOneWidget,
            );
            await tester.tap(find.byKey(const Key('dashboard-menu-button')));
            await tester.pumpAndSettle();
            expect(
              find.byKey(const Key('dashboard-menu-drawer')),
              findsOneWidget,
            );
            await tester.tap(find.byKey(const Key('drawer-nav-cursos')));
          } else {
            await tester.tap(find.byKey(const Key('nav-cursos')));
          }
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'Cursos en $ancho px');

          if (ancho < 700) {
            await tester.tap(
              find.descendant(
                of: find.byKey(const Key('dashboard-bottom-nav')),
                matching: find.text('Tareas'),
              ),
            );
          } else if (ancho < 1024) {
            await tester.tap(find.byKey(const Key('dashboard-menu-button')));
            await tester.pumpAndSettle();
            await tester.tap(find.byKey(const Key('drawer-nav-tareas')));
          } else {
            await tester.tap(find.byKey(const Key('nav-tareas')));
          }
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'Tareas en $ancho px');

          if (ancho < 700) {
            await tester.tap(
              find.descendant(
                of: find.byKey(const Key('dashboard-bottom-nav')),
                matching: find.text('Perfil'),
              ),
            );
          } else if (ancho < 1024) {
            await tester.tap(find.byKey(const Key('dashboard-menu-button')));
            await tester.pumpAndSettle();
            await tester.tap(find.byKey(const Key('drawer-nav-perfil')));
          } else {
            await tester.tap(find.byKey(const Key('nav-perfil')));
          }
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'Perfil en $ancho px');

          // Verifica tambien CourseDetailScreen en el mismo ancho
          final MateriaApiModel materia = MateriaApiModel.fromJson(
            materiasJsonDemo().first,
          );
          final List<InscripcionApiModel> participantes =
              inscripcionesJsonDemo()
                  .map(InscripcionApiModel.fromJson)
                  .toList();

          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: CourseDetailScreen(
                materia: materia,
                participantes: participantes,
                sesion: crearSesionAlumno(),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            tester.takeException(),
            isNull,
            reason: 'CourseDetailScreen en $ancho px',
          );

          apiClient.dispose();
        }
      },
    );

    testWidgets(
      'Soporta modo claro y oscuro y alterna tema desde el encabezado',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1024, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        for (final bool darkMode in <bool>[false, true]) {
          int cambiosTema = 0;
          int regresoPortal = 0;
          final ApiClient apiClient = ApiClient(
            httpClient: crearMockApi(),
            cacheService: OfflineCacheService(store: _MemoriaStore()),
            tokenProvider: () async => 'jwt-valido',
            campusIdProvider: () async => 1,
          );

          await tester.pumpWidget(
            envolverDashboard(
              apiClient: apiClient,
              dashboardKey: ValueKey<String>('tema-$darkMode'),
              isDarkMode: darkMode,
              onToggleTheme: () => cambiosTema++,
              onAbrirPortalPublico: () => regresoPortal++,
              seccionInicial: DashboardSection.inicio,
            ),
          );
          await tester.pumpAndSettle();

          final Scaffold scaffold = tester.widget<Scaffold>(
            find.byType(Scaffold).first,
          );
          expect(
            scaffold.backgroundColor,
            darkMode ? AppColors.darkBackground : AppColors.lightBackground,
          );

          await tester.tap(find.byKey(const Key('dashboard-theme-toggle')));
          await tester.pump();
          expect(cambiosTema, 1);

          await tester.tap(find.byKey(const Key('dashboard-profile-menu')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('dashboard-menu-salir-aula')));
          await tester.pump();
          expect(regresoPortal, 1);
          expect(tester.takeException(), isNull);
          apiClient.dispose();
        }
      },
    );

    testWidgets(
      'Cierre de sesion desde Perfil pide confirmacion, limpia cache y regresa al Login',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1200, 860);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final _MemoriaStore store = _MemoriaStore();
        final OfflineCacheService cache = OfflineCacheService(store: store);
        final SessionStorage storage = SessionStorage(store: store);
        final UsuarioSesion sesion = crearSesionAlumno();
        await storage.guardarSesion(sesion);

        final ApiClient apiClient = ApiClient(
          httpClient: crearMockApi(),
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
            apiClient: apiClient,
            authRepository: authRepo,
            sesionInicial: sesion,
            moduloInicial: 'Aula Virtual',
          ),
        );
        await tester.pumpAndSettle();

        // Confirma que el cache se poblo al cargar el dashboard
        expect(
          store.datos.keys.where(
            (String k) => k.startsWith(OfflineCacheService.prefijoCache),
          ),
          isNotEmpty,
        );

        // Abre Perfil desde el menu de cuenta, pulsa Cerrar sesion y confirma
        await tester.tap(find.byKey(const Key('dashboard-profile-menu')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ir a Perfil'));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('profile-logout-button')));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('logout-confirm-button')));
        await tester.pumpAndSettle();

        // Debe limpiar tokens + cache y volver a LoginScreen
        expect(find.text('Bienvenido'), findsOneWidget);
        expect(find.text('Portal Academico'), findsOneWidget);
        expect(store.datos['auth_token'], isNull);
        expect(
          store.datos.keys.where(
            (String k) => k.startsWith(OfflineCacheService.prefijoCache),
          ),
          isEmpty,
        );
        apiClient.dispose();
      },
    );

    testWidgets('Navega a Tareas y muestra la bandeja del alumno', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final ApiClient apiClient = ApiClient(
        httpClient: crearMockApi(),
        cacheService: OfflineCacheService(store: _MemoriaStore()),
      );

      await tester.pumpWidget(
        envolverDashboard(
          apiClient: apiClient,
          tareasRepository: MockTareasRepository(latencia: Duration.zero),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav-tareas')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('dashboard-tareas-section')), findsOneWidget);
      expect(find.byKey(const Key('tareas-alumno-view')), findsOneWidget);
      expect(find.text('Mis tareas'), findsOneWidget);
      apiClient.dispose();
    });

    testWidgets('Navega a Tareas y muestra la gestion docente', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final ApiClient apiClient = ApiClient(
        httpClient: crearMockApi(),
        cacheService: OfflineCacheService(store: _MemoriaStore()),
      );

      await tester.pumpWidget(
        envolverDashboard(
          apiClient: apiClient,
          sesion: crearSesionAlumno(
            correo: 'profesor.central@edu.uaa.mx',
            rol: 'profesor',
          ),
          tareasRepository: MockTareasRepository(latencia: Duration.zero),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav-tareas')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('dashboard-tareas-section')), findsOneWidget);
      expect(find.byKey(const Key('tareas-docente-view')), findsOneWidget);
      expect(find.text('Gestion de tareas'), findsOneWidget);
      apiClient.dispose();
    });

    testWidgets(
      'Navega a Inscripciones, Finanzas, Horario y Kardex desde el shell',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final ApiClient apiClient = ApiClient(
          httpClient: crearMockApi(),
          cacheService: OfflineCacheService(store: _MemoriaStore()),
        );

        await tester.pumpWidget(
          envolverDashboard(
            apiClient: apiClient,
            tareasRepository: MockTareasRepository(latencia: Duration.zero),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('nav-inscripciones')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('inscripciones-view')), findsOneWidget);

        await tester.tap(find.byKey(const Key('nav-finanzas')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('finanzas-view')), findsOneWidget);

        await tester.tap(find.byKey(const Key('nav-horario')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('horario-view')), findsOneWidget);

        await tester.tap(find.byKey(const Key('nav-kardex')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('kardex-view')), findsOneWidget);
        expect(tester.takeException(), isNull);

        apiClient.dispose();
      },
    );

    testWidgets('El coordinador accede al panel de analitica institucional', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final ApiClient apiClient = ApiClient(
        httpClient: crearMockApi(),
        cacheService: OfflineCacheService(store: _MemoriaStore()),
      );

      await tester.pumpWidget(
        envolverDashboard(
          apiClient: apiClient,
          sesion: crearSesionAlumno(
            correo: 'coordinador@edu.uaa.mx',
            rol: 'coordinador',
          ),
          tareasRepository: MockTareasRepository(latencia: Duration.zero),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav-analitica')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('analitica-view')), findsOneWidget);
      expect(find.text('Analitica institucional'), findsOneWidget);
      apiClient.dispose();
    });

    testWidgets('Abre el panel de notificaciones con tareas y avisos', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final ApiClient apiClient = ApiClient(
        httpClient: crearMockApi(),
        cacheService: OfflineCacheService(store: _MemoriaStore()),
      );

      await tester.pumpWidget(
        envolverDashboard(
          apiClient: apiClient,
          tareasRepository: MockTareasRepository(latencia: Duration.zero),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('dashboard-notifications-button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('notificaciones-panel')), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Notificaciones'), findsOneWidget);
      expect(find.text('Periodo de Inscripciones 2026-2'), findsWidgets);
      apiClient.dispose();
    });

    testWidgets('Muestra las notificaciones en hoja inferior en celular', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final ApiClient apiClient = ApiClient(
        httpClient: crearMockApi(),
        cacheService: OfflineCacheService(store: _MemoriaStore()),
        tokenProvider: () async => 'jwt-valido',
        campusIdProvider: () async => 1,
      );

      await tester.pumpWidget(
        envolverDashboard(
          apiClient: apiClient,
          tareasRepository: MockTareasRepository(latencia: Duration.zero),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('dashboard-notifications-button')));
      await tester.pumpAndSettle();

      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.byKey(const Key('notificaciones-panel')), findsOneWidget);
      apiClient.dispose();
    });

    testWidgets(
      'Muestra el menu lateral oculto y lo despliega al pasar el mouse',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final ApiClient apiClient = ApiClient(
          httpClient: crearMockApi(),
          cacheService: OfflineCacheService(store: _MemoriaStore()),
          tokenProvider: () async => 'jwt-valido',
          campusIdProvider: () async => 1,
        );

        await tester.pumpWidget(
          envolverDashboard(
            apiClient: apiClient,
            menuLateralColapsadoInicial: true,
            tareasRepository: MockTareasRepository(latencia: Duration.zero),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('LumenUAA'), findsNothing);
        expect(find.byKey(const Key('nav-inicio')), findsNothing);
        expect(
          find.byKey(const Key('dashboard-sidebar-handle')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('dashboard-sync-button')), findsNothing);

        final TestGesture gesture = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        await gesture.addPointer(location: const Offset(600, 400));
        addTearDown(gesture.removePointer);
        await tester.pumpAndSettle();

        await gesture.moveTo(const Offset(5, 400));
        await tester.pumpAndSettle();

        expect(find.text('LumenUAA'), findsOneWidget);
        expect(find.byKey(const Key('nav-inicio')), findsOneWidget);

        await gesture.moveTo(const Offset(600, 400));
        await tester.pumpAndSettle();

        expect(find.text('LumenUAA'), findsNothing);
        expect(find.byKey(const Key('nav-inicio')), findsNothing);
        apiClient.dispose();
      },
    );

    testWidgets(
      'Recorre cursos con flechas y abre la lista completa de avisos',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final List<Map<String, Object?>> materias = <Map<String, Object?>>[
          ...materiasJsonDemo(),
          <String, Object?>{
            'clave': 'ISC-604',
            'nombre': 'Arquitectura de Software',
            'creditos': 8,
            'id_campus': 1,
            'campus_nombre': 'Campus Central',
            'periodo_semestral': '2026-2',
            'cupo_maximo': 28,
            'cupo_actual': 4,
            'lugares_disponibles': 24,
            'tiene_cupo_disponible': true,
            'prerrequisitos': <String>[],
          },
          <String, Object?>{
            'clave': 'ISC-605',
            'nombre': 'Inteligencia Artificial',
            'creditos': 8,
            'id_campus': 1,
            'campus_nombre': 'Campus Central',
            'periodo_semestral': '2026-2',
            'cupo_maximo': 24,
            'cupo_actual': 20,
            'lugares_disponibles': 4,
            'tiene_cupo_disponible': true,
            'prerrequisitos': <String>[],
          },
        ];
        final Map<String, Object?> informacion = informacionJsonDemo();
        informacion['avisos'] = <Map<String, Object?>>[
          ...(informacion['avisos']! as List<Map<String, Object?>>),
          for (int i = 3; i <= 6; i++)
            <String, Object?>{
              'id_aviso': 'AVI-$i',
              'titulo': 'Aviso institucional $i',
              'resumen': 'Detalle del aviso institucional $i.',
              'id_campus': 1,
              'fecha_publicacion': '2026-11-${10 + i}',
            },
        ];

        final ApiClient apiClient = ApiClient(
          httpClient: crearMockApi(
            materias: materias,
            informacion: informacion,
          ),
          cacheService: OfflineCacheService(store: _MemoriaStore()),
          tokenProvider: () async => 'jwt-valido',
          campusIdProvider: () async => 1,
        );

        await tester.pumpWidget(
          envolverDashboard(
            apiClient: apiClient,
            tareasRepository: MockTareasRepository(latencia: Duration.zero),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('5 cursos'), findsOneWidget);
        expect(find.text('VER TODOS LOS CURSOS'), findsOneWidget);
        expect(
          tester
              .widget<IconButton>(
                find.byKey(const Key('inicio-cursos-siguiente')),
              )
              .onPressed,
          isNotNull,
        );
        await tester.ensureVisible(
          find.byKey(const Key('inicio-cursos-siguiente')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('inicio-cursos-siguiente')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          tester
              .widget<IconButton>(
                find.byKey(const Key('inicio-cursos-anterior')),
              )
              .onPressed,
          isNotNull,
        );

        await tester.ensureVisible(
          find.byKey(const Key('inicio-ver-avisos-button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('inicio-ver-avisos-button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('avisos-lista-completa')), findsOneWidget);
        expect(find.text('6 avisos publicados'), findsOneWidget);
        await tester.tap(find.byTooltip('Cerrar').last);
        await tester.pumpAndSettle();
        apiClient.dispose();
      },
    );

    testWidgets(
      'Abre el menu hamburguesa en celular y navega a un modulo secundario',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final ApiClient apiClient = ApiClient(
          httpClient: crearMockApi(),
          cacheService: OfflineCacheService(store: _MemoriaStore()),
          tokenProvider: () async => 'jwt-valido',
          campusIdProvider: () async => 1,
        );

        await tester.pumpWidget(
          envolverDashboard(
            apiClient: apiClient,
            tareasRepository: MockTareasRepository(latencia: Duration.zero),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('dashboard-menu-button')), findsOneWidget);
        await tester.tap(find.byKey(const Key('dashboard-menu-button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('dashboard-menu-drawer')), findsOneWidget);
        await tester.tap(find.byKey(const Key('drawer-nav-horario')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('horario-view')), findsOneWidget);
        apiClient.dispose();
      },
    );

    testWidgets(
      'Las migas y el boton de regreso conservan la pantalla anterior',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final ApiClient apiClient = ApiClient(
          httpClient: crearMockApi(),
          cacheService: OfflineCacheService(store: _MemoriaStore()),
          tokenProvider: () async => 'jwt-valido',
          campusIdProvider: () async => 1,
        );

        await tester.pumpWidget(
          envolverDashboard(
            apiClient: apiClient,
            tareasRepository: MockTareasRepository(latencia: Duration.zero),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('dashboard-back-section-button')),
          findsNothing,
        );

        await tester.tap(find.byKey(const Key('nav-cursos')));
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<Text>(find.byKey(const Key('dashboard-header-title')))
              .data,
          'Cursos',
        );
        expect(
          find.byKey(const Key('dashboard-back-section-button')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const Key('dashboard-back-section-button')),
        );
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<Text>(find.byKey(const Key('dashboard-header-title')))
              .data,
          'Inicio',
        );

        await tester.tap(find.byKey(const Key('nav-cursos')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('breadcrumb-aula-virtual')));
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<Text>(find.byKey(const Key('dashboard-header-title')))
              .data,
          'Inicio',
        );
        apiClient.dispose();
      },
    );

    testWidgets('Edita el nombre del perfil y actualiza el saludo de Inicio', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final _MemoriaStore store = _MemoriaStore();
      final OfflineCacheService cache = OfflineCacheService(store: store);
      final ApiClient apiClient = ApiClient(
        httpClient: crearMockApi(),
        cacheService: cache,
        tokenProvider: () async => 'jwt-valido',
        campusIdProvider: () async => 1,
      );
      final HttpAuthRepository authRepo = HttpAuthRepository(
        apiClient: apiClient,
        storage: SessionStorage(store: store),
        offlineCache: cache,
        habilitarRetardoProgresivo: false,
      );

      await tester.pumpWidget(
        EsimmaApp(
          apiClient: apiClient,
          authRepository: authRepo,
          sesionInicial: crearSesionAlumno(),
          moduloInicial: 'Aula Virtual',
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('dashboard-profile-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ir a Perfil'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('perfil-editar-nombre')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('perfil-nombre-field')),
        'Angel Azael',
      );
      await tester.tap(find.byKey(const Key('perfil-nombre-guardar')));
      await tester.pumpAndSettle();

      expect(store.datos['auth_nombre'], 'Angel Azael');

      await tester.tap(find.byKey(const Key('breadcrumb-aula-virtual')));
      await tester.pumpAndSettle();

      expect(find.text('Bienvenido, Angel Azael'), findsOneWidget);
      apiClient.dispose();
    });

    testWidgets('No muestra terminos tecnicos en las pantallas del shell', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final ApiClient apiClient = ApiClient(
        httpClient: crearMockApi(),
        cacheService: OfflineCacheService(store: _MemoriaStore()),
      );

      await tester.pumpWidget(
        envolverDashboard(
          apiClient: apiClient,
          tareasRepository: MockTareasRepository(latencia: Duration.zero),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav-perfil')));
      await tester.pumpAndSettle();

      final RegExp prohibidos = RegExp(
        r'\b(shard|nodo|postgres|mongodb|jwt|hash|cache|demo|mock|backend|endpoint|api)\b',
        caseSensitive: false,
      );
      final List<String> textos = tester
          .widgetList<Text>(find.byType(Text))
          .map((Text texto) => texto.data ?? '')
          .where((String texto) => texto.isNotEmpty)
          .toList();
      for (final String texto in textos) {
        expect(
          prohibidos.hasMatch(texto),
          isFalse,
          reason: 'Texto tecnico visible: $texto',
        );
      }

      apiClient.dispose();
    });
  });
}
