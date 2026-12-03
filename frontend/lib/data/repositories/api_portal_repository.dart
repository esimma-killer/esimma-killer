import '../../core/network/api_client.dart';
import '../../domain/entities/pago_models.dart';
import '../../domain/entities/usuario_sesion.dart';

// Filtros locales simples para el modulo de cursos
enum FiltroCursos { todas, conCupo, miCampus }

// Resumen tipado de una materia devuelta por /api/v1/academico/materias
class MateriaApiModel {
  final String clave;
  final String nombre;
  final int creditos;
  final int idCampus;
  final String campusNombre;
  final String periodoSemestral;
  final int cupoMaximo;
  final int cupoActual;
  final int lugaresDisponibles;
  final bool tieneCupoDisponible;
  final List<String> prerrequisitos;

  const MateriaApiModel({
    required this.clave,
    required this.nombre,
    required this.creditos,
    required this.idCampus,
    required this.campusNombre,
    required this.periodoSemestral,
    required this.cupoMaximo,
    required this.cupoActual,
    required this.lugaresDisponibles,
    required this.tieneCupoDisponible,
    this.prerrequisitos = const <String>[],
  });

  // Alias compatible con usos previos del campo cupo_disponible
  int get cupoDisponible => lugaresDisponibles;

  // Calcula la proporcion de lugares ocupados en rango [0, 1]
  double get porcentajeOcupacion {
    if (cupoMaximo <= 0) {
      return 0.0;
    }
    return (cupoActual / cupoMaximo).clamp(0.0, 1.0);
  }

  // Calcula la proporcion de lugares disponibles en rango [0, 1]
  double get porcentajeDisponibilidad {
    if (cupoMaximo <= 0) {
      return 0.0;
    }
    return (lugaresDisponibles / cupoMaximo).clamp(0.0, 1.0);
  }

  // Construye el modelo desde el JSON devuelto por FastAPI (MateriaResponse)
  factory MateriaApiModel.fromJson(Map<String, dynamic> json) {
    final int idCampus = (json['id_campus'] as num?)?.toInt() ?? 1;
    final int cupoMaximo = ((json['cupo_maximo'] as num?)?.toInt() ?? 0).clamp(
      0,
      100000,
    );
    final int? rawLugares =
        (json['lugares_disponibles'] as num?)?.toInt() ??
        (json['cupo_disponible'] as num?)?.toInt();
    final int? rawActual = (json['cupo_actual'] as num?)?.toInt();

    final int lugaresDisponibles =
        (rawLugares ??
                (rawActual != null ? (cupoMaximo - rawActual) : cupoMaximo))
            .clamp(0, cupoMaximo > 0 ? cupoMaximo : 100000);
    final int cupoActual = (rawActual ?? (cupoMaximo - lugaresDisponibles))
        .clamp(0, cupoMaximo > 0 ? cupoMaximo : 100000);

    final bool tieneCupo = json['tiene_cupo_disponible'] is bool
        ? json['tiene_cupo_disponible'] as bool
        : lugaresDisponibles > 0;

    final String campusRaw = (json['campus_nombre'] ?? '').toString().trim();
    final String campusNombre = _normalizarNombreCampus(campusRaw, idCampus);

    final List<String> prerrequisitos = <String>[];
    final Object? rawPrerreq = json['prerrequisitos'];
    if (rawPrerreq is List<dynamic>) {
      for (final Object? item in rawPrerreq) {
        final String valor = (item ?? '').toString().trim();
        if (valor.isNotEmpty) {
          prerrequisitos.add(valor);
        }
      }
    }

    return MateriaApiModel(
      clave: (json['clave'] ?? '').toString().trim(),
      nombre: (json['nombre'] ?? '').toString().trim(),
      creditos: (json['creditos'] as num?)?.toInt() ?? 0,
      idCampus: idCampus,
      campusNombre: campusNombre,
      periodoSemestral: (json['periodo_semestral'] ?? '').toString().trim(),
      cupoMaximo: cupoMaximo,
      cupoActual: cupoActual,
      lugaresDisponibles: lugaresDisponibles,
      tieneCupoDisponible: tieneCupo,
      prerrequisitos: List<String>.unmodifiable(prerrequisitos),
    );
  }

  static String _normalizarNombreCampus(String raw, int idCampus) {
    final String upper = raw.trim().toUpperCase();
    if (upper.isEmpty || upper == 'CENTRAL' || upper == 'CAMPUS CENTRAL') {
      return idCampus == 2 ? 'Campus Sur' : 'Campus Central';
    }
    if (upper == 'SUR' || upper == 'CAMPUS SUR') {
      return 'Campus Sur';
    }
    return raw.trim();
  }
}

// Modelo tipado de una inscripcion devuelta por /api/v1/academico/inscripciones
class InscripcionApiModel {
  final String folio;
  final String alumnoMatricula;
  final String alumnoNombre;
  final String materiaClave;
  final String materiaNombre;
  final int idCampus;
  final String periodo;
  final String fechaInscripcion;
  final String estado;
  final int? cupoRestante;

  const InscripcionApiModel({
    required this.folio,
    required this.alumnoMatricula,
    required this.alumnoNombre,
    required this.materiaClave,
    required this.materiaNombre,
    required this.idCampus,
    required this.periodo,
    required this.fechaInscripcion,
    required this.estado,
    this.cupoRestante,
  });

  // Indica si la inscripcion sigue vigente
  bool get estaActiva {
    final String normalizado = estado.trim().toUpperCase();
    return normalizado != 'CANCELADA' && normalizado != 'BAJA';
  }

  // Construye el modelo desde InscripcionResponse de FastAPI sin campos sensibles
  factory InscripcionApiModel.fromJson(Map<String, dynamic> json) {
    return InscripcionApiModel(
      folio: (json['folio'] ?? '').toString().trim(),
      alumnoMatricula: (json['alumno_matricula'] ?? '').toString().trim(),
      alumnoNombre: (json['alumno_nombre'] ?? '').toString().trim(),
      materiaClave: (json['materia_clave'] ?? '').toString().trim(),
      materiaNombre: (json['materia_nombre'] ?? '').toString().trim(),
      idCampus: (json['id_campus'] as num?)?.toInt() ?? 1,
      periodo: (json['periodo'] ?? '').toString().trim(),
      fechaInscripcion: (json['fecha_inscripcion'] ?? '').toString().trim(),
      estado: (json['estado'] ?? 'CONFIRMADA').toString().trim(),
      cupoRestante: (json['cupo_restante'] as num?)?.toInt(),
    );
  }
}

// Aviso institucional simplificado proveniente de /api/v1/informacion
class AvisoApiModel {
  final String idAviso;
  final String titulo;
  final String resumen;
  final int idCampus;
  final String fechaPublicacion;

  const AvisoApiModel({
    required this.idAviso,
    required this.titulo,
    required this.resumen,
    required this.idCampus,
    required this.fechaPublicacion,
  });

  // Devuelve el nombre legible del campus del aviso
  String get campusEtiqueta {
    if (idCampus == 1) {
      return 'Campus Central';
    }
    if (idCampus == 2) {
      return 'Campus Sur';
    }
    return 'Institucional';
  }

  // Construye el aviso desde AvisoInstitucionalModel de FastAPI
  factory AvisoApiModel.fromJson(Map<String, dynamic> json) {
    return AvisoApiModel(
      idAviso: (json['id_aviso'] ?? '').toString().trim(),
      titulo: (json['titulo'] ?? '').toString().trim(),
      resumen: (json['resumen'] ?? '').toString().trim(),
      idCampus: (json['id_campus'] as num?)?.toInt() ?? 1,
      fechaPublicacion: (json['fecha_publicacion'] ?? '').toString().trim(),
    );
  }

  // Extrae hasta limite avisos recientes priorizando el campus del usuario
  static List<AvisoApiModel> extraerDesdeInformacion(
    Map<String, dynamic> payload, {
    int? idCampus,
    int limite = 3,
  }) {
    final Object? rawAvisos = payload['avisos'];
    if (rawAvisos is! List<dynamic>) {
      return const <AvisoApiModel>[];
    }

    final List<AvisoApiModel> todos = rawAvisos
        .whereType<Map<String, dynamic>>()
        .map(AvisoApiModel.fromJson)
        .where((AvisoApiModel aviso) => aviso.titulo.isNotEmpty)
        .toList();

    if (todos.isEmpty || limite <= 0) {
      return const <AvisoApiModel>[];
    }

    if (idCampus == null) {
      return todos.take(limite).toList();
    }

    final List<AvisoApiModel> delCampus = todos
        .where((AvisoApiModel aviso) => aviso.idCampus == idCampus)
        .toList();
    final List<AvisoApiModel> otros = todos
        .where((AvisoApiModel aviso) => aviso.idCampus != idCampus)
        .toList();

    return <AvisoApiModel>[...delCampus, ...otros].take(limite).toList();
  }
}

// Evento del calendario escolar proveniente de /api/v1/informacion
class EventoCalendarioApiModel {
  final String evento;
  final String fechaRaw;
  final DateTime? fecha;

  const EventoCalendarioApiModel({
    required this.evento,
    required this.fechaRaw,
    this.fecha,
  });

  // Construye un evento del calendario escolar desde calendario_escolar de FastAPI
  factory EventoCalendarioApiModel.fromJson(Map<String, dynamic> json) {
    final String fechaTexto = (json['fecha'] ?? '').toString().trim();
    return EventoCalendarioApiModel(
      evento: (json['evento'] ?? '').toString().trim(),
      fechaRaw: fechaTexto,
      fecha: DateTime.tryParse(fechaTexto),
    );
  }
}

// Paquete tipado de /api/v1/informacion usado en el inicio del Aula Virtual
class InformacionDashboardApiModel {
  final String periodoActual;
  final List<AvisoApiModel> avisos;
  final List<EventoCalendarioApiModel> eventosCalendario;

  const InformacionDashboardApiModel({
    required this.periodoActual,
    required this.avisos,
    required this.eventosCalendario,
  });

  // Extrae periodo, avisos recientes y fechas del calendario desde /api/v1/informacion
  factory InformacionDashboardApiModel.fromPayload(
    Map<String, dynamic> payload, {
    int? idCampus,
    int limiteAvisos = 3,
  }) {
    final List<EventoCalendarioApiModel> eventos = <EventoCalendarioApiModel>[];
    final Object? rawEventos = payload['calendario_escolar'];
    if (rawEventos is List<dynamic>) {
      for (final Object? item in rawEventos) {
        if (item is Map<String, dynamic>) {
          final EventoCalendarioApiModel parsed =
              EventoCalendarioApiModel.fromJson(item);
          if (parsed.evento.isNotEmpty) {
            eventos.add(parsed);
          }
        }
      }
    }

    return InformacionDashboardApiModel(
      periodoActual: (payload['periodo_actual'] ?? '').toString().trim(),
      avisos: AvisoApiModel.extraerDesdeInformacion(
        payload,
        idCampus: idCampus,
        limite: limiteAvisos,
      ),
      eventosCalendario: List<EventoCalendarioApiModel>.unmodifiable(eventos),
    );
  }
}

// Metricas reales consolidadas para el tablero principal de Inicio
class DashboardResumenDatos {
  final int totalMateriasCampus;
  final int totalInscripcionesActivas;
  final String campusYShard;
  final bool desdeCache;
  final bool sinConexion;

  const DashboardResumenDatos({
    required this.totalMateriasCampus,
    required this.totalInscripcionesActivas,
    required this.campusYShard,
    required this.desdeCache,
    required this.sinConexion,
  });

  // Nombre legible del campus sin terminologia interna
  String get campus => campusYShard;

  // Etiqueta sobria del estado de red para el resumen
  String get etiquetaConexion {
    if (sinConexion) {
      return 'Sin conexion';
    }
    if (desdeCache) {
      return 'Datos guardados';
    }
    return 'En linea';
  }
}

// Utilidades puras para filtrado de cursos, participantes y metricas del dashboard
class CursoHelpers {
  const CursoHelpers._();

  // Filtra materias localmente por texto (clave o nombre) y criterio simple
  static List<MateriaApiModel> filtrarMaterias({
    required List<MateriaApiModel> materias,
    String consulta = '',
    FiltroCursos filtro = FiltroCursos.todas,
    int? idCampusUsuario,
  }) {
    final String texto = consulta.trim().toLowerCase();

    return materias.where((MateriaApiModel materia) {
      if (texto.isNotEmpty) {
        final bool coincideClave = materia.clave.toLowerCase().contains(texto);
        final bool coincideNombre = materia.nombre.toLowerCase().contains(
          texto,
        );
        if (!coincideClave && !coincideNombre) {
          return false;
        }
      }

      switch (filtro) {
        case FiltroCursos.todas:
          return true;
        case FiltroCursos.conCupo:
          return materia.tieneCupoDisponible && materia.lugaresDisponibles > 0;
        case FiltroCursos.miCampus:
          if (idCampusUsuario == null) {
            return true;
          }
          return materia.idCampus == idCampusUsuario;
      }
    }).toList();
  }

  // Agrupa inscripciones activas por materia_clave filtrando por campus y evitando duplicados
  static Map<String, List<InscripcionApiModel>> agruparParticipantesPorMateria(
    List<InscripcionApiModel> inscripciones, {
    int? idCampus,
  }) {
    final Map<String, List<InscripcionApiModel>> agrupado =
        <String, List<InscripcionApiModel>>{};
    final Map<String, Set<String>> matriculasVistas = <String, Set<String>>{};

    for (final InscripcionApiModel inscripcion in inscripciones) {
      if (!inscripcion.estaActiva) {
        continue;
      }
      if (idCampus != null && inscripcion.idCampus != idCampus) {
        continue;
      }

      final String clave = inscripcion.materiaClave.trim().toUpperCase();
      if (clave.isEmpty) {
        continue;
      }

      final String matriculaKey = inscripcion.alumnoMatricula
          .trim()
          .toUpperCase();
      final Set<String> vistas = matriculasVistas.putIfAbsent(
        clave,
        () => <String>{},
      );
      if (matriculaKey.isNotEmpty && !vistas.add(matriculaKey)) {
        continue;
      }

      agrupado
          .putIfAbsent(clave, () => <InscripcionApiModel>[])
          .add(inscripcion);
    }

    return agrupado;
  }

  // Devuelve los participantes de una materia especifica en el campus correspondiente
  static List<InscripcionApiModel> participantesDeMateria({
    required List<InscripcionApiModel> inscripciones,
    required String materiaClave,
    int? idCampus,
  }) {
    final Map<String, List<InscripcionApiModel>> agrupado =
        agruparParticipantesPorMateria(inscripciones, idCampus: idCampus);
    return agrupado[materiaClave.trim().toUpperCase()] ??
        const <InscripcionApiModel>[];
  }

  // Detecta si una inscripcion corresponde al usuario autenticado sin usar CURP ni correo
  static bool esUsuarioActual(
    InscripcionApiModel inscripcion,
    UsuarioSesion sesion,
  ) {
    final String matricula = inscripcion.alumnoMatricula.trim().toUpperCase();
    if (matricula.isEmpty) {
      return false;
    }

    final String? idUsuario = sesion.idUsuario?.trim().toUpperCase();
    if (idUsuario != null && idUsuario.isNotEmpty && idUsuario == matricula) {
      return true;
    }

    final String prefijoCorreo = sesion.correoInstitucional
        .split('@')
        .first
        .trim()
        .toUpperCase();
    if (prefijoCorreo == matricula) {
      return true;
    }

    final RegExp digitosExp = RegExp(r'(\d{5,8})');
    final RegExpMatch? matchCorreo = digitosExp.firstMatch(prefijoCorreo);
    final RegExpMatch? matchMatricula = digitosExp.firstMatch(matricula);
    if (matchCorreo != null &&
        matchMatricula != null &&
        matchCorreo.group(1) == matchMatricula.group(1)) {
      return true;
    }

    return false;
  }

  // Calcula conteos reales para el resumen del dashboard de Inicio
  static DashboardResumenDatos calcularResumenDashboard({
    required List<MateriaApiModel> materias,
    required List<InscripcionApiModel> inscripciones,
    required UsuarioSesion sesion,
    required bool desdeCache,
    required bool sinConexion,
  }) {
    final int? campusUsuario = sesion.idCampus;

    final int totalMaterias = campusUsuario == null
        ? materias.length
        : materias
              .where((MateriaApiModel m) => m.idCampus == campusUsuario)
              .length;

    final int totalInscripciones = inscripciones.where((
      InscripcionApiModel ins,
    ) {
      if (!ins.estaActiva) {
        return false;
      }
      if (campusUsuario == null) {
        return true;
      }
      return ins.idCampus == campusUsuario;
    }).length;

    return DashboardResumenDatos(
      totalMateriasCampus: totalMaterias,
      totalInscripcionesActivas: totalInscripciones,
      campusYShard: sesion.campusConShard,
      desdeCache: desdeCache,
      sinConexion: sinConexion,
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

  // Obtiene periodo, avisos recientes y calendario escolar desde /api/v1/informacion
  Future<RespuestaApi<InformacionDashboardApiModel>> obtenerResumenInformacion({
    int? idCampus,
    int limiteAvisos = 3,
  }) async {
    final RespuestaApi<Map<String, dynamic>> respuesta =
        await obtenerInformacionInstitucional();
    return RespuestaApi<InformacionDashboardApiModel>(
      datos: InformacionDashboardApiModel.fromPayload(
        respuesta.datos,
        idCampus: idCampus,
        limiteAvisos: limiteAvisos,
      ),
      desdeCache: respuesta.desdeCache,
      actualizadoEn: respuesta.actualizadoEn,
    );
  }

  // Obtiene hasta limite avisos recientes desde /api/v1/informacion con cache offline
  Future<RespuestaApi<List<AvisoApiModel>>> listarAvisosRecientes({
    int? idCampus,
    int limite = 3,
  }) async {
    final RespuestaApi<Map<String, dynamic>> respuesta =
        await obtenerInformacionInstitucional();
    return RespuestaApi<List<AvisoApiModel>>(
      datos: AvisoApiModel.extraerDesdeInformacion(
        respuesta.datos,
        idCampus: idCampus,
        limite: limite,
      ),
      desdeCache: respuesta.desdeCache,
      actualizadoEn: respuesta.actualizadoEn,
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

  // Lista inscripciones activas tipadas con cache offline
  Future<RespuestaApi<List<InscripcionApiModel>>> listarInscripciones() {
    return _apiClient.getConCache<List<InscripcionApiModel>>(
      ruta: '/academico/inscripciones',
      claveCache: 'inscripciones',
      parser: (Object? json) {
        if (json is List<dynamic>) {
          return json
              .whereType<Map<String, dynamic>>()
              .map(InscripcionApiModel.fromJson)
              .toList();
        }
        return <InscripcionApiModel>[];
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

  // Consulta el horario semanal de referencia del campus
  Future<RespuestaApi<List<Map<String, dynamic>>>> listarHorarios({
    int? idCampus,
  }) {
    final Map<String, String>? query = idCampus == null
        ? null
        : <String, String>{'id_campus': idCampus.toString()};
    return _apiClient.getConCache<List<Map<String, dynamic>>>(
      ruta: '/academico/horarios',
      queryParameters: query,
      claveCache: idCampus == null
          ? 'horarios_todos'
          : 'horarios_campus_$idCampus',
      parser: (Object? json) {
        if (json is List<dynamic>) {
          return json.whereType<Map<String, dynamic>>().toList();
        }
        return <Map<String, dynamic>>[];
      },
    );
  }

  // Consulta las metricas consolidadas de analitica institucional
  Future<Map<String, dynamic>> obtenerMetricasAnalitica({int? idCampus}) async {
    final Object? json = await _apiClient.getJson(
      '/analitica/metricas',
      queryParameters: idCampus == null
          ? null
          : <String, String>{'id_campus': idCampus.toString()},
    );
    if (json is Map<String, dynamic>) {
      return json;
    }
    return <String, dynamic>{};
  }

  // Construye la URL de una grafica PNG protegida por el token de la sesion
  String urlGraficaAnalitica(String tipo, {int? idCampus}) {
    final String campus = idCampus == null ? '' : '&id_campus=$idCampus';
    return '${_apiClient.baseUrl}/analitica/graficas/$tipo?formato=png$campus';
  }

  // Registra un pago simulado en POST /api/v1/pagos y devuelve el folio y estatus
  Future<PagoApiModel> procesarPago({
    required String folio,
    required String alumnoMatricula,
    required double monto,
    required String concepto,
    required String referenciaBancaria,
    required int idCampus,
  }) async {
    final Object? json = await _apiClient.postJson(
      '/pagos',
      body: <String, Object?>{
        'folio': folio,
        'alumno_matricula': alumnoMatricula,
        'monto': monto,
        'concepto': concepto,
        'referencia_bancaria': referenciaBancaria,
        'id_campus': idCampus,
      },
    );
    if (json is Map<String, dynamic>) {
      return PagoApiModel.fromJson(json);
    }
    return PagoApiModel(
      folio: folio,
      alumnoMatricula: alumnoMatricula,
      monto: monto,
      concepto: concepto,
      estatus: 'RECHAZADO',
      estaAprobado: false,
      referenciaBancaria: referenciaBancaria,
      fechaCreacion: '',
      motivoRechazo: 'No fue posible registrar el pago.',
    );
  }

  // Consulta un pago por folio con respaldo en cache local
  Future<PagoApiModel?> obtenerPagoPorFolio(String folio) async {
    final RespuestaApi<List<Map<String, dynamic>>> respuesta =
        await listarPagos();
    for (final Map<String, dynamic> item in respuesta.datos) {
      if ((item['folio'] ?? '').toString() == folio) {
        return PagoApiModel.fromJson(item);
      }
    }
    return null;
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
