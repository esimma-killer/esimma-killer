import '../../core/network/api_client.dart';

// Resumen tipado de una materia devuelta por /api/v1/academico/materias
class MateriaApiModel {
  final String clave;
  final String nombre;
  final int creditos;
  final int cupoMaximo;
  final int cupoDisponible;
  final int idCampus;
  final String periodoSemestral;

  const MateriaApiModel({
    required this.clave,
    required this.nombre,
    required this.creditos,
    required this.cupoMaximo,
    required this.cupoDisponible,
    required this.idCampus,
    required this.periodoSemestral,
  });

  // Construye el modelo desde el JSON devuelto por FastAPI
  factory MateriaApiModel.fromJson(Map<String, dynamic> json) {
    return MateriaApiModel(
      clave: (json['clave'] ?? '').toString(),
      nombre: (json['nombre'] ?? '').toString(),
      creditos: (json['creditos'] as num?)?.toInt() ?? 0,
      cupoMaximo: (json['cupo_maximo'] as num?)?.toInt() ?? 0,
      cupoDisponible: (json['cupo_disponible'] as num?)?.toInt() ?? 0,
      idCampus: (json['id_campus'] as num?)?.toInt() ?? 1,
      periodoSemestral: (json['periodo_semestral'] ?? '').toString(),
    );
  }
}

// Resumen de salud de la API devuelto por /api/v1/health
class EstadoSaludApi {
  final String status;
  final String appName;
  final String version;
  final Map<String, String> shardsStatus;

  const EstadoSaludApi({
    required this.status,
    required this.appName,
    required this.version,
    required this.shardsStatus,
  });

  // Construye el estado de salud desde el JSON de /api/v1/health
  factory EstadoSaludApi.fromJson(Map<String, dynamic> json) {
    final Map<String, String> shards = <String, String>{};
    final Object? rawShards = json['shards_status'];
    if (rawShards is Map<String, dynamic>) {
      for (final MapEntry<String, dynamic> entry in rawShards.entries) {
        shards[entry.key] = entry.value.toString();
      }
    }
    return EstadoSaludApi(
      status: (json['status'] ?? 'desconocido').toString(),
      appName: (json['app_name'] ?? 'E-SIIMA API').toString(),
      version: (json['version'] ?? '').toString(),
      shardsStatus: shards,
    );
  }
}

// Repositorio HTTP con respaldo en cache local para los endpoints del backend FastAPI
class ApiPortalRepository {
  final ApiClient _apiClient;

  const ApiPortalRepository(this._apiClient);

  // Obtiene la cartelera institucional de /api/v1/informacion con respaldo offline
  Future<RespuestaApi<Map<String, dynamic>>> obtenerInformacionInstitucional() {
    return _apiClient.getConCache<Map<String, dynamic>>(
      ruta: '/informacion',
      claveCache: 'informacion_institucional',
      incluirAuth: false,
      parser: (Object? json) {
        if (json is Map<String, dynamic>) {
          return json;
        }
        return <String, dynamic>{};
      },
    );
  }

  // Obtiene el estado de salud y shards de /api/v1/health con respaldo offline
  Future<RespuestaApi<EstadoSaludApi>> obtenerEstadoSalud() {
    return _apiClient.getConCache<EstadoSaludApi>(
      ruta: '/health',
      claveCache: 'estado_salud_api',
      incluirAuth: false,
      parser: (Object? json) {
        if (json is Map<String, dynamic>) {
          return EstadoSaludApi.fromJson(json);
        }
        return const EstadoSaludApi(
          status: 'desconocido',
          appName: 'E-SIIMA API',
          version: '',
          shardsStatus: <String, String>{},
        );
      },
    );
  }

  // Lista las materias del campus desde /api/v1/academico/materias con cache offline
  Future<RespuestaApi<List<MateriaApiModel>>> listarMaterias({int? idCampus}) {
    final Map<String, String>? query = idCampus == null
        ? null
        : <String, String>{'id_campus': idCampus.toString()};
    final String claveCache = idCampus == null
        ? 'materias_todas'
        : 'materias_campus_$idCampus';

    return _apiClient.getConCache<List<MateriaApiModel>>(
      ruta: '/academico/materias',
      queryParameters: query,
      claveCache: claveCache,
      parser: (Object? json) {
        if (json is List<dynamic>) {
          return json
              .whereType<Map<String, dynamic>>()
              .map(MateriaApiModel.fromJson)
              .toList();
        }
        return <MateriaApiModel>[];
      },
    );
  }

  // Lista inscripciones activas con cache offline
  Future<RespuestaApi<List<Map<String, dynamic>>>> listarInscripciones() {
    return _apiClient.getConCache<List<Map<String, dynamic>>>(
      ruta: '/academico/inscripciones',
      claveCache: 'inscripciones',
      parser: (Object? json) {
        if (json is List<dynamic>) {
          return json.whereType<Map<String, dynamic>>().toList();
        }
        return <Map<String, dynamic>>[];
      },
    );
  }

  // Registra una nueva inscripcion en POST /api/v1/academico/inscripciones
  Future<Map<String, dynamic>> crearInscripcion({
    required String folio,
    required String alumnoMatricula,
    required String materiaClave,
    required String periodo,
  }) async {
    final Object? json = await _apiClient.postJson(
      '/academico/inscripciones',
      body: <String, Object?>{
        'folio': folio,
        'alumno_matricula': alumnoMatricula,
        'materia_clave': materiaClave,
        'periodo': periodo,
      },
    );
    if (json is Map<String, dynamic>) {
      return json;
    }
    return <String, dynamic>{};
  }

  // Registra una entrega de tarea en POST /api/v1/academico/entregas
  Future<Map<String, dynamic>> registrarEntrega({
    required String idEntrega,
    required String idTarea,
    required String alumnoMatricula,
    required String archivoUrl,
    required String contenidoTexto,
  }) async {
    final Object? json = await _apiClient.postJson(
      '/academico/entregas',
      body: <String, Object?>{
        'id_entrega': idEntrega,
        'id_tarea': idTarea,
        'alumno_matricula': alumnoMatricula,
        'archivo_url': archivoUrl,
        'contenido_texto': contenidoTexto,
      },
    );
    if (json is Map<String, dynamic>) {
      return json;
    }
    return <String, dynamic>{};
  }

  // Lista pagos con cache offline
  Future<RespuestaApi<List<Map<String, dynamic>>>> listarPagos({
    String? alumnoMatricula,
  }) {
    final Map<String, String>? query =
        alumnoMatricula == null || alumnoMatricula.isEmpty
        ? null
        : <String, String>{'alumno_matricula': alumnoMatricula};
    final String claveCache = alumnoMatricula == null || alumnoMatricula.isEmpty
        ? 'pagos_todos'
        : 'pagos_$alumnoMatricula';

    return _apiClient.getConCache<List<Map<String, dynamic>>>(
      ruta: '/pagos',
      queryParameters: query,
      claveCache: claveCache,
      parser: (Object? json) {
        if (json is List<dynamic>) {
          return json.whereType<Map<String, dynamic>>().toList();
        }
        return <Map<String, dynamic>>[];
      },
    );
  }

  // Consulta bitacora protegida por rol coordinador (/api/v1/academico/auditoria)
  Future<List<Map<String, dynamic>>> consultarAuditoria() async {
    final Object? json = await _apiClient.getJson('/academico/auditoria');
    if (json is List<dynamic>) {
      return json.whereType<Map<String, dynamic>>().toList();
    }
    return <Map<String, dynamic>>[];
  }
}
