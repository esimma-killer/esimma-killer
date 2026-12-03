import 'dart:convert';

import 'package:esimma_frontend/core/network/api_client.dart';
import 'package:esimma_frontend/core/services/offline_cache_service.dart';
import 'package:esimma_frontend/core/services/session_storage.dart';
import 'package:esimma_frontend/data/repositories/mock_auth_repository.dart';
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
    'E-SIIMA abre su pantalla informativa y no el dashboard de Aula',
    (WidgetTester tester) async {
      final _StoreMemoria store = _StoreMemoria();
      final ApiClient apiClient = ApiClient(
        httpClient: MockClient((http.Request request) async {
          return http.Response(jsonEncode(<String, Object?>{}), 200);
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
          sesionInicial: UsuarioSesion(
            idUsuario: '2001',
            correoInstitucional: 'profesor.central@edu.uaa.mx',
            rolBackend: 'profesor',
            idCampus: 1,
            token: 'token-demo',
            expiraEn: DateTime.now().add(const Duration(hours: 8)),
          ),
          moduloInicial: 'E-SIIMA',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('siima-placeholder-screen')), findsOneWidget);
      expect(find.text('Gestion de tareas'), findsNothing);
      expect(find.byKey(const Key('dashboard-tareas-section')), findsNothing);
      apiClient.dispose();
    },
  );
}
