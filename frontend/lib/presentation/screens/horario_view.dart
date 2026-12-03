import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../data/repositories/api_portal_repository.dart';
import '../../data/repositories/horario_repository.dart';
import '../../domain/entities/usuario_sesion.dart';
import '../widgets/empty_state_card.dart';

// Vista semanal del horario de referencia del alumno o docente
class HorarioView extends StatelessWidget {
  final UsuarioSesion sesion;
  final List<MateriaApiModel> materias;
  final String periodo;
  final List<BloqueHorario>? bloquesApi;

  const HorarioView({
    super.key,
    required this.sesion,
    required this.materias,
    required this.periodo,
    this.bloquesApi,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final List<BloqueHorario> bloques =
        bloquesApi?.isNotEmpty == true
        ? bloquesApi!
        : HorarioRepository.obtenerHorario(materias: materias, sesion: sesion);

    return SingleChildScrollView(
      key: const Key('horario-view'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1520),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Mi horario',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                periodo.isEmpty
                    ? 'Horario semanal del periodo'
                    : 'Horario semanal del ciclo $periodo',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 16),
              if (bloques.isEmpty)
                const EmptyStateCard(
                  key: Key('horario-vacio'),
                  icon: Icons.schedule_outlined,
                  titulo: 'No hay horario registrado',
                  descripcion:
                      'Cuando existan materias inscritas para tu campus, apareceran en tu horario semanal.',
                )
              else ...<Widget>[
                _buildLeyenda(context, bloques.length),
                const SizedBox(height: 14),
                LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints constraints) {
                    final bool columnas = constraints.maxWidth >= 1100;
                    if (!columnas) {
                      return Column(
                        children: <Widget>[
                          for (final DiaHorario dia in DiaHorario.values)
                            _buildDiaMovil(context, dia, bloques),
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        for (int i = 0; i < DiaHorario.values.length; i++)
                          Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(
                                right: i == DiaHorario.values.length - 1
                                    ? 0
                                    : 8,
                              ),
                              child: _buildColumnaDia(
                                context,
                                DiaHorario.values[i],
                                bloques,
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.darkSurfaceMuted
                        : AppColors.topStripBackground,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Icon(Icons.info_outline, size: 18, color: textSecondary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Horario de referencia del periodo. La coordinacion academica confirmara aulas y docentes antes del inicio de clases.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // Leyenda con el dia actual resaltado
  Widget _buildLeyenda(BuildContext context, int totalClases) {
    final ThemeData theme = Theme.of(context);
    final int hoy = DateTime.now().weekday;
    final String nombreHoy = hoy >= 1 && hoy <= 5
        ? DiaHorario.values[hoy - 1].etiqueta
        : 'Fin de semana';
    return Wrap(
      spacing: 10,
      runSpacing: 6,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.accentCrimson.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            'Hoy: $nombreHoy',
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppColors.accentCrimson,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Text(
          '$totalClases clases en la semana',
          style: theme.textTheme.labelSmall,
        ),
      ],
    );
  }

  // Tarjeta de un bloque horario
  Widget _buildBloque(BuildContext context, BloqueHorario bloque) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurfaceMuted : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                Icons.schedule_outlined,
                size: 15,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Text(
                bloque.rangoHorario,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            bloque.materiaNombre,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            bloque.materiaClave,
            style: theme.textTheme.labelSmall?.copyWith(color: textSecondary),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            children: <Widget>[
              _buildDato(theme, Icons.meeting_room_outlined, bloque.aula),
              _buildDato(theme, Icons.person_outline, bloque.docente),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDato(ThemeData theme, IconData icono, String texto) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(icono, size: 13, color: theme.colorScheme.primary),
        const SizedBox(width: 4),
        Text(
          texto,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.brightness == Brightness.dark
                ? AppColors.darkTextSecondary
                : AppColors.lightTextSecondary,
          ),
        ),
      ],
    );
  }

  // Columna de escritorio por dia
  Widget _buildColumnaDia(
    BuildContext context,
    DiaHorario dia,
    List<BloqueHorario> bloques,
  ) {
    final ThemeData theme = Theme.of(context);
    final bool esHoy = DateTime.now().weekday == dia.index + 1;
    final List<BloqueHorario> delDia =
        bloques.where((BloqueHorario bloque) => bloque.dia == dia).toList()
          ..sort(
            (BloqueHorario a, BloqueHorario b) =>
                a.horaInicio.compareTo(b.horaInicio),
          );

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: esHoy
            ? AppColors.accentCrimson.withValues(alpha: 0.05)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: esHoy
              ? AppColors.accentCrimson.withValues(alpha: 0.35)
              : (theme.brightness == Brightness.dark
                    ? AppColors.darkBorder
                    : AppColors.lightBorder),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            dia.etiqueta.toUpperCase(),
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: esHoy ? AppColors.accentCrimson : null,
            ),
          ),
          const SizedBox(height: 8),
          if (delDia.isEmpty)
            Text(
              'Sin clases',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.brightness == Brightness.dark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
              ),
            )
          else
            for (final BloqueHorario bloque in delDia)
              _buildBloque(context, bloque),
        ],
      ),
    );
  }

  // Lista agrupada por dia para movil y tablet
  Widget _buildDiaMovil(
    BuildContext context,
    DiaHorario dia,
    List<BloqueHorario> bloques,
  ) {
    final ThemeData theme = Theme.of(context);
    final List<BloqueHorario> delDia =
        bloques.where((BloqueHorario bloque) => bloque.dia == dia).toList()
          ..sort(
            (BloqueHorario a, BloqueHorario b) =>
                a.horaInicio.compareTo(b.horaInicio),
          );
    if (delDia.isEmpty) {
      return const SizedBox.shrink();
    }
    final bool esHoy = DateTime.now().weekday == dia.index + 1;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            dia.etiqueta.toUpperCase(),
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: esHoy ? AppColors.accentCrimson : null,
            ),
          ),
          const SizedBox(height: 6),
          for (final BloqueHorario bloque in delDia)
            _buildBloque(context, bloque),
        ],
      ),
    );
  }
}
