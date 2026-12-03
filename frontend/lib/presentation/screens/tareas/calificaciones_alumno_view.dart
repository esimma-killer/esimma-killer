import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../domain/entities/tarea_models.dart';
import '../../widgets/tareas/tareas_empty_state.dart';

// Vista de calificaciones y promedio del alumno
class CalificacionesAlumnoView extends StatelessWidget {
  final List<CalificacionApiModel> calificaciones;
  final VoidCallback? onActualizar;

  const CalificacionesAlumnoView({
    super.key,
    required this.calificaciones,
    this.onActualizar,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ResumenCalificaciones resumen = ResumenCalificaciones(calificaciones);

    if (calificaciones.isEmpty) {
      return TareasEmptyState(
        key: const Key('calificaciones-vacio'),
        icono: Icons.grade_outlined,
        titulo: 'Aun no tienes calificaciones',
        mensaje:
            'Cuando el docente evalue una tarea aparecera en este historial.',
        accionTexto: 'Actualizar',
        onAccion: onActualizar,
      );
    }

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool dosColumnas = constraints.maxWidth >= 900;
        final double anchoTarjeta = dosColumnas
            ? (constraints.maxWidth - 12) / 2
            : constraints.maxWidth;

        final List<Widget> tarjetas = calificaciones
            .map(
              (CalificacionApiModel item) => SizedBox(
                width: anchoTarjeta,
                child: _CalificacionCard(calificacion: item),
              ),
            )
            .toList(growable: false);

        return ListView(
          key: const Key('calificaciones-alumno-view'),
          padding: EdgeInsets.zero,
          children: <Widget>[
            _PromedioCard(
              promedio: resumen.promedio,
              aprobadas: resumen.aprobadas,
              total: calificaciones.length,
              theme: theme,
            ),
            const SizedBox(height: 16),
            if (dosColumnas)
              Wrap(spacing: 12, runSpacing: 12, children: tarjetas)
            else
              Column(
                children: <Widget>[
                  for (int i = 0; i < tarjetas.length; i++) ...<Widget>[
                    if (i > 0) const SizedBox(height: 12),
                    tarjetas[i],
                  ],
                ],
              ),
          ],
        );
      },
    );
  }
}

// Tarjeta de promedio general
class _PromedioCard extends StatelessWidget {
  final double promedio;
  final int aprobadas;
  final int total;
  final ThemeData theme;

  const _PromedioCard({
    required this.promedio,
    required this.aprobadas,
    required this.total,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    final bool isDark = theme.brightness == Brightness.dark;
    final Color color = promedio >= 6
        ? AppColors.statusActiveFor(theme.brightness)
        : AppColors.statusErrorFor(theme.brightness);

    return Card(
      key: const Key('promedio-alumno'),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Promedio general',
              style: theme.textTheme.labelLarge?.copyWith(
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${promedio.toStringAsFixed(1)} / 10',
              style: theme.textTheme.headlineMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (promedio / 10).clamp(0, 1),
                minHeight: 8,
                color: color,
                backgroundColor: isDark
                    ? AppColors.darkSurfaceMuted
                    : AppColors.lightSurfaceMuted,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '$aprobadas de $total materias aprobadas',
              style: theme.textTheme.bodySmall?.copyWith(
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Tarjeta de una materia calificada
class _CalificacionCard extends StatelessWidget {
  final CalificacionApiModel calificacion;

  const _CalificacionCard({required this.calificacion});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color color = calificacion.aprobada
        ? AppColors.statusActiveFor(theme.brightness)
        : AppColors.statusErrorFor(theme.brightness);
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;

    return Card(
      key: ValueKey<String>('calificacion-card-${calificacion.materiaClave}'),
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
                        calificacion.materiaNombre,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${calificacion.materiaClave} - ${calificacion.periodo}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  calificacion.valor.toStringAsFixed(1),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (calificacion.valor / 10).clamp(0, 1),
                minHeight: 6,
                color: color,
                backgroundColor: isDark
                    ? AppColors.darkSurfaceMuted
                    : AppColors.lightSurfaceMuted,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                calificacion.aprobada ? 'Aprobada' : 'Reprobada',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (calificacion.retroalimentacion.trim().isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              Text(
                calificacion.retroalimentacion,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: textSecondary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
