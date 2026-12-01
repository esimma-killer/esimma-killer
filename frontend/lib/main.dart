import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/services/window_title_service.dart';
import 'core/theme/app_theme.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/mock_auth_repository.dart';
import 'domain/entities/usuario_sesion.dart';
import 'presentation/screens/landing_page_screen.dart';
import 'presentation/screens/login_screen.dart';

// Punto de entrada principal de la aplicacion Flutter
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Limita la memoria de imagenes decodificadas para evitar picos en equipos con poca RAM
  PaintingBinding.instance.imageCache.maximumSizeBytes = 64 << 20;
  runApp(const EsimmaApp());
}

// Widget raiz de la aplicacion con login obligatorio, sesion persistente de 48h y tema automatico
class EsimmaApp extends StatefulWidget {
  final AuthRepository? authRepository;
  final UsuarioSesion? sesionInicial;

  const EsimmaApp({
    super.key,
    this.authRepository,
    this.sesionInicial,
  });

  @override
  State<EsimmaApp> createState() => _EsimmaAppState();
}

class _EsimmaAppState extends State<EsimmaApp> {
  final WindowTitleService _windowTitleService = const WindowTitleService();
  late final AuthRepository _authRepository;

  UsuarioSesion? _sesion;
  String? _moduloActivo;
  String? _mensajeSesionExpirada;

  bool _isDarkMode = false;
  bool _esProfesor = false;
  String _vistaActual = 'Inicio';
  String _tabTitle = 'LumenUAA | Portal Academico';

  @override
  void initState() {
    super.initState();
    _authRepository = widget.authRepository ?? MockAuthRepository();
    _sesion = widget.sesionInicial;
    if (_sesion != null) {
      _esProfesor = _sesion!.rolBackend != 'estudiante';
      _tabTitle = 'LumenUAA | ${_sesion!.rolEtiqueta} - Inicio';
    }
    _restaurarPreferenciasYSesion();
  }

  // Restaura automaticamente el tema de la sesion anterior y la sesion vigente de 48h
  Future<void> _restaurarPreferenciasYSesion() async {
    final bool? temaGuardado = await _authRepository.cargarTemaOscuro();
    final UsuarioSesion? sesionGuardada = _sesion ??
        await _authRepository.restaurarSesion();
    if (!mounted) {
      return;
    }

    setState(() {
      if (temaGuardado != null) {
        _isDarkMode = temaGuardado;
      }
      if (sesionGuardada != null) {
        _sesion = sesionGuardada;
        _esProfesor = sesionGuardada.rolBackend != 'estudiante';
        _mensajeSesionExpirada = null;
      } else if (_authRepository.ultimaSesionExpiro) {
        _sesion = null;
        _mensajeSesionExpirada = 'Tu sesion expiro. Inicia sesion nuevamente.';
      }
    });

    if (_sesion != null) {
      _aplicarTituloDirecto('LumenUAA | ${_sesion!.rolEtiqueta} - $_vistaActual');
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
    final String rol = _esProfesor ? 'Profesor' : 'Alumno';
    _aplicarTituloDirecto('LumenUAA | $rol - $_vistaActual');
  }

  // Abre directamente el panel del modulo sin pedir otro login porque ya existe sesion activa
  void _abrirModuloAutenticado(String destino) {
    if (_sesion == null) {
      return;
    }
    setState(() {
      _moduloActivo = destino;
    });
    _aplicarTituloDirecto('LumenUAA | ${_sesion!.rolEtiqueta} - $destino');
  }

  // Actualiza el estado global cuando el login y la verificacion MFA concluyen
  void _manejarLoginExitoso(UsuarioSesion sesion) {
    setState(() {
      _sesion = sesion;
      _esProfesor = sesion.rolBackend != 'estudiante';
      _moduloActivo = null;
      _mensajeSesionExpirada = null;
      _vistaActual = 'Inicio';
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
    });
    _aplicarTituloDirecto('LumenUAA | Portal Academico');
  }

  // Construye la pantalla activa: Login es siempre la puerta de entrada sin sesion
  Widget _construirPantallaActiva() {
    if (_sesion == null) {
      return LoginScreen(
        authRepository: _authRepository,
        mensajeSesionExpirada: _mensajeSesionExpirada,
        onLoginExitoso: _manejarLoginExitoso,
      );
    }

    if (_moduloActivo != null) {
      return SesionActivaDestinoScreen(
        sesion: _sesion!,
        moduloSolicitado: _moduloActivo,
        isDarkMode: _isDarkMode,
        onToggleTheme: _toggleTheme,
        onCerrarSesion: _manejarCerrarSesion,
        onAbrirPortalPublico: () {
          setState(() {
            _moduloActivo = null;
          });
          _actualizarTitulo();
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

  // Construye el MaterialApp con cambio instantaneo de tema sin interpolacion por cuadros
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: _tabTitle,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: _isDarkMode ? ThemeMode.dark : ThemeMode.light,
      themeAnimationDuration: Duration.zero,
      home: Title(
        title: _tabTitle,
        color: const Color(0xFF15325E),
        child: _construirPantallaActiva(),
      ),
    );
  }
}
