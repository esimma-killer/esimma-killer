import '../../core/services/session_storage.dart';
import '../../domain/entities/usuario_sesion.dart';
import '../../domain/exceptions/auth_exception.dart';
import 'auth_repository.dart';

// Registro interno inmutable para las credenciales de demostracion
class _UsuarioDemo {
  final String correo;
  final String password;
  final String rolBackend;
  final int? idCampus;

  const _UsuarioDemo({
    required this.correo,
    required this.password,
    required this.rolBackend,
    required this.idCampus,
  });
}

// Implementacion mock de autenticacion alineada al contrato del issue #19 con MFA demo
class MockAuthRepository implements AuthRepository {
  static const Duration duracionSesion = Duration(hours: 48);

  static const Map<String, _UsuarioDemo> _usuariosDemo = <String, _UsuarioDemo>{
    'alumno.central@edu.uaa.mx': _UsuarioDemo(
      correo: 'alumno.central@edu.uaa.mx',
      password: 'AlumnoCentral123!',
      rolBackend: 'estudiante',
      idCampus: 1,
    ),
    'profesor.central@edu.uaa.mx': _UsuarioDemo(
      correo: 'profesor.central@edu.uaa.mx',
      password: 'ProfesorCentral123!',
      rolBackend: 'profesor',
      idCampus: 1,
    ),
    'coordinador@edu.uaa.mx': _UsuarioDemo(
      correo: 'coordinador@edu.uaa.mx',
      password: 'Coordinador123!',
      rolBackend: 'coordinador',
      idCampus: null,
    ),
    'al123456@edu.uaa.mx': _UsuarioDemo(
      correo: 'al123456@edu.uaa.mx',
      password: 'Alumno123!',
      rolBackend: 'estudiante',
      idCampus: 1,
    ),
    'docente00001@edu.uaa.mx': _UsuarioDemo(
      correo: 'docente00001@edu.uaa.mx',
      password: 'Docente123!',
      rolBackend: 'profesor',
      idCampus: 1,
    ),
  };

  final SessionStorage _storage;
  final Duration latenciaSimulada;
  final DateTime Function() _reloj;

  MockAuthRepository({
    SessionStorage? storage,
    this.latenciaSimulada = const Duration(milliseconds: 400),
    DateTime Function()? reloj,
  }) : _storage = storage ?? SessionStorage(reloj: reloj),
       _reloj = reloj ?? DateTime.now;

  @override
  bool get ultimaSesionExpiro => _storage.ultimaSesionExpiro;

  // Genera un numero de verificacion de dos digitos para simular Microsoft Authenticator
  String _generarCodigoVerificacion(DateTime ahora, String correo) {
    final int sumaCorreo = correo.codeUnits.fold<int>(
      0,
      (int a, int b) => a + b,
    );
    final int semilla = (ahora.millisecondsSinceEpoch + sumaCorreo).abs();
    final int numero = 10 + (semilla % 90);
    return numero.toString();
  }

  // Valida correo normalizado y contrasena sensible a mayusculas para generar el desafio MFA
  @override
  Future<DesafioMfa> solicitarDesafioMfa({
    required String correo,
    required String password,
  }) async {
    if (latenciaSimulada > Duration.zero) {
      await Future<void>.delayed(latenciaSimulada);
    }

    final String correoNormalizado = correo.trim().toLowerCase();
    if (!esCorreoInstitucionalAprobado(correoNormalizado)) {
      throw const AuthException('Correo institucional no valido.');
    }

    final _UsuarioDemo? usuario = _usuariosDemo[correoNormalizado];
    if (usuario == null || usuario.password != password) {
      throw const AuthException('Correo o contrasena incorrectos.');
    }

    final DateTime ahora = _reloj();
    return DesafioMfa(
      correoInstitucional: usuario.correo,
      rolBackend: usuario.rolBackend,
      idCampus: usuario.idCampus,
      codigoVerificacion: _generarCodigoVerificacion(ahora, usuario.correo),
    );
  }

  // Completa la autenticacion tras la aprobacion simulada y guarda la sesion por 48 horas
  @override
  Future<UsuarioSesion> confirmarDesafioMfa(DesafioMfa desafio) async {
    if (latenciaSimulada > Duration.zero) {
      await Future<void>.delayed(latenciaSimulada);
    }

    final DateTime ahora = _reloj();
    final UsuarioSesion sesion = UsuarioSesion(
      correoInstitucional: desafio.correoInstitucional,
      rolBackend: desafio.rolBackend,
      idCampus: desafio.idCampus,
      token:
          'mock-${desafio.rolBackend}-${desafio.idCampus ?? 0}-${ahora.millisecondsSinceEpoch}',
      expiraEn: ahora.add(duracionSesion),
    );

    await _storage.guardarSesion(sesion);
    return sesion;
  }

  // Ejecuta validacion y emision directa de sesion por 48 horas
  @override
  Future<UsuarioSesion> iniciarSesion({
    required String correo,
    required String password,
  }) async {
    final DesafioMfa desafio = await solicitarDesafioMfa(
      correo: correo,
      password: password,
    );
    return confirmarDesafioMfa(desafio);
  }

  // Restaura la sesion desde almacenamiento seguro si sigue vigente
  @override
  Future<UsuarioSesion?> restaurarSesion() {
    return _storage.restaurarSesion();
  }

  // Elimina la sesion almacenada en el dispositivo
  @override
  Future<void> cerrarSesion() {
    return _storage.limpiarSesion();
  }

  // Guarda la preferencia de tema oscuro del usuario
  @override
  Future<void> guardarTemaOscuro(bool isDarkMode) {
    return _storage.guardarTemaOscuro(isDarkMode);
  }

  // Recupera la preferencia de tema oscuro guardada previamente
  @override
  Future<bool?> cargarTemaOscuro() {
    return _storage.cargarTemaOscuro();
  }
}
