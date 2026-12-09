import '../../core/network/api_client.dart';
import '../../core/services/offline_cache_service.dart';
import '../../core/services/session_storage.dart';
import '../../domain/entities/usuario_sesion.dart';
import '../../domain/exceptions/api_exception.dart';
import '../../domain/exceptions/auth_exception.dart';
import 'auth_repository.dart';

// Implementacion real de autenticacion JWT contra la API FastAPI (/api/v1/auth/*)
class HttpAuthRepository implements AuthRepository {
  static const Duration duracionSesion = Duration(hours: 48);
  static const Duration duracionDesafioMfa = Duration(minutes: 2);
  static const int maxIntentosAntesBloqueo = 5;
  static const Duration bloqueoBase = Duration(seconds: 30);
  static const Duration retardoBaseBackoff = Duration(milliseconds: 400);
  static const Duration topeRetardoProgresivo = Duration(seconds: 8);

  final ApiClient apiClient;
  final SessionStorage _storage;
  final OfflineCacheService? offlineCache;
  final DateTime Function() _reloj;
  final bool habilitarRetardoProgresivo;

  // Contadores en memoria para contencion de fuerza bruta en cliente
  final Map<String, int> _intentosFallidos = <String, int>{};
  final Map<String, DateTime> _bloqueadoHasta = <String, DateTime>{};
  final Map<String, int> _ciclosBloqueo = <String, int>{};

  HttpAuthRepository({
    required this.apiClient,
    SessionStorage? storage,
    this.offlineCache,
    DateTime Function()? reloj,
    this.habilitarRetardoProgresivo = true,
  }) : _storage = storage ?? SessionStorage(reloj: reloj),
       _reloj = reloj ?? DateTime.now;

  @override
  bool get ultimaSesionExpiro => _storage.ultimaSesionExpiro;

  // Calcula el retardo progresivo exponencial tras fallos previos
  Duration calcularRetardoProgresivo(String correo) {
    if (!habilitarRetardoProgresivo) {
      return Duration.zero;
    }
    final int fallos = _intentosFallidos[correo.trim().toLowerCase()] ?? 0;
    if (fallos <= 0) {
      return Duration.zero;
    }
    final int factor = 1 << fallos.clamp(1, 4);
    final int millis = retardoBaseBackoff.inMilliseconds * factor;
    final int tope = topeRetardoProgresivo.inMilliseconds;
    return Duration(milliseconds: millis > tope ? tope : millis);
  }

  // Registra un fallo de credenciales y activa bloqueo temporal al llegar al limite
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

  // Reinicia la proteccion de fuerza bruta tras autenticar correctamente
  void _limpiarProteccionFuerzaBruta(String correoNormalizado) {
    _intentosFallidos.remove(correoNormalizado);
    _bloqueadoHasta.remove(correoNormalizado);
    _ciclosBloqueo.remove(correoNormalizado);
  }

  // Genera un numero de verificacion de dos digitos para el paso demo de Microsoft Authenticator
  String _generarCodigoVerificacion(DateTime ahora, String correo) {
    final int sumaCorreo = correo.codeUnits.fold<int>(
      0,
      (int a, int b) => a + b,
    );
    final int semilla = (ahora.millisecondsSinceEpoch + sumaCorreo).abs();
    final int numero = 10 + (semilla % 90);
    return numero.toString();
  }

  // Autentica credenciales reales en POST /api/v1/auth/login y consulta GET /api/v1/auth/me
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

    if (!esCorreoInstitucionalAprobado(correoNormalizado)) {
      throw const AuthException('Correo institucional no valido.');
    }

    final Duration retardo = calcularRetardoProgresivo(correoNormalizado);
    if (retardo > Duration.zero) {
      await Future<void>.delayed(retardo);
    }

    try {
      final Object? loginRaw = await apiClient.postJson(
        '/auth/login',
        incluirAuth: false,
        permitirReintentoRefresh: false,
        body: <String, Object?>{
          'correo_institucional': correoNormalizado,
          'password': password,
        },
      );

      if (loginRaw is! Map<String, dynamic>) {
        throw const AuthException(
          'Respuesta inesperada del servidor de autenticacion.',
        );
      }

      final String? accessToken = loginRaw['access_token'] as String?;
      final String? refreshToken = loginRaw['refresh_token'] as String?;
      if (accessToken == null || accessToken.isEmpty) {
        throw const AuthException(
          'El servidor no devolvio un token de acceso valido.',
        );
      }

      final Object? meRaw = await apiClient.getJson(
        '/auth/me',
        incluirAuth: true,
        tokenExplicito: accessToken,
        permitirReintentoRefresh: false,
      );

      if (meRaw is! Map<String, dynamic>) {
        throw const AuthException(
          'No se pudo leer el perfil del usuario autenticado.',
        );
      }

      final bool activo = meRaw['activo'] as bool? ?? true;
      if (!activo) {
        throw const AuthException(
          'Tu cuenta institucional se encuentra inactiva.',
        );
      }

      final String idUsuario = (meRaw['id_usuario'] ?? '').toString();
      final String? matricula = (meRaw['matricula'] as String?)?.trim();
      final String? nombreCompleto = (meRaw['nombre'] as String?)?.trim();
      final String correoConfirmado =
          (meRaw['correo_institucional'] as String?)?.trim().toLowerCase() ??
          correoNormalizado;
      final String rolBackend = (meRaw['rol'] as String?) ?? 'estudiante';
      final Object? campusRaw = meRaw['id_campus'];
      final int? idCampus = campusRaw is int
          ? campusRaw
          : int.tryParse(campusRaw?.toString() ?? '');

      _limpiarProteccionFuerzaBruta(correoNormalizado);
      final DateTime marcaActual = _reloj();

      return DesafioMfa(
        idUsuario: idUsuario.isEmpty ? null : idUsuario,
        matricula: matricula,
        nombreCompleto: (nombreCompleto == null || nombreCompleto.isEmpty)
            ? null
            : nombreCompleto,
        correoInstitucional: correoConfirmado,
        rolBackend: rolBackend,
        idCampus: idCampus,
        codigoVerificacion: _generarCodigoVerificacion(
          marcaActual,
          correoConfirmado,
        ),
        expiraEn: marcaActual.add(duracionDesafioMfa),
        accessToken: accessToken,
        refreshToken: refreshToken,
      );
    } on ApiException catch (excepcion) {
      if (excepcion.type == ApiErrorType.noAutorizado) {
        _registrarIntentoFallido(correoNormalizado, _reloj());
        throw const AuthException('Correo o contrasena incorrectos.');
      }
      if (excepcion.type == ApiErrorType.sinPermisos) {
        throw AuthException(excepcion.message);
      }
      if (excepcion.esFalloDeRed) {
        throw const AuthException(
          'No hay conexion con el servidor institucional. Verifica tu conexion e intenta nuevamente.',
        );
      }
      throw AuthException(excepcion.message);
    }
  }

  // Confirma el desafio MFA vigente y persiste los tokens reales JWT por 48 horas
  @override
  Future<UsuarioSesion> confirmarDesafioMfa(DesafioMfa desafio) async {
    final DateTime ahora = _reloj();
    if (desafio.estaExpirado(ahora)) {
      throw const AuthException(
        'La solicitud de verificacion expiro. Inicia sesion nuevamente.',
      );
    }

    final String? accessToken = desafio.accessToken;
    if (accessToken == null || accessToken.isEmpty) {
      throw const AuthException(
        'La solicitud de verificacion no cuenta con token valido.',
      );
    }

    final UsuarioSesion sesion = UsuarioSesion(
      idUsuario: desafio.idUsuario,
      matricula: desafio.matricula,
      nombreCompleto: desafio.nombreCompleto,
      correoInstitucional: desafio.correoInstitucional,
      rolBackend: desafio.rolBackend,
      idCampus: desafio.idCampus,
      token: accessToken,
      refreshToken: desafio.refreshToken,
      expiraEn: ahora.add(duracionSesion),
    );

    await _storage.guardarSesion(sesion);
    return sesion;
  }

  // Atajo para pruebas o clientes sin paso MFA interactivo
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

  // Renueva el access token mediante POST /api/v1/auth/refresh usando el refresh token guardado
  @override
  Future<UsuarioSesion?> renovarSesion() async {
    final UsuarioSesion? actual = await _storage.restaurarSesion();
    final String? refreshToken = actual?.refreshToken;
    if (actual == null || refreshToken == null || refreshToken.isEmpty) {
      return null;
    }

    try {
      final Object? raw = await apiClient.postJson(
        '/auth/refresh',
        incluirAuth: false,
        permitirReintentoRefresh: false,
        body: <String, Object?>{'refresh_token': refreshToken},
      );

      if (raw is! Map<String, dynamic>) {
        return null;
      }
      final String? nuevoAccess = raw['access_token'] as String?;
      final String? nuevoRefresh = raw['refresh_token'] as String?;
      if (nuevoAccess == null || nuevoAccess.isEmpty) {
        return null;
      }

      final UsuarioSesion actualizada = actual.copiarConTokens(
        nuevoToken: nuevoAccess,
        nuevoRefreshToken: nuevoRefresh ?? actual.refreshToken,
      );
      await _storage.guardarSesion(actualizada);
      return actualizada;
    } on ApiException {
      return null;
    }
  }

  // Restaura la sesion guardada y borra el cache si la sesion ya expiro
  @override
  Future<UsuarioSesion?> restaurarSesion() async {
    final UsuarioSesion? sesion = await _storage.restaurarSesion();
    if (_storage.ultimaSesionExpiro) {
      await offlineCache?.limpiarTodo();
    }
    return sesion;
  }

  // Limpia tokens y datos offline para no filtrar informacion entre usuarios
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

  // Persiste la preferencia de modo oscuro
  @override
  Future<void> guardarTemaOscuro(bool isDarkMode) {
    return _storage.guardarTemaOscuro(isDarkMode);
  }

  // Carga la preferencia de modo oscuro guardada
  @override
  Future<bool?> cargarTemaOscuro() {
    return _storage.cargarTemaOscuro();
  }
}
