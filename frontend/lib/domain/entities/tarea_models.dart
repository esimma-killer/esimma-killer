// Estados visuales de una tarea academica
enum EstadoTarea { pendiente, entregada, calificada, vencida }

// Puntualidad calculada por el backend al registrar una entrega
enum EstadoPuntualidad { aTiempo, tardia }

// Etiquetas simples para mostrar en la interfaz
extension EstadoTareaEtiqueta on EstadoTarea {
  String get etiqueta {
    switch (this) {
      case EstadoTarea.pendiente:
        return 'Pendiente';
      case EstadoTarea.entregada:
        return 'Entregada';
      case EstadoTarea.calificada:
        return 'Calificada';
      case EstadoTarea.vencida:
        return 'Vencida';
    }
  }
}

extension EstadoPuntualidadEtiqueta on EstadoPuntualidad {
  String get etiqueta {
    switch (this) {
      case EstadoPuntualidad.aTiempo:
        return 'A tiempo';
      case EstadoPuntualidad.tardia:
        return 'Tardia';
    }
  }
}

// Tarea academica tal como la consume la interfaz
class TareaApiModel {
  final String idTarea;
  final String materiaClave;
  final String materiaNombre;
  final String titulo;
  final String descripcion;
  final DateTime fechaLimite;
  final double ponderacion;
  final int idCampus;
  final EstadoTarea estado;
  final double? calificacion;
  final String? retroalimentacion;
  final String? idEntrega;
  final bool esDemo;

  const TareaApiModel({
    required this.idTarea,
    required this.materiaClave,
    required this.materiaNombre,
    required this.titulo,
    required this.descripcion,
    required this.fechaLimite,
    required this.ponderacion,
    required this.idCampus,
    required this.estado,
    this.calificacion,
    this.retroalimentacion,
    this.idEntrega,
    this.esDemo = false,
  });

  // Construye una tarea desde el JSON del backend o del repositorio mock
  factory TareaApiModel.fromJson(Map<String, dynamic> json) {
    final Object? calificacionRaw = json['calificacion'];
    final double? calificacion = calificacionRaw == null
        ? null
        : _numero(calificacionRaw);
    final String? idEntrega = json['id_entrega']?.toString();
    final String? estadoRaw = json['estado']?.toString();

    return TareaApiModel(
      idTarea: (json['id_tarea'] ?? '').toString(),
      materiaClave: (json['materia_clave'] ?? '').toString(),
      materiaNombre: (json['materia_nombre'] ?? '').toString(),
      titulo: (json['titulo'] ?? '').toString(),
      descripcion: (json['descripcion'] ?? '').toString(),
      fechaLimite: _fecha(json['fecha_limite']),
      ponderacion: _numero(json['ponderacion']).toDouble(),
      idCampus: _entero(json['id_campus']),
      estado: _estadoTarea(
        estadoRaw,
        calificacion: calificacion,
        idEntrega: idEntrega,
      ),
      calificacion: calificacion,
      retroalimentacion: json['retroalimentacion']?.toString(),
      idEntrega: idEntrega,
      esDemo: json['es_demo'] == true,
    );
  }

  // Devuelve una copia con los campos que cambian durante el flujo
  TareaApiModel copyWith({
    EstadoTarea? estado,
    double? calificacion,
    String? retroalimentacion,
    String? idEntrega,
    bool? esDemo,
  }) {
    return TareaApiModel(
      idTarea: idTarea,
      materiaClave: materiaClave,
      materiaNombre: materiaNombre,
      titulo: titulo,
      descripcion: descripcion,
      fechaLimite: fechaLimite,
      ponderacion: ponderacion,
      idCampus: idCampus,
      estado: estado ?? this.estado,
      calificacion: calificacion ?? this.calificacion,
      retroalimentacion: retroalimentacion ?? this.retroalimentacion,
      idEntrega: idEntrega ?? this.idEntrega,
      esDemo: esDemo ?? this.esDemo,
    );
  }

  // Indica si la tarea ya no admite una entrega normal
  bool estaVencida(DateTime referencia) {
    return estado == EstadoTarea.vencida ||
        (estado == EstadoTarea.pendiente && referencia.isAfter(fechaLimite));
  }

  // Indica si la tarea ya fue evaluada
  bool get estaCalificada =>
      estado == EstadoTarea.calificada && calificacion != null;
}

// Borrador usado por el formulario docente para publicar una tarea
class TareaDraft {
  final String materiaClave;
  final String materiaNombre;
  final String titulo;
  final String descripcion;
  final DateTime fechaLimite;
  final double ponderacion;
  final int idCampus;

  const TareaDraft({
    required this.materiaClave,
    required this.materiaNombre,
    required this.titulo,
    required this.descripcion,
    required this.fechaLimite,
    required this.ponderacion,
    required this.idCampus,
  });
}

// Entrega registrada por un alumno
class EntregaApiModel {
  final String idEntrega;
  final String idTarea;
  final String alumnoMatricula;
  final String archivoUrl;
  final DateTime fechaEntrega;
  final String hashSha256;
  final EstadoPuntualidad estadoPuntualidad;
  final double? calificacion;
  final String? retroalimentacion;
  final bool esDemo;

  const EntregaApiModel({
    required this.idEntrega,
    required this.idTarea,
    required this.alumnoMatricula,
    required this.archivoUrl,
    required this.fechaEntrega,
    required this.hashSha256,
    required this.estadoPuntualidad,
    this.calificacion,
    this.retroalimentacion,
    this.esDemo = false,
  });

  // Construye una entrega desde el JSON del backend o del mock
  factory EntregaApiModel.fromJson(Map<String, dynamic> json) {
    final String? estadoRaw =
        (json['estado_puntualidad'] ?? json['estado_entrega'])?.toString();
    final bool aTiempo =
        json['es_entrega_a_tiempo'] == true ||
        estadoRaw?.toUpperCase() == 'A_TIEMPO';

    return EntregaApiModel(
      idEntrega: (json['id_entrega'] ?? '').toString(),
      idTarea: (json['id_tarea'] ?? '').toString(),
      alumnoMatricula: (json['alumno_matricula'] ?? '').toString(),
      archivoUrl: (json['archivo_url'] ?? '').toString(),
      fechaEntrega: _fecha(json['fecha_entrega']),
      hashSha256: (json['hash_sha256'] ?? '').toString(),
      estadoPuntualidad: aTiempo
          ? EstadoPuntualidad.aTiempo
          : EstadoPuntualidad.tardia,
      calificacion: json['calificacion'] == null
          ? null
          : _numero(json['calificacion']),
      retroalimentacion: json['retroalimentacion']?.toString(),
      esDemo: json['es_demo'] == true,
    );
  }

  // Version corta del hash para tarjetas y tablas
  String get hashCorto {
    if (hashSha256.length <= 12) {
      return hashSha256;
    }
    return '${hashSha256.substring(0, 12)}...';
  }
}

// Calificacion final de una materia en un periodo
class CalificacionApiModel {
  final String materiaClave;
  final String materiaNombre;
  final String periodo;
  final double valor;
  final String retroalimentacion;
  final bool aprobada;

  const CalificacionApiModel({
    required this.materiaClave,
    required this.materiaNombre,
    required this.periodo,
    required this.valor,
    required this.retroalimentacion,
    required this.aprobada,
  });

  // Construye una calificacion desde el JSON del backend o del mock
  factory CalificacionApiModel.fromJson(Map<String, dynamic> json) {
    final double valor = _numero(
      json['valor_ponderado'] ?? json['valor'] ?? 0,
    ).toDouble();
    final Object? aprobadaRaw = json['esta_aprobada'] ?? json['aprobada'];

    return CalificacionApiModel(
      materiaClave: (json['materia_clave'] ?? '').toString(),
      materiaNombre: (json['materia_nombre'] ?? '').toString(),
      periodo: (json['periodo'] ?? '').toString(),
      valor: valor,
      retroalimentacion: (json['retroalimentacion'] ?? '').toString(),
      aprobada: aprobadaRaw is bool ? aprobadaRaw : valor >= 6.0,
    );
  }
}

// Resumen calculado para la vista de calificaciones
class ResumenCalificaciones {
  final List<CalificacionApiModel> calificaciones;

  const ResumenCalificaciones(this.calificaciones);

  // Promedio simple de las materias con calificacion
  double get promedio {
    if (calificaciones.isEmpty) {
      return 0;
    }
    final double suma = calificaciones.fold<double>(
      0,
      (double total, CalificacionApiModel item) => total + item.valor,
    );
    return suma / calificaciones.length;
  }

  // Cantidad de materias aprobadas
  int get aprobadas =>
      calificaciones.where((CalificacionApiModel item) => item.aprobada).length;
}

// Convierte valores numericos de JSON a double de forma tolerante
double _numero(Object? valor) {
  if (valor is num) {
    return valor.toDouble();
  }
  return double.tryParse(valor?.toString() ?? '') ?? 0;
}

// Convierte valores numericos de JSON a entero de forma tolerante
int _entero(Object? valor) {
  if (valor is num) {
    return valor.toInt();
  }
  return int.tryParse(valor?.toString() ?? '') ?? 0;
}

// Convierte una fecha ISO a DateTime y falla si el contrato viene corrupto
DateTime _fecha(Object? valor) {
  final DateTime? fecha = DateTime.tryParse(valor?.toString() ?? '');
  if (fecha == null) {
    throw const FormatException('Fecha invalida en el contrato de tareas.');
  }
  return fecha;
}

// Normaliza el estado recibido del backend o lo deduce de los datos
EstadoTarea _estadoTarea(
  String? raw, {
  required double? calificacion,
  required String? idEntrega,
}) {
  switch (raw?.toUpperCase()) {
    case 'PENDIENTE':
      return EstadoTarea.pendiente;
    case 'ENTREGADA':
      return EstadoTarea.entregada;
    case 'CALIFICADA':
      return EstadoTarea.calificada;
    case 'VENCIDA':
      return EstadoTarea.vencida;
    default:
      if (calificacion != null) {
        return EstadoTarea.calificada;
      }
      if (idEntrega != null && idEntrega.isNotEmpty) {
        return EstadoTarea.entregada;
      }
      return EstadoTarea.pendiente;
  }
}
