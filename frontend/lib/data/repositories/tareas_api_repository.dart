import '../../core/network/api_client.dart';
import '../../domain/entities/tarea_models.dart';
import '../../domain/entities/usuario_sesion.dart';
import '../../domain/exceptions/tareas_exception.dart';
import 'tareas_repository.dart';

// Repositorio real del modulo de tareas conectado a los endpoints academicos
class TareasApiRepository implements TareasRepository {
  final ApiClient _apiClient;

  const TareasApiRepository(this._apiClient);

  String _matricula(UsuarioSesion sesion) {
    final String matricula = sesion.matricula?.trim() ?? '';
    if (matricula.isNotEmpty) return matricula;
    return sesion.correoInstitucional;
  }

  List<dynamic> _lista(Object? json) {
    if (json is List<dynamic>) {
      return json;
    }
    return const <dynamic>[];
  }

  @override
  Future<List<TareaApiModel>> listarTareas({
    required UsuarioSesion sesion,
  }) async {
    final Object? json = await _apiClient.getJson(
      '/academico/tareas',
      queryParameters: sesion.idCampus == null
          ? null
          : <String, String>{'id_campus': sesion.idCampus.toString()},
    );
    return _lista(json)
        .whereType<Map<String, dynamic>>()
        .map(TareaApiModel.fromJson)
        .toList(growable: false);
  }

  @override
  Future<List<EntregaApiModel>> listarEntregas({
    required UsuarioSesion sesion,
    String? idTarea,
  }) async {
    final Map<String, String> query = <String, String>{};
    if (idTarea != null && idTarea.isNotEmpty) {
      query['id_tarea'] = idTarea;
    }
    if (sesion.idCampus != null) {
      query['id_campus'] = sesion.idCampus.toString();
    }
    final Object? json = await _apiClient.getJson(
      '/academico/entregas',
      queryParameters: query.isEmpty ? null : query,
    );
    return _lista(json)
        .whereType<Map<String, dynamic>>()
        .map(EntregaApiModel.fromJson)
        .toList(growable: false);
  }

  @override
  Future<EntregaApiModel> entregarTarea({
    required UsuarioSesion sesion,
    required TareaApiModel tarea,
    required String archivoUrl,
    required String contenidoTexto,
  }) async {
    final String idEntrega =
        'ENT-${DateTime.now().millisecondsSinceEpoch}';
    final Object? json = await _apiClient.postJson(
      '/academico/entregas',
      body: <String, Object?>{
        'id_entrega': idEntrega,
        'id_tarea': tarea.idTarea,
        'alumno_matricula': _matricula(sesion),
        'archivo_url': archivoUrl.trim(),
        'contenido_texto': contenidoTexto.trim(),
      },
    );
    if (json is Map<String, dynamic>) {
      return EntregaApiModel.fromJson(json);
    }
    throw const TareasException('No fue posible registrar la entrega.');
  }

  @override
  Future<TareaApiModel> crearTarea({
    required UsuarioSesion sesion,
    required TareaDraft borrador,
  }) async {
    final Object? json = await _apiClient.postJson(
      '/academico/tareas',
      body: <String, Object?>{
        'id_tarea': 'TAR-${DateTime.now().millisecondsSinceEpoch}',
        'materia_clave': borrador.materiaClave,
        'titulo': borrador.titulo.trim(),
        'descripcion': borrador.descripcion.trim(),
        'fecha_limite': borrador.fechaLimite.toUtc().toIso8601String(),
        'ponderacion': borrador.ponderacion,
      },
    );
    if (json is Map<String, dynamic>) {
      return TareaApiModel.fromJson(json);
    }
    throw const TareasException('No fue posible publicar la tarea.');
  }

  @override
  Future<TareaApiModel> calificarEntrega({
    required UsuarioSesion sesion,
    required String idTarea,
    String? idEntrega,
    required double calificacion,
    required String retroalimentacion,
  }) async {
    if (idEntrega == null || idEntrega.isEmpty) {
      throw const TareasException('La entrega seleccionada no es valida.');
    }
    final Object? respuesta = await _apiClient.postJson(
      '/academico/entregas/${Uri.encodeComponent(idEntrega)}/calificar',
      body: <String, Object?>{
        'calificacion': calificacion,
        'retroalimentacion': retroalimentacion.trim(),
      },
    );
    final List<TareaApiModel> tareas = await listarTareas(sesion: sesion);
    TareaApiModel? tareaCalificada;
    for (final TareaApiModel tarea in tareas) {
      if (tarea.idTarea == idTarea) {
        tareaCalificada = tarea;
        break;
      }
    }
    if (tareaCalificada == null) {
      throw const TareasException('La tarea calificada no se encontro.');
    }
    if (respuesta is Map<String, dynamic>) {
      final double? nota = (respuesta['calificacion'] as num?)?.toDouble();
      if (nota != null) {
        return tareaCalificada.copyWith(
          estado: EstadoTarea.calificada,
          calificacion: nota,
          retroalimentacion: respuesta['retroalimentacion']?.toString(),
        );
      }
    }
    return tareaCalificada;
  }

  @override
  Future<List<CalificacionApiModel>> listarCalificaciones({
    required UsuarioSesion sesion,
    String? periodo,
  }) async {
    final Object? json = await _apiClient.getJson(
      '/academico/calificaciones',
      queryParameters: periodo == null || periodo.isEmpty
          ? null
          : <String, String>{'periodo': periodo},
    );
    return _lista(json)
        .whereType<Map<String, dynamic>>()
        .map(CalificacionApiModel.fromJson)
        .toList(growable: false);
  }
}
