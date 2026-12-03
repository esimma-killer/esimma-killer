import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/network/api_client.dart';
import 'core/navigation/destinos_app.dart';
import 'core/services/window_title_service.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'data/repositories/api_portal_repository.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/http_auth_repository.dart';
import 'data/repositories/mock_tareas_repository.dart';
import 'data/repositories/tareas_repository.dart';
import 'domain/entities/usuario_sesion.dart';
import 'domain/exceptions/api_exception.dart';
import 'presentation/screens/dashboard_screen.dart';
import 'presentation/screens/landing_page_screen.dart';
import 'presentation/screens/login_screen.dart';
import 'presentation/screens/siima_placeholder_screen.dart';
import 'presentation/widgets/offline_status_banner.dart';

// Punto de entrada principal de la aplicacion Flutter
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Limita la memoria de imagenes decodificadas para evitar picos en equipos con poca RAM
  PaintingBinding.instance.imageCache.maximumSizeBytes = 64 << 20;
  runApp(const EsimmaApp());
}

// Widget raiz de la aplicacion con cliente HTTP JWT, cache offline, sesion de 48h y tema automatico
class EsimmaApp extends StatefulWidget {
  final AuthRepository? authRepository;
  final ApiClient? apiClient;
  final UsuarioSesion? sesionInicial;
  final String? moduloInicial;
  final TareasRepository? tareasRepository;
  final DateTime Function()? reloj;

  const EsimmaApp({
    super.key,
    this.authRepository,
    this.apiClient,
    this.sesionInicial,
    this.moduloInicial,
    this.tareasRepository,
    this.reloj,
  });

  @override
  State<EsimmaApp> createState() => _EsimmaAppState();
}

class _EsimmaAppState extends State<EsimmaApp> with WidgetsBindingObserver {
  final WindowTitleService _windowTitleService = const WindowTitleService();
  final GlobalKey<ScaffoldMessengerState> _scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();
  late final ApiClient _apiClient;
  late final bool _creoApiClientInterno;
  late final AuthRepository _authRepository;
  late final ApiPortalRepository _apiPortalRepository;
  late final TareasRepository _tareasRepository;
  late final DateTime Function() _reloj;

  UsuarioSesion? _sesion;
  String? _moduloActivo;
  String? _mensajeSesionExpirada;
  bool _cargandoInicial = true;
  DashboardSection _seccionInicial = DashboardSection.inicio;
  bool _abrirPublicarTarea = false;
  bool _abrirRevisarEntregas = false;

  bool _isDarkMode = false;
  bool _esProfesor = false;
  String _vistaActual = 'Inicio';
  String _tabTitle = 'LumenUAA | Portal Academico';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _reloj = widget.reloj ?? DateTime.now;
    _creoApiClientInterno = widget.apiClient == null;
    _apiClient = widget.apiClient ?? ApiClient(reloj: _reloj);
    _authRepository =
        widget.authRepository ??
        HttpAuthRepository(
          apiClient: _apiClient,
          offlineCache: _apiClient.cacheService,
          reloj: _reloj,
        );
    _apiPortalRepository = ApiPortalRepository(_apiClient);
    // Instancia unica del mock para conservar tareas entre sesiones de la app
    _tareasRepository = widget.tareasRepository ?? MockTareasRepository();

    // Conecta el interceptor del cliente HTTP con la sesion activa, renovacion JWT y 401
    _apiClient.tokenProvider = () async => _sesion?.token;
    _apiClient.campusIdProvider = () async => _sesion?.idCampus;
    _apiClient.onRefreshToken = _renovarTokenDesdeInterceptor;
    _apiClient.onSesionExpirada = _manejarExpiracionDesdeApi;
    _apiClient.onErrorHttp = _mostrarAvisoErrorHttp;

    _sesion = widget.sesionInicial;
    _moduloActivo = widget.moduloInicial;
    _cargandoInicial = widget.sesionInicial == null;
    if (_sesion != null) {
      _esProfesor = _sesion!.rolBackend != 'estudiante';
      _tabTitle = 'LumenUAA | ${_sesion!.rolEtiqueta} - Inicio';
    }
    _restaurarPreferenciasYSesion();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_creoApiClientInterno) {
      _apiClient.dispose();
    }
    super.dispose();
  }

  // Revisa si la sesion expiro cuando el usuario regresa a la aplicacion
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _verificarVigenciaSesionActiva();
    }
  }

  // Intenta renovar el access token cuando el backend devuelve HTTP 401
  Future<String?> _renovarTokenDesdeInterceptor() async {
    final UsuarioSesion? renovada = await _authRepository.renovarSesion();
    if (renovada == null) {
      return null;
    }
    if (mounted) {
      setState(() {
        _sesion = renovada;
      });
    } else {
      _sesion = renovada;
    }
    return renovada.token;
  }

  // Redirige al login cuando el backend rechaza la sesion por 401 y no se pudo renovar
  Future<void> _manejarExpiracionDesdeApi(String motivo) async {
    await _authRepository.cerrarSesion();
    if (!mounted) {
      return;
    }
    setState(() {
      _sesion = null;
      _moduloActivo = null;
      _mensajeSesionExpirada = motivo.isNotEmpty
          ? motivo
          : 'Tu sesion expiro. Inicia sesion nuevamente.';
    });
    _aplicarTituloDirecto('LumenUAA | Portal Academico');
  }

  // Valida en tiempo de ejecucion si la sesion activa supero las 48 horas
  Future<bool> _verificarVigenciaSesionActiva() async {
    final UsuarioSesion? actual = _sesion;
    if (actual == null) {
      return false;
    }
    if (!actual.estaExpirada(_reloj())) {
      return true;
    }

    await _manejarExpiracionDesdeApi(
      'Tu sesion expiro. Inicia sesion nuevamente.',
    );
    return false;
  }

  // Restaura automaticamente el tema de la sesion anterior y la sesion vigente de 48h
  Future<void> _restaurarPreferenciasYSesion() async {
    final bool? temaGuardado = await _authRepository.cargarTemaOscuro();
    final UsuarioSesion? sesionGuardada =
        _sesion ?? await _authRepository.restaurarSesion();
    if (!mounted) {
      return;
    }

    setState(() {
      _cargandoInicial = false;
      if (temaGuardado != null) {
        _isDarkMode = temaGuardado;
      }
      if (sesionGuardada != null && !sesionGuardada.estaExpirada(_reloj())) {
        _sesion = sesionGuardada;
        _esProfesor = sesionGuardada.rolBackend != 'estudiante';
        _mensajeSesionExpirada = null;
      } else if (_authRepository.ultimaSesionExpiro ||
          (sesionGuardada != null && sesionGuardada.estaExpirada(_reloj()))) {
        _sesion = null;
        _mensajeSesionExpirada = 'Tu sesion expiro. Inicia sesion nuevamente.';
      }
    });

    if (_sesion != null) {
      _aplicarTituloDirecto(
        'LumenUAA | ${_sesion!.rolEtiqueta} - $_vistaActual',
      );
    } else {
      _aplicarTituloDirecto('LumenUAA | Portal Academico');
    }
  }

  // Alterna entre modo claro y oscuro y guarda la preferencia para proximas sesiones
  void _toggleTheme() {
    final bool nuevoModoOscuro = !_isDarkMode;
    setState(() {
      _isDarkMode = nuevoModoOscuro;
    });
    _authRepository.guardarTemaOscuro(nuevoModoOscuro);
  }

  // Aplica un titulo directo en pestana, selector del sistema y ventana de escritorio
  void _aplicarTituloDirecto(String nuevoTitulo) {
    if (_tabTitle != nuevoTitulo) {
      setState(() {
        _tabTitle = nuevoTitulo;
      });
    }
    SystemChrome.setApplicationSwitcherDescription(
      ApplicationSwitcherDescription(
        label: nuevoTitulo,
        primaryColor: 0xFF15325E,
      ),
    );
    _windowTitleService.actualizar(nuevoTitulo);
  }

  // Actualiza el titulo de la pestana y de la ventana de Windows con rol y vista actual
  void _actualizarTitulo({bool? esProfesor, String? vista}) {
    if (esProfesor != null) {
      _esProfesor = esProfesor;
    }
    if (vista != null && vista.isNotEmpty) {
      _vistaActual = vista;
    }
    final String rol =
        _sesion?.rolEtiqueta ?? (_esProfesor ? 'Profesor' : 'Alumno');
    _aplicarTituloDirecto('LumenUAA | $rol - $_vistaActual');
  }

  // Abre directamente el panel del modulo validando primero que la sesion siga vigente
  Future<void> _abrirModuloAutenticado(DestinoAula destino) async {
    final bool vigente = await _verificarVigenciaSesionActiva();
    if (!vigente || !mounted || _sesion == null) {
      return;
    }
    if (destino == DestinoAula.siima) {
      setState(() {
        _moduloActivo = 'E-SIIMA';
        _vistaActual = 'E-SIIMA';
      });
      _aplicarTituloDirecto('LumenUAA | ${_sesion!.rolEtiqueta} - E-SIIMA');
      return;
    }

    setState(() {
      _moduloActivo = 'Aula Virtual';
      _seccionInicial = _seccionParaDestino(destino);
      _abrirPublicarTarea = destino == DestinoAula.tareasPublicar;
      _abrirRevisarEntregas = destino == DestinoAula.tareasRevisar;
      _vistaActual = destino.etiqueta;
    });
    _aplicarTituloDirecto(
      'LumenUAA | ${_sesion!.rolEtiqueta} - ${destino.etiqueta}',
    );
  }

  // Traduce un destino del portal a la seccion interna del dashboard
  DashboardSection _seccionParaDestino(DestinoAula destino) {
    switch (destino) {
      case DestinoAula.inicio:
      case DestinoAula.siima:
        return DashboardSection.inicio;
      case DestinoAula.cursos:
        return DashboardSection.cursos;
      case DestinoAula.tareas:
      case DestinoAula.tareasPublicar:
      case DestinoAula.tareasRevisar:
        return DashboardSection.tareas;
      case DestinoAula.inscripciones:
        return DashboardSection.inscripciones;
      case DestinoAula.finanzas:
        return DashboardSection.finanzas;
      case DestinoAula.horario:
        return DashboardSection.horario;
      case DestinoAula.kardex:
        return DashboardSection.kardex;
      case DestinoAula.perfil:
        return DashboardSection.perfil;
    }
  }

  // Abre un modulo de Aula Virtual desde el hub de E-SIIMA
  void _abrirModuloDesdeSiima(DestinoAula destino) {
    setState(() {
      _moduloActivo = 'Aula Virtual';
      _seccionInicial = _seccionParaDestino(destino);
      _abrirPublicarTarea = destino == DestinoAula.tareasPublicar;
      _abrirRevisarEntregas = destino == DestinoAula.tareasRevisar;
      _vistaActual = destino.etiqueta;
    });
    _aplicarTituloDirecto(
      'LumenUAA | ${_sesion!.rolEtiqueta} - ${destino.etiqueta}',
    );
  }

  // Actualiza el estado global cuando el login y la verificacion MFA concluyen
  void _manejarLoginExitoso(UsuarioSesion sesion) {
    setState(() {
      _sesion = sesion;
      _esProfesor = sesion.rolBackend != 'estudiante';
      _moduloActivo = null;
      _mensajeSesionExpirada = null;
      _vistaActual = 'Inicio';
      _seccionInicial = DashboardSection.inicio;
      _abrirPublicarTarea = false;
      _abrirRevisarEntregas = false;
    });
    _aplicarTituloDirecto('LumenUAA | ${sesion.rolEtiqueta} - Inicio');
  }

  // Cierra la sesion actual y regresa a la pantalla de inicio de sesion conservando el tema
  Future<void> _manejarCerrarSesion() async {
    await _authRepository.cerrarSesion();
    if (!mounted) {
      return;
    }
    setState(() {
      _sesion = null;
      _moduloActivo = null;
      _mensajeSesionExpirada = null;
      _seccionInicial = DashboardSection.inicio;
      _abrirPublicarTarea = false;
      _abrirRevisarEntregas = false;
    });
    _aplicarTituloDirecto('LumenUAA | Portal Academico');
  }

  // Reintenta la conectividad contra /api/v1/health desde el banner offline
  Future<void> _reintentarConexion() async {
    await _apiClient.verificarConectividad();
  }

  // Muestra un aviso plano y sobrio para errores HTTP que requieren atencion
  void _mostrarAvisoErrorHttp(ApiException error) {
    final ScaffoldMessengerState? messenger =
        _scaffoldMessengerKey.currentState;
    if (messenger == null) {
      return;
    }

    final Color fondo = switch (error.type) {
      ApiErrorType.sinPermisos => AppColors.statusWarning,
      ApiErrorType.servidor ||
      ApiErrorType.tiempoAgotado => AppColors.statusError,
      _ => AppColors.primaryNavy,
    };
    final IconData icono = switch (error.type) {
      ApiErrorType.sinPermisos => Icons.lock_outline,
      ApiErrorType.noEncontrado => Icons.search_off_outlined,
      ApiErrorType.tiempoAgotado => Icons.timer_off_outlined,
      _ => Icons.error_outline,
    };

    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        key: const Key('global-http-error-snackbar'),
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        backgroundColor: fondo,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        content: Row(
          children: <Widget>[
            Icon(icono, size: 18, color: Colors.white),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                error.message,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        action: SnackBarAction(
          label: 'Cerrar',
          textColor: Colors.white,
          onPressed: () => messenger.hideCurrentSnackBar(),
        ),
      ),
    );
  }

  // Construye la pantalla activa evitando parpadeo inicial del login al restaurar sesion
  Widget _construirPantallaActiva() {
    if (_cargandoInicial) {
      return const Scaffold(
        body: Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    if (_sesion == null) {
      return LoginScreen(
        authRepository: _authRepository,
        mensajeSesionExpirada: _mensajeSesionExpirada,
        onLoginExitoso: _manejarLoginExitoso,
      );
    }

    if (_moduloActivo == 'E-SIIMA') {
      return SiimaPlaceholderScreen(
        sesion: _sesion!,
        isDarkMode: _isDarkMode,
        onToggleTheme: _toggleTheme,
        onCerrarSesion: _manejarCerrarSesion,
        onAbrirDestino: _abrirModuloDesdeSiima,
        onAbrirPortalPublico: () {
          setState(() {
            _moduloActivo = null;
            _seccionInicial = DashboardSection.inicio;
          });
          _actualizarTitulo(vista: 'Inicio');
        },
      );
    }

    if (_moduloActivo != null) {
      return DashboardScreen(
        key: ValueKey<String>(
          'dashboard-${_seccionInicial.name}-$_abrirPublicarTarea-$_abrirRevisarEntregas',
        ),
        sesion: _sesion!,
        apiPortalRepository: _apiPortalRepository,
        modoOfflineListenable: _apiClient.modoOfflineNotifier,
        isDarkMode: _isDarkMode,
        onToggleTheme: _toggleTheme,
        onCerrarSesion: _manejarCerrarSesion,
        onSectionChanged: (String vista) => _actualizarTitulo(vista: vista),
        tareasRepository: _tareasRepository,
        seccionInicial: _seccionInicial,
        abrirPublicarTarea: _abrirPublicarTarea,
        abrirRevisarEntregas: _abrirRevisarEntregas,
        onAbrirPortalPublico: () {
          setState(() {
            _moduloActivo = null;
            _seccionInicial = DashboardSection.inicio;
          });
          _actualizarTitulo(vista: 'Inicio');
        },
      );
    }

    return LandingPageScreen(
      isDarkMode: _isDarkMode,
      onToggleTheme: _toggleTheme,
      usuarioAutenticado: _sesion,
      onCerrarSesion: _manejarCerrarSesion,
      onRoleChanged: (bool esProfesor) =>
          _actualizarTitulo(esProfesor: esProfesor),
      onSectionChanged: (String vista) => _actualizarTitulo(vista: vista),
      onLoginRequested: _abrirModuloAutenticado,
    );
  }

  // Construye el MaterialApp con banner offline global y cambio instantaneo de tema
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: _tabTitle,
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: _scaffoldMessengerKey,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: _isDarkMode ? ThemeMode.dark : ThemeMode.light,
      themeAnimationDuration: Duration.zero,
      home: Title(
        title: _tabTitle,
        color: const Color(0xFF15325E),
        child: Column(
          children: <Widget>[
            OfflineStatusBanner(
              modoOfflineListenable: _apiClient.modoOfflineNotifier,
              onReintentar: _reintentarConexion,
            ),
            Expanded(child: _construirPantallaActiva()),
          ],
        ),
      ),
    );
  }
}
