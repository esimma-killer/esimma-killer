import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/repositories/tareas_repository.dart';
import '../../../domain/entities/tarea_models.dart';
import '../../../domain/entities/usuario_sesion.dart';
import '../../widgets/tareas/entrega_tarea_form.dart';
import '../../widgets/tareas/tarea_card.dart';
import '../../widgets/tareas/tarea_detail_panel.dart';
import '../../widgets/tareas/tareas_empty_state.dart';
import 'calificaciones_alumno_view.dart';

// Secciones principales del modulo del alumno
enum SeccionAlumnoTareas { tareas, calificaciones }

// Filtros disponibles en la bandeja del alumno
enum FiltroTareasAlumno { todas, pendientes, entregadas, vencidas }

// Etiquetas visibles de los filtros
extension FiltroTareasAlumnoEtiqueta on FiltroTareasAlumno {
  String get etiqueta {
    switch (this) {
      case FiltroTareasAlumno.todas:
        return 'Todas';
      case FiltroTareasAlumno.pendientes:
        return 'Pendientes';
      case FiltroTareasAlumno.entregadas:
        return 'Entregadas';
      case FiltroTareasAlumno.vencidas:
        return 'Vencidas';
    }
  }
}

// Vista de consulta de tareas del alumno, aislada del shell de #28
class TareasAlumnoView extends StatefulWidget {
  final UsuarioSesion sesion;
  final TareasRepository repository;
  final SeccionAlumnoTareas seccionInicial;

  const TareasAlumnoView({
    super.key,
    required this.sesion,
    required this.repository,
    this.seccionInicial = SeccionAlumnoTareas.tareas,
  });

  @override
  State<TareasAlumnoView> createState() => _TareasAlumnoViewState();
}

class _TareasAlumnoViewState extends State<TareasAlumnoView> {
  bool _cargando = true;
  String? _error;
  List<TareaApiModel> _tareas = <TareaApiModel>[];
  List<CalificacionApiModel> _calificaciones = <CalificacionApiModel>[];
  SeccionAlumnoTareas _seccion = SeccionAlumnoTareas.tareas;
  FiltroTareasAlumno _filtro = FiltroTareasAlumno.todas;
  TareaApiModel? _seleccionada;

  @override
  void initState() {
    super.initState();
    _seccion = widget.seccionInicial;
    _cargarDatos();
  }

  // Carga tareas y calificaciones del alumno, incluidos los reintentos
  Future<void> _cargarDatos() async {
    setState(() {
      _cargando = true;
      _error = null;
    });

    try {
      final List<TareaApiModel> tareas = await widget.repository.listarTareas(
        sesion: widget.sesion,
      );
      final List<CalificacionApiModel> calificaciones = await widget.repository
          .listarCalificaciones(sesion: widget.sesion);
      if (!mounted) {
        return;
      }
      setState(() {
        _cargando = false;
        _tareas = tareas;
        _calificaciones = calificaciones;
        _seleccionada = _mantenerSeleccion(tareas);
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _cargando = false;
        _error = 'No fue posible cargar la informacion. Intenta nuevamente.';
      });
    }
  }

  // Conserva la tarea seleccionada tras una recarga si sigue existiendo
  TareaApiModel? _mantenerSeleccion(List<TareaApiModel> tareas) {
    final TareaApiModel? actual = _seleccionada;
    if (actual != null) {
      for (final TareaApiModel tarea in tareas) {
        if (tarea.idTarea == actual.idTarea) {
          return tarea;
        }
      }
    }
    return tareas.isEmpty ? null : tareas.first;
  }

  // Devuelve las tareas que corresponden al filtro activo
  List<TareaApiModel> get _tareasFiltradas {
    switch (_filtro) {
      case FiltroTareasAlumno.todas:
        return _tareas;
      case FiltroTareasAlumno.pendientes:
        return _tareas
            .where((TareaApiModel t) => t.estado == EstadoTarea.pendiente)
            .toList(growable: false);
      case FiltroTareasAlumno.entregadas:
        return _tareas
            .where((TareaApiModel t) => t.estado == EstadoTarea.entregada)
            .toList(growable: false);
      case FiltroTareasAlumno.vencidas:
        return _tareas
            .where((TareaApiModel t) => t.estado == EstadoTarea.vencida)
            .toList(growable: false);
    }
  }

  // Cambia el filtro y ajusta la seleccion del panel de escritorio
  void _cambiarFiltro(FiltroTareasAlumno filtro) {
    setState(() {
      _filtro = filtro;
      final List<TareaApiModel> filtradas = _tareasFiltradas;
      final TareaApiModel? actual = _seleccionada;
      final bool sigueVisible =
          actual != null &&
          filtradas.any(
            (TareaApiModel tarea) => tarea.idTarea == actual.idTarea,
          );
      if (!sigueVisible) {
        _seleccionada = filtradas.isEmpty ? null : filtradas.first;
      }
    });
  }

  // Abre el detalle como hoja inferior en movil y tablet
  Future<void> _abrirDetalle(TareaApiModel tarea) {
    final NavigatorState navigator = Navigator.of(context);
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext context) {
        return Padding(
          padding: const EdgeInsets.all(12),
          child: TareaDetailPanel(
            tarea: tarea,
            onCerrar: () => navigator.pop(),
            onEntregar: _puedeEntregar(tarea)
                ? () {
                    navigator.pop();
                    _abrirFormularioEntrega(tarea);
                  }
                : null,
          ),
        );
      },
    );
  }

  // Indica si una tarea admite una entrega desde la interfaz
  bool _puedeEntregar(TareaApiModel tarea) {
    return tarea.estado == EstadoTarea.pendiente ||
        tarea.estado == EstadoTarea.vencida;
  }

  // Abre el formulario de entrega en dialogo o hoja inferior
  Future<void> _abrirFormularioEntrega(TareaApiModel tarea) {
    Widget crearFormulario(VoidCallback cerrar) {
      return EntregaTareaForm(
        tarea: tarea,
        onEntregar: (String archivoUrl, String contenido) {
          return widget.repository.entregarTarea(
            sesion: widget.sesion,
            tarea: tarea,
            archivoUrl: archivoUrl,
            contenidoTexto: contenido,
          );
        },
        onExito: _actualizarTareaConEntrega,
        onCerrar: cerrar,
      );
    }

    final bool esDesktop = MediaQuery.of(context).size.width >= 700;
    if (esDesktop) {
      return showDialog<void>(
        context: context,
        builder: (BuildContext context) {
          return Dialog(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: crearFormulario(() => Navigator.of(context).pop()),
            ),
          );
        },
      );
    }

    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext context) {
        return Padding(
          padding: const EdgeInsets.all(12),
          child: crearFormulario(() => Navigator.of(context).pop()),
        );
      },
    );
  }

  // Refleja en la lista y el detalle la entrega recien registrada
  void _actualizarTareaConEntrega(EntregaApiModel entrega) {
    setState(() {
      _tareas = _tareas
          .map(
            (TareaApiModel tarea) => tarea.idTarea == entrega.idTarea
                ? tarea.copyWith(
                    estado: EstadoTarea.entregada,
                    idEntrega: entrega.idEntrega,
                  )
                : tarea,
          )
          .toList(growable: false);
      for (final TareaApiModel tarea in _tareas) {
        if (tarea.idTarea == entrega.idTarea) {
          _seleccionada = tarea;
          break;
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool esDesktop = constraints.maxWidth >= 1024;
        final double padding = constraints.maxWidth < 700 ? 16 : 24;
        final double anchoDetalle = constraints.maxWidth >= 1440 ? 460 : 380;

        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            key: const Key('tareas-alumno-view'),
            constraints: const BoxConstraints(maxWidth: 1520),
            child: Padding(
              padding: EdgeInsets.all(padding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _buildHeader(theme),
                  const SizedBox(height: 12),
                  _buildSeccionSelector(theme),
                  const SizedBox(height: 16),
                  if (_seccion == SeccionAlumnoTareas.tareas) ...<Widget>[
                    _buildFiltros(theme),
                    const SizedBox(height: 16),
                  ],
                  Expanded(
                    child: _buildContenido(
                      theme: theme,
                      esDesktop: esDesktop,
                      anchoDetalle: anchoDetalle,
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

  // Encabezado compacto con resumen de tareas o calificaciones
  Widget _buildHeader(ThemeData theme) {
    final bool esCalificaciones =
        _seccion == SeccionAlumnoTareas.calificaciones;
    final int pendientes = _tareas
        .where((TareaApiModel t) => t.estado == EstadoTarea.pendiente)
        .length;
    final ResumenCalificaciones resumen = ResumenCalificaciones(
      _calificaciones,
    );

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 8,
      children: <Widget>[
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              esCalificaciones ? 'Mis calificaciones' : 'Mis tareas',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              esCalificaciones
                  ? '${_calificaciones.length} materias en el historial'
                  : pendientes == 1
                  ? '1 tarea pendiente'
                  : '$pendientes tareas pendientes',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.brightness == Brightness.dark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        _ResumenChip(
          icono: esCalificaciones
              ? Icons.grade_outlined
              : Icons.assignment_outlined,
          texto: esCalificaciones
              ? 'Promedio ${resumen.promedio.toStringAsFixed(1)}'
              : '${_tareas.length} en total',
        ),
      ],
    );
  }

  // Selector simple entre la bandeja de tareas y el historial
  Widget _buildSeccionSelector(ThemeData theme) {
    return Wrap(
      spacing: 8,
      children: <Widget>[
        _ChipSeccion(
          etiqueta: 'Tareas',
          icono: Icons.assignment_outlined,
          activo: _seccion == SeccionAlumnoTareas.tareas,
          onTap: () {
            setState(() {
              _seccion = SeccionAlumnoTareas.tareas;
            });
          },
        ),
        _ChipSeccion(
          etiqueta: 'Calificaciones',
          icono: Icons.grade_outlined,
          activo: _seccion == SeccionAlumnoTareas.calificaciones,
          onTap: () {
            setState(() {
              _seccion = SeccionAlumnoTareas.calificaciones;
            });
          },
        ),
      ],
    );
  }

  // Chips de filtro sin selects ni menus innecesarios
  Widget _buildFiltros(ThemeData theme) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: FiltroTareasAlumno.values
          .map((FiltroTareasAlumno filtro) {
            final bool activo = filtro == _filtro;
            return ChoiceChip(
              label: Text(filtro.etiqueta),
              selected: activo,
              showCheckmark: false,
              onSelected: (_) => _cambiarFiltro(filtro),
              labelStyle: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: activo ? theme.colorScheme.onPrimary : null,
              ),
              selectedColor: theme.colorScheme.primary,
              side: BorderSide(
                color: theme.brightness == Brightness.dark
                    ? AppColors.darkBorder
                    : AppColors.lightBorder,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            );
          })
          .toList(growable: false),
    );
  }

  // Decide entre lista movil o lista con detalle lateral en escritorio
  Widget _buildContenido({
    required ThemeData theme,
    required bool esDesktop,
    required double anchoDetalle,
  }) {
    if (_cargando) {
      return const _TareasLoading();
    }
    if (_error != null) {
      return TareasEmptyState(
        key: const Key('tareas-error'),
        icono: Icons.cloud_off_outlined,
        titulo: 'No se pudo cargar la informacion',
        mensaje: _error!,
        accionTexto: 'Reintentar',
        onAccion: _cargarDatos,
      );
    }
    if (_seccion == SeccionAlumnoTareas.calificaciones) {
      return CalificacionesAlumnoView(
        calificaciones: _calificaciones,
        onActualizar: _cargarDatos,
      );
    }
    if (_tareas.isEmpty) {
      return TareasEmptyState(
        key: const Key('tareas-vacio'),
        icono: Icons.assignment_outlined,
        titulo: 'No tienes tareas asignadas',
        mensaje:
            'Cuando el docente publique una tarea aparecera en esta bandeja.',
        accionTexto: 'Actualizar',
        onAccion: _cargarDatos,
      );
    }

    final List<TareaApiModel> filtradas = _tareasFiltradas;
    if (filtradas.isEmpty) {
      return TareasEmptyState(
        key: const Key('tareas-filtro-vacio'),
        icono: Icons.filter_alt_off_outlined,
        titulo: 'No hay tareas con este filtro',
        mensaje: 'Cambia el filtro para consultar el resto de tus tareas.',
        accionTexto: 'Ver todas',
        onAccion: () => _cambiarFiltro(FiltroTareasAlumno.todas),
      );
    }

    if (!esDesktop) {
      return _ListaTareas(
        tareas: filtradas,
        seleccionada: null,
        onSeleccionar: _abrirDetalle,
      );
    }

    final TareaApiModel? detalle = _seleccionada;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          flex: 3,
          child: _ListaTareas(
            tareas: filtradas,
            seleccionada: detalle,
            onSeleccionar: (TareaApiModel tarea) {
              setState(() {
                _seleccionada = tarea;
              });
            },
          ),
        ),
        const SizedBox(width: 16),
        SizedBox(
          width: anchoDetalle,
          child: SingleChildScrollView(
            child: detalle == null
                ? _DetalleVacio(theme: theme)
                : TareaDetailPanel(
                    tarea: detalle,
                    onEntregar: _puedeEntregar(detalle)
                        ? () => _abrirFormularioEntrega(detalle)
                        : null,
                  ),
          ),
        ),
      ],
    );
  }
}

// Lista reusable de tarjetas de tareas
class _ListaTareas extends StatelessWidget {
  final List<TareaApiModel> tareas;
  final TareaApiModel? seleccionada;
  final ValueChanged<TareaApiModel> onSeleccionar;

  const _ListaTareas({
    required this.tareas,
    required this.seleccionada,
    required this.onSeleccionar,
  });

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      key: const Key('tareas-lista'),
      padding: EdgeInsets.zero,
      itemCount: tareas.length,
      separatorBuilder: (BuildContext context, int index) {
        return const SizedBox(height: 10);
      },
      itemBuilder: (BuildContext context, int index) {
        final TareaApiModel tarea = tareas[index];
        return TareaCard(
          tarea: tarea,
          seleccionada: seleccionada?.idTarea == tarea.idTarea,
          onTap: () => onSeleccionar(tarea),
        );
      },
    );
  }
}

// Estado del panel lateral cuando aun no hay seleccion
class _DetalleVacio extends StatelessWidget {
  final ThemeData theme;

  const _DetalleVacio({required this.theme});

  @override
  Widget build(BuildContext context) {
    return Card(
      key: const Key('tareas-detalle-vacio'),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.touch_app_outlined,
              size: 30,
              color: theme.brightness == Brightness.dark
                  ? AppColors.darkTextSecondary
                  : AppColors.lightTextSecondary,
            ),
            const SizedBox(height: 10),
            Text(
              'Selecciona una tarea',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Consulta aqui el detalle, la fecha limite y la ponderacion.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.brightness == Brightness.dark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Placeholder de carga con tarjetas planas
class _TareasLoading extends StatelessWidget {
  const _TareasLoading();

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const Key('tareas-loading'),
      padding: EdgeInsets.zero,
      children: const <Widget>[
        _TarjetaCargando(),
        SizedBox(height: 10),
        _TarjetaCargando(),
        SizedBox(height: 10),
        _TarjetaCargando(),
      ],
    );
  }
}

class _TarjetaCargando extends StatelessWidget {
  const _TarjetaCargando();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(width: 180, child: LinearProgressIndicator(minHeight: 8)),
            SizedBox(height: 12),
            SizedBox(width: 260, child: LinearProgressIndicator(minHeight: 6)),
            SizedBox(height: 8),
            SizedBox(width: 120, child: LinearProgressIndicator(minHeight: 6)),
          ],
        ),
      ),
    );
  }
}

// Chip de seleccion de seccion principal
class _ChipSeccion extends StatelessWidget {
  final String etiqueta;
  final IconData icono;
  final bool activo;
  final VoidCallback onTap;

  const _ChipSeccion({
    required this.etiqueta,
    required this.icono,
    required this.activo,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return ChoiceChip(
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icono, size: 16),
          const SizedBox(width: 6),
          Text(etiqueta),
        ],
      ),
      selected: activo,
      showCheckmark: false,
      onSelected: (_) => onTap(),
      selectedColor: theme.colorScheme.primary,
      labelStyle: theme.textTheme.labelMedium?.copyWith(
        fontWeight: FontWeight.w700,
        color: activo ? theme.colorScheme.onPrimary : null,
      ),
      side: BorderSide(
        color: theme.brightness == Brightness.dark
            ? AppColors.darkBorder
            : AppColors.lightBorder,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    );
  }
}

// Chip compacto del encabezado
class _ResumenChip extends StatelessWidget {
  final IconData icono;
  final String texto;

  const _ResumenChip({required this.icono, required this.texto});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: theme.brightness == Brightness.dark
            ? AppColors.darkSurfaceMuted
            : AppColors.lightSurfaceMuted,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: theme.brightness == Brightness.dark
              ? AppColors.darkBorder
              : AppColors.lightBorder,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icono, size: 15),
          const SizedBox(width: 6),
          Text(
            texto,
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
