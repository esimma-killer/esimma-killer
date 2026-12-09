// Clasificacion estructurada de errores HTTP y de conectividad
enum ApiErrorType {
  sinConexion,
  tiempoAgotado,
  noAutorizado,
  sinPermisos,
  noEncontrado,
  validacion,
  servidor,
  desconocido,
}

// Excepcion centralizada para errores de red y respuestas HTTP de la API REST
class ApiException implements Exception {
  final ApiErrorType type;
  final String message;
  final int? statusCode;
  final String? codigoBackend;

  const ApiException({
    required this.type,
    required this.message,
    this.statusCode,
    this.codigoBackend,
  });

  // Indica si el fallo corresponde a ausencia de red o tiempo de espera agotado
  bool get esFalloDeRed =>
      type == ApiErrorType.sinConexion || type == ApiErrorType.tiempoAgotado;

  // Indica si el servidor rechazo el token por expiracion o invalidez (HTTP 401)
  bool get requiereReautenticacion => type == ApiErrorType.noAutorizado;

  // Indica si el error debe mostrarse como aviso global plano en la interfaz
  bool get requiereAvisoGlobal =>
      type == ApiErrorType.sinPermisos ||
      type == ApiErrorType.noEncontrado ||
      type == ApiErrorType.servidor ||
      type == ApiErrorType.tiempoAgotado;

  @override
  String toString() => message;
}
