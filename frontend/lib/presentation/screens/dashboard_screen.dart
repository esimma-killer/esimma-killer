import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../data/repositories/api_portal_repository.dart';
import '../../data/repositories/horario_repository.dart';
import '../../data/repositories/mock_tareas_repository.dart';
import '../../data/repositories/tareas_repository.dart';
import '../../domain/entities/tarea_models.dart';
import '../../domain/entities/usuario_sesion.dart';
import '../../domain/exceptions/api_exception.dart';
import '../widgets/course_card.dart';
import '../widgets/course_carousel.dart';
import '../widgets/dialogos_portal.dart';
import '../widgets/empty_state_card.dart';
import '../widgets/inicio_rol_panel.dart';
import '../widgets/section_loading_placeholder.dart';
import 'course_detail_screen.dart';
import 'analitica_view.dart';
import 'finanzas_view.dart';
import 'horario_view.dart';
import 'inscripciones_view.dart';
import 'kardex_view.dart';
import 'tareas/tareas_alumno_view.dart';
import 'tareas/tareas_docente_view.dart';

// Destinos principales del shell autenticado de LumenUAA (Issues #28, #29 y #50)
enum DashboardSection {
  inicio,
  cursos,
  tareas,
  inscripciones,
  finanzas,
  horario,
  kardex,
  analitica,
  perfil,
}

// Datos de un destino del menu lateral compartido entre escritorio y tablet
class _DestinoMenu {
  final DashboardSection seccion;
  final IconData icono;
  final IconData iconoActivo;
  final String etiqueta;

  const _DestinoMenu({
    required this.seccion,
    required this.icono,
    required this.iconoActivo,
    required this.etiqueta,
  });
}

// Contenedor autenticado responsivo con Inicio, Cursos y Perfil conectado a la API REST
class DashboardScreen extends StatefulWidget {
  final UsuarioSesion sesion;
  final ApiPortalRepository apiPortalRepository;
  final bool isDarkMode;
  final VoidCallback onToggleTheme;
  final VoidCallback onCerrarSesion;
  final VoidCallback? onAbrirPortalPublico;
  final Future<void> Function(String nombre)? onCambiarNombre;
  final ValueChanged<String>? onSectionChanged;
  final ValueListenable<bool>? modoOfflineListenable;
  final DashboardSection seccionInicial;
  final bool menuLateralColapsadoInicial;
  final TareasRepository? tareasRepository;
  final bool abrirPublicarTarea;
  final bool abrirRevisarEntregas;

  const DashboardScreen({
    super.key,
    required this.sesion,
    required this.apiPortalRepository,
    required this.isDarkMode,
    required this.onToggleTheme,
    required this.onCerrarSesion,
    this.onAbrirPortalPublico,
    this.onCambiarNombre,
    this.onSectionChanged,
    this.modoOfflineListenable,
    this.seccionInicial = DashboardSection.inicio,
    this.menuLateralColapsadoInicial = true,
    this.tareasRepository,
    this.abrirPublicarTarea = false,
    this.abrirRevisarEntregas = false,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with WidgetsBindingObserver {
  late DashboardSection _seccionActiva;
  late final TareasRepository _tareasRepository;
  final TextEditingController _busquedaController = TextEditingController();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  String _consultaBusqueda = '';
  FiltroCursos _filtroCursos = FiltroCursos.todas;
  late bool _menuLateralColapsado;
  Timer? _temporizadorSincronizacion;

  bool _cargandoInicial = true;
  bool _sincronizando = false;
  bool _materiasDesdeCache = false;
  bool _inscripcionesDesdeCache = false;
  bool _avisosDesdeCache = false;
  bool _sinConexion = false;

  List<MateriaApiModel> _materias = <MateriaApiModel>[];
  List<InscripcionApiModel> _inscripciones = <InscripcionApiModel>[];
  List<AvisoApiModel> _avisos = <AvisoApiModel>[];
  List<EventoCalendarioApiModel> _eventosCalendario =
      <EventoCalendarioApiModel>[];
  List<TareaApiModel> _tareas = <TareaApiModel>[];
  List<EntregaApiModel> _entregas = <EntregaApiModel>[];
  List<CalificacionApiModel> _calificaciones = <CalificacionApiModel>[];
  List<BloqueHorario> _horarios = <BloqueHorario>[];
  String _periodoActual = '';
  DateTime _mesCalendario = DateTime(DateTime.now().year, DateTime.now().month);
  bool _calendarioExpandido = false;
  bool _notificacionesVistas = false;
  late final Set<DashboardSection> _seccionesVisitadas;
  final List<DashboardSection> _historialSecciones = <DashboardSection>[];
  String? _errorMaterias;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _seccionActiva = widget.seccionInicial;
    _menuLateralColapsado = widget.menuLateralColapsadoInicial;
    _seccionesVisitadas = <DashboardSection>{widget.seccionInicial};
    _tareasRepository = widget.tareasRepository ?? MockTareasRepository();
    _sinConexion = widget.modoOfflineListenable?.value ?? false;
    widget.modoOfflineListenable?.addListener(_onModoOfflineChanged);
    _cargarDatos();
    _temporizadorSincronizacion = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _cargarDatos(silencioso: true),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      _cargarDatos(silencioso: true);
    }
  }

  @override
  void didUpdateWidget(covariant DashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.modoOfflineListenable != widget.modoOfflineListenable) {
      oldWidget.modoOfflineListenable?.removeListener(_onModoOfflineChanged);
      _sinConexion = widget.modoOfflineListenable?.value ?? _sinConexion;
      widget.modoOfflineListenable?.addListener(_onModoOfflineChanged);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _temporizadorSincronizacion?.cancel();
    widget.modoOfflineListenable?.removeListener(_onModoOfflineChanged);
    _busquedaController.dispose();
    super.dispose();
  }

  // Sincroniza el indicador local cuando cambia el estado offline del cliente HTTP
  void _onModoOfflineChanged() {
    final bool nuevoEstado = widget.modoOfflineListenable?.value ?? false;
    if (mounted && nuevoEstado != _sinConexion) {
      setState(() {
        _sinConexion = nuevoEstado;
      });
    }
  }

  // Indica si al menos una fuente mostrada proviene del cache fuera de linea
  bool get _desdeCache =>
      _materiasDesdeCache || _inscripcionesDesdeCache || _avisosDesdeCache;

  // Destinos compartidos por el menu lateral y el cajon movil
  List<_DestinoMenu> get _destinosMenu {
    return <_DestinoMenu>[
      const _DestinoMenu(
        seccion: DashboardSection.inicio,
        icono: Icons.dashboard_outlined,
        iconoActivo: Icons.dashboard,
        etiqueta: 'Inicio',
      ),
      const _DestinoMenu(
        seccion: DashboardSection.cursos,
        icono: Icons.menu_book_outlined,
        iconoActivo: Icons.menu_book,
        etiqueta: 'Cursos',
      ),
      const _DestinoMenu(
        seccion: DashboardSection.tareas,
        icono: Icons.assignment_outlined,
        iconoActivo: Icons.assignment,
        etiqueta: 'Tareas',
      ),
      const _DestinoMenu(
        seccion: DashboardSection.inscripciones,
        icono: Icons.how_to_reg_outlined,
        iconoActivo: Icons.how_to_reg,
        etiqueta: 'Inscripciones',
      ),
      const _DestinoMenu(
        seccion: DashboardSection.finanzas,
        icono: Icons.payments_outlined,
        iconoActivo: Icons.payments,
        etiqueta: 'Finanzas',
      ),
      const _DestinoMenu(
        seccion: DashboardSection.horario,
        icono: Icons.schedule_outlined,
        iconoActivo: Icons.schedule,
        etiqueta: 'Horario',
      ),
      const _DestinoMenu(
        seccion: DashboardSection.kardex,
        icono: Icons.school_outlined,
        iconoActivo: Icons.school,
        etiqueta: 'Kardex',
      ),
      if (widget.sesion.rolBackend == 'coordinador')
        const _DestinoMenu(
          seccion: DashboardSection.analitica,
          icono: Icons.insights_outlined,
          iconoActivo: Icons.insights,
          etiqueta: 'Analitica',
        ),
      const _DestinoMenu(
        seccion: DashboardSection.perfil,
        icono: Icons.person_outline,
        iconoActivo: Icons.person,
        etiqueta: 'Perfil',
      ),
    ];
  }

  // Muestra el menu lateral cuando el puntero entra en su zona sensible
  void _mostrarMenuLateral() {
    if (_menuLateralColapsado) {
      setState(() {
        _menuLateralColapsado = false;
      });
    }
  }

  // Oculta el menu lateral cuando el puntero sale de su area
  void _ocultarMenuLateral() {
    if (!_menuLateralColapsado) {
      setState(() {
        _menuLateralColapsado = true;
      });
    }
  }

  // Pestana visible que anuncia el menu lateral oculto
  Widget _buildHandleMenuLateral(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    return Align(
      alignment: Alignment.centerLeft,
      child: Tooltip(
        message: 'Abrir menu',
        child: Material(
          color: isDark ? AppColors.darkSurface : AppColors.primaryNavy,
          borderRadius: const BorderRadius.horizontal(
            right: Radius.circular(6),
          ),
          child: InkWell(
            key: const Key('dashboard-sidebar-handle'),
            borderRadius: const BorderRadius.horizontal(
              right: Radius.circular(6),
            ),
            onTap: _mostrarMenuLateral,
            child: Container(
              width: 20,
              height: 72,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: isDark ? AppColors.darkBorder : Colors.white24,
                  ),
                  right: BorderSide(
                    color: isDark ? AppColors.darkBorder : Colors.white24,
                  ),
                  bottom: BorderSide(
                    color: isDark ? AppColors.darkBorder : Colors.white24,
                  ),
                ),
                borderRadius: const BorderRadius.horizontal(
                  right: Radius.circular(6),
                ),
              ),
              child: Icon(
                Icons.chevron_right,
                size: 18,
                color: isDark ? AppColors.darkTextPrimary : Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Abre el cajon lateral en celular y tablet con todos los destinos
  Widget _buildNavegacionDrawer(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color surfaceColor = isDark
        ? AppColors.darkSurface
        : AppColors.lightSurface;
    final Color textPrimary = isDark
        ? AppColors.darkTextPrimary
        : AppColors.lightTextPrimary;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final Color borderColor = isDark
        ? AppColors.darkBorder
        : AppColors.lightBorder;

    return Drawer(
      key: const Key('dashboard-menu-drawer'),
      backgroundColor: surfaceColor,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              padding: const EdgeInsets.all(18),
              color: isDark
                  ? AppColors.darkSurfaceMuted
                  : AppColors.primaryNavy,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Container(
                        width: 42,
                        height: 42,
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Image.asset(
                          AppConstants.logoUaaLightAsset,
                          fit: BoxFit.contain,
                          errorBuilder:
                              (
                                BuildContext context,
                                Object error,
                                StackTrace? stackTrace,
                              ) => const Icon(
                                Icons.school_outlined,
                                color: AppColors.primaryNavy,
                              ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'LumenUAA',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                              ),
                            ),
                            Text(
                              'AULA VIRTUAL',
                              style: TextStyle(
                                color: AppColors.footerAccentBlue,
                                fontWeight: FontWeight.w700,
                                fontSize: 10,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        key: const Key('drawer-close-button'),
                        onPressed: () => Navigator.of(context).pop(),
                        tooltip: 'Cerrar menu',
                        icon: const Icon(Icons.close, color: Colors.white),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    widget.sesion.nombreVisible,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${widget.sesion.rolEtiqueta} · ${widget.sesion.campusEtiqueta}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.white.withValues(alpha: 0.82),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(10),
                children: <Widget>[
                  for (final _DestinoMenu destino in _destinosMenu)
                    ListTile(
                      key: Key('drawer-nav-${destino.seccion.name}'),
                      selected: _seccionActiva == destino.seccion,
                      selectedTileColor:
                          (isDark
                                  ? AppColors.secondaryBlue
                                  : AppColors.primaryNavy)
                              .withValues(alpha: 0.12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                      leading: Icon(
                        _seccionActiva == destino.seccion
                            ? destino.iconoActivo
                            : destino.icono,
                        color: _seccionActiva == destino.seccion
                            ? (isDark
                                  ? AppColors.footerAccentBlue
                                  : AppColors.primaryNavy)
                            : textSecondary,
                      ),
                      title: Text(
                        destino.etiqueta,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: textPrimary,
                          fontWeight: _seccionActiva == destino.seccion
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                      onTap: () {
                        Navigator.of(context).pop();
                        _seleccionarSeccion(destino.seccion);
                      },
                    ),
                  Divider(height: 1, color: borderColor),
                  ListTile(
                    key: const Key('drawer-calendar-button'),
                    leading: Icon(
                      Icons.calendar_month_outlined,
                      color: textSecondary,
                    ),
                    title: Text(
                      'Calendario escolar',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: textPrimary,
                      ),
                    ),
                    onTap: () {
                      Navigator.of(context).pop();
                      _abrirCalendarioModal();
                    },
                  ),
                  if (widget.onAbrirPortalPublico != null)
                    ListTile(
                      key: const Key('drawer-salir-aula'),
                      leading: Icon(
                        Icons.exit_to_app_outlined,
                        color: textSecondary,
                      ),
                      title: Text(
                        'Salir de Aula Virtual',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: textPrimary,
                        ),
                      ),
                      onTap: () {
                        Navigator.of(context).pop();
                        widget.onAbrirPortalPublico?.call();
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Muestra la lista completa de avisos cuando superan los visibles en Inicio
  Future<void> _abrirTodosLosAvisos() async {
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) {
        final ThemeData theme = Theme.of(sheetContext);
        final bool isDark = theme.brightness == Brightness.dark;
        final Color textSecondary = isDark
            ? AppColors.darkTextSecondary
            : AppColors.lightTextSecondary;

        return Card(
          margin: const EdgeInsets.all(12),
          child: SizedBox(
            height: MediaQuery.of(sheetContext).size.height * 0.78,
            child: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                'Avisos y comunicados',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${_avisos.length} avisos publicados',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(sheetContext).pop(),
                          icon: const Icon(Icons.close, size: 20),
                          tooltip: 'Cerrar',
                        ),
                      ],
                    ),
                  ),
                  Divider(
                    height: 1,
                    color: isDark
                        ? AppColors.darkBorder
                        : AppColors.lightBorder,
                  ),
                  Expanded(
                    child: ListView.separated(
                      key: const Key('avisos-lista-completa'),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: _avisos.length,
                      separatorBuilder: (BuildContext context, int index) =>
                          Divider(
                            height: 1,
                            indent: 16,
                            endIndent: 16,
                            color: isDark
                                ? AppColors.darkBorder
                                : AppColors.lightBorder,
                          ),
                      itemBuilder: (BuildContext context, int index) {
                        final AvisoApiModel aviso = _avisos[index];
                        return ListTile(
                          leading: const Icon(Icons.campaign_outlined),
                          title: Text(
                            aviso.titulo,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            '${aviso.fechaPublicacion} · ${aviso.campusEtiqueta}',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () {
                            Navigator.of(sheetContext).pop();
                            showDialog<void>(
                              context: context,
                              builder: (BuildContext dialogContext) =>
                                  AlertDialog(
                                    title: Text(aviso.titulo),
                                    content: Text(aviso.resumen),
                                    actions: <Widget>[
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.of(dialogContext).pop(),
                                        child: const Text('Cerrar'),
                                      ),
                                    ],
                                  ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // Titulo sobrio correspondiente a cada destino del shell
  String _tituloSeccion(DashboardSection seccion) {
    switch (seccion) {
      case DashboardSection.inicio:
        return 'Inicio';
      case DashboardSection.cursos:
        return 'Cursos';
      case DashboardSection.tareas:
        return 'Tareas';
      case DashboardSection.inscripciones:
        return 'Inscripciones';
      case DashboardSection.finanzas:
        return 'Finanzas';
      case DashboardSection.horario:
        return 'Horario';
      case DashboardSection.kardex:
        return 'Kardex';
      case DashboardSection.analitica:
        return 'Analitica';
      case DashboardSection.perfil:
        return 'Perfil';
    }
  }

  // Cambia la seccion activa, registra la visita y conserva el historial
  void _seleccionarSeccion(
    DashboardSection nuevaSeccion, {
    bool registrarHistorial = true,
  }) {
    if (_seccionActiva == nuevaSeccion) {
      return;
    }
    setState(() {
      if (registrarHistorial) {
        _historialSecciones.add(_seccionActiva);
        if (_historialSecciones.length > 20) {
          _historialSecciones.removeAt(0);
        }
      }
      _seccionActiva = nuevaSeccion;
      _seccionesVisitadas.add(nuevaSeccion);
    });
    widget.onSectionChanged?.call(_tituloSeccion(nuevaSeccion));
  }

  // Regresa a la seccion anterior o a Inicio si no hay historial
  void _volverSeccionAnterior() {
    if (_historialSecciones.isEmpty) {
      if (_seccionActiva != DashboardSection.inicio) {
        _seleccionarSeccion(DashboardSection.inicio, registrarHistorial: false);
      }
      return;
    }
    final DashboardSection anterior = _historialSecciones.removeLast();
    _seleccionarSeccion(anterior, registrarHistorial: false);
  }

  // Vuelve a Inicio desde la primera miga del breadcrumb
  void _irAInicioDesdeMigas() {
    if (_seccionActiva == DashboardSection.inicio) {
      return;
    }
    _historialSecciones.clear();
    _seleccionarSeccion(DashboardSection.inicio, registrarHistorial: false);
  }

  // Breadcrumb de Aula Virtual con boton de regreso al historial interno
  Widget _buildMigasPan(BuildContext context, {required Color color}) {
    final ThemeData theme = Theme.of(context);
    final bool mostrarVolver =
        _seccionActiva != DashboardSection.inicio ||
        _historialSecciones.isNotEmpty;

    return Row(
      children: <Widget>[
        if (mostrarVolver)
          IconButton(
            key: const Key('dashboard-back-section-button'),
            onPressed: _volverSeccionAnterior,
            tooltip: 'Volver a la pantalla anterior',
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.arrow_back, size: 20, color: color),
          ),
        Flexible(
          child: InkWell(
            key: const Key('breadcrumb-aula-virtual'),
            onTap: _irAInicioDesdeMigas,
            borderRadius: BorderRadius.circular(4),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Text(
                'Aula Virtual',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: color.withValues(alpha: 0.78),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
        Text(
          ' / ',
          style: theme.textTheme.labelLarge?.copyWith(
            color: color.withValues(alpha: 0.55),
          ),
        ),
        Flexible(
          child: Text(
            _tituloSeccion(_seccionActiva),
            key: const Key('dashboard-header-title'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleLarge?.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }

  // Carga en paralelo materias, inscripciones y avisos con tolerancia independiente a fallos
  Future<void> _cargarDatos({bool silencioso = false}) async {
    if (!mounted || _sincronizando) {
      return;
    }

    if (silencioso) {
      _sincronizando = true;
    } else {
      setState(() {
        _sincronizando = true;
        _errorMaterias = null;
      });
    }

    List<MateriaApiModel> nuevasMaterias = _materias;
    bool materiasCache = _materiasDesdeCache;
    String? errorMaterias;

    List<InscripcionApiModel> nuevasInscripciones = _inscripciones;
    bool inscripcionesCache = _inscripcionesDesdeCache;

    List<AvisoApiModel> nuevosAvisos = _avisos;
    List<EventoCalendarioApiModel> nuevosEventos = _eventosCalendario;
    String nuevoPeriodo = _periodoActual;
    bool avisosCache = _avisosDesdeCache;

    List<TareaApiModel> nuevasTareas = _tareas;
    List<EntregaApiModel> nuevasEntregas = _entregas;
    List<CalificacionApiModel> nuevasCalificaciones = _calificaciones;
    List<BloqueHorario> nuevosHorarios = _horarios;

    Future<void> cargarMaterias() async {
      try {
        final RespuestaApi<List<MateriaApiModel>> respuesta = await widget
            .apiPortalRepository
            .listarMaterias(idCampus: widget.sesion.idCampus);
        nuevasMaterias = respuesta.datos;
        materiasCache = respuesta.desdeCache;
      } on ApiException catch (excepcion) {
        errorMaterias = excepcion.message;
      } catch (_) {
        errorMaterias = 'No se pudieron cargar las materias del campus.';
      }
    }

    Future<void> cargarInscripciones() async {
      try {
        final RespuestaApi<List<InscripcionApiModel>> respuesta = await widget
            .apiPortalRepository
            .listarInscripciones();
        nuevasInscripciones = respuesta.datos;
        inscripcionesCache = respuesta.desdeCache;
      } on ApiException {
        // Conserva datos previos o lista vacia si falla inscripciones
      } catch (_) {
        // Error silencioso en carga secundaria
      }
    }

    Future<void> cargarAvisos() async {
      try {
        final RespuestaApi<InformacionDashboardApiModel> respuesta =
            await widget.apiPortalRepository.obtenerResumenInformacion(
              idCampus: widget.sesion.idCampus,
              limiteAvisos: 20,
            );
        nuevosAvisos = respuesta.datos.avisos;
        nuevosEventos = respuesta.datos.eventosCalendario;
        nuevoPeriodo = respuesta.datos.periodoActual;
        avisosCache = respuesta.desdeCache;
      } on ApiException {
        // Si /informacion no responde, Inicio omite avisos sin bloquear materias
      } catch (_) {
        // Error silencioso en carga secundaria
      }
    }

    Future<void> cargarModulosAcademicos() async {
      try {
        nuevasTareas = await _tareasRepository.listarTareas(
          sesion: widget.sesion,
        );
        nuevasEntregas = await _tareasRepository.listarEntregas(
          sesion: widget.sesion,
        );
        nuevasCalificaciones = await _tareasRepository.listarCalificaciones(
          sesion: widget.sesion,
        );
      } catch (_) {
        // Los modulos conservan los datos previos si el repositorio falla
      }

      try {
        final RespuestaApi<List<Map<String, dynamic>>> respuesta = await widget
            .apiPortalRepository
            .listarHorarios(idCampus: widget.sesion.idCampus);
        nuevosHorarios = HorarioRepository.desdeJson(respuesta.datos);
      } catch (_) {
        // El horario cae al calculo de referencia local si no hay respuesta
      }
    }

    await Future.wait<void>(<Future<void>>[
      cargarMaterias(),
      cargarInscripciones(),
      cargarAvisos(),
      cargarModulosAcademicos(),
    ]);

    if (!mounted) {
      return;
    }

    setState(() {
      _cargandoInicial = false;
      _sincronizando = false;
      _materias = nuevasMaterias;
      _materiasDesdeCache = materiasCache;
      _errorMaterias = errorMaterias;
      _inscripciones = nuevasInscripciones;
      _inscripcionesDesdeCache = inscripcionesCache;
      _avisos = nuevosAvisos;
      _eventosCalendario = nuevosEventos;
      _periodoActual = nuevoPeriodo;
      _avisosDesdeCache = avisosCache;
      _tareas = nuevasTareas;
      _entregas = nuevasEntregas;
      _calificaciones = nuevasCalificaciones;
      _horarios = nuevosHorarios;
      _sinConexion = widget.modoOfflineListenable?.value ?? _sinConexion;
    });
  }

  // Abre la pantalla de detalle de una materia con sus participantes agrupados por campus
  void _abrirDetalleMateria(MateriaApiModel materia) {
    final List<InscripcionApiModel> participantes =
        CursoHelpers.participantesDeMateria(
          inscripciones: _inscripciones,
          materiaClave: materia.clave,
          idCampus: materia.idCampus,
        );

    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext routeContext) => CourseDetailScreen(
          materia: materia,
          participantes: participantes,
          sesion: widget.sesion,
          desdeCache: _materiasDesdeCache || _inscripcionesDesdeCache,
        ),
      ),
    );
  }

  // Limpia la busqueda local y restablece el filtro de cursos
  void _limpiarFiltrosCursos() {
    _busquedaController.clear();
    setState(() {
      _consultaBusqueda = '';
      _filtroCursos = FiltroCursos.todas;
    });
  }

  // Solicita confirmacion unificada antes de cerrar sesion y limpiar datos locales
  Future<void> _confirmarCerrarSesion() async {
    final bool confirmado = await confirmarCierreSesion(context);
    if (confirmado && mounted) {
      widget.onCerrarSesion();
    }
  }

  // Obtiene la inicial visible para el avatar del encabezado y perfil
  String _inicialUsuario() {
    final String nombre = widget.sesion.nombreVisible.trim();
    if (nombre.isNotEmpty) {
      return nombre.substring(0, 1).toUpperCase();
    }
    return widget.sesion.rolEtiqueta.substring(0, 1).toUpperCase();
  }

  // Formatea fechas de expiracion de sesion sin dependencias externas
  String _formatearExpiracion(DateTime fecha) {
    final DateTime local = fecha.toLocal();
    final String dia = local.day.toString().padLeft(2, '0');
    final String mes = local.month.toString().padLeft(2, '0');
    final String hora = local.hour.toString().padLeft(2, '0');
    final String minuto = local.minute.toString().padLeft(2, '0');
    return '$dia/$mes/${local.year} $hora:$minuto';
  }

  // Construye una grilla fluida por filas que respeta altura intrinseca sin desbordes
  Widget _buildResponsiveRows({
    required List<Widget> items,
    required int columns,
    double spacing = 16,
  }) {
    final int effectiveColumns = (items.length == 2 && columns >= 2)
        ? 2
        : columns;
    final List<Widget> rows = <Widget>[];
    for (int i = 0; i < items.length; i += effectiveColumns) {
      final List<Widget> rowChildren = <Widget>[];
      for (int col = 0; col < effectiveColumns; col++) {
        final int index = i + col;
        if (col > 0) {
          rowChildren.add(SizedBox(width: spacing));
        }
        if (index < items.length) {
          rowChildren.add(Expanded(child: items[index]));
        } else {
          rowChildren.add(const Expanded(child: SizedBox.shrink()));
        }
      }
      if (i > 0) {
        rows.add(SizedBox(height: spacing));
      }
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: rowChildren,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }

  // Encabezado superior fijo con paleta azul institucional, chip de campus, tema y perfil
  Widget _buildTopHeader(
    BuildContext context,
    double availableWidth, {
    required bool mostrarMenuHamburguesa,
  }) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color surfaceColor = isDark
        ? AppColors.darkSurface
        : AppColors.lightSurface;
    final Color headerBg = isDark
        ? AppColors.darkSurface
        : AppColors.primaryNavy;
    final Color headerBorder = isDark
        ? AppColors.darkBorder
        : AppColors.darkNavyFooter;
    final Color headerFg = isDark ? AppColors.darkTextPrimary : Colors.white;
    final Color borderColor = isDark
        ? AppColors.darkBorder
        : AppColors.lightBorder;
    final Color textPrimary = isDark
        ? AppColors.darkTextPrimary
        : AppColors.lightTextPrimary;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final bool compactHeader = availableWidth < 900;

    final bool mostrarChipEstado = _sinConexion || _desdeCache;
    final String estadoTexto = _sinConexion
        ? 'Sin conexion'
        : 'Datos guardados';

    final Widget campusChip = Container(
      key: const Key('dashboard-campus-chip'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurfaceMuted : AppColors.secondaryBlue,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isDark
              ? AppColors.darkBorder
              : Colors.white.withValues(alpha: 0.22),
          width: 1,
        ),
      ),
      child: Text(
        widget.sesion.campusEtiqueta,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelSmall?.copyWith(
          color: headerFg,
          fontWeight: FontWeight.w600,
        ),
      ),
    );

    final Widget? connectionChip = mostrarChipEstado
        ? Container(
            key: const Key('dashboard-connection-chip'),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.accentCrimson.withValues(alpha: 0.22)
                  : Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: isDark
                    ? AppColors.accentCrimson.withValues(alpha: 0.5)
                    : Colors.white.withValues(alpha: 0.28),
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: AppColors.accentCrimson,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  estadoTexto,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: headerFg,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          )
        : null;

    final Widget? menuButton = mostrarMenuHamburguesa
        ? IconButton(
            key: const Key('dashboard-menu-button'),
            onPressed: () => _scaffoldKey.currentState?.openDrawer(),
            tooltip: 'Abrir menu',
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.menu, size: 22, color: headerFg),
          )
        : null;

    final int totalNotificaciones = _notificacionesPendientes();
    final Widget notificationsButton = IconButton(
      key: const Key('dashboard-notifications-button'),
      onPressed: _abrirNotificaciones,
      tooltip: 'Notificaciones',
      visualDensity: VisualDensity.compact,
      icon: Badge.count(
        count: totalNotificaciones,
        isLabelVisible: totalNotificaciones > 0 && !_notificacionesVistas,
        child: Icon(
          Icons.notifications_none_outlined,
          size: 20,
          color: headerFg,
        ),
      ),
    );

    final Widget themeToggleButton = IconButton(
      key: const Key('dashboard-theme-toggle'),
      onPressed: widget.onToggleTheme,
      tooltip: widget.isDarkMode
          ? 'Cambiar a modo claro'
          : 'Cambiar a modo oscuro',
      visualDensity: VisualDensity.compact,
      icon: Icon(
        widget.isDarkMode
            ? Icons.light_mode_outlined
            : Icons.dark_mode_outlined,
        size: 20,
        color: headerFg,
      ),
    );

    final Widget profileMenu = PopupMenuButton<String>(
      key: const Key('dashboard-profile-menu'),
      tooltip: 'Menu de cuenta',
      elevation: 0,
      color: surfaceColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: BorderSide(color: borderColor, width: 1),
      ),
      onSelected: (String value) {
        if (value == 'perfil') {
          _seleccionarSeccion(DashboardSection.perfil);
        } else if (value == 'salir') {
          widget.onAbrirPortalPublico?.call();
        } else if (value == 'logout') {
          _confirmarCerrarSesion();
        }
      },
      itemBuilder: (BuildContext menuContext) => <PopupMenuEntry<String>>[
        PopupMenuItem<String>(
          enabled: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                widget.sesion.nombreVisible,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                widget.sesion.correoInstitucional,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: textSecondary,
                ),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem<String>(
          value: 'perfil',
          child: Row(
            children: <Widget>[
              Icon(Icons.person_outline, size: 18),
              SizedBox(width: 8),
              Text('Ir a Perfil'),
            ],
          ),
        ),
        if (widget.onAbrirPortalPublico != null)
          const PopupMenuItem<String>(
            key: Key('dashboard-menu-salir-aula'),
            value: 'salir',
            child: Row(
              children: <Widget>[
                Icon(Icons.exit_to_app_outlined, size: 18),
                SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Salir de Aula Virtual',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        const PopupMenuItem<String>(
          key: Key('dashboard-menu-logout'),
          value: 'logout',
          child: Row(
            children: <Widget>[
              Icon(Icons.logout_outlined, size: 18),
              SizedBox(width: 8),
              Text('Cerrar sesion'),
            ],
          ),
        ),
      ],
      child: Container(
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.accentCrimson,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          _inicialUsuario(),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: availableWidth < 700 ? 16 : 24,
        vertical: 12,
      ),
      decoration: BoxDecoration(
        color: headerBg,
        border: Border(bottom: BorderSide(color: headerBorder, width: 1)),
      ),
      child: compactHeader
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    ?menuButton,
                    Expanded(child: _buildMigasPan(context, color: headerFg)),
                    IconButton(
                      key: const Key('sidebar-calendar-toggle'),
                      onPressed: _abrirCalendarioModal,
                      tooltip: 'Calendario escolar',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.calendar_month_outlined,
                        size: 20,
                        color: headerFg,
                      ),
                    ),
                    themeToggleButton,
                    const SizedBox(width: 4),
                    notificationsButton,
                    profileMenu,
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: <Widget>[campusChip, ?connectionChip],
                ),
              ],
            )
          : Row(
              children: <Widget>[
                ?menuButton,
                Expanded(child: _buildMigasPan(context, color: headerFg)),
                const SizedBox(width: 16),
                Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: <Widget>[
                    campusChip,
                    ?connectionChip,
                    notificationsButton,
                    themeToggleButton,
                    profileMenu,
                  ],
                ),
              ],
            ),
    );
  }

  // Barra lateral fija para escritorio (1024-1599 y >= 1600)
  Widget _buildDesktopSidebar(BuildContext context, double sidebarWidth) {
    if (_menuLateralColapsado) {
      return SizedBox(
        key: const Key('sidebar-collapsed-area'),
        width: sidebarWidth,
        height: double.infinity,
      );
    }

    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color surfaceColor = isDark
        ? AppColors.darkSurface
        : AppColors.lightSurface;
    final Color borderColor = isDark
        ? AppColors.darkBorder
        : AppColors.lightBorder;
    final Color textPrimary = isDark
        ? AppColors.darkTextPrimary
        : AppColors.lightTextPrimary;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final Color activeBg = isDark
        ? AppColors.secondaryBlue
        : AppColors.primaryNavy;

    Widget buildNavItem({
      required DashboardSection section,
      required IconData icon,
      required IconData activeIcon,
      required String label,
      required Key itemKey,
    }) {
      final bool selected = _seccionActiva == section;
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Tooltip(
          message: label,
          waitDuration: const Duration(milliseconds: 500),
          child: Material(
            color: selected ? activeBg : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            child: InkWell(
              key: itemKey,
              borderRadius: BorderRadius.circular(6),
              onTap: () => _seleccionarSeccion(section),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: selected ? activeBg : Colors.transparent,
                    width: 1,
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    Icon(
                      selected ? activeIcon : icon,
                      size: 20,
                      color: selected ? Colors.white : textSecondary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: selected ? Colors.white : textPrimary,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      width: sidebarWidth,
      decoration: BoxDecoration(
        color: surfaceColor,
        border: Border(right: BorderSide(color: borderColor, width: 1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSurface : AppColors.primaryNavy,
              border: Border(
                bottom: BorderSide(
                  color: isDark ? borderColor : AppColors.darkNavyFooter,
                  width: 1,
                ),
              ),
            ),
            child: Row(
              children: <Widget>[
                Container(
                  width: 36,
                  height: 36,
                  padding: const EdgeInsets.all(4),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Image.asset(
                    AppConstants.logoUaaLightAsset,
                    fit: BoxFit.contain,
                    errorBuilder:
                        (
                          BuildContext context,
                          Object error,
                          StackTrace? stackTrace,
                        ) => const Icon(
                          Icons.school_outlined,
                          size: 18,
                          color: AppColors.primaryNavy,
                        ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'LumenUAA',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'AULA VIRTUAL',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppColors.footerAccentBlue,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  key: const Key('sidebar-collapse-toggle'),
                  onPressed: _ocultarMenuLateral,
                  tooltip: 'Ocultar menu',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.chevron_left,
                    size: 20,
                    color: isDark ? textPrimary : Colors.white,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: <Widget>[
                buildNavItem(
                  section: DashboardSection.inicio,
                  icon: Icons.dashboard_outlined,
                  activeIcon: Icons.dashboard,
                  label: 'Inicio',
                  itemKey: const Key('nav-inicio'),
                ),
                buildNavItem(
                  section: DashboardSection.cursos,
                  icon: Icons.menu_book_outlined,
                  activeIcon: Icons.menu_book,
                  label: 'Cursos',
                  itemKey: const Key('nav-cursos'),
                ),
                buildNavItem(
                  section: DashboardSection.tareas,
                  icon: Icons.assignment_outlined,
                  activeIcon: Icons.assignment,
                  label: 'Tareas',
                  itemKey: const Key('nav-tareas'),
                ),
                buildNavItem(
                  section: DashboardSection.inscripciones,
                  icon: Icons.how_to_reg_outlined,
                  activeIcon: Icons.how_to_reg,
                  label: 'Inscripciones',
                  itemKey: const Key('nav-inscripciones'),
                ),
                buildNavItem(
                  section: DashboardSection.finanzas,
                  icon: Icons.payments_outlined,
                  activeIcon: Icons.payments,
                  label: 'Finanzas',
                  itemKey: const Key('nav-finanzas'),
                ),
                buildNavItem(
                  section: DashboardSection.horario,
                  icon: Icons.schedule_outlined,
                  activeIcon: Icons.schedule,
                  label: 'Horario',
                  itemKey: const Key('nav-horario'),
                ),
                buildNavItem(
                  section: DashboardSection.kardex,
                  icon: Icons.school_outlined,
                  activeIcon: Icons.school,
                  label: 'Kardex',
                  itemKey: const Key('nav-kardex'),
                ),
                if (widget.sesion.rolBackend == 'coordinador')
                  buildNavItem(
                    section: DashboardSection.analitica,
                    icon: Icons.insights_outlined,
                    activeIcon: Icons.insights,
                    label: 'Analitica',
                    itemKey: const Key('nav-analitica'),
                  ),
                buildNavItem(
                  section: DashboardSection.perfil,
                  icon: Icons.person_outline,
                  activeIcon: Icons.person,
                  label: 'Perfil',
                  itemKey: const Key('nav-perfil'),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Divider(height: 1, color: borderColor),
                ),
                Material(
                  color: _calendarioExpandido
                      ? (isDark
                            ? AppColors.darkSurfaceMuted
                            : AppColors.topStripBackground)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                  child: InkWell(
                    key: const Key('sidebar-calendar-toggle'),
                    borderRadius: BorderRadius.circular(6),
                    onTap: () {
                      setState(() {
                        _calendarioExpandido = !_calendarioExpandido;
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: _calendarioExpandido
                              ? borderColor
                              : Colors.transparent,
                          width: 1,
                        ),
                      ),
                      child: Row(
                        children: <Widget>[
                          Icon(
                            Icons.calendar_month_outlined,
                            size: 20,
                            color: _calendarioExpandido
                                ? AppColors.accentCrimson
                                : textSecondary,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Calendario',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: textPrimary,
                                fontWeight: _calendarioExpandido
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                          Icon(
                            _calendarioExpandido
                                ? Icons.keyboard_arrow_up
                                : Icons.keyboard_arrow_down,
                            size: 18,
                            color: textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeInOut,
                  alignment: Alignment.topCenter,
                  child: _calendarioExpandido
                      ? Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Container(
                            key: const Key('sidebar-calendar-panel'),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? AppColors.darkBackground
                                  : AppColors.lightBackground,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: borderColor, width: 1),
                            ),
                            padding: const EdgeInsets.all(6),
                            child: _buildCalendarioContenido(
                              context,
                              compacto: true,
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Destinos visibles en la barra inferior movil; el resto vive en "Mas"
  static const List<DashboardSection> _seccionesMovil = <DashboardSection>[
    DashboardSection.inicio,
    DashboardSection.cursos,
    DashboardSection.tareas,
    DashboardSection.finanzas,
    DashboardSection.perfil,
  ];

  int _indiceNavegacionMovil() {
    final int index = _seccionesMovil.indexOf(_seccionActiva);
    return index >= 0 ? index : _seccionesMovil.length;
  }

  void _seleccionarDestinoMovil(int index) {
    if (index >= _seccionesMovil.length) {
      _abrirMasModulos();
      return;
    }
    _seleccionarSeccion(_seccionesMovil[index]);
  }

  // Hoja de navegacion secundaria para modulos que no caben en la barra inferior
  Future<void> _abrirMasModulos() async {
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) {
        final ThemeData theme = Theme.of(sheetContext);
        Widget item({
          required IconData icono,
          required String titulo,
          required String subtitulo,
          required VoidCallback onTap,
        }) {
          return ListTile(
            leading: Icon(icono, color: theme.colorScheme.primary),
            title: Text(
              titulo,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(subtitulo),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(sheetContext).pop();
              onTap();
            },
          );
        }

        return Card(
          margin: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'Mas modulos de Aula Virtual',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      icon: const Icon(Icons.close, size: 20),
                      tooltip: 'Cerrar',
                    ),
                  ],
                ),
              ),
              item(
                icono: Icons.how_to_reg_outlined,
                titulo: 'Inscripciones',
                subtitulo: 'Catalogo, cupo y carga academica',
                onTap: () =>
                    _seleccionarSeccion(DashboardSection.inscripciones),
              ),
              item(
                icono: Icons.schedule_outlined,
                titulo: 'Horario',
                subtitulo: 'Clases de la semana y aulas',
                onTap: () => _seleccionarSeccion(DashboardSection.horario),
              ),
              item(
                icono: Icons.school_outlined,
                titulo: 'Kardex',
                subtitulo: 'Promedio, creditos e historial',
                onTap: () => _seleccionarSeccion(DashboardSection.kardex),
              ),
              if (widget.sesion.rolBackend == 'coordinador')
                item(
                  icono: Icons.insights_outlined,
                  titulo: 'Analitica',
                  subtitulo: 'Puntualidad, carga academica y trafico',
                  onTap: () => _seleccionarSeccion(DashboardSection.analitica),
                ),
              item(
                icono: Icons.calendar_month_outlined,
                titulo: 'Calendario escolar',
                subtitulo: 'Fechas clave del periodo',
                onTap: _abrirCalendarioModal,
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  // Cuenta las notificaciones accionables del rol y los avisos del campus
  int _notificacionesPendientes() {
    final int tareas = widget.sesion.rolBackend == 'estudiante'
        ? _tareas
              .where(
                (TareaApiModel tarea) => tarea.estado == EstadoTarea.pendiente,
              )
              .length
        : _entregas
              .where((EntregaApiModel entrega) => entrega.calificacion == null)
              .length;
    return tareas + _avisos.length;
  }

  // Panel de notificaciones con tareas, entregas y avisos institucionales
  Future<void> _abrirNotificaciones() async {
    setState(() {
      _notificacionesVistas = true;
    });
    final bool esAlumno = widget.sesion.rolBackend == 'estudiante';
    final List<TareaApiModel> tareas = esAlumno
        ? _tareas
              .where(
                (TareaApiModel tarea) => tarea.estado == EstadoTarea.pendiente,
              )
              .toList()
        : const <TareaApiModel>[];
    final List<EntregaApiModel> entregas = esAlumno
        ? const <EntregaApiModel>[]
        : _entregas
              .where((EntregaApiModel entrega) => entrega.calificacion == null)
              .toList();

    // En escritorio se muestra un pop-up anclado al boton de notificaciones.
    if (MediaQuery.sizeOf(context).width >= 1024) {
      await showDialog<void>(
        context: context,
        barrierColor: Colors.black.withValues(alpha: 0.18),
        builder: (BuildContext dialogContext) {
          final ThemeData theme = Theme.of(dialogContext);
          final bool isDark = theme.brightness == Brightness.dark;
          return Align(
            alignment: Alignment.topRight,
            child: Padding(
              padding: const EdgeInsets.only(top: 72, right: 24),
              child: Material(
                color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(
                    color: isDark
                        ? AppColors.darkBorder
                        : AppColors.lightBorder,
                  ),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: 430,
                    maxHeight: 560,
                  ),
                  child: _buildNotificacionesContenido(
                    dialogContext,
                    tareas: tareas,
                    entregas: entregas,
                    onCerrar: () => Navigator.of(dialogContext).pop(),
                  ),
                ),
              ),
            ),
          );
        },
      );
      return;
    }

    // En celular y tablet se conserva la hoja inferior.
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) {
        return Card(
          margin: const EdgeInsets.all(12),
          child: SafeArea(
            child: _buildNotificacionesContenido(
              sheetContext,
              tareas: tareas,
              entregas: entregas,
              onCerrar: () => Navigator.of(sheetContext).pop(),
            ),
          ),
        );
      },
    );
  }

  // Contenido compartido por el pop-up de escritorio y la hoja movil
  Widget _buildNotificacionesContenido(
    BuildContext panelContext, {
    required List<TareaApiModel> tareas,
    required List<EntregaApiModel> entregas,
    required VoidCallback onCerrar,
  }) {
    final ThemeData theme = Theme.of(panelContext);
    final Color textSecondary = theme.brightness == Brightness.dark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final int total = tareas.length + entregas.length + _avisos.length;

    return ListView(
      key: const Key('notificaciones-panel'),
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                'Notificaciones',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            IconButton(
              onPressed: onCerrar,
              icon: const Icon(Icons.close, size: 20),
              tooltip: 'Cerrar',
            ),
          ],
        ),
        if (total == 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Column(
              children: <Widget>[
                Icon(
                  Icons.notifications_off_outlined,
                  size: 30,
                  color: textSecondary,
                ),
                const SizedBox(height: 8),
                Text(
                  'Sin notificaciones pendientes',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Las tareas, entregas y avisos apareceran aqui.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: textSecondary,
                  ),
                ),
              ],
            ),
          ),
        if (tareas.isNotEmpty) ...<Widget>[
          Text(
            'Tareas por entregar',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          ...tareas.map(
            (TareaApiModel tarea) => ListTile(
              leading: const Icon(Icons.assignment_outlined),
              title: Text(tarea.titulo),
              subtitle: Text(
                '${tarea.materiaClave} - ${_formatearNotificacionFecha(tarea.fechaLimite)}',
              ),
              onTap: () {
                onCerrar();
                _seleccionarSeccion(DashboardSection.tareas);
              },
            ),
          ),
        ],
        if (entregas.isNotEmpty) ...<Widget>[
          Text(
            'Entregas por calificar',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          ...entregas.map(
            (EntregaApiModel entrega) => ListTile(
              leading: const Icon(Icons.fact_check_outlined),
              title: Text('Entrega ${entrega.idEntrega}'),
              subtitle: Text(
                'Alumno ${entrega.alumnoMatricula} - ${_formatearNotificacionFecha(entrega.fechaEntrega)}',
              ),
              onTap: () {
                onCerrar();
                _seleccionarSeccion(DashboardSection.tareas);
              },
            ),
          ),
        ],
        if (_avisos.isNotEmpty) ...<Widget>[
          Text(
            'Avisos del campus',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          ..._avisos.map(
            (AvisoApiModel aviso) => ListTile(
              leading: const Icon(Icons.campaign_outlined),
              title: Text(aviso.titulo),
              subtitle: Text(aviso.resumen),
              onTap: () {
                onCerrar();
                showDialog<void>(
                  context: context,
                  builder: (BuildContext dialogContext) => AlertDialog(
                    title: Text(aviso.titulo),
                    content: Text(aviso.resumen),
                    actions: <Widget>[
                      TextButton(
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        child: const Text('Cerrar'),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }

  String _formatearNotificacionFecha(DateTime fecha) {
    final DateTime local = fecha.toLocal();
    final String dia = local.day.toString().padLeft(2, '0');
    final String mes = local.month.toString().padLeft(2, '0');
    return '$dia/$mes/${local.year}';
  }

  // Abre el calendario escolar en hoja modal para tablet y movil
  Future<void> _abrirCalendarioModal() async {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color surfaceColor = isDark
        ? AppColors.darkSurface
        : AppColors.lightSurface;
    final Color borderColor = isDark
        ? AppColors.darkBorder
        : AppColors.lightBorder;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: surfaceColor,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
        side: BorderSide(color: borderColor, width: 1),
      ),
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext ctx, StateSetter setModalState) {
            return SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        const Icon(
                          Icons.calendar_month_outlined,
                          size: 20,
                          color: AppColors.accentCrimson,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'CALENDARIO ESCOLAR${_periodoActual.isNotEmpty ? ' $_periodoActual' : ''}',
                            style: Theme.of(ctx).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(sheetContext).pop(),
                          icon: const Icon(Icons.close, size: 20),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _buildCalendarioContenido(
                      ctx,
                      compacto: false,
                      onChanged: () => setModalState(() {}),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // Construye el contenido del calendario mensual y fechas clave para sidebar o modal
  Widget _buildCalendarioContenido(
    BuildContext context, {
    required bool compacto,
    VoidCallback? onChanged,
  }) {
    const List<String> meses = <String>[
      'Enero',
      'Febrero',
      'Marzo',
      'Abril',
      'Mayo',
      'Junio',
      'Julio',
      'Agosto',
      'Septiembre',
      'Octubre',
      'Noviembre',
      'Diciembre',
    ];
    const List<String> mesesCortos = <String>[
      'ENE',
      'FEB',
      'MAR',
      'ABR',
      'MAY',
      'JUN',
      'JUL',
      'AGO',
      'SEP',
      'OCT',
      'NOV',
      'DIC',
    ];
    const List<String> diasSemana = <String>['L', 'M', 'M', 'J', 'V', 'S', 'D'];

    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color borderColor = isDark
        ? AppColors.darkBorder
        : AppColors.lightBorder;
    final Color mutedSurface = isDark
        ? AppColors.darkSurfaceMuted
        : AppColors.lightSurfaceMuted;
    final Color textPrimary = isDark
        ? AppColors.darkTextPrimary
        : AppColors.lightTextPrimary;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;

    final int anio = _mesCalendario.year;
    final int mes = _mesCalendario.month;
    final int diasEnMes = DateTime(anio, mes + 1, 0).day;
    final int offsetInicio = DateTime(anio, mes, 1).weekday - 1;
    final DateTime hoy = DateTime.now();

    final Set<int> diasConEvento = <int>{};
    for (final EventoCalendarioApiModel ev in _eventosCalendario) {
      if (ev.fecha != null &&
          ev.fecha!.year == anio &&
          ev.fecha!.month == mes) {
        diasConEvento.add(ev.fecha!.day);
      }
    }

    final double alturaCelda = compacto ? 28 : 32;
    final int totalCeldas = ((offsetInicio + diasEnMes + 6) ~/ 7) * 7;
    final List<Widget> filasSemana = <Widget>[];
    for (int fila = 0; fila < totalCeldas; fila += 7) {
      final List<Widget> celdas = <Widget>[];
      for (int col = 0; col < 7; col++) {
        final int diaNum = fila + col - offsetInicio + 1;
        if (diaNum < 1 || diaNum > diasEnMes) {
          celdas.add(Expanded(child: SizedBox(height: alturaCelda)));
        } else {
          final bool esHoy =
              hoy.year == anio && hoy.month == mes && hoy.day == diaNum;
          final bool tieneEvento = diasConEvento.contains(diaNum);
          final Color? fondoCelda = esHoy
              ? AppColors.primaryNavy
              : (tieneEvento
                    ? AppColors.accentCrimson.withValues(
                        alpha: isDark ? 0.30 : 0.14,
                      )
                    : null);
          final Color textoCelda = esHoy
              ? Colors.white
              : (tieneEvento
                    ? (isDark
                          ? AppColors.darkTextPrimary
                          : AppColors.accentCrimson)
                    : textPrimary);

          celdas.add(
            Expanded(
              child: Container(
                height: alturaCelda,
                margin: EdgeInsets.all(compacto ? 1 : 2),
                decoration: BoxDecoration(
                  color: fondoCelda,
                  borderRadius: BorderRadius.circular(compacto ? 4 : 6),
                  border: tieneEvento && !esHoy
                      ? Border.all(
                          color: AppColors.accentCrimson.withValues(alpha: 0.5),
                          width: 1,
                        )
                      : null,
                ),
                alignment: Alignment.center,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Text(
                        '$diaNum',
                        maxLines: 1,
                        softWrap: false,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: textoCelda,
                          fontSize: compacto ? 10 : 11,
                          letterSpacing: 0,
                          height: 1.0,
                          fontWeight: (esHoy || tieneEvento)
                              ? FontWeight.w800
                              : FontWeight.w500,
                        ),
                      ),
                      if (tieneEvento)
                        Container(
                          width: compacto ? 3 : 4,
                          height: compacto ? 3 : 4,
                          margin: const EdgeInsets.only(top: 2),
                          decoration: BoxDecoration(
                            color: esHoy
                                ? Colors.white
                                : AppColors.accentCrimson,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }
      }
      filasSemana.add(Row(children: celdas));
    }

    final Widget calendarioMes = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            IconButton(
              key: const Key('calendar-prev-month'),
              onPressed: () {
                setState(() {
                  _mesCalendario = DateTime(anio, mes - 1);
                });
                onChanged?.call();
              },
              padding: EdgeInsets.zero,
              constraints: BoxConstraints.tightFor(
                width: compacto ? 28 : 36,
                height: compacto ? 28 : 36,
              ),
              tooltip: 'Mes anterior',
              icon: Icon(
                Icons.chevron_left,
                size: compacto ? 18 : 20,
                color: textPrimary,
              ),
            ),
            Expanded(
              child: Text(
                compacto
                    ? '${mesesCortos[mes - 1]} $anio'
                    : '${meses[mes - 1]} $anio',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    (compacto
                            ? theme.textTheme.labelMedium
                            : theme.textTheme.titleSmall)
                        ?.copyWith(
                          color: textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
              ),
            ),
            IconButton(
              key: const Key('calendar-next-month'),
              onPressed: () {
                setState(() {
                  _mesCalendario = DateTime(anio, mes + 1);
                });
                onChanged?.call();
              },
              padding: EdgeInsets.zero,
              constraints: BoxConstraints.tightFor(
                width: compacto ? 28 : 36,
                height: compacto ? 28 : 36,
              ),
              tooltip: 'Mes siguiente',
              icon: Icon(
                Icons.chevron_right,
                size: compacto ? 18 : 20,
                color: textPrimary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: diasSemana
              .map(
                (String dia) => Expanded(
                  child: Text(
                    dia,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: textSecondary,
                      fontWeight: FontWeight.w700,
                      fontSize: compacto ? 10 : 11,
                    ),
                  ),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 4),
        ...filasSemana,
      ],
    );

    final Widget listaFechas = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          'Fechas del ciclo',
          style:
              (compacto
                      ? theme.textTheme.labelMedium
                      : theme.textTheme.labelLarge)
                  ?.copyWith(color: textPrimary, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        if (_eventosCalendario.isEmpty)
          Text(
            'Sin fechas registradas.',
            style: theme.textTheme.bodySmall?.copyWith(color: textSecondary),
          )
        else
          Column(
            children: _eventosCalendario.map((EventoCalendarioApiModel ev) {
              final DateTime? fecha = ev.fecha;
              final String diaEtiqueta = fecha != null
                  ? fecha.day.toString().padLeft(2, '0')
                  : '--';
              final String mesEtiqueta = fecha != null
                  ? mesesCortos[fecha.month - 1]
                  : '';
              final bool esEntrega =
                  ev.evento.toLowerCase().contains('entrega') ||
                  ev.evento.toLowerCase().contains('fin');

              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Material(
                  color: mutedSurface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                    side: BorderSide(color: borderColor, width: 1),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: fecha == null
                        ? null
                        : () {
                            setState(() {
                              _mesCalendario = DateTime(
                                fecha.year,
                                fecha.month,
                              );
                            });
                            onChanged?.call();
                          },
                    child: Padding(
                      padding: EdgeInsets.all(compacto ? 7 : 10),
                      child: Row(
                        children: <Widget>[
                          Container(
                            width: compacto ? 36 : 46,
                            clipBehavior: Clip.antiAlias,
                            decoration: BoxDecoration(
                              color: isDark
                                  ? AppColors.darkSurface
                                  : AppColors.lightSurface,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: borderColor, width: 1),
                            ),
                            child: Column(
                              children: <Widget>[
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 2,
                                  ),
                                  color: esEntrega
                                      ? AppColors.accentCrimson
                                      : AppColors.primaryNavy,
                                  child: Text(
                                    mesEtiqueta.isNotEmpty
                                        ? mesEtiqueta
                                        : 'UAA',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 8,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 3,
                                  ),
                                  child: Text(
                                    diaEtiqueta,
                                    style: TextStyle(
                                      color: textPrimary,
                                      fontSize: compacto ? 11 : 13,
                                      fontWeight: FontWeight.w800,
                                      height: 1.1,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  ev.evento,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: textPrimary,
                                    fontSize: compacto ? 11 : 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (!compacto && ev.fechaRaw.isNotEmpty)
                                  Text(
                                    ev.fechaRaw,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: textSecondary,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        calendarioMes,
        SizedBox(height: compacto ? 10 : 14),
        Divider(height: 1, color: borderColor),
        SizedBox(height: compacto ? 10 : 12),
        listaFechas,
      ],
    );
  }

  // Construye la tarjeta de aviso o comunicado con categoria clara para el alumno
  Widget _buildAvisoCard(BuildContext context, AvisoApiModel aviso) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color borderColor = isDark
        ? AppColors.darkBorder
        : AppColors.lightBorder;
    final Color textPrimary = isDark
        ? AppColors.darkTextPrimary
        : AppColors.lightTextPrimary;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;

    final String textoBusq = '${aviso.titulo} ${aviso.resumen}'.toLowerCase();
    final bool esEntrega =
        textoBusq.contains('entrega') || textoBusq.contains('cierre');
    final Color badgeColor = esEntrega
        ? AppColors.accentCrimson
        : AppColors.secondaryBlue;
    final String etiquetaTipo = esEntrega
        ? 'ENTREGAS Y FECHAS'
        : 'AVISO GENERAL';

    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: BorderSide(color: borderColor, width: 1),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(width: 4, color: badgeColor),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: badgeColor,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            etiquetaTipo,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 10,
                            ),
                          ),
                        ),
                        Text(
                          aviso.campusEtiqueta,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (aviso.fechaPublicacion.isNotEmpty)
                          Text(
                            aviso.fechaPublicacion,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: textSecondary,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      aviso.titulo,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      aviso.resumen,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Encabezado de seccion con barra guinda caracteristica de la Landing Page UAA
  Widget _buildSectionHeading(BuildContext context, String titulo) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          titulo.toUpperCase(),
          style: theme.textTheme.titleSmall?.copyWith(
            color: isDark ? AppColors.darkTextPrimary : AppColors.primaryNavy,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 5),
        Container(width: 40, height: 3, color: AppColors.accentCrimson),
      ],
    );
  }

  // Vista 1: Inicio de Aula Virtual con identidad visual UAA, avisos arriba, cursos y calendario
  Widget _buildInicioSection(
    BuildContext context, {
    required double contentWidth,
    required double horizontalPadding,
  }) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color borderColor = isDark
        ? AppColors.darkBorder
        : AppColors.lightBorder;

    final bool esAlumno = widget.sesion.rolBackend == 'estudiante';
    final List<InscripcionApiModel> miCarga = _inscripciones
        .where(
          (InscripcionApiModel inscripcion) =>
              inscripcion.estaActiva &&
              CursoHelpers.esUsuarioActual(inscripcion, widget.sesion),
        )
        .toList(growable: false);
    final int tareasPendientes = _tareas
        .where((TareaApiModel tarea) => tarea.estado == EstadoTarea.pendiente)
        .length;
    final int tareasPublicadas = _tareas.length;
    final Set<String> tareasCalificadas = _tareas
        .where((TareaApiModel tarea) => tarea.calificacion != null)
        .map((TareaApiModel tarea) => tarea.idTarea)
        .toSet();
    final int entregasPorCalificar = _entregas
        .where(
          (EntregaApiModel entrega) =>
              !tareasCalificadas.contains(entrega.idTarea),
        )
        .length;
    final double promedio = _calificaciones.isEmpty
        ? 0
        : _calificaciones
                  .map((CalificacionApiModel item) => item.valor)
                  .fold<double>(
                    0,
                    (double total, double valor) => total + valor,
                  ) /
              _calificaciones.length;

    final int avisosColumns = contentWidth >= 1024
        ? 3
        : (contentWidth >= 700 ? 2 : 1);

    final Widget columnaPrincipal = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        InicioRolPanel(
          sesion: widget.sesion,
          tareasPendientes: tareasPendientes,
          tareasPublicadas: tareasPublicadas,
          entregasPorCalificar: entregasPorCalificar,
          materiasInscritas: esAlumno ? miCarga.length : _materias.length,
          promedioTexto: promedio == 0
              ? 'Sin registro'
              : promedio.toStringAsFixed(1),
          onInscribir: () =>
              _seleccionarSeccion(DashboardSection.inscripciones),
          onPagar: () => _seleccionarSeccion(DashboardSection.finanzas),
          onHorario: () => _seleccionarSeccion(DashboardSection.horario),
          onKardex: () => _seleccionarSeccion(DashboardSection.kardex),
          onTareas: () => _seleccionarSeccion(DashboardSection.tareas),
          onPublicar: () => _seleccionarSeccion(DashboardSection.tareas),
          onRevisar: () => _seleccionarSeccion(DashboardSection.tareas),
          onCursos: () => _seleccionarSeccion(DashboardSection.cursos),
        ),
        const SizedBox(height: 24),
        _buildSectionHeading(context, 'Mis cursos'),
        const SizedBox(height: 12),
        if (_materias.isEmpty && _inscripciones.isEmpty)
          EmptyStateCard(
            key: const Key('inicio-empty-state'),
            icon: Icons.menu_book_outlined,
            titulo: _errorMaterias != null
                ? 'Sin datos sincronizados'
                : 'Aun no hay materias ni inscripciones',
            descripcion:
                _errorMaterias ??
                'Cuando existan materias o inscripciones registradas para tu campus, apareceran aqui.',
            etiquetaAccion: 'Reintentar',
            accionKey: const Key('inicio-retry-button'),
            onAccion: _cargarDatos,
          )
        else if (_materias.isNotEmpty) ...<Widget>[
          CourseCarousel(
            key: const Key('inicio-cursos-carrusel'),
            materias: _materias,
            anchoDisponible: contentWidth,
            onMateriaTap: (MateriaApiModel materia) =>
                _abrirDetalleMateria(materia),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 42,
            child: FilledButton(
              key: const Key('inicio-ver-cursos-button'),
              onPressed: () => _seleccionarSeccion(DashboardSection.cursos),
              style: FilledButton.styleFrom(
                elevation: 0,
                backgroundColor: AppColors.accentCrimson,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              child: const Text(
                'VER TODOS LOS CURSOS',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                  fontSize: 12,
                ),
              ),
            ),
          ),
        ],
        if (_avisos.isNotEmpty) ...<Widget>[
          const SizedBox(height: 24),
          _buildSectionHeading(context, 'Avisos y comunicados'),
          const SizedBox(height: 12),
          _buildResponsiveRows(
            columns: avisosColumns,
            items: _avisos
                .take(3)
                .map((AvisoApiModel aviso) => _buildAvisoCard(context, aviso))
                .toList(),
          ),
          if (_avisos.length > 3) ...<Widget>[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('inicio-ver-avisos-button'),
                onPressed: _abrirTodosLosAvisos,
                icon: const Icon(Icons.campaign_outlined, size: 18),
                label: Text('VER TODOS LOS AVISOS (${_avisos.length})'),
              ),
            ),
          ],
        ],
      ],
    );

    final String imagenHeroCampus = widget.sesion.idCampus == 2
        ? AppConstants.campusHeroImages[1]
        : AppConstants.campusHeroImages[0];

    return RefreshIndicator(
      onRefresh: _cargarDatos,
      child: SingleChildScrollView(
        key: const Key('inicio-scroll-view'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.symmetric(
          horizontal: horizontalPadding,
          vertical: 20,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Container(
                  width: double.infinity,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: borderColor, width: 1),
                  ),
                  child: Stack(
                    children: <Widget>[
                      Positioned.fill(
                        child: Image.asset(
                          imagenHeroCampus,
                          fit: BoxFit.cover,
                          errorBuilder:
                              (
                                BuildContext context,
                                Object error,
                                StackTrace? stackTrace,
                              ) => Container(color: AppColors.primaryNavy),
                        ),
                      ),
                      Positioned.fill(
                        child: Container(
                          color: AppColors.primaryNavy.withValues(alpha: 0.80),
                        ),
                      ),
                      SizedBox(
                        width: double.infinity,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 22,
                            vertical: 22,
                          ),
                          child: Wrap(
                            spacing: 14,
                            runSpacing: 12,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: <Widget>[
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 760,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: <Widget>[
                                        if (_periodoActual.isNotEmpty)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 9,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: AppColors.accentCrimson,
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              'CICLO $_periodoActual',
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                    color: Colors.white,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                            ),
                                          ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 9,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.secondaryBlue,
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                          ),
                                          child: Text(
                                            widget.sesion.campusEtiqueta
                                                .toUpperCase(),
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      'Bienvenido, ${widget.sesion.nombreVisible}',
                                      key: const Key('dashboard-welcome-title'),
                                      style: theme.textTheme.headlineSmall
                                          ?.copyWith(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${widget.sesion.nombreVisible} · Aula Virtual Universidad Autonoma de Aguascalientes',
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            color: Colors.white.withValues(
                                              alpha: 0.88,
                                            ),
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              if (_desdeCache)
                                Container(
                                  key: const Key('dashboard-cache-chip'),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.accentCrimson,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Text(
                                    'Datos guardados',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (_cargandoInicial)
                  const SectionLoadingPlaceholder(itemCount: 3)
                else ...<Widget>[const SizedBox(height: 6), columnaPrincipal],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Vista 2: Catalogo de cursos con busqueda local, filtros simples y pull-to-refresh
  Widget _buildCursosSection(
    BuildContext context, {
    required double contentWidth,
    required double horizontalPadding,
  }) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color surfaceColor = isDark
        ? AppColors.darkSurface
        : AppColors.lightSurface;
    final Color borderColor = isDark
        ? AppColors.darkBorder
        : AppColors.lightBorder;
    final Color textPrimary = isDark
        ? AppColors.darkTextPrimary
        : AppColors.lightTextPrimary;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;

    final List<MateriaApiModel> filtradas = CursoHelpers.filtrarMaterias(
      materias: _materias,
      consulta: _consultaBusqueda,
      filtro: _filtroCursos,
      idCampusUsuario: widget.sesion.idCampus,
    );

    final int gridColumns = contentWidth >= 1024
        ? 3
        : (contentWidth >= 700 ? 2 : 1);

    Widget buildFilterChip({
      required FiltroCursos valor,
      required String etiqueta,
      required Key chipKey,
    }) {
      final bool selected = _filtroCursos == valor;
      final Color selectedBg = isDark
          ? AppColors.secondaryBlue
          : AppColors.primaryNavy;
      return ChoiceChip(
        key: chipKey,
        label: Text(etiqueta),
        selected: selected,
        showCheckmark: false,
        elevation: 0,
        pressElevation: 0,
        backgroundColor: surfaceColor,
        selectedColor: selectedBg,
        side: BorderSide(color: selected ? selectedBg : borderColor, width: 1),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        labelStyle: theme.textTheme.labelMedium?.copyWith(
          color: selected ? Colors.white : textPrimary,
          fontWeight: FontWeight.w600,
        ),
        onSelected: (_) {
          setState(() {
            _filtroCursos = valor;
          });
        },
      );
    }

    return RefreshIndicator(
      onRefresh: _cargarDatos,
      child: SingleChildScrollView(
        key: const Key('cursos-scroll-view'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.symmetric(
          horizontal: horizontalPadding,
          vertical: 20,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: TextField(
                        key: const Key('courses-search-field'),
                        controller: _busquedaController,
                        onChanged: (String value) {
                          setState(() {
                            _consultaBusqueda = value;
                          });
                        },
                        decoration: InputDecoration(
                          hintText: 'Buscar por clave o nombre de materia',
                          prefixIcon: const Icon(Icons.search, size: 20),
                          suffixIcon: _consultaBusqueda.isNotEmpty
                              ? IconButton(
                                  key: const Key('courses-search-clear'),
                                  tooltip: 'Limpiar busqueda',
                                  onPressed: () {
                                    _busquedaController.clear();
                                    setState(() {
                                      _consultaBusqueda = '';
                                    });
                                  },
                                  icon: const Icon(Icons.close, size: 18),
                                )
                              : null,
                          filled: true,
                          fillColor: surfaceColor,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(6),
                            borderSide: BorderSide(
                              color: borderColor,
                              width: 1,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(6),
                            borderSide: BorderSide(
                              color: theme.colorScheme.primary,
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (_materiasDesdeCache)
                      Container(
                        key: const Key('courses-cache-chip'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.statusWarning.withValues(
                            alpha: 0.14,
                          ),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: AppColors.statusWarning,
                            width: 1,
                          ),
                        ),
                        child: const Text(
                          'Datos guardados',
                          style: TextStyle(
                            color: AppColors.statusWarning,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    buildFilterChip(
                      valor: FiltroCursos.todas,
                      etiqueta: 'Todas',
                      chipKey: const Key('filter-todas'),
                    ),
                    buildFilterChip(
                      valor: FiltroCursos.conCupo,
                      etiqueta: 'Con cupo',
                      chipKey: const Key('filter-con-cupo'),
                    ),
                    buildFilterChip(
                      valor: FiltroCursos.miCampus,
                      etiqueta: 'Mi campus',
                      chipKey: const Key('filter-mi-campus'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (_cargandoInicial)
                  const SectionLoadingPlaceholder(itemCount: 6)
                else if (_materias.isEmpty)
                  EmptyStateCard(
                    key: const Key('courses-empty-state'),
                    icon: Icons.school_outlined,
                    titulo: _errorMaterias != null
                        ? 'No fue posible cargar las materias'
                        : 'Sin materias disponibles',
                    descripcion:
                        _errorMaterias ??
                        'No se encontraron asignaturas registradas para ${widget.sesion.campusEtiqueta}.',
                    etiquetaAccion: 'Reintentar',
                    accionKey: const Key('courses-retry-button'),
                    onAccion: _cargarDatos,
                  )
                else if (filtradas.isEmpty)
                  EmptyStateCard(
                    key: const Key('courses-empty-filter-state'),
                    icon: Icons.filter_alt_off_outlined,
                    titulo: 'Sin coincidencias para tu busqueda',
                    descripcion:
                        'Ninguna materia cumple con los criterios seleccionados. Limpia los filtros para ver todo el catalogo.',
                    etiquetaAccion: 'Limpiar filtros',
                    accionKey: const Key('courses-clear-filters-button'),
                    onAccion: _limpiarFiltrosCursos,
                  )
                else ...<Widget>[
                  Text(
                    'Mostrando ${filtradas.length} de ${_materias.length} materias',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildResponsiveRows(
                    columns: gridColumns,
                    items: filtradas
                        .map(
                          (MateriaApiModel materia) => CourseCard(
                            materia: materia,
                            onTap: () => _abrirDetalleMateria(materia),
                          ),
                        )
                        .toList(),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Vista 3: modulo de tareas del alumno o del docente segun el rol
  Widget _buildTareasSection(BuildContext context) {
    final Widget contenido = widget.sesion.rolBackend == 'estudiante'
        ? TareasAlumnoView(sesion: widget.sesion, repository: _tareasRepository)
        : TareasDocenteView(
            sesion: widget.sesion,
            repository: _tareasRepository,
            seccionInicial: widget.abrirRevisarEntregas
                ? SeccionDocenteTareas.revisar
                : SeccionDocenteTareas.publicar,
          );

    return KeyedSubtree(
      key: const Key('dashboard-tareas-section'),
      child: contenido,
    );
  }

  // Vista de inscripciones conectada al catalogo y al backend academico
  Widget _buildInscripcionesSection(BuildContext context) {
    return InscripcionesView(
      sesion: widget.sesion,
      repository: widget.apiPortalRepository,
      materias: _materias,
      inscripciones: _inscripciones,
      periodo: _periodoActual,
      onActualizar: _cargarDatos,
    );
  }

  // Vista de finanzas con estado de cuenta y pagos simulados
  Widget _buildFinanzasSection(BuildContext context) {
    return FinanzasView(
      sesion: widget.sesion,
      repository: widget.apiPortalRepository,
    );
  }

  // Vista de horario semanal de referencia construida desde la carga academica
  Widget _buildHorarioSection(BuildContext context) {
    return HorarioView(
      sesion: widget.sesion,
      materias: _materias,
      periodo: _periodoActual,
      bloquesApi: _horarios,
    );
  }

  // Vista de kardex con promedio, creditos e historial por periodo
  Widget _buildKardexSection(BuildContext context) {
    return KardexView(
      sesion: widget.sesion,
      materias: _materias,
      inscripciones: _inscripciones,
      calificaciones: _calificaciones,
      periodo: _periodoActual,
    );
  }

  // Construye unicamente las secciones visitadas para conservar estado sin cargas innecesarias
  Widget _construirSeccion(
    BuildContext context,
    DashboardSection seccion, {
    required double contentWidth,
    required double horizontalPadding,
  }) {
    if (!_seccionesVisitadas.contains(seccion)) {
      return const SizedBox.shrink();
    }
    switch (seccion) {
      case DashboardSection.inicio:
        return _buildInicioSection(
          context,
          contentWidth: contentWidth,
          horizontalPadding: horizontalPadding,
        );
      case DashboardSection.cursos:
        return _buildCursosSection(
          context,
          contentWidth: contentWidth,
          horizontalPadding: horizontalPadding,
        );
      case DashboardSection.tareas:
        return _buildTareasSection(context);
      case DashboardSection.inscripciones:
        return _buildInscripcionesSection(context);
      case DashboardSection.finanzas:
        return _buildFinanzasSection(context);
      case DashboardSection.horario:
        return _buildHorarioSection(context);
      case DashboardSection.kardex:
        return _buildKardexSection(context);
      case DashboardSection.analitica:
        return AnaliticaView(
          sesion: widget.sesion,
          repository: widget.apiPortalRepository,
        );
      case DashboardSection.perfil:
        return _buildPerfilSection(
          context,
          contentWidth: contentWidth,
          horizontalPadding: horizontalPadding,
        );
    }
  }

  // Permite editar el nombre visible usado en el saludo y el perfil
  Future<void> _abrirDialogoEditarNombre() async {
    String nombreEditado = widget.sesion.nombreVisible;
    final String? nombre = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Editar nombre'),
        content: TextFormField(
          key: const Key('perfil-nombre-field'),
          initialValue: nombreEditado,
          autofocus: true,
          maxLength: 60,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Nombre para mostrar'),
          onChanged: (String valor) => nombreEditado = valor,
          onFieldSubmitted: (String valor) =>
              Navigator.of(dialogContext).pop(valor),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('perfil-nombre-guardar'),
            onPressed: () => Navigator.of(dialogContext).pop(nombreEditado),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    if (!mounted || nombre == null) {
      return;
    }
    final String limpio = nombre.trim();
    if (limpio.isEmpty) {
      return;
    }
    await widget.onCambiarNombre?.call(limpio);
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Nombre actualizado.')));
  }

  // Vista 4: Perfil con datos de cuenta, unico toggle de tema y unico cierre de sesion
  Widget _buildPerfilSection(
    BuildContext context, {
    required double contentWidth,
    required double horizontalPadding,
  }) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color borderColor = isDark
        ? AppColors.darkBorder
        : AppColors.lightBorder;
    final Color textPrimary = isDark
        ? AppColors.darkTextPrimary
        : AppColors.lightTextPrimary;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final bool stackedRows = contentWidth < 460;

    Widget buildProfileRow(String etiqueta, String valor) {
      if (stackedRows) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                etiqueta,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                valor,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        );
      }
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              width: 140,
              child: Text(
                etiqueta,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                valor,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      key: const Key('perfil-scroll-view'),
      padding: EdgeInsets.symmetric(
        horizontal: horizontalPadding,
        vertical: 20,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
              side: BorderSide(color: borderColor, width: 1),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.primaryNavy,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          _inicialUsuario(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              widget.sesion.nombreVisible,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: textPrimary,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${widget.sesion.rolEtiqueta} · ${widget.sesion.correoInstitucional}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        key: const Key('perfil-editar-nombre'),
                        onPressed: _abrirDialogoEditarNombre,
                        tooltip: 'Editar nombre',
                        icon: Icon(
                          Icons.edit_outlined,
                          size: 20,
                          color: textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Divider(height: 1, color: borderColor),
                  const SizedBox(height: 8),
                  buildProfileRow('Correo', widget.sesion.correoInstitucional),
                  buildProfileRow('Rol', widget.sesion.rolEtiqueta),
                  buildProfileRow('Campus', widget.sesion.campusEtiqueta),
                  buildProfileRow(
                    'Vigencia de sesion',
                    _formatearExpiracion(widget.sesion.expiraEn),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      OutlinedButton.icon(
                        key: const Key('perfil-ir-inscripciones'),
                        onPressed: () =>
                            _seleccionarSeccion(DashboardSection.inscripciones),
                        icon: const Icon(Icons.how_to_reg_outlined, size: 16),
                        label: const Text('Inscripciones'),
                      ),
                      OutlinedButton.icon(
                        key: const Key('perfil-ir-finanzas'),
                        onPressed: () =>
                            _seleccionarSeccion(DashboardSection.finanzas),
                        icon: const Icon(Icons.payments_outlined, size: 16),
                        label: const Text('Finanzas'),
                      ),
                      OutlinedButton.icon(
                        key: const Key('perfil-ir-horario'),
                        onPressed: () =>
                            _seleccionarSeccion(DashboardSection.horario),
                        icon: const Icon(Icons.schedule_outlined, size: 16),
                        label: const Text('Horario'),
                      ),
                      OutlinedButton.icon(
                        key: const Key('perfil-ir-kardex'),
                        onPressed: () =>
                            _seleccionarSeccion(DashboardSection.kardex),
                        icon: const Icon(Icons.school_outlined, size: 16),
                        label: const Text('Kardex'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Divider(height: 1, color: borderColor),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 44,
                    child: FilledButton.icon(
                      key: const Key('profile-logout-button'),
                      onPressed: _confirmarCerrarSesion,
                      icon: const Icon(Icons.logout_outlined, size: 18),
                      label: const Text(
                        'Cerrar sesion',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      style: FilledButton.styleFrom(
                        elevation: 0,
                        backgroundColor: AppColors.statusError,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color surfaceColor = isDark
        ? AppColors.darkSurface
        : AppColors.lightSurface;
    final Color borderColor = isDark
        ? AppColors.darkBorder
        : AppColors.lightBorder;
    final Color indicatorColor =
        (isDark ? AppColors.secondaryBlue : AppColors.primaryNavy).withValues(
          alpha: isDark ? 0.25 : 0.12,
        );

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double totalWidth = constraints.maxWidth;
        final bool isMobile = totalWidth < 700;
        final bool isTablet = totalWidth >= 700 && totalWidth < 1024;
        final bool isLargeDesktop = totalWidth >= 1600;
        final double sidebarWidth = _menuLateralColapsado
            ? 0
            : (isLargeDesktop ? 248 : 240);
        final double contentAreaWidth = (isMobile || isTablet)
            ? totalWidth
            : totalWidth - sidebarWidth;
        final double horizontalPadding = isMobile
            ? 16
            : (isTablet ? 24 : (isLargeDesktop ? 32 : 28));

        final Widget mainContent = Column(
          children: <Widget>[
            _buildTopHeader(
              context,
              contentAreaWidth,
              mostrarMenuHamburguesa: isMobile || isTablet,
            ),
            Expanded(
              child: IndexedStack(
                index: _seccionActiva.index,
                children: <Widget>[
                  for (final DashboardSection seccion
                      in DashboardSection.values)
                    _construirSeccion(
                      context,
                      seccion,
                      contentWidth: contentAreaWidth,
                      horizontalPadding: horizontalPadding,
                    ),
                ],
              ),
            ),
          ],
        );

        return PopScope<void>(
          canPop: _historialSecciones.isEmpty,
          onPopInvokedWithResult: (bool didPop, void result) {
            if (!didPop) {
              _volverSeccionAnterior();
            }
          },
          child: Scaffold(
            key: _scaffoldKey,
            backgroundColor: theme.scaffoldBackgroundColor,
            drawer: isMobile || isTablet
                ? _buildNavegacionDrawer(context)
                : null,
            body: SafeArea(
              child: (isMobile || isTablet)
                  ? mainContent
                  : Stack(
                      children: <Widget>[
                        Positioned.fill(
                          child: Row(
                            children: <Widget>[
                              if (!_menuLateralColapsado)
                                MouseRegion(
                                  key: const Key(
                                    'dashboard-sidebar-hover-region',
                                  ),
                                  onEnter: (_) => _mostrarMenuLateral(),
                                  onExit: (_) => _ocultarMenuLateral(),
                                  child: _buildDesktopSidebar(
                                    context,
                                    sidebarWidth,
                                  ),
                                ),
                              Expanded(child: mainContent),
                            ],
                          ),
                        ),
                        if (_menuLateralColapsado)
                          Positioned(
                            left: 0,
                            top: 0,
                            bottom: 0,
                            width: 22,
                            child: MouseRegion(
                              key: const Key('dashboard-sidebar-hover-region'),
                              opaque: false,
                              onEnter: (_) => _mostrarMenuLateral(),
                              child: _buildHandleMenuLateral(context),
                            ),
                          ),
                      ],
                    ),
            ),
            bottomNavigationBar: isMobile
                ? Container(
                    decoration: BoxDecoration(
                      color: surfaceColor,
                      border: Border(
                        top: BorderSide(color: borderColor, width: 1),
                      ),
                    ),
                    child: NavigationBar(
                      key: const Key('dashboard-bottom-nav'),
                      selectedIndex: _indiceNavegacionMovil(),
                      onDestinationSelected: _seleccionarDestinoMovil,
                      backgroundColor: surfaceColor,
                      indicatorColor: indicatorColor,
                      elevation: 0,
                      labelBehavior:
                          NavigationDestinationLabelBehavior.alwaysShow,
                      destinations: const <NavigationDestination>[
                        NavigationDestination(
                          icon: Icon(Icons.dashboard_outlined),
                          selectedIcon: Icon(Icons.dashboard),
                          label: 'Inicio',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.menu_book_outlined),
                          selectedIcon: Icon(Icons.menu_book),
                          label: 'Cursos',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.assignment_outlined),
                          selectedIcon: Icon(Icons.assignment),
                          label: 'Tareas',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.payments_outlined),
                          selectedIcon: Icon(Icons.payments),
                          label: 'Finanzas',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.person_outline),
                          selectedIcon: Icon(Icons.person),
                          label: 'Perfil',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.more_horiz),
                          selectedIcon: Icon(Icons.more_horiz),
                          label: 'Mas',
                        ),
                      ],
                    ),
                  )
                : null,
          ),
        );
      },
    );
  }
}
