import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../domain/entities/tarea_models.dart';
import 'tareas_visuals.dart';

// Tarjeta plana para una tarea del alumno
class TareaCard extends StatelessWidget {
  final TareaApiModel tarea;
  final VoidCallback onTap;
  final bool seleccionada;

  const TareaCard({
    super.key,
    required this.tarea,
    required this.onTap,
    this.seleccionada = false,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color borderColor = isDark
        ? AppColors.darkBorder
        : AppColors.lightBorder;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final Color estadoColor = colorEstadoTarea(tarea.estado);

    return Card(
      key: ValueKey<String>('tarea-card-${tarea.idTarea}'),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: BorderSide(
          color: seleccionada ? theme.colorScheme.primary : borderColor,
          width: seleccionada ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(
                    iconoEstadoTarea(tarea.estado),
                    size: 20,
                    color: estadoColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tarea.titulo,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _EstadoChip(estado: tarea.estado, color: estadoColor),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                tarea.materiaNombre,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  _DatoTarea(
                    icono: Icons.calendar_today_outlined,
                    texto: formatearFechaTarea(tarea.fechaLimite),
                    color: textSecondary,
                  ),
                  _DatoTarea(
                    icono: Icons.percent_outlined,
                    texto: '${tarea.ponderacion.toStringAsFixed(0)}%',
                    color: textSecondary,
                  ),
                  if (tarea.calificacion != null)
                    _DatoTarea(
                      icono: Icons.grade_outlined,
                      texto: tarea.calificacion!.toStringAsFixed(1),
                      color: estadoColor,
                    ),
                  if (tarea.esDemo)
                    _DatoTarea(
                      icono: Icons.science_outlined,
                      texto: 'Demo',
                      color: textSecondary,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Chip compacto con el estado actual
class _EstadoChip extends StatelessWidget {
  final EstadoTarea estado;
  final Color color;

  const _EstadoChip({required this.estado, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        estado.etiqueta,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

// Dato pequeno con icono para fecha, ponderacion o calificacion
class _DatoTarea extends StatelessWidget {
  final IconData icono;
  final String texto;
  final Color color;

  const _DatoTarea({
    required this.icono,
    required this.texto,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(icono, size: 14, color: color),
        const SizedBox(width: 4),
        Text(
          texto,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
