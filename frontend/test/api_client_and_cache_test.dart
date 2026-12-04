import 'dart:async';
import 'dart:convert';

import 'package:esimma_frontend/core/network/api_client.dart';
import 'package:esimma_frontend/core/services/offline_cache_service.dart';
import 'package:esimma_frontend/core/services/session_storage.dart';
import 'package:esimma_frontend/data/repositories/http_auth_repository.dart';
import 'package:esimma_frontend/domain/entities/usuario_sesion.dart';
import 'package:esimma_frontend/domain/exceptions/api_exception.dart';
import 'package:esimma_frontend/domain/exceptions/auth_exception.dart';
import 'package:esimma_frontend/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

// Almacen en memoria para aislar cache offline y sesion en pruebas
class _StoreEnMemoria implements SecureKeyValueStore {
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
  group('ApiClient: Bearer JWT, errores HTTP y renovacion en 401', () {
    test(
      'Inyecta automaticamente Authorization Bearer y X-Campus-ID',
      () async {
        String? authRecibido;
        String? campusRecibido;

        final MockClient mockHttp = MockClient((http.Request request) async {
          authRecibido = request.headers['Authorization'];
          campusRecibido = request.headers['X-Campus-ID'];
          return http.Response(jsonEncode(<String, Object?>{'ok': true}), 200);
        });

        final ApiClient client = ApiClient(
          baseUrl: 'http://127.0.0.1:8000/api/v1',
          httpClient: mockHttp,
          cacheService: OfflineCacheService(store: _StoreEnMemoria()),
          tokenProvider: () async => 'jwt-token-valido',
          campusIdProvider: () async => 2,
        );

        final Object? resp = await client.getJson('/academico/materias');
        expect(resp, isA<Map<String, dynamic>>());
        expect(authRecibido, 'Bearer jwt-token-valido');
        expect(campusRecibido, '2');
        expect(client.estaFueraDeLinea, isFalse);

        authRecibido = 'pendiente';
        campusRecibido = 'pendiente';
        await client.getJson('/informacion', incluirAuth: false);
        expect(authRecibido, isNull);
        expect(campusRecibido, isNull);
        client.dispose();
      },
    );

    test(
      'Mapea correctamente 400, 403, 404, 500, timeout y sin conexion',
      () async {
        int escenario = 403;
        final MockClient mockHttp = MockClient((http.Request request) async {
          switch (escenario) {
            case 400:
              return http.Response(
                jsonEncode(<String, Object?>{
                  'error': 'CupoAgotadoError',
                  'mensaje': 'La materia ya no tiene cupo disponible.',
                }),
                400,
              );
            case 403:
              return http.Response(
                jsonEncode(<String, Object?>{
                  'detail': 'No tienes permisos para acceder a este recurso.',
                }),
                403,
              );
            case 404:
              return http.Response(
                jsonEncode(<String, Object?>{
                  'mensaje': 'Materia no encontrada.',
                }),
                404,
              );
            case 500:
              return http.Response('Internal Server Error', 500);
            case -1:
              throw TimeoutException('timeout');
            default:
              throw http.ClientException('Sin red');
          }
        });

        final ApiClient client = ApiClient(
          httpClient: mockHttp,
          cacheService: OfflineCacheService(store: _StoreEnMemoria()),
          tokenProvider: () async => 'token-prueba-errores',
        );

        escenario = 400;
        await expectLater(
          client.getJson('/academico/inscripciones'),
          throwsA(
            predicate<ApiException>(
              (ApiException e) =>
                  e.type == ApiErrorType.validacion &&
                  e.statusCode == 400 &&
                  e.message.contains('cupo disponible'),
            ),
          ),
        );

        escenario = 403;
        await expectLater(
          client.getJson('/academico/auditoria'),
          throwsA(
            predicate<ApiException>(
              (ApiException e) =>
                  e.type == ApiErrorType.sinPermisos && e.statusCode == 403,
            ),
          ),
        );

        escenario = 404;
        await expectLater(
          client.getJson('/academico/alumnos/NOEXISTE'),
          throwsA(
            predicate<ApiException>(
              (ApiException e) =>
                  e.type == ApiErrorType.noEncontrado &&
                  e.statusCode == 404 &&
                  e.message == 'Materia no encontrada.',
            ),
          ),
        );

        escenario = 500;
        await expectLater(
          client.getJson('/academico/materias'),
          throwsA(
            predicate<ApiException>(
              (ApiException e) =>
                  e.type == ApiErrorType.servidor && e.statusCode == 500,
            ),
          ),
        );

        escenario = -1;
        await expectLater(
          client.getJson('/academico/materias'),
          throwsA(
            predicate<ApiException>(
              (ApiException e) =>
                  e.type == ApiErrorType.tiempoAgotado && e.esFalloDeRed,
            ),
          ),
        );

        escenario = -2;
        await expectLater(
          client.getJson('/academico/materias'),
          throwsA(
            predicate<ApiException>(
              (ApiException e) =>
                  e.type == ApiErrorType.sinConexion && e.esFalloDeRed,
            ),
          ),
        );
        expect(client.estaFueraDeLinea, isTrue);
        client.dispose();
      },
    );

    test(
      'Renueva el token JWT en 401 y reintenta la peticion automaticamente',
      () async {
        int llamadas = 0;
        final List<String?> tokensEnviados = <String?>[];

        final MockClient mockHttp = MockClient((http.Request request) async {
          llamadas++;
          tokensEnviados.add(request.headers['Authorization']);
          if (llamadas == 1) {
            return http.Response(
              jsonEncode(<String, Object?>{'detail': 'Token expirado'}),
              401,
            );
          }
          return http.Response(
            jsonEncode(<Map<String, Object?>>[
              <String, Object?>{
                'clave': 'ISC-301',
                'nombre': 'Sistemas Distribuidos',
              },
            ]),
            200,
          );
        });

        final ApiClient client = ApiClient(
          httpClient: mockHttp,
          cacheService: OfflineCacheService(store: _StoreEnMemoria()),
          tokenProvider: () async => 'token-viejo',
          onRefreshToken: () async => 'token-renovado',
        );

        final Object? resp = await client.getJson('/academico/materias');
        expect(resp, isA<List<dynamic>>());
        expect(llamadas, 2);
        expect(tokensEnviados, <String?>[
          'Bearer token-viejo',
          'Bearer token-renovado',
        ]);
        client.dispose();
      },
    );

    test(
      'Comparte una sola renovacion JWT entre peticiones simultaneas',
      () async {
        int refreshLlamadas = 0;
        final Completer<void> liberarRefresh = Completer<void>();

        final MockClient mockHttp = MockClient((http.Request request) async {
          if (request.headers['Authorization'] == 'Bearer token-viejo') {
            return http.Response(
              jsonEncode(<String, Object?>{'detail': 'Token expirado'}),
              401,
            );
          }
          return http.Response(jsonEncode(<String, Object?>{'ok': true}), 200);
        });

        final ApiClient client = ApiClient(
          httpClient: mockHttp,
          cacheService: OfflineCacheService(store: _StoreEnMemoria()),
          tokenProvider: () async => 'token-viejo',
          onRefreshToken: () async {
            refreshLlamadas++;
            await liberarRefresh.future;
            return 'token-renovado';
          },
        );

        final List<Future<Object?>> peticiones = <Future<Object?>>[
          client.getJson('/academico/materias'),
          client.getJson('/academico/inscripciones'),
          client.getJson('/pagos'),
        ];

        await Future<void>.delayed(Duration.zero);
        expect(refreshLlamadas, 1);

        liberarRefresh.complete();
        final List<Object?> respuestas = await Future.wait(peticiones);
        expect(respuestas, hasLength(3));
        expect(refreshLlamadas, 1);
        client.dispose();
      },
    );

    test('Notifica onErrorHttp en 403, 404, 500 y timeout', () async {
      int escenario = 403;
      final List<ApiErrorType> errores = <ApiErrorType>[];
      final MockClient mockHttp = MockClient((http.Request request) async {
        switch (escenario) {
          case 403:
            return http.Response('{}', 403);
          case 404:
            return http.Response('{}', 404);
          case 500:
            return http.Response('{}', 500);
          default:
            throw TimeoutException('timeout');
        }
      });

      final ApiClient client = ApiClient(
        httpClient: mockHttp,
        cacheService: OfflineCacheService(store: _StoreEnMemoria()),
        tokenProvider: () async => 'token-prueba',
      );
      client.onErrorHttp = (ApiException error) => errores.add(error.type);

      for (final int codigo in <int>[403, 404, 500]) {
        escenario = codigo;
        await expectLater(
          client.getJson('/academico/materias'),
          throwsA(anything),
        );
      }
      escenario = -1;
      await expectLater(
        client.getJson('/academico/materias'),
        throwsA(anything),
      );

      expect(errores, <ApiErrorType>[
        ApiErrorType.sinPermisos,
        ApiErrorType.noEncontrado,
        ApiErrorType.servidor,
        ApiErrorType.tiempoAgotado,
      ]);
      client.dispose();
    });

    test('Notifica onSesionExpirada si el 401 no se puede renovar', () async {
      String? motivoNotificado;

      final MockClient mockHttp = MockClient((http.Request request) async {
        return http.Response(
          jsonEncode(<String, Object?>{'detail': 'Token invalido.'}),
          401,
        );
      });

      final ApiClient client = ApiClient(
        httpClient: mockHttp,
        cacheService: OfflineCacheService(store: _StoreEnMemoria()),
        tokenProvider: () async => 'token-corrupto',
        onRefreshToken: () async => null,
        onSesionExpirada: (String motivo) async {
          motivoNotificado = motivo;
        },
      );

      await expectLater(
        client.getJson('/academico/auditoria'),
        throwsA(
          predicate<ApiException>(
            (ApiException e) => e.type == ApiErrorType.noAutorizado,
          ),
        ),
      );
      expect(motivoNotificado, 'Token invalido.');
      client.dispose();
    });

    test(
      'Bloquea en cliente peticiones privadas sin token sin salir a la red',
      () async {
        int llamadasRed = 0;
        String? motivoNotificado;

        final MockClient mockHttp = MockClient((http.Request request) async {
          llamadasRed++;
          return http.Response('{}', 200);
        });

        final ApiClient client = ApiClient(
          httpClient: mockHttp,
          cacheService: OfflineCacheService(store: _StoreEnMemoria()),
          tokenProvider: () async => null,
          onSesionExpirada: (String motivo) async {
            motivoNotificado = motivo;
          },
        );

        await expectLater(
          client.getJson('/pagos'),
          throwsA(
            predicate<ApiException>(
              (ApiException e) =>
                  e.type == ApiErrorType.noAutorizado && e.statusCode == 401,
            ),
          ),
        );
        expect(llamadasRed, 0);
        expect(motivoNotificado, isNotNull);
        client.dispose();
      },
    );
  });

  group('HttpAuthRepository conectado al contrato FastAPI (/api/v1/auth)', () {
    test(
      'Autentica con /auth/login + /auth/me, guarda JWT y renueva con /auth/refresh',
      () async {
        final _StoreEnMemoria store = _StoreEnMemoria();
        final MockClient mockHttp = MockClient((http.Request request) async {
          if (request.url.path.endsWith('/auth/login')) {
            final Map<String, dynamic> body =
                jsonDecode(request.body) as Map<String, dynamic>;
            if (body['correo_institucional'] == 'alumno.central@edu.uaa.mx' &&
                body['password'] == 'AlumnoCentral123!') {
              return http.Response(
                jsonEncode(<String, Object?>{
                  'access_token': 'real-jwt-access-1',
                  'refresh_token': 'real-jwt-refresh-1',
                  'token_type': 'bearer',
                }),
                200,
              );
            }
            return http.Response(
              jsonEncode(<String, Object?>{
                'detail': 'Credenciales invalidas.',
              }),
              401,
            );
          }
          if (request.url.path.endsWith('/auth/me')) {
            expect(
              request.headers['Authorization'],
              'Bearer real-jwt-access-1',
            );
            return http.Response(
              jsonEncode(<String, Object?>{
                'id_usuario': '1001',
                'correo_institucional': 'alumno.central@edu.uaa.mx',
                'rol': 'estudiante',
                'activo': true,
                'id_campus': 1,
              }),
              200,
            );
          }
          if (request.url.path.endsWith('/auth/refresh')) {
            return http.Response(
              jsonEncode(<String, Object?>{
                'access_token': 'real-jwt-access-2',
                'refresh_token': 'real-jwt-refresh-2',
                'token_type': 'bearer',
              }),
              200,
            );
          }
          return http.Response('Not found', 404);
        });

        final ApiClient apiClient = ApiClient(
          httpClient: mockHttp,
          cacheService: OfflineCacheService(store: store),
        );
        final HttpAuthRepository authRepo = HttpAuthRepository(
          apiClient: apiClient,
          storage: SessionStorage(store: store),
          habilitarRetardoProgresivo: false,
        );

        final UsuarioSesion sesion = await authRepo.iniciarSesion(
          correo: 'alumno.central@edu.uaa.mx',
          password: 'AlumnoCentral123!',
        );
        expect(sesion.idUsuario, '1001');
        expect(sesion.rolBackend, 'estudiante');
        expect(sesion.idCampus, 1);
        expect(sesion.token, 'real-jwt-access-1');
        expect(sesion.refreshToken, 'real-jwt-refresh-1');
        expect(store.datos['auth_token'], 'real-jwt-access-1');
        expect(store.datos['auth_refresh_token'], 'real-jwt-refresh-1');

        final UsuarioSesion? renovada = await authRepo.renovarSesion();
        expect(renovada, isNotNull);
        expect(renovada!.token, 'real-jwt-access-2');
        expect(store.datos['auth_token'], 'real-jwt-access-2');

        // Contrasena incorrecta devuelve AuthException limpia
        await expectLater(
          authRepo.iniciarSesion(
            correo: 'alumno.central@edu.uaa.mx',
            password: 'ClaveIncorrecta',
          ),
          throwsA(isA<AuthException>()),
        );

        apiClient.dispose();
      },
    );
  });

  group('Cache fuera de linea y banner offline en la interfaz', () {
    test('El cache expira automaticamente despues de 24 horas', () async {
      final _StoreEnMemoria store = _StoreEnMemoria();
      DateTime ahora = DateTime(2026, 12, 1, 10, 0);
      final OfflineCacheService cache = OfflineCacheService(
        store: store,
        reloj: () => ahora,
      );

      await cache.guardarJson('materias_campus_1', <String, Object?>{
        'clave': 'ISC-301',
      });
      expect(await cache.leerJson('materias_campus_1'), isNotNull);

      ahora = ahora.add(const Duration(hours: 24, seconds: 1));
      expect(await cache.leerJson('materias_campus_1'), isNull);
      expect(
        store.datos.containsKey(
          '${OfflineCacheService.prefijoCache}materias_campus_1',
        ),
        isFalse,
      );
    });

    test('Cerrar sesion elimina tokens y todo el cache offline', () async {
      final _StoreEnMemoria store = _StoreEnMemoria();
      final OfflineCacheService cache = OfflineCacheService(store: store);
      await cache.guardarJson('materias_campus_1', <String, Object?>{
        'clave': 'ISC-301',
      });
      await cache.guardarJson('pagos_ID345678', <String, Object?>{
        'folio': 'PAG-1',
      });

      final SessionStorage storage = SessionStorage(store: store);
      await storage.guardarSesion(
        UsuarioSesion(
          idUsuario: '1001',
          correoInstitucional: 'alumno.central@edu.uaa.mx',
          rolBackend: 'estudiante',
          idCampus: 1,
          token: 'token',
          refreshToken: 'refresh',
          expiraEn: DateTime.now().add(const Duration(hours: 1)),
        ),
      );

      final ApiClient apiClient = ApiClient(
        httpClient: MockClient((http.Request request) async {
          return http.Response('{}', 200);
        }),
        cacheService: cache,
      );
      final HttpAuthRepository repo = HttpAuthRepository(
        apiClient: apiClient,
        storage: storage,
        offlineCache: cache,
      );

      await repo.cerrarSesion();

      expect(store.datos['auth_token'], isNull);
      expect(
        store.datos.keys.where(
          (String key) => key.startsWith(OfflineCacheService.prefijoCache),
        ),
        isEmpty,
      );
      apiClient.dispose();
    });

    test(
      'Una sesion expirada al restaurar tambien limpia el cache offline',
      () async {
        final _StoreEnMemoria store = _StoreEnMemoria();
        DateTime ahora = DateTime(2026, 12, 1, 10, 0);
        final OfflineCacheService cache = OfflineCacheService(
          store: store,
          reloj: () => ahora,
        );
        await cache.guardarJson('materias_campus_1', <String, Object?>{
          'clave': 'ISC-301',
        });

        final SessionStorage storage = SessionStorage(
          store: store,
          reloj: () => ahora,
        );
        await storage.guardarSesion(
          UsuarioSesion(
            correoInstitucional: 'alumno.central@edu.uaa.mx',
            rolBackend: 'estudiante',
            idCampus: 1,
            token: 'token',
            expiraEn: ahora.add(const Duration(hours: 1)),
          ),
        );

        ahora = ahora.add(const Duration(hours: 2));
        final ApiClient apiClient = ApiClient(
          httpClient: MockClient((http.Request request) async {
            return http.Response('{}', 200);
          }),
          cacheService: cache,
        );
        final HttpAuthRepository repo = HttpAuthRepository(
          apiClient: apiClient,
          storage: storage,
          offlineCache: cache,
          reloj: () => ahora,
        );

        expect(await repo.restaurarSesion(), isNull);
        expect(
          store.datos.keys.where(
            (String key) => key.startsWith(OfflineCacheService.prefijoCache),
          ),
          isEmpty,
        );
        apiClient.dispose();
      },
    );

    testWidgets(
      'Guarda materias en cache, muestra banner offline al desconectar y se recupera al reconectar',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(820, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final _StoreEnMemoria store = _StoreEnMemoria();
        bool servidorDisponible = true;

        final MockClient mockHttp = MockClient((http.Request request) async {
          if (!servidorDisponible) {
            throw http.ClientException('Connection refused');
          }
          if (request.url.path.endsWith('/health')) {
            return http.Response(
              jsonEncode(<String, Object?>{'status': 'ok'}),
              200,
            );
          }
          if (request.url.path.endsWith('/academico/materias')) {
            return http.Response(
              jsonEncode(<Map<String, Object?>>[
                <String, Object?>{
                  'clave': 'ISC-301',
                  'nombre': 'Sistemas Distribuidos',
                  'creditos': 8,
                  'cupo_maximo': 30,
                  'cupo_disponible': 12,
                  'id_campus': 1,
                  'periodo_semestral': '2026-2',
                },
                <String, Object?>{
                  'clave': 'ISC-305',
                  'nombre': 'Bases de Datos Avanzadas',
                  'creditos': 8,
                  'cupo_maximo': 30,
                  'cupo_disponible': 18,
                  'id_campus': 1,
                  'periodo_semestral': '2026-2',
                },
              ]),
              200,
            );
          }
          if (request.url.path.endsWith('/academico/inscripciones')) {
            return http.Response(jsonEncode(<Object?>[]), 200);
          }
          if (request.url.path.endsWith('/informacion')) {
            return http.Response(
              jsonEncode(<String, Object?>{'avisos': <Object?>[]}),
              200,
            );
          }
          return http.Response('Not found', 404);
        });

        final ApiClient apiClient = ApiClient(
          httpClient: mockHttp,
          cacheService: OfflineCacheService(store: store),
        );
        final HttpAuthRepository authRepo = HttpAuthRepository(
          apiClient: apiClient,
          storage: SessionStorage(store: store),
          habilitarRetardoProgresivo: false,
        );

        final UsuarioSesion sesionVigente = UsuarioSesion(
          idUsuario: '1001',
          correoInstitucional: 'alumno.central@edu.uaa.mx',
          rolBackend: 'estudiante',
          idCampus: 1,
          token: 'real-jwt-access',
          refreshToken: 'real-jwt-refresh',
          expiraEn: DateTime.now().add(const Duration(hours: 48)),
        );

        await tester.pumpWidget(
          EsimmaApp(
            apiClient: apiClient,
            authRepository: authRepo,
            sesionInicial: sesionVigente,
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));

        // 1. Con conexion: abre AULA VIRTUAL y sincroniza 2 materias desde la API
        await tester.tap(find.text('AULA VIRTUAL').first);
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byKey(const Key('inicio-cursos-carrusel')),
            matching: find.text('2 cursos'),
          ),
          findsOneWidget,
        );
        expect(find.byKey(const Key('offline-status-banner')), findsNothing);

        // 2. Corta la red y espera la sincronizacion automatica: sirve desde cache
        servidorDisponible = false;
        await tester.pump(const Duration(seconds: 21));
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byKey(const Key('inicio-cursos-carrusel')),
            matching: find.text('2 cursos'),
          ),
          findsOneWidget,
        );
        expect(find.byKey(const Key('dashboard-cache-chip')), findsOneWidget);
        expect(find.byKey(const Key('offline-status-banner')), findsOneWidget);
        expect(
          find.text('Modo fuera de linea · Mostrando datos guardados'),
          findsOneWidget,
        );

        // 3. Restaura la red y pulsa Reintentar en el banner: debe desaparecer el indicador offline
        servidorDisponible = true;
        await tester.tap(find.byKey(const Key('offline-retry-button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('offline-status-banner')), findsNothing);
        apiClient.dispose();
      },
    );

    testWidgets(
      'Un HTTP 401 no renovable redirige automaticamente a la pantalla de Login',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(820, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final _StoreEnMemoria store = _StoreEnMemoria();
        final MockClient mockHttp = MockClient((http.Request request) async {
          if (request.url.path.endsWith('/auth/refresh')) {
            return http.Response(
              jsonEncode(<String, Object?>{'detail': 'Refresh token vencido.'}),
              401,
            );
          }
          return http.Response(
            jsonEncode(<String, Object?>{'detail': 'Token expirado.'}),
            401,
          );
        });

        final ApiClient apiClient = ApiClient(
          httpClient: mockHttp,
          cacheService: OfflineCacheService(store: store),
        );
        final HttpAuthRepository authRepo = HttpAuthRepository(
          apiClient: apiClient,
          storage: SessionStorage(store: store),
          habilitarRetardoProgresivo: false,
        );

        final UsuarioSesion sesionVigente = UsuarioSesion(
          idUsuario: '1001',
          correoInstitucional: 'alumno.central@edu.uaa.mx',
          rolBackend: 'estudiante',
          idCampus: 1,
          token: 'token-vencido-en-servidor',
          refreshToken: 'refresh-vencido',
          expiraEn: DateTime.now().add(const Duration(hours: 48)),
        );

        await tester.pumpWidget(
          EsimmaApp(
            apiClient: apiClient,
            authRepository: authRepo,
            sesionInicial: sesionVigente,
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));

        // Al abrir AULA VIRTUAL recibe 401 -> refresh falla -> redirige automaticamente al Login
        await tester.tap(find.text('AULA VIRTUAL').first);
        await tester.pumpAndSettle();

        expect(find.text('Bienvenido'), findsOneWidget);
        expect(find.text('Token expirado.'), findsOneWidget);
        apiClient.dispose();
      },
    );
  });
}
