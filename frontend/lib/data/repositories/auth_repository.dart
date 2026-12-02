import '../../domain/entities/usuario_sesion.dart';

// Valida formato y dominio institucional permitido (@edu.uaa.mx)
bool esCorreoInstitucionalAprobado(String valor) {
  final String correo = valor.trim().toLowerCase();
  const String dominio = '@edu.uaa.mx';
  if (!correo.endsWith(dominio)) {
    return false;
  }

  final String local = correo.substring(0, correo.length - dominio.length);
  if (local.isEmpty || local.contains(RegExp(r'\s'))) {
    return false;
  }

  final bool alumno = RegExp(r'^al\d{6}$').hasMatch(local);
  final bool docente = RegExp(r'^docente\d{5}$').hasMatch(local);
  final bool personal = RegExp(r'^[a-z]+(\.[a-z]+)+$').hasMatch(local);
  final bool casosDemo = <String>{
    'alumno.central',
    'profesor.central',
    'coordinador',
  }.contains(local);

  return alumno || docente || personal || casosDemo;
}

// Desafio temporal de verificacion en dos pasos simulado con Microsoft Authenticator
class DesafioMfa {
  final String correoInstitucional;
  final String rolBackend;
  final int? idCampus;
  final String codigoVerificacion;
  final DateTime expiraEn;

  const DesafioMfa({
    required this.correoInstitucional,
    required this.rolBackend,
    required this.idCampus,
    required this.codigoVerificacion,
    required this.expiraEn,
  });

  // Indica si la solicitud de verificacion ya supero su vigencia
  bool estaExpirado([DateTime? referencia]) {
    final DateTime ahora = referencia ?? DateTime.now();
    return !expiraEn.isAfter(ahora);
  }
}

// Contrato de autenticacion del cliente Flutter.
// Nota de integracion: cuando el consumo HTTP de JWT (#19) se conecte a produccion,
// crear HttpAuthRepository implementando esta interfaz y cambiar solo la instancia en main.dart.
// Punto de extension futuro: MFA real con Microsoft Authenticator (Entra ID).
abstract class AuthRepository {
  // Indica si la ultima restauracion de sesion encontro un token vencido
  bool get ultimaSesionExpiro;

  // Valida credenciales y genera un desafio mock de Microsoft Authenticator
  Future<DesafioMfa> solicitarDesafioMfa({
    required String correo,
    required String password,
  });

  // Confirma el desafio MFA aprobado y emite la sesion persistida
  Future<UsuarioSesion> confirmarDesafioMfa(DesafioMfa desafio);

  // Inicia sesion de forma directa (atajo compatible con flujos sin paso MFA interactivo)
  Future<UsuarioSesion> iniciarSesion({
    required String correo,
    required String password,
  });

  // Restaura una sesion activa persistida previamente en el dispositivo
  Future<UsuarioSesion?> restaurarSesion();

  // Cierra la sesion actual y elimina el token persistido
  Future<void> cerrarSesion();

  // Persiste la preferencia de modo oscuro del usuario entre sesiones
  Future<void> guardarTemaOscuro(bool isDarkMode);

  // Recupera la preferencia de modo oscuro de la sesion anterior
  Future<bool?> cargarTemaOscuro();
}
