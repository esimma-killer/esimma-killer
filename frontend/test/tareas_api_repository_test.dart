import 'dart:convert';

import 'package:esimma_frontend/core/network/api_client.dart';
import 'package:esimma_frontend/core/services/offline_cache_service.dart';
import 'package:esimma_frontend/core/services/session_storage.dart';
import 'package:esimma_frontend/data/repositories/tareas_api_repository.dart';
import 'package:esimma_frontend/domain/entities/tarea_models.dart';
import 'package:esimma_frontend/domain/entities/usuario_sesion.dart';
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
    token: 'token',
    expiraEn: DateTime.now().add(const Duration(hours: 8)),
  );

  Map<String, Object?> tareaJson({bool calificada = false}) {
    return <String, Object?>{
      'id_tarea': 'TAR-API-1',
      'materia_clave': 'ISC-601',
      'materia_nombre': 'Bases de Datos Distribuidas',
      'titulo': 'Practica de API',
      'descripcion': 'Descripcion de prueba',
      'fecha_limite': '2026-12-10T23:59:00',
      'ponderacion': 20,
      'id_campus': 1,
      'estado': calificada ? 'CALIFICADA' : 'PENDIENTE',
      'calificacion': calificada ? 9.1 : null,
      'retroalimentacion': calificada ? 'Bien' : null,
      'id_entrega': calificada ? 'ENT-API-1' : null,
    };
  }

  test('lista, crea, entrega y califica usando los endpoints academicos', () async {
    final List<String> rutas = <String>[];
    final List<Map<String, dynamic>> cuerpos = <Map<String, dynamic>>[];
    bool calificada = false;

    final ApiClient apiClient = ApiClient(
      httpClient: MockClient((http.Request request) async {
        rutas.add(request.url.path);
        if (request.body.isNotEmpty) {
          final Object? body = jsonDecode(request.body);
          if (body is Map<String, dynamic>) {
            cuerpos.add(body);
          }
        }
        if (request.url.path.endsWith('/academico/tareas')) {
          if (request.method == 'POST') {
            return http.Response(jsonEncode(tareaJson()), 201);
          }
          return http.Response(
            jsonEncode(<Object?>[tareaJson(calificada: calificada)]),
            200,
          );
        }
        if (request.url.path.endsWith('/academico/entregas')) {
          return http.Response(
            jsonEncode(<String, Object?>{
              'id_entrega': 'ENT-API-1',
              'id_tarea': 'TAR-API-1',
              'alumno_matricula': 'ID345678',
              'archivo_url': 'https://storage.uaa.mx/entrega.pdf',
              'fecha_entrega': '2026-12-05T10:00:00',
              'hash_sha256': 'abc',
              'estado_entrega': 'A_TIEMPO',
              'es_entrega_a_tiempo': true,
            }),
            201,
          );
        }
        if (request.url.path.endsWith('/calificar')) {
          calificada = true;
          return http.Response(
            jsonEncode(<String, Object?>{'id_entrega': 'ENT-API-1'}),
            200,
          );
        }
        return http.Response('Not found', 404);
      }),
      cacheService: OfflineCacheService(store: _MemoriaStore()),
    );
    final TareasApiRepository repository = TareasApiRepository(apiClient);
    apiClient.tokenProvider = () async => 'token';
    apiClient.campusIdProvider = () async => 1;

    final List<TareaApiModel> tareas = await repository.listarTareas(
      sesion: sesion,
    );
    expect(tareas.single.titulo, 'Practica de API');
    expect(rutas.first, contains('/academico/tareas'));

    final TareaApiModel creada = await repository.crearTarea(
      sesion: sesion,
      borrador: TareaDraft(
        materiaClave: 'ISC-601',
        materiaNombre: 'Bases de Datos Distribuidas',
        titulo: 'Nueva tarea',
        descripcion: 'Contenido',
        fechaLimite: DateTime(2026, 12, 10, 23, 59),
        ponderacion: 20,
        idCampus: 1,
      ),
    );
    expect(creada.idTarea, 'TAR-API-1');
    expect(cuerpos.last['materia_clave'], 'ISC-601');

    final EntregaApiModel entrega = await repository.entregarTarea(
      sesion: sesion,
      tarea: tareas.single,
      archivoUrl: 'https://storage.uaa.mx/entrega.pdf',
      contenidoTexto: 'texto',
    );
    expect(entrega.idEntrega, 'ENT-API-1');
    expect(cuerpos.last['alumno_matricula'], 'ID345678');

    final TareaApiModel calificadaTarea = await repository.calificarEntrega(
      sesion: sesion,
      idTarea: 'TAR-API-1',
      idEntrega: 'ENT-API-1',
      calificacion: 9.1,
      retroalimentacion: 'Bien',
    );
    expect(calificadaTarea.estado, EstadoTarea.calificada);
    expect(calificadaTarea.calificacion, 9.1);
    expect(
      rutas.any((String ruta) => ruta.contains('/entregas/ENT-API-1/calificar')),
      isTrue,
    );

    apiClient.dispose();
  });
}
