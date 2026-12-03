import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../data/repositories/api_portal_repository.dart';
import '../../domain/entities/tarea_models.dart';
import '../../domain/entities/usuario_sesion.dart';
import '../widgets/empty_state_card.dart';

// Vista de kardex con promedio, creditos, avance e historial por periodo
class KardexView extends StatelessWidget {
  final UsuarioSesion sesion;
  final List<MateriaApiModel> materias;
  final List<InscripcionApiModel> inscripciones;
  final List<CalificacionApiModel> calificaciones;
  final String periodo;

  const KardexView({
    super.key,
    required this.sesion,
    required this.materias,
    required this.inscripciones,
    required this.calificaciones,
    required this.periodo,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;

    final List<InscripcionApiModel> miCarga = inscripciones
        .where(
          (InscripcionApiModel inscripcion) =>
              inscripcion.estaActiva &&
              CursoHelpers.esUsuarioActual(inscripcion, sesion),
        )
        .toList(growable: false);

    final List<CalificacionApiModel> calificadas = calificaciones
        .where((CalificacionApiModel item) => item.valor > 0)
        .toList(growable: false);
    final double promedio = calificadas.isEmpty
        ? 0
        : calificadas.fold<double>(
                0,
                (double total, CalificacionApiModel item) => total + item.valor,
              ) /
              calificadas.length;

    int creditosInscritos = 0;
    int creditosAprobados = 0;
    for (final InscripcionApiModel inscripcion in miCarga) {
      for (final MateriaApiModel materia in materias) {
        if (materia.clave.toUpperCase() ==
            inscripcion.materiaClave.toUpperCase()) {
          creditosInscritos += materia.creditos;
          final CalificacionApiModel? nota = _buscarCalificacion(materia.clave);
          if (nota != null && nota.aprobada) {
            creditosAprobados += materia.creditos;
          }
          break;
        }
      }
    }

    final double avance = creditosInscritos <= 0
        ? 0
        : (creditosAprobados / creditosInscritos).clamp(0.0, 1.0);

    return SingleChildScrollView(
      key: const Key('kardex-view'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Kardex',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                periodo.isEmpty
                    ? 'Historial academico del alumno'
                    : 'Historial academico del ciclo $periodo',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  final bool dosColumnas = constraints.maxWidth >= 720;
                  final Widget promedioCard = _PromedioKardexCard(
                    promedio: promedio,
                    creditosAprobados: creditosAprobados,
                    creditosInscritos: creditosInscritos,
                  );
                  final Widget avanceCard = _AvanceKardexCard(
                    avance: avance,
                    materiasCalificadas: calificadas.length,
                  );
                  if (!dosColumnas) {
                    return Column(
                      children: <Widget>[
                        promedioCard,
                        const SizedBox(height: 12),
                        avanceCard,
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(child: promedioCard),
                      const SizedBox(width: 12),
                      Expanded(child: avanceCard),
                    ],
                  );
                },
              ),
              const SizedBox(height: 22),
              Text(
                'Materias del periodo',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              if (miCarga.isEmpty)
                const EmptyStateCard(
                  key: Key('kardex-vacio'),
                  icon: Icons.school_outlined,
                  titulo: 'No tienes materias inscritas',
                  descripcion:
                      'Inscribete a una materia para comenzar a construir tu historial academico.',
                )
              else
                Column(
                  key: const Key('kardex-materias'),
                  children: miCarga
                      .map(
                        (InscripcionApiModel inscripcion) => _MateriaKardexCard(
                          inscripcion: inscripcion,
                          materia: _buscarMateria(inscripcion.materiaClave),
                          calificacion: _buscarCalificacion(
                            inscripcion.materiaClave,
                          ),
                          periodoActual: periodo,
                        ),
                      )
                      .toList(),
                ),
              if (calificadas.isNotEmpty) ...<Widget>[
                const SizedBox(height: 22),
                Text(
                  'Historial de calificaciones',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Column(
                  key: const Key('kardex-historial'),
                  children: calificadas
                      .map(
                        (CalificacionApiModel item) =>
                            _HistorialCard(calificacion: item),
                      )
                      .toList(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  MateriaApiModel? _buscarMateria(String clave) {
    for (final MateriaApiModel materia in materias) {
      if (materia.clave.toUpperCase() == clave.toUpperCase()) {
        return materia;
      }
    }
    return null;
  }

  CalificacionApiModel? _buscarCalificacion(String clave) {
    for (final CalificacionApiModel item in calificaciones) {
      if (item.materiaClave.toUpperCase() == clave.toUpperCase()) {
        return item;
      }
    }
    return null;
  }
}

// Tarjeta de promedio general
class _PromedioKardexCard extends StatelessWidget {
  final double promedio;
  final int creditosAprobados;
  final int creditosInscritos;

  const _PromedioKardexCard({
    required this.promedio,
    required this.creditosAprobados,
    required this.creditosInscritos,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color color = promedio >= 6
        ? AppColors.statusActiveFor(theme.brightness)
        : AppColors.statusErrorFor(theme.brightness);
    return Card(
      key: const Key('kardex-promedio'),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Promedio general',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              promedio == 0
                  ? 'Sin calificaciones'
                  : promedio.toStringAsFixed(1),
              style: theme.textTheme.headlineMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '$creditosAprobados de $creditosInscritos creditos aprobados',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

// Tarjeta de avance de creditos
class _AvanceKardexCard extends StatelessWidget {
  final double avance;
  final int materiasCalificadas;

  const _AvanceKardexCard({
    required this.avance,
    required this.materiasCalificadas,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    return Card(
      key: const Key('kardex-avance'),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Avance del periodo',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: avance,
              minHeight: 8,
              backgroundColor: isDark
                  ? AppColors.darkSurfaceMuted
                  : AppColors.lightSurfaceMuted,
            ),
            const SizedBox(height: 8),
            Text(
              '${(avance * 100).round()}% de creditos aprobados',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 4),
            Text(
              '$materiasCalificadas materias con calificacion registrada',
              style: theme.textTheme.bodySmall?.copyWith(
                color: isDark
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

// Fila de una materia inscrita con su estado y calificacion
class _MateriaKardexCard extends StatelessWidget {
  final InscripcionApiModel inscripcion;
  final MateriaApiModel? materia;
  final CalificacionApiModel? calificacion;
  final String periodoActual;

  const _MateriaKardexCard({
    required this.inscripcion,
    required this.materia,
    required this.calificacion,
    required this.periodoActual,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final bool calificada = calificacion != null;
    final Color color = calificada
        ? (calificacion!.aprobada
              ? AppColors.statusActiveFor(theme.brightness)
              : AppColors.statusErrorFor(theme.brightness))
        : AppColors.statusWarningFor(theme.brightness);

    return Card(
      key: ValueKey<String>('kardex-materia-${inscripcion.materiaClave}'),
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
                    inscripcion.materiaNombre,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${inscripcion.materiaClave} - '
                    '${materia?.creditos ?? 0} creditos - '
                    '${calificacion?.periodo.isNotEmpty == true ? calificacion!.periodo : (periodoActual.isEmpty ? 'Periodo actual' : periodoActual)}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: textSecondary,
                    ),
                  ),
                  if (calificacion != null &&
                      calificacion!.retroalimentacion.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 6),
                    Text(
                      calificacion!.retroalimentacion,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Text(
                  calificada ? calificacion!.valor.toStringAsFixed(1) : '--',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    calificada
                        ? (calificacion!.aprobada ? 'Aprobada' : 'Reprobada')
                        : 'En curso',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w700,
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
}

// Tarjeta del historial de calificaciones por periodo
class _HistorialCard extends StatelessWidget {
  final CalificacionApiModel calificacion;

  const _HistorialCard({required this.calificacion});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final Color color = calificacion.aprobada
        ? AppColors.statusActiveFor(theme.brightness)
        : AppColors.statusErrorFor(theme.brightness);
    return Card(
      key: ValueKey<String>(
        'kardex-historial-${calificacion.materiaClave}-${calificacion.periodo}',
      ),
      child: ListTile(
        leading: Icon(Icons.grade_outlined, color: color),
        title: Text(calificacion.materiaNombre),
        subtitle: Text(
          '${calificacion.materiaClave} - ${calificacion.periodo}',
          style: theme.textTheme.labelSmall?.copyWith(color: textSecondary),
        ),
        trailing: Text(
          calificacion.valor.toStringAsFixed(1),
          style: theme.textTheme.titleSmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}
