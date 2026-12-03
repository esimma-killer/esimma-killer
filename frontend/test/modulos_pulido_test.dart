import 'package:esimma_frontend/core/network/api_client.dart';
import 'package:esimma_frontend/core/services/offline_cache_service.dart';
import 'package:esimma_frontend/core/services/session_storage.dart';
import 'package:esimma_frontend/core/theme/app_theme.dart';
import 'package:esimma_frontend/data/repositories/api_portal_repository.dart';
import 'package:esimma_frontend/domain/entities/tarea_models.dart';
import 'package:esimma_frontend/domain/entities/usuario_sesion.dart';
import 'package:esimma_frontend/presentation/screens/finanzas_view.dart';
import 'package:esimma_frontend/presentation/screens/horario_view.dart';
import 'package:esimma_frontend/presentation/screens/inscripciones_view.dart';
import 'package:esimma_frontend/presentation/screens/kardex_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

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
  final UsuarioSesion sesion = UsuarioSesion(
    idUsuario: 'ID345678',
    correoInstitucional: 'alumno.central@edu.uaa.mx',
    rolBackend: 'estudiante',
    idCampus: 1,
    token: 'token-prueba',
    expiraEn: DateTime.now().add(const Duration(hours: 48)),
  );

  const List<MateriaApiModel> materias = <MateriaApiModel>[
    MateriaApiModel(
      clave: 'ISC-601',
      nombre: 'Bases de Datos Distribuidas',
      creditos: 8,
      idCampus: 1,
      campusNombre: 'Campus Central',
      periodoSemestral: '2026-2',
      cupoMaximo: 30,
      cupoActual: 14,
      lugaresDisponibles: 16,
      tieneCupoDisponible: true,
      prerrequisitos: <String>['ISC-401'],
    ),
    MateriaApiModel(
      clave: 'ISC-605',
      nombre: 'Ingenieria de Software',
      creditos: 8,
      idCampus: 1,
      campusNombre: 'Campus Central',
      periodoSemestral: '2026-2',
      cupoMaximo: 25,
      cupoActual: 25,
      lugaresDisponibles: 0,
      tieneCupoDisponible: false,
    ),
  ];

  const List<InscripcionApiModel> inscripciones = <InscripcionApiModel>[
    InscripcionApiModel(
      folio: 'INS-001',
      alumnoMatricula: 'ID345678',
      alumnoNombre: 'Alumno de Prueba',
      materiaClave: 'ISC-601',
      materiaNombre: 'Bases de Datos Distribuidas',
      idCampus: 1,
      periodo: '2026-2',
      fechaInscripcion: '2026-08-15',
      estado: 'CONFIRMADA',
      cupoRestante: 16,
    ),
  ];

  const List<CalificacionApiModel> calificaciones = <CalificacionApiModel>[
    CalificacionApiModel(
      materiaClave: 'ISC-601',
      materiaNombre: 'Bases de Datos Distribuidas',
      periodo: '2026-2',
      valor: 9.2,
      retroalimentacion: 'Buen analisis de dependencias funcionales.',
      aprobada: true,
    ),
  ];

  ApiClient crearApi() {
    return ApiClient(
      httpClient: MockClient((http.Request request) async {
        if (request.url.path.endsWith('/pagos')) {
          return http.Response('[]', 200);
        }
        return http.Response('{}', 200);
      }),
      cacheService: OfflineCacheService(store: _MemoriaStore()),
    );
  }

  testWidgets('Los modulos nuevos no desbordan en movil, tablet y escritorio', (
    WidgetTester tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final double ancho in <double>[360, 768, 1024, 1440, 1920]) {
      tester.view.physicalSize = Size(ancho, 900);
      tester.view.devicePixelRatio = 1;

      final ApiClient apiClient = crearApi();
      final ApiPortalRepository repository = ApiPortalRepository(apiClient);

      final List<Widget> vistas = <Widget>[
        InscripcionesView(
          sesion: sesion,
          repository: repository,
          materias: materias,
          inscripciones: inscripciones,
          periodo: '2026-2',
          onActualizar: () async {},
        ),
        FinanzasView(sesion: sesion, repository: repository),
        HorarioView(sesion: sesion, materias: materias, periodo: '2026-2'),
        KardexView(
          sesion: sesion,
          materias: materias,
          inscripciones: inscripciones,
          calificaciones: calificaciones,
          periodo: '2026-2',
        ),
      ];

      for (final Widget vista in vistas) {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(body: vista),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: '${vista.runtimeType} en $ancho px',
        );
      }

      apiClient.dispose();
    }
  });
}
