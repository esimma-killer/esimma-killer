// Excepcion controlada para errores de autenticacion en el frontend
class AuthException implements Exception {
  final String message;

  const AuthException(this.message);

  @override
  String toString() => message;
}
