import '../../core/services/offline_cache_service.dart';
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
  final String nombre;

  const _UsuarioDemo({
    required this.correo,
    required this.password,
    required this.rolBackend,
    required this.idCampus,
    required this.nombre,
  });
}

// Implementacion mock de autenticacion alineada al contrato del issue #19
// Incluye retardo progresivo exponencial, bloqueo temporal ante fuerza bruta y MFA demo
class MockAuthRepository implements AuthRepository {
  static const Duration duracionSesion = Duration(hours: 48);
  static const Duration duracionDesafioMfa = Duration(minutes: 2);
  static const int maxIntentosAntesBloqueo = 5;
  static const Duration bloqueoBase = Duration(seconds: 30);
  static const Duration topeRetardoProgresivo = Duration(seconds: 8);

  // Credenciales de demostracion exclusivas del mock de desarrollo (Issue #22).
  // En el Issue #30 se reemplaza este repositorio por HttpAuthRepository contra /api/v1/auth/login.
  static const Map<String, _UsuarioDemo> _usuariosDemo = <String, _UsuarioDemo>{
    'alumno.central@edu.uaa.mx': _UsuarioDemo(
      correo: 'alumno.central@edu.uaa.mx',
      password: 'AlumnoCentral123!',
      rolBackend: 'estudiante',
      idCampus: 1,
      nombre: 'Gael Emiliano Nafarrate',
    ),
    'profesor.central@edu.uaa.mx': _UsuarioDemo(
      correo: 'profesor.central@edu.uaa.mx',
      password: 'ProfesorCentral123!',
      rolBackend: 'profesor',
      idCampus: 1,
      nombre: 'David Montoya',
    ),
    'administrativo@edu.uaa.mx': _UsuarioDemo(
      correo: 'administrativo@edu.uaa.mx',
      password: 'Administrativo123!',
      rolBackend: 'administrativo',
      idCampus: null,
      nombre: 'Francisco Javier Sanchez',
    ),
    'al123456@edu.uaa.mx': _UsuarioDemo(
      correo: 'al123456@edu.uaa.mx',
      password: 'Alumno123!',
      rolBackend: 'estudiante',
      idCampus: 1,
      nombre: 'Alumno de Prueba',
    ),
    'docente00001@edu.uaa.mx': _UsuarioDemo(
      correo: 'docente00001@edu.uaa.mx',
      password: 'Docente123!',
      rolBackend: 'profesor',
      idCampus: 1,
      nombre: 'Docente de Prueba',
    ),
  };

  final SessionStorage _storage;
  final OfflineCacheService? offlineCache;
  final Duration latenciaSimulada;
  final DateTime Function() _reloj;

  // Contadores en memoria para contencion de fuerza bruta por correo normalizado
  final Map<String, int> _intentosFallidos = <String, int>{};
  final Map<String, DateTime> _bloqueadoHasta = <String, DateTime>{};
  final Map<String, int> _ciclosBloqueo = <String, int>{};

  MockAuthRepository({
    SessionStorage? storage,
    this.offlineCache,
    this.latenciaSimulada = const Duration(milliseconds: 400),
    DateTime Function()? reloj,
  }) : _storage = storage ?? SessionStorage(reloj: reloj),
       _reloj = reloj ?? DateTime.now;

  @override
  bool get ultimaSesionExpiro => _storage.ultimaSesionExpiro;

  // Calcula el retardo progresivo exponencial (backoff) segun los fallos acumulados
  Duration calcularRetardoProgresivo(String correo) {
    final String clave = correo.trim().toLowerCase();
    if (latenciaSimulada <= Duration.zero) {
      return Duration.zero;
    }
    final int fallos = _intentosFallidos[clave] ?? 0;
    final int factor = 1 << fallos.clamp(0, 4);
    final int millis = latenciaSimulada.inMilliseconds * factor;
    final int topeMillis = topeRetardoProgresivo.inMilliseconds;
    return Duration(milliseconds: millis > topeMillis ? topeMillis : millis);
  }

  // Devuelve cuantos intentos fallidos consecutivos tiene registrados una cuenta
  int intentosFallidosPara(String correo) {
    return _intentosFallidos[correo.trim().toLowerCase()] ?? 0;
  }

  // Registra un fallo y activa bloqueo temporal progresivo al llegar al limite
  void _registrarIntentoFallido(String correoNormalizado, DateTime ahora) {
    final int nuevosIntentos = (_intentosFallidos[correoNormalizado] ?? 0) + 1;
    if (nuevosIntentos >= maxIntentosAntesBloqueo) {
      final int ciclo = _ciclosBloqueo[correoNormalizado] ?? 0;
      final int multiplicador = 1 << ciclo.clamp(0, 3);
      final Duration duracionBloqueo = Duration(
        seconds: bloqueoBase.inSeconds * multiplicador,
      );
      _bloqueadoHasta[correoNormalizado] = ahora.add(duracionBloqueo);
      _ciclosBloqueo[correoNormalizado] = ciclo + 1;
      _intentosFallidos[correoNormalizado] = 0;
      throw AuthException(
        'Demasiados intentos fallidos. Espera ${duracionBloqueo.inSeconds} segundos antes de volver a intentar.',
      );
    }
    _intentosFallidos[correoNormalizado] = nuevosIntentos;
  }

  // Reinicia los contadores de proteccion al autenticar correctamente
  void _limpiarProteccionFuerzaBruta(String correoNormalizado) {
    _intentosFallidos.remove(correoNormalizado);
    _bloqueadoHasta.remove(correoNormalizado);
    _ciclosBloqueo.remove(correoNormalizado);
  }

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

  // Valida credenciales aplicando bloqueo temporal y retardo progresivo exponencial
  @override
  Future<DesafioMfa> solicitarDesafioMfa({
    required String correo,
    required String password,
  }) async {
    final String correoNormalizado = correo.trim().toLowerCase();
    final DateTime ahora = _reloj();

    final DateTime? finBloqueo = _bloqueadoHasta[correoNormalizado];
    if (finBloqueo != null) {
      if (ahora.isBefore(finBloqueo)) {
        final int segundosRestantes = finBloqueo
            .difference(ahora)
            .inSeconds
            .clamp(1, 3600);
        throw AuthException(
          'Demasiados intentos fallidos. Espera $segundosRestantes segundos antes de volver a intentar.',
        );
      }
      _bloqueadoHasta.remove(correoNormalizado);
    }

    final Duration retardo = calcularRetardoProgresivo(correoNormalizado);
    if (retardo > Duration.zero) {
      await Future<void>.delayed(retardo);
    }

    if (!esCorreoInstitucionalAprobado(correoNormalizado)) {
      throw const AuthException('Correo institucional no valido.');
    }

    final _UsuarioDemo? usuario = _usuariosDemo[correoNormalizado];
    if (usuario == null || usuario.password != password) {
      _registrarIntentoFallido(correoNormalizado, _reloj());
      throw const AuthException('Correo o contrasena incorrectos.');
    }

    _limpiarProteccionFuerzaBruta(correoNormalizado);
    final DateTime marcaActual = _reloj();
    return DesafioMfa(
      correoInstitucional: usuario.correo,
      rolBackend: usuario.rolBackend,
      idCampus: usuario.idCampus,
      codigoVerificacion: _generarCodigoVerificacion(
        marcaActual,
        usuario.correo,
      ),
      expiraEn: marcaActual.add(duracionDesafioMfa),
      nombreCompleto: usuario.nombre,
    );
  }

  // Completa la autenticacion si el desafio MFA sigue vigente y guarda la sesion por 48 horas
  @override
  Future<UsuarioSesion> confirmarDesafioMfa(DesafioMfa desafio) async {
    if (latenciaSimulada > Duration.zero) {
      await Future<void>.delayed(latenciaSimulada);
    }

    final DateTime ahora = _reloj();
    if (desafio.estaExpirado(ahora)) {
      throw const AuthException(
        'La solicitud de verificacion expiro. Inicia sesion nuevamente.',
      );
    }

    final UsuarioSesion sesion = UsuarioSesion(
      idUsuario: desafio.idUsuario,
      nombreCompleto: desafio.nombreCompleto,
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

  // Renueva la sesion mock vigente si aun existe en almacenamiento
  @override
  Future<UsuarioSesion?> renovarSesion() async {
    final UsuarioSesion? actual = await _storage.restaurarSesion();
    if (actual == null) {
      return null;
    }
    final DateTime ahora = _reloj();
    final UsuarioSesion renovada = actual.copiarConTokens(
      nuevoToken:
          'mock-${actual.rolBackend}-${actual.idCampus ?? 0}-${ahora.millisecondsSinceEpoch}',
      nuevaExpiracion: ahora.add(duracionSesion),
    );
    await _storage.guardarSesion(renovada);
    return renovada;
  }

  // Restaura la sesion y limpia el cache si la sesion anterior expiro
  @override
  Future<UsuarioSesion?> restaurarSesion() async {
    final UsuarioSesion? sesion = await _storage.restaurarSesion();
    if (_storage.ultimaSesionExpiro) {
      await offlineCache?.limpiarTodo();
    }
    return sesion;
  }

  // Elimina la sesion y el cache offline para proteger al siguiente usuario
  @override
  Future<void> cerrarSesion() async {
    await _storage.limpiarSesion();
    await offlineCache?.limpiarTodo();
  }

  // Persiste el nombre visible editado desde el perfil
  @override
  Future<void> actualizarNombrePerfil(String nombre) {
    return _storage.actualizarNombre(nombre);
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
