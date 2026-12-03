import 'dart:convert';

import 'package:esimma_frontend/core/network/api_client.dart';
import 'package:esimma_frontend/core/services/offline_cache_service.dart';
import 'package:esimma_frontend/core/services/session_storage.dart';
import 'package:esimma_frontend/data/repositories/mock_auth_repository.dart';
import 'package:esimma_frontend/data/repositories/mock_tareas_repository.dart';
import 'package:esimma_frontend/domain/entities/tarea_models.dart';
import 'package:esimma_frontend/domain/entities/usuario_sesion.dart';
import 'package:esimma_frontend/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _StoreMemoria implements SecureKeyValueStore {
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
  testWidgets(
    'EsimmaApp comparte la misma instancia mock entre docente y alumno',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final _StoreMemoria store = _StoreMemoria();
      final MockTareasRepository tareas = MockTareasRepository(
        latencia: Duration.zero,
      );
      final UsuarioSesion docente = UsuarioSesion(
        idUsuario: '2001',
        correoInstitucional: 'profesor.central@edu.uaa.mx',
        rolBackend: 'profesor',
        idCampus: 1,
        token: 'docente',
        expiraEn: DateTime.now().add(const Duration(hours: 8)),
      );
      final UsuarioSesion alumno = UsuarioSesion(
        idUsuario: '1001',
        correoInstitucional: 'alumno.central@edu.uaa.mx',
        rolBackend: 'estudiante',
        idCampus: 1,
        token: 'alumno',
        expiraEn: DateTime.now().add(const Duration(hours: 8)),
      );

      await tareas.crearTarea(
        sesion: docente,
        borrador: TareaDraft(
          materiaClave: 'ISC-601',
          materiaNombre: 'Bases de Datos Distribuidas',
          titulo: 'Tarea compartida entre sesiones',
          descripcion: 'Publicada por el docente y visible para el alumno.',
          fechaLimite: DateTime.now().add(const Duration(days: 2)),
          ponderacion: 20,
          idCampus: 1,
        ),
      );

      final ApiClient apiClient = ApiClient(
        httpClient: MockClient((http.Request request) async {
          if (request.url.path.endsWith('/academico/materias')) {
            return http.Response(jsonEncode(<Object?>[]), 200);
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
          return http.Response('{}', 200);
        }),
        cacheService: OfflineCacheService(store: store),
      );

      await tester.pumpWidget(
        EsimmaApp(
          apiClient: apiClient,
          authRepository: MockAuthRepository(
            storage: SessionStorage(store: store),
            latenciaSimulada: Duration.zero,
          ),
          sesionInicial: alumno,
          moduloInicial: 'Aula Virtual',
          tareasRepository: tareas,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav-tareas')));
      await tester.pumpAndSettle();

      expect(find.text('Tarea compartida entre sesiones'), findsOneWidget);
      apiClient.dispose();
    },
  );
}
