import '../../domain/entities/tarea_models.dart';
import '../../domain/entities/usuario_sesion.dart';

// Contrato del modulo de tareas para aislar la UI de la fuente de datos
abstract class TareasRepository {
  // Lista las tareas visibles para el rol y campus de la sesion
  Future<List<TareaApiModel>> listarTareas({required UsuarioSesion sesion});

  // Lista entregas del alumno o del grupo para docentes
  Future<List<EntregaApiModel>> listarEntregas({
    required UsuarioSesion sesion,
    String? idTarea,
  });

  // Registra la entrega de una tarea por parte del alumno
  Future<EntregaApiModel> entregarTarea({
    required UsuarioSesion sesion,
    required TareaApiModel tarea,
    required String archivoUrl,
    required String contenidoTexto,
  });

  // Publica una nueva tarea desde el rol docente
  Future<TareaApiModel> crearTarea({
    required UsuarioSesion sesion,
    required TareaDraft borrador,
  });

  // Registra la calificacion y retroalimentacion de una entrega
  Future<TareaApiModel> calificarEntrega({
    required UsuarioSesion sesion,
    required String idTarea,
    String? idEntrega,
    required double calificacion,
    required String retroalimentacion,
  });

  // Lista calificaciones por periodo para el alumno o el grupo
  Future<List<CalificacionApiModel>> listarCalificaciones({
    required UsuarioSesion sesion,
    String? periodo,
  });
}
