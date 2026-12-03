import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../domain/entities/tarea_models.dart';
import '../../widgets/tareas/tareas_empty_state.dart';

// Acta docente: entregas por tarea con acceso directo a calificar
class ActaDocenteView extends StatefulWidget {
  final List<TareaApiModel> tareas;
  final List<EntregaApiModel> entregas;
  final void Function(TareaApiModel tarea, EntregaApiModel entrega) onCalificar;

  const ActaDocenteView({
    super.key,
    required this.tareas,
    required this.entregas,
    required this.onCalificar,
  });

  @override
  State<ActaDocenteView> createState() => _ActaDocenteViewState();
}

class _ActaDocenteViewState extends State<ActaDocenteView> {
  String? _idTareaSeleccionada;

  @override
  void initState() {
    super.initState();
    _idTareaSeleccionada = widget.tareas.isEmpty
        ? null
        : widget.tareas.first.idTarea;
  }

  @override
  void didUpdateWidget(covariant ActaDocenteView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final bool sigueExistiendo = widget.tareas.any(
      (TareaApiModel tarea) => tarea.idTarea == _idTareaSeleccionada,
    );
    if (!sigueExistiendo) {
      _idTareaSeleccionada = widget.tareas.isEmpty
          ? null
          : widget.tareas.first.idTarea;
    }
  }

  TareaApiModel? get _tareaSeleccionada {
    for (final TareaApiModel tarea in widget.tareas) {
      if (tarea.idTarea == _idTareaSeleccionada) {
        return tarea;
      }
    }
    return null;
  }

  List<EntregaApiModel> get _entregasSeleccionadas {
    final String? idTarea = _idTareaSeleccionada;
    if (idTarea == null) {
      return const <EntregaApiModel>[];
    }
    return widget.entregas
        .where((EntregaApiModel entrega) => entrega.idTarea == idTarea)
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final List<EntregaApiModel> entregas = _entregasSeleccionadas;
    final int calificadas = entregas
        .where((EntregaApiModel entrega) => entrega.calificacion != null)
        .length;

    if (widget.tareas.isEmpty) {
      return const TareasEmptyState(
        key: Key('acta-sin-tareas'),
        icono: Icons.grading_outlined,
        titulo: 'No hay tareas publicadas',
        mensaje:
            'Publica una tarea para comenzar a capturar calificaciones del grupo.',
      );
    }

    return ListView(
      key: const Key('acta-docente-view'),
      padding: EdgeInsets.zero,
      children: <Widget>[
        Text(
          'Acta de calificaciones',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Selecciona una tarea para revisar las entregas y capturar la calificacion.',
          style: theme.textTheme.bodySmall?.copyWith(color: textSecondary),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: widget.tareas
              .map(
                (TareaApiModel tarea) => ChoiceChip(
                  key: ValueKey<String>('acta-tarea-${tarea.idTarea}'),
                  label: Text(tarea.titulo),
                  selected: tarea.idTarea == _idTareaSeleccionada,
                  showCheckmark: false,
                  onSelected: (_) {
                    setState(() {
                      _idTareaSeleccionada = tarea.idTarea;
                    });
                  },
                  selectedColor: theme.colorScheme.primary,
                  labelStyle: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: tarea.idTarea == _idTareaSeleccionada
                        ? theme.colorScheme.onPrimary
                        : null,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              )
              .toList(growable: false),
        ),
        const SizedBox(height: 14),
        _ResumenActa(
          total: entregas.length,
          calificadas: calificadas,
          pendientes: entregas.length - calificadas,
        ),
        const SizedBox(height: 12),
        if (entregas.isEmpty)
          const TareasEmptyState(
            key: Key('acta-sin-entregas'),
            icono: Icons.inbox_outlined,
            titulo: 'Sin entregas para esta tarea',
            mensaje:
                'Cuando los alumnos entreguen apareceran aqui listos para calificar.',
          )
        else
          ...entregas.map(
            (EntregaApiModel entrega) => _EntregaActaCard(
              entrega: entrega,
              tarea: _tareaSeleccionada,
              onCalificar: () {
                final TareaApiModel? tarea = _tareaSeleccionada;
                if (tarea != null) {
                  widget.onCalificar(tarea, entrega);
                }
              },
            ),
          ),
      ],
    );
  }
}

// Resumen de captura de una tarea
class _ResumenActa extends StatelessWidget {
  final int total;
  final int calificadas;
  final int pendientes;

  const _ResumenActa({
    required this.total,
    required this.calificadas,
    required this.pendientes,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      children: <Widget>[
        _DatoActa(
          icono: Icons.inbox_outlined,
          texto: '$total entregas',
          color: theme.colorScheme.primary,
        ),
        _DatoActa(
          icono: Icons.check_circle_outline,
          texto: '$calificadas calificadas',
          color: AppColors.statusActiveFor(theme.brightness),
        ),
        _DatoActa(
          icono: Icons.pending_actions_outlined,
          texto: '$pendientes pendientes',
          color: AppColors.statusWarningFor(theme.brightness),
        ),
      ],
    );
  }
}

// Dato compacto del resumen de acta
class _DatoActa extends StatelessWidget {
  final IconData icono;
  final String texto;
  final Color color;

  const _DatoActa({
    required this.icono,
    required this.texto,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icono, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            texto,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

// Fila de una entrega con su calificacion actual y accion de captura
class _EntregaActaCard extends StatelessWidget {
  final EntregaApiModel entrega;
  final TareaApiModel? tarea;
  final VoidCallback onCalificar;

  const _EntregaActaCard({
    required this.entrega,
    required this.tarea,
    required this.onCalificar,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final bool calificada = entrega.calificacion != null;

    return Card(
      key: ValueKey<String>('acta-entrega-${entrega.idEntrega}'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Alumno ${entrega.alumnoMatricula}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${tarea?.materiaClave ?? ''} - ${tarea?.materiaNombre ?? ''}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: textSecondary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Entregada: ${_formatearFecha(entrega.fechaEntrega)}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: textSecondary,
                    ),
                  ),
                  if (entrega.retroalimentacion != null &&
                      entrega.retroalimentacion!.isNotEmpty)
                    Text(
                      entrega.retroalimentacion!,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: textSecondary,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Text(
                  calificada
                      ? entrega.calificacion!.toStringAsFixed(1)
                      : '--',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: calificada
                        ? AppColors.statusActiveFor(theme.brightness)
                        : AppColors.statusWarningFor(theme.brightness),
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  key: ValueKey<String>(
                    'acta-calificar-${entrega.idEntrega}',
                  ),
                  onPressed: onCalificar,
                  icon: const Icon(Icons.edit_outlined, size: 15),
                  label: Text(calificada ? 'Editar' : 'Calificar'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _formatearFecha(DateTime fecha) {
    final DateTime local = fecha.toLocal();
    final String dia = local.day.toString().padLeft(2, '0');
    final String mes = local.month.toString().padLeft(2, '0');
    return '$dia/$mes/${local.year}';
  }
}
