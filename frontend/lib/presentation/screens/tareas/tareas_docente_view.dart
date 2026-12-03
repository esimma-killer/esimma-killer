import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/repositories/tareas_repository.dart';
import '../../../domain/entities/tarea_models.dart';
import '../../../domain/entities/usuario_sesion.dart';
import '../../widgets/tareas/calificar_entrega_form.dart';
import '../../widgets/tareas/publicar_tarea_form.dart';
import '../../widgets/tareas/tareas_empty_state.dart';
import '../../widgets/tareas/tareas_visuals.dart';
import 'acta_docente_view.dart';

// Secciones del modulo docente
enum SeccionDocenteTareas { publicar, revisar, calificaciones }

// Vista del docente para publicar tareas, revisar entregas y calificar
class TareasDocenteView extends StatefulWidget {
  final UsuarioSesion sesion;
  final TareasRepository repository;
  final SeccionDocenteTareas seccionInicial;

  const TareasDocenteView({
    super.key,
    required this.sesion,
    required this.repository,
    this.seccionInicial = SeccionDocenteTareas.publicar,
  });

  @override
  State<TareasDocenteView> createState() => _TareasDocenteViewState();
}

class _TareasDocenteViewState extends State<TareasDocenteView> {
  bool _cargando = true;
  String? _error;
  List<TareaApiModel> _tareas = <TareaApiModel>[];
  List<EntregaApiModel> _entregas = <EntregaApiModel>[];
  SeccionDocenteTareas _seccion = SeccionDocenteTareas.publicar;

  @override
  void initState() {
    super.initState();
    _seccion = widget.seccionInicial;
    _cargarDatos();
  }

  // Carga tareas, entregas y calificaciones del docente
  Future<void> _cargarDatos() async {
    setState(() {
      _cargando = true;
      _error = null;
    });

    try {
      final List<TareaApiModel> tareas = await widget.repository.listarTareas(
        sesion: widget.sesion,
      );
      final List<EntregaApiModel> entregas = await widget.repository
          .listarEntregas(sesion: widget.sesion);
      if (!mounted) {
        return;
      }
      setState(() {
        _cargando = false;
        _tareas = tareas;
        _entregas = entregas;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _cargando = false;
        _error = 'No fue posible cargar la informacion docente.';
      });
    }
  }

  // Agrega al inicio la tarea recien publicada para que quede visible
  void _agregarTarea(TareaApiModel tarea) {
    setState(() {
      _tareas = <TareaApiModel>[tarea, ..._tareas];
    });
  }

  // Actualiza la tarea calificada y recarga las calificaciones
  void _actualizarTareaCalificada(TareaApiModel tarea) {
    setState(() {
      _tareas = _tareas
          .map(
            (TareaApiModel item) =>
                item.idTarea == tarea.idTarea ? tarea : item,
          )
          .toList(growable: false);
    });
    unawaited(_cargarDatos());
  }

  // Abre el formulario de calificacion en dialogo o hoja inferior
  Future<void> _abrirCalificar(TareaApiModel tarea, EntregaApiModel entrega) {
    Widget crearFormulario() {
      return CalificarEntregaForm(
        tarea: tarea,
        entrega: entrega,
        onCalificar: (double nota, String retroalimentacion) {
          return widget.repository.calificarEntrega(
            sesion: widget.sesion,
            idTarea: tarea.idTarea,
            idEntrega: entrega.idEntrega,
            calificacion: nota,
            retroalimentacion: retroalimentacion,
          );
        },
        onCalificada: _actualizarTareaCalificada,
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
              child: crearFormulario(),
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
          child: crearFormulario(),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double padding = constraints.maxWidth < 700 ? 16 : 24;

        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            key: const Key('tareas-docente-view'),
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
                  Expanded(child: _buildContenido(theme)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // Encabezado con el resumen del grupo
  Widget _buildHeader(ThemeData theme) {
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
              'Gestion de tareas',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${_tareas.length} tareas | ${_entregas.length} entregas',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.brightness == Brightness.dark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        Container(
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
              const Icon(Icons.school_outlined, size: 15),
              const SizedBox(width: 6),
              Text(
                widget.sesion.rolEtiqueta,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // Selector de Publicar, Revisar y Calificaciones
  Widget _buildSeccionSelector(ThemeData theme) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        _ChipDocente(
          etiqueta: 'Publicar',
          icono: Icons.add_task_outlined,
          activo: _seccion == SeccionDocenteTareas.publicar,
          onTap: () {
            setState(() {
              _seccion = SeccionDocenteTareas.publicar;
            });
          },
        ),
        _ChipDocente(
          etiqueta: 'Revisar',
          icono: Icons.rate_review_outlined,
          activo: _seccion == SeccionDocenteTareas.revisar,
          onTap: () {
            setState(() {
              _seccion = SeccionDocenteTareas.revisar;
            });
          },
        ),
        _ChipDocente(
          etiqueta: 'Calificaciones',
          icono: Icons.grade_outlined,
          activo: _seccion == SeccionDocenteTareas.calificaciones,
          onTap: () {
            setState(() {
              _seccion = SeccionDocenteTareas.calificaciones;
            });
          },
        ),
      ],
    );
  }

  // Contenido segun la seccion docente activa
  Widget _buildContenido(ThemeData theme) {
    if (_cargando) {
      return const _DocenteLoading();
    }
    if (_error != null) {
      return TareasEmptyState(
        key: const Key('docente-error'),
        icono: Icons.cloud_off_outlined,
        titulo: 'No se pudo cargar la informacion',
        mensaje: _error!,
        accionTexto: 'Reintentar',
        onAccion: _cargarDatos,
      );
    }

    switch (_seccion) {
      case SeccionDocenteTareas.publicar:
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: PublicarTareaForm(
              tareas: _tareas,
              idCampus: widget.sesion.idCampus ?? 1,
              onPublicar: (TareaDraft borrador) {
                return widget.repository.crearTarea(
                  sesion: widget.sesion,
                  borrador: borrador,
                );
              },
              onPublicada: _agregarTarea,
            ),
          ),
        );
      case SeccionDocenteTareas.revisar:
        return _buildRevision(theme);
      case SeccionDocenteTareas.calificaciones:
        return ActaDocenteView(
          tareas: _tareas,
          entregas: _entregas,
          onCalificar: _abrirCalificar,
        );
    }
  }

  // Lista de entregas recibidas con acceso a calificar
  Widget _buildRevision(ThemeData theme) {
    if (_entregas.isEmpty) {
      return TareasEmptyState(
        key: const Key('docente-revisar-vacio'),
        icono: Icons.inbox_outlined,
        titulo: 'No hay entregas por revisar',
        mensaje: 'Cuando los alumnos entreguen una tarea aparecera aqui.',
        accionTexto: 'Actualizar',
        onAccion: _cargarDatos,
      );
    }

    final List<_EntregaRevision> revisiones = <_EntregaRevision>[];
    for (final EntregaApiModel entrega in _entregas) {
      final int indice = _tareas.indexWhere(
        (TareaApiModel tarea) => tarea.idTarea == entrega.idTarea,
      );
      if (indice >= 0) {
        revisiones.add(
          _EntregaRevision(tarea: _tareas[indice], entrega: entrega),
        );
      }
    }

    if (revisiones.isEmpty) {
      return const TareasEmptyState(
        key: Key('docente-revisar-vacio'),
        icono: Icons.inbox_outlined,
        titulo: 'No hay entregas por revisar',
        mensaje: 'Las entregas de tus tareas apareceran en esta lista.',
      );
    }

    return ListView.separated(
      key: const Key('docente-revisar-lista'),
      padding: EdgeInsets.zero,
      itemCount: revisiones.length,
      separatorBuilder: (BuildContext context, int index) {
        return const SizedBox(height: 10);
      },
      itemBuilder: (BuildContext context, int index) {
        final _EntregaRevision revision = revisiones[index];
        return _EntregaRevisionCard(
          revision: revision,
          onCalificar: () => _abrirCalificar(revision.tarea, revision.entrega),
        );
      },
    );
  }
}

// Relacion entre una entrega y su tarea
class _EntregaRevision {
  final TareaApiModel tarea;
  final EntregaApiModel entrega;

  const _EntregaRevision({required this.tarea, required this.entrega});
}

// Tarjeta de una entrega recibida
class _EntregaRevisionCard extends StatelessWidget {
  final _EntregaRevision revision;
  final VoidCallback onCalificar;

  const _EntregaRevisionCard({
    required this.revision,
    required this.onCalificar,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final Color puntualidadColor =
        revision.entrega.estadoPuntualidad == EstadoPuntualidad.aTiempo
        ? AppColors.statusActiveFor(theme.brightness)
        : AppColors.statusErrorFor(theme.brightness);
    final bool calificada = revision.entrega.calificacion != null;

    return Card(
      key: ValueKey<String>('docente-entrega-${revision.entrega.idEntrega}'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        revision.tarea.titulo,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${revision.tarea.materiaClave} - ${revision.tarea.materiaNombre}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: puntualidadColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    revision.entrega.estadoPuntualidad.etiqueta,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: puntualidadColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 14,
              runSpacing: 6,
              children: <Widget>[
                Text(
                  'Alumno: ${revision.entrega.alumnoMatricula}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: textSecondary,
                  ),
                ),
                Text(
                  formatearFechaTarea(revision.entrega.fechaEntrega),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: textSecondary,
                  ),
                ),
                Text(
                  'Entrega: ${revision.entrega.idEntrega}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: textSecondary,
                  ),
                ),
                if (calificada)
                  Text(
                    'Calificacion: ${revision.entrega.calificacion!.toStringAsFixed(1)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.statusActiveFor(theme.brightness),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
            if (revision.entrega.archivoUrl.isNotEmpty) ...<Widget>[
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(
                    Icons.link_outlined,
                    size: 15,
                    color: textSecondary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: SelectableText(
                      revision.entrega.archivoUrl,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                key: ValueKey<String>(
                  'docente-calificar-${revision.entrega.idEntrega}',
                ),
                onPressed: onCalificar,
                style: OutlinedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text(calificada ? 'Editar calificacion' : 'Calificar'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Chip de seccion docente
class _ChipDocente extends StatelessWidget {
  final String etiqueta;
  final IconData icono;
  final bool activo;
  final VoidCallback onTap;

  const _ChipDocente({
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

// Placeholder de carga para el modulo docente
class _DocenteLoading extends StatelessWidget {
  const _DocenteLoading();

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const Key('docente-loading'),
      padding: EdgeInsets.zero,
      children: const <Widget>[
        _DocenteLoadingCard(),
        SizedBox(height: 10),
        _DocenteLoadingCard(),
      ],
    );
  }
}

class _DocenteLoadingCard extends StatelessWidget {
  const _DocenteLoadingCard();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(width: 220, child: LinearProgressIndicator(minHeight: 8)),
            SizedBox(height: 12),
            SizedBox(width: 300, child: LinearProgressIndicator(minHeight: 6)),
            SizedBox(height: 8),
            SizedBox(width: 140, child: LinearProgressIndicator(minHeight: 6)),
          ],
        ),
      ),
    );
  }
}
