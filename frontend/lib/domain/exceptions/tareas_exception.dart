// Excepcion simple para errores de reglas del modulo de tareas
class TareasException implements Exception {
  final String message;

  const TareasException(this.message);

  @override
  String toString() => message;
}
