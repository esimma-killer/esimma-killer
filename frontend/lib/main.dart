import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/network/api_client.dart';
import 'core/navigation/destinos_app.dart';
import 'core/navigation/url_navegacion.dart';
import 'core/services/window_title_service.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'data/repositories/api_portal_repository.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/http_auth_repository.dart';
import 'data/repositories/tareas_api_repository.dart';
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
  String? _rutaPendiente;
  String _rutaActual = '/portal';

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
    // Repositorio real de tareas conectado a los endpoints academicos
    _tareasRepository =
        widget.tareasRepository ?? TareasApiRepository(_apiClient);

    // Conecta el interceptor del cliente HTTP con la sesion activa, renovacion JWT y 401
    _apiClient.tokenProvider = () async => _sesion?.token;
    _apiClient.campusIdProvider = () async => _sesion?.idCampus;
    _apiClient.onRefreshToken = _renovarTokenDesdeInterceptor;
    _apiClient.onSesionExpirada = _manejarExpiracionDesdeApi;
    _apiClient.onErrorHttp = _mostrarAvisoErrorHttp;

    _sesion = widget.sesionInicial;
    _moduloActivo = widget.moduloInicial;
    _cargandoInicial = widget.sesionInicial == null;
    _rutaPendiente = rutaInicial();
    escucharRuta(_aplicarRutaExterna);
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
    if (_sesion == null && _mensajeSesionExpirada != null) {
      return;
    }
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
      final String? ruta = _rutaPendiente;
      if (ruta != null) {
        _rutaPendiente = null;
        _aplicarRuta(ruta);
      }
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
        _rutaActual = '/siima';
      });
      _aplicarTituloDirecto('LumenUAA | ${_sesion!.rolEtiqueta} - E-SIIMA');
      actualizarRuta('/siima');
      return;
    }

    setState(() {
      _moduloActivo = 'Aula Virtual';
      _seccionInicial = _seccionParaDestino(destino);
      _abrirPublicarTarea = destino == DestinoAula.tareasPublicar;
      _abrirRevisarEntregas = destino == DestinoAula.tareasRevisar;
      _vistaActual = destino.etiqueta;
      _rutaActual = '/aula/${_slugDestino(destino)}';
    });
    _aplicarTituloDirecto(
      'LumenUAA | ${_sesion!.rolEtiqueta} - ${destino.etiqueta}',
    );
    actualizarRuta(_rutaActual);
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
      case DestinoAula.analitica:
        return DashboardSection.analitica;
      case DestinoAula.perfil:
        return DashboardSection.perfil;
    }
  }

  // Slug de URL asociado a cada destino
  String _slugDestino(DestinoAula destino) {
    switch (destino) {
      case DestinoAula.inicio:
        return 'inicio';
      case DestinoAula.cursos:
        return 'cursos';
      case DestinoAula.tareas:
        return 'tareas';
      case DestinoAula.tareasPublicar:
        return 'tareas';
      case DestinoAula.tareasRevisar:
        return 'tareas';
      case DestinoAula.inscripciones:
        return 'inscripciones';
      case DestinoAula.finanzas:
        return 'finanzas';
      case DestinoAula.horario:
        return 'horario';
      case DestinoAula.kardex:
        return 'kardex';
      case DestinoAula.analitica:
        return 'analitica';
      case DestinoAula.perfil:
        return 'perfil';
      case DestinoAula.siima:
        return 'siima';
    }
  }

  DestinoAula? _destinoDesdeSlug(String slug) {
    switch (slug.toLowerCase()) {
      case 'inicio':
        return DestinoAula.inicio;
      case 'cursos':
        return DestinoAula.cursos;
      case 'tareas':
        return DestinoAula.tareas;
      case 'inscripciones':
        return DestinoAula.inscripciones;
      case 'finanzas':
        return DestinoAula.finanzas;
      case 'horario':
        return DestinoAula.horario;
      case 'kardex':
        return DestinoAula.kardex;
      case 'analitica':
        return DestinoAula.analitica;
      case 'perfil':
        return DestinoAula.perfil;
      default:
        return null;
    }
  }

  // Aplica una ruta del navegador al estado de la aplicacion
  void _aplicarRuta(String ruta) {
    if (!mounted) {
      return;
    }
    final List<String> partes = ruta
        .split('/')
        .where((String parte) => parte.isNotEmpty)
        .toList();
    if (partes.isEmpty || partes.first.toLowerCase() == 'portal') {
      _irAlPortal();
      return;
    }

    if (partes.first.toLowerCase() == 'siima') {
      setState(() {
        _moduloActivo = 'E-SIIMA';
        _vistaActual = 'E-SIIMA';
        _rutaActual = '/siima';
      });
      _aplicarTituloDirecto('LumenUAA | ${_sesion!.rolEtiqueta} - E-SIIMA');
      return;
    }

    if (partes.first.toLowerCase() == 'aula') {
      final String slug = partes.length > 1 ? partes[1] : 'inicio';
      final DestinoAula destino = _destinoDesdeSlug(slug) ?? DestinoAula.inicio;
      setState(() {
        _moduloActivo = 'Aula Virtual';
        _seccionInicial = _seccionParaDestino(destino);
        _abrirPublicarTarea = false;
        _abrirRevisarEntregas = false;
        _vistaActual = destino.etiqueta;
        _rutaActual = '/aula/${_slugDestino(destino)}';
      });
      _aplicarTituloDirecto(
        'LumenUAA | ${_sesion!.rolEtiqueta} - ${destino.etiqueta}',
      );
      return;
    }

    _irAlPortal();
  }

  // Callback del navegador para atras/adelante y enlaces directos
  void _aplicarRutaExterna(String ruta) {
    if (ruta.isEmpty || ruta == _rutaActual) {
      return;
    }
    if (_sesion == null) {
      _rutaPendiente = ruta;
      return;
    }
    _aplicarRuta(ruta);
  }

  void _irAlPortal() {
    if (!mounted) {
      return;
    }
    setState(() {
      _moduloActivo = null;
      _seccionInicial = DashboardSection.inicio;
      _vistaActual = 'Inicio';
      _rutaActual = '/portal';
    });
    _aplicarTituloDirecto('LumenUAA | Portal Academico');
    actualizarRuta('/portal');
  }

  // Actualiza la URL visible al cambiar de seccion dentro de Aula Virtual
  void _sincronizarRutaAula(String vista) {
    final String slug = switch (vista) {
      'Inicio' => 'inicio',
      'Cursos' => 'cursos',
      'Tareas' => 'tareas',
      'Inscripciones' => 'inscripciones',
      'Finanzas' => 'finanzas',
      'Horario' => 'horario',
      'Kardex' => 'kardex',
      'Analitica' => 'analitica',
      'Perfil' => 'perfil',
      _ => 'inicio',
    };
    final String ruta = '/aula/$slug';
    if (_rutaActual != ruta) {
      _rutaActual = ruta;
      actualizarRuta(ruta);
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
      _rutaActual = '/aula/${_slugDestino(destino)}';
    });
    _aplicarTituloDirecto(
      'LumenUAA | ${_sesion!.rolEtiqueta} - ${destino.etiqueta}',
    );
    actualizarRuta(_rutaActual);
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
    final String? ruta = _rutaPendiente;
    if (ruta != null) {
      _rutaPendiente = null;
      _aplicarRuta(ruta);
    } else {
      _rutaActual = '/portal';
      actualizarRuta('/portal');
    }
  }

  // Actualiza el nombre visible del perfil y refresca el saludo de Aula Virtual
  Future<void> _actualizarNombrePerfil(String nombre) async {
    final UsuarioSesion? actual = _sesion;
    final String limpio = nombre.trim();
    if (actual == null || limpio.isEmpty) {
      return;
    }
    await _authRepository.actualizarNombrePerfil(limpio);
    if (!mounted) {
      return;
    }
    setState(() {
      _sesion = actual.copiarConNombre(limpio);
    });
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
      _rutaActual = '/portal';
    });
    _aplicarTituloDirecto('LumenUAA | Portal Academico');
    actualizarRuta('/portal');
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
        onAbrirPortalPublico: _irAlPortal,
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
        onSectionChanged: (String vista) {
          _actualizarTitulo(vista: vista);
          _sincronizarRutaAula(vista);
        },
        tareasRepository: _tareasRepository,
        seccionInicial: _seccionInicial,
        abrirPublicarTarea: _abrirPublicarTarea,
        abrirRevisarEntregas: _abrirRevisarEntregas,
        onAbrirPortalPublico: _irAlPortal,
        onCambiarNombre: _actualizarNombrePerfil,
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
