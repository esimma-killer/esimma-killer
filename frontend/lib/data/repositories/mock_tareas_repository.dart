import '../../domain/entities/tarea_models.dart';
import '../../domain/entities/usuario_sesion.dart';
import '../../domain/exceptions/tareas_exception.dart';
import 'tareas_repository.dart';

// Repositorio local con datos sinteticos para validar el diseno de #29
class MockTareasRepository implements TareasRepository {
  final DateTime Function() _reloj;
  final Duration latencia;

  final List<TareaApiModel> _tareas = <TareaApiModel>[];
  final List<EntregaApiModel> _entregas = <EntregaApiModel>[];
  final List<CalificacionApiModel> _calificaciones = <CalificacionApiModel>[];

  MockTareasRepository({
    DateTime Function()? reloj,
    this.latencia = Duration.zero,
  }) : _reloj = reloj ?? DateTime.now {
    _cargarSemilla();
  }

  // Genera tareas y calificaciones sinteticas relativas al reloj actual
  void _cargarSemilla() {
    final DateTime ahora = _reloj();

    _tareas.addAll(<TareaApiModel>[
      TareaApiModel(
        idTarea: 'TAR-001',
        materiaClave: 'ISC-601',
        materiaNombre: 'Bases de Datos Distribuidas',
        titulo: 'Practica 01: Organizacion de datos por campus',
        descripcion:
            'Documenta la organizacion distribuida de la informacion academica por campus.',
        fechaLimite: ahora.add(const Duration(days: 2)),
        ponderacion: 20,
        idCampus: 1,
        estado: EstadoTarea.pendiente,
        esDemo: true,
      ),
      TareaApiModel(
        idTarea: 'TAR-002',
        materiaClave: 'ISC-605',
        materiaNombre: 'Ingenieria de Software',
        titulo: 'Reporte de arquitectura',
        descripcion:
            'Entrega el diagrama de componentes y la justificacion de las decisiones de diseno.',
        fechaLimite: ahora.subtract(const Duration(days: 1)),
        ponderacion: 15,
        idCampus: 1,
        estado: EstadoTarea.entregada,
        idEntrega: 'ENT-002',
        esDemo: true,
      ),
      TareaApiModel(
        idTarea: 'TAR-003',
        materiaClave: 'ISC-601',
        materiaNombre: 'Bases de Datos Distribuidas',
        titulo: 'Cuestionario de normalizacion',
        descripcion:
            'Resuelve los ejercicios de formas normales y justifica cada dependencia funcional.',
        fechaLimite: ahora.subtract(const Duration(days: 5)),
        ponderacion: 10,
        idCampus: 1,
        estado: EstadoTarea.calificada,
        calificacion: 9.2,
        retroalimentacion: 'Buen analisis de dependencias funcionales.',
        idEntrega: 'ENT-003',
        esDemo: true,
      ),
      TareaApiModel(
        idTarea: 'TAR-004',
        materiaClave: 'ISC-610',
        materiaNombre: 'Redes de Computadoras',
        titulo: 'Laboratorio de subneteo',
        descripcion:
            'Calcula las subredes del bloque asignado y documenta las pruebas de conectividad.',
        fechaLimite: ahora.subtract(const Duration(days: 2)),
        ponderacion: 10,
        idCampus: 1,
        estado: EstadoTarea.vencida,
        esDemo: true,
      ),
      TareaApiModel(
        idTarea: 'TAR-005',
        materiaClave: 'ISC-620',
        materiaNombre: 'Sistemas Operativos',
        titulo: 'Practica de planificacion de procesos',
        descripcion:
            'Compara los algoritmos de planificacion vistos en clase con una tabla de tiempos.',
        fechaLimite: ahora.add(const Duration(days: 4)),
        ponderacion: 15,
        idCampus: 2,
        estado: EstadoTarea.pendiente,
        esDemo: true,
      ),
    ]);

    _entregas.addAll(<EntregaApiModel>[
      EntregaApiModel(
        idEntrega: 'ENT-002',
        idTarea: 'TAR-002',
        alumnoMatricula: '1001',
        archivoUrl: 'https://demo.uaa.mx/entregas/arquitectura.pdf',
        fechaEntrega: ahora.subtract(const Duration(hours: 30)),
        hashSha256: _hashDemo('ENT-002'),
        estadoPuntualidad: EstadoPuntualidad.aTiempo,
        esDemo: true,
      ),
      EntregaApiModel(
        idEntrega: 'ENT-003',
        idTarea: 'TAR-003',
        alumnoMatricula: '1001',
        archivoUrl: 'https://demo.uaa.mx/entregas/normalizacion.pdf',
        fechaEntrega: ahora.subtract(const Duration(days: 6)),
        hashSha256: _hashDemo('ENT-003'),
        estadoPuntualidad: EstadoPuntualidad.aTiempo,
        esDemo: true,
      ),
      EntregaApiModel(
        idEntrega: 'ENT-006',
        idTarea: 'TAR-002',
        alumnoMatricula: '2002',
        archivoUrl: 'https://demo.uaa.mx/entregas/arquitectura-2002.pdf',
        fechaEntrega: ahora.subtract(const Duration(hours: 18)),
        hashSha256: _hashDemo('ENT-006'),
        estadoPuntualidad: EstadoPuntualidad.tardia,
        esDemo: true,
      ),
    ]);

    _calificaciones.addAll(<CalificacionApiModel>[
      const CalificacionApiModel(
        materiaClave: 'ISC-601',
        materiaNombre: 'Bases de Datos Distribuidas',
        periodo: '2026-2',
        valor: 9.2,
        retroalimentacion: 'Buen analisis de dependencias funcionales.',
        aprobada: true,
      ),
      const CalificacionApiModel(
        materiaClave: 'ISC-605',
        materiaNombre: 'Ingenieria de Software',
        periodo: '2026-2',
        valor: 8.4,
        retroalimentacion: 'La arquitectura esta bien justificada.',
        aprobada: true,
      ),
    ]);
  }

  @override
  Future<List<TareaApiModel>> listarTareas({
    required UsuarioSesion sesion,
  }) async {
    await _esperar();
    final int? campus = sesion.idCampus;
    return _tareas
        .where(
          (TareaApiModel tarea) => campus == null || tarea.idCampus == campus,
        )
        .toList(growable: false);
  }

  @override
  Future<List<EntregaApiModel>> listarEntregas({
    required UsuarioSesion sesion,
    String? idTarea,
  }) async {
    await _esperar();
    final Set<String> tareasDelCampus = _tareas
        .where(
          (TareaApiModel tarea) =>
              sesion.idCampus == null || tarea.idCampus == sesion.idCampus,
        )
        .map((TareaApiModel tarea) => tarea.idTarea)
        .toSet();

    return _entregas
        .where((EntregaApiModel entrega) {
          if (!tareasDelCampus.contains(entrega.idTarea)) {
            return false;
          }
          if (idTarea != null && idTarea.isNotEmpty) {
            return entrega.idTarea == idTarea;
          }
          if (sesion.rolBackend == 'estudiante') {
            return entrega.alumnoMatricula == _matriculaDe(sesion);
          }
          return true;
        })
        .toList(growable: false);
  }

  @override
  Future<EntregaApiModel> entregarTarea({
    required UsuarioSesion sesion,
    required TareaApiModel tarea,
    required String archivoUrl,
    required String contenidoTexto,
  }) async {
    await _esperar();
    if (sesion.rolBackend != 'estudiante') {
      throw const TareasException('Solo un alumno puede entregar tareas.');
    }
    if (archivoUrl.trim().isEmpty && contenidoTexto.trim().isEmpty) {
      throw const TareasException(
        'Agrega una URL o el contenido de la entrega.',
      );
    }

    final int indice = _tareas.indexWhere(
      (TareaApiModel item) => item.idTarea == tarea.idTarea,
    );
    if (indice < 0) {
      throw const TareasException('La tarea solicitada no existe.');
    }
    final TareaApiModel actual = _tareas[indice];
    if (sesion.idCampus != null && actual.idCampus != sesion.idCampus) {
      throw const TareasException('La tarea pertenece a otro campus.');
    }
    if (actual.estado == EstadoTarea.entregada ||
        actual.estado == EstadoTarea.calificada) {
      throw const TareasException('La tarea ya fue entregada.');
    }

    final DateTime fechaEntrega = _reloj();
    final String idEntrega =
        'ENT-${fechaEntrega.microsecondsSinceEpoch}-${_entregas.length + 1}';
    final EntregaApiModel entrega = EntregaApiModel(
      idEntrega: idEntrega,
      idTarea: actual.idTarea,
      alumnoMatricula: _matriculaDe(sesion),
      archivoUrl: archivoUrl.trim(),
      fechaEntrega: fechaEntrega,
      hashSha256: _hashDemo(
        '$idEntrega|${archivoUrl.trim()}|${contenidoTexto.trim()}',
      ),
      estadoPuntualidad: fechaEntrega.isAfter(actual.fechaLimite)
          ? EstadoPuntualidad.tardia
          : EstadoPuntualidad.aTiempo,
      esDemo: true,
    );

    _tareas[indice] = actual.copyWith(
      estado: EstadoTarea.entregada,
      idEntrega: idEntrega,
    );
    _entregas.add(entrega);
    return entrega;
  }

  @override
  Future<TareaApiModel> crearTarea({
    required UsuarioSesion sesion,
    required TareaDraft borrador,
  }) async {
    await _esperar();
    if (sesion.rolBackend != 'profesor' && sesion.rolBackend != 'coordinador') {
      throw const TareasException('Solo un docente puede publicar tareas.');
    }
    if (borrador.titulo.trim().isEmpty) {
      throw const TareasException('El titulo de la tarea es obligatorio.');
    }
    if (!borrador.fechaLimite.isAfter(_reloj())) {
      throw const TareasException('La fecha limite debe estar en el futuro.');
    }
    if (borrador.ponderacion <= 0 || borrador.ponderacion > 100) {
      throw const TareasException('La ponderacion debe estar entre 1 y 100.');
    }
    if (sesion.idCampus != null && borrador.idCampus != sesion.idCampus) {
      throw const TareasException('No puedes publicar tareas en otro campus.');
    }

    final TareaApiModel tarea = TareaApiModel(
      idTarea: 'TAR-${_reloj().microsecondsSinceEpoch}-${_tareas.length + 1}',
      materiaClave: borrador.materiaClave,
      materiaNombre: borrador.materiaNombre,
      titulo: borrador.titulo.trim(),
      descripcion: borrador.descripcion.trim(),
      fechaLimite: borrador.fechaLimite,
      ponderacion: borrador.ponderacion,
      idCampus: borrador.idCampus,
      estado: EstadoTarea.pendiente,
      esDemo: true,
    );
    // Insertamos al inicio para que la tarea recien publicada sea la primera
    _tareas.insert(0, tarea);
    return tarea;
  }

  @override
  Future<TareaApiModel> calificarEntrega({
    required UsuarioSesion sesion,
    required String idTarea,
    String? idEntrega,
    required double calificacion,
    required String retroalimentacion,
  }) async {
    await _esperar();
    if (sesion.rolBackend != 'profesor' && sesion.rolBackend != 'coordinador') {
      throw const TareasException('Solo un docente puede calificar entregas.');
    }
    if (calificacion < 0 || calificacion > 10) {
      throw const TareasException('La calificacion debe estar entre 0 y 10.');
    }

    final int indice = _tareas.indexWhere(
      (TareaApiModel item) => item.idTarea == idTarea,
    );
    if (indice < 0) {
      throw const TareasException('La tarea solicitada no existe.');
    }
    final TareaApiModel actual = _tareas[indice];
    if (sesion.idCampus != null && actual.idCampus != sesion.idCampus) {
      throw const TareasException('No puedes calificar tareas de otro campus.');
    }
    final bool tieneEntrega = _entregas.any(
      (EntregaApiModel entrega) =>
          entrega.idTarea == actual.idTarea &&
          (idEntrega == null || entrega.idEntrega == idEntrega),
    );
    if (!tieneEntrega) {
      throw const TareasException('La tarea no tiene entregas por calificar.');
    }

    final TareaApiModel calificada = actual.copyWith(
      estado: EstadoTarea.calificada,
      calificacion: calificacion,
      retroalimentacion: retroalimentacion.trim(),
    );
    _tareas[indice] = calificada;

    final int indiceEntrega = _entregas.indexWhere(
      (EntregaApiModel entrega) =>
          entrega.idTarea == actual.idTarea &&
          (idEntrega == null || entrega.idEntrega == idEntrega),
    );
    if (indiceEntrega >= 0) {
      final EntregaApiModel entrega = _entregas[indiceEntrega];
      _entregas[indiceEntrega] = EntregaApiModel(
        idEntrega: entrega.idEntrega,
        idTarea: entrega.idTarea,
        alumnoMatricula: entrega.alumnoMatricula,
        archivoUrl: entrega.archivoUrl,
        fechaEntrega: entrega.fechaEntrega,
        hashSha256: entrega.hashSha256,
        estadoPuntualidad: entrega.estadoPuntualidad,
        calificacion: calificacion,
        retroalimentacion: retroalimentacion.trim(),
        esDemo: entrega.esDemo,
      );
    }

    final CalificacionApiModel nuevaCalificacion = CalificacionApiModel(
      materiaClave: actual.materiaClave,
      materiaNombre: actual.materiaNombre,
      periodo: '2026-2',
      valor: calificacion,
      retroalimentacion: retroalimentacion.trim(),
      aprobada: calificacion >= 6.0,
    );
    final int indiceCalificacion = _calificaciones.indexWhere(
      (CalificacionApiModel item) => item.materiaClave == actual.materiaClave,
    );
    if (indiceCalificacion >= 0) {
      _calificaciones[indiceCalificacion] = nuevaCalificacion;
    } else {
      _calificaciones.add(nuevaCalificacion);
    }
    return calificada;
  }

  @override
  Future<List<CalificacionApiModel>> listarCalificaciones({
    required UsuarioSesion sesion,
    String? periodo,
  }) async {
    await _esperar();
    return _calificaciones
        .where(
          (CalificacionApiModel item) =>
              periodo == null || periodo.isEmpty || item.periodo == periodo,
        )
        .toList(growable: false);
  }

  // Espera simulada para que la UI muestre estados de carga reales
  Future<void> _esperar() async {
    if (latencia > Duration.zero) {
      await Future<void>.delayed(latencia);
    }
  }

  // Identificador local del alumno para el mock
  String _matriculaDe(UsuarioSesion sesion) {
    final String matricula = sesion.matricula?.trim() ?? '';
    if (matricula.isNotEmpty) return matricula;
    return sesion.correoInstitucional;
  }

  // Genera un hash demostrativo de 64 caracteres; no sustituye SHA-256 real
  String _hashDemo(String semilla) {
    int hash = 0x811c9dc5;
    for (final int code in semilla.codeUnits) {
      hash ^= code;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(8, '0') * 8;
  }
}
