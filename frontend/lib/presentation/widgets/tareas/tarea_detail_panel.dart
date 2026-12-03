import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../domain/entities/tarea_models.dart';
import 'tareas_visuals.dart';

// Panel de consulta de una tarea con accion opcional de entrega
class TareaDetailPanel extends StatelessWidget {
  final TareaApiModel tarea;
  final VoidCallback? onCerrar;
  final VoidCallback? onEntregar;

  const TareaDetailPanel({
    super.key,
    required this.tarea,
    this.onCerrar,
    this.onEntregar,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final Color borderColor = isDark
        ? AppColors.darkBorder
        : AppColors.lightBorder;
    final Color estadoColor = colorEstadoTarea(
      tarea.estado,
      brightness: theme.brightness,
    );

    return Card(
      key: const Key('tarea-detail-panel'),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                _EstadoDetalle(estado: tarea.estado, color: estadoColor),
                const Spacer(),
                if (onCerrar != null)
                  IconButton(
                    key: const Key('tarea-detail-close'),
                    onPressed: onCerrar,
                    tooltip: 'Cerrar detalle',
                    icon: const Icon(Icons.close, size: 20),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              tarea.titulo,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${tarea.materiaClave} - ${tarea.materiaNombre}',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 18),
            if (tarea.descripcion.trim().isNotEmpty)
              Text(
                tarea.descripcion,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: isDark
                      ? AppColors.darkTextPrimary
                      : AppColors.lightTextPrimary,
                  height: 1.45,
                ),
              )
            else
              Text(
                'Sin descripcion adicional.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: textSecondary,
                ),
              ),
            const SizedBox(height: 20),
            Divider(color: borderColor),
            const SizedBox(height: 12),
            _InfoDetalle(
              icono: Icons.calendar_today_outlined,
              etiqueta: 'Fecha limite',
              valor: formatearFechaTarea(tarea.fechaLimite),
            ),
            const SizedBox(height: 10),
            _InfoDetalle(
              icono: Icons.percent_outlined,
              etiqueta: 'Ponderacion',
              valor: '${tarea.ponderacion.toStringAsFixed(0)}%',
            ),
            const SizedBox(height: 10),
            _InfoDetalle(
              icono: Icons.location_city_outlined,
              etiqueta: 'Campus',
              valor: tarea.idCampus == 2 ? 'Campus Sur' : 'Campus Central',
            ),
            if (tarea.calificacion != null) ...<Widget>[
              const SizedBox(height: 20),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: estadoColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: estadoColor.withValues(alpha: 0.35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Calificacion',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: estadoColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tarea.calificacion!.toStringAsFixed(1),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: estadoColor,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (tarea.retroalimentacion != null &&
                        tarea.retroalimentacion!.trim().isNotEmpty) ...<Widget>[
                      const SizedBox(height: 6),
                      Text(
                        tarea.retroalimentacion!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (tarea.idEntrega != null) ...<Widget>[
              const SizedBox(height: 16),
              _InfoDetalle(
                icono: Icons.link_outlined,
                etiqueta: 'Entrega registrada',
                valor: tarea.idEntrega!,
              ),
            ],
            if (onEntregar != null) ...<Widget>[
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: FilledButton.icon(
                  key: const Key('tarea-entregar-button'),
                  onPressed: onEntregar,
                  style: FilledButton.styleFrom(
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  icon: const Icon(Icons.upload_file_outlined, size: 18),
                  label: Text(
                    tarea.estado == EstadoTarea.vencida
                        ? 'Entregar tarde'
                        : 'Entregar tarea',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// Chip de estado del detalle con mas presencia visual
class _EstadoDetalle extends StatelessWidget {
  final EstadoTarea estado;
  final Color color;

  const _EstadoDetalle({required this.estado, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        estado.etiqueta,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

// Fila de informacion del detalle
class _InfoDetalle extends StatelessWidget {
  final IconData icono;
  final String etiqueta;
  final String valor;

  const _InfoDetalle({
    required this.icono,
    required this.etiqueta,
    required this.valor,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color secondary = theme.brightness == Brightness.dark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(icono, size: 18, color: secondary),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                etiqueta,
                style: theme.textTheme.labelSmall?.copyWith(color: secondary),
              ),
              const SizedBox(height: 2),
              Text(
                valor,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
