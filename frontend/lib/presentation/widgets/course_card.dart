import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_colors.dart';
import '../../data/repositories/api_portal_repository.dart';

// Tarjeta plana de curso con fotografia del campus UAA y paleta institucional
class CourseCard extends StatelessWidget {
  final MateriaApiModel materia;
  final VoidCallback onTap;

  const CourseCard({super.key, required this.materia, required this.onTap});

  // Calcula un indice determinista a partir de la clave para tono e imagen del campus
  int _hashClave(String clave) {
    int suma = 0;
    for (final int code in clave.codeUnits) {
      suma += code;
    }
    return suma;
  }

  // Selecciona un tono institucional sobrio determinista segun la clave de la materia
  Color _colorBandaPorClave(String clave) {
    const List<Color> paleta = <Color>[
      AppColors.primaryNavy,
      AppColors.secondaryBlue,
      AppColors.accentCrimson,
      AppColors.slateBlue,
    ];
    return paleta[_hashClave(clave) % paleta.length];
  }

  // Selecciona una fotografia institucional del campus UAA para el encabezado de la tarjeta
  String _imagenCampusPorClave(String clave) {
    const List<String> imagenes = AppConstants.campusHeroImages;
    return imagenes[(_hashClave(clave) + 2) % imagenes.length];
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color surfaceColor = isDark
        ? AppColors.darkSurface
        : AppColors.lightSurface;
    final Color mutedSurface = isDark
        ? AppColors.darkSurfaceMuted
        : AppColors.lightSurfaceMuted;
    final Color borderColor = isDark
        ? AppColors.darkBorder
        : AppColors.lightBorder;
    final Color textPrimary = isDark
        ? AppColors.darkTextPrimary
        : AppColors.lightTextPrimary;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final Color bandaColor = _colorBandaPorClave(materia.clave);
    final Color estadoCupoColor = materia.tieneCupoDisponible
        ? AppColors.statusActive
        : AppColors.statusError;

    return Material(
      color: surfaceColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: BorderSide(color: borderColor, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('course-card-${materia.clave}'),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SizedBox(
              height: 112,
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  Image.asset(
                    _imagenCampusPorClave(materia.clave),
                    fit: BoxFit.cover,
                    errorBuilder:
                        (
                          BuildContext context,
                          Object error,
                          StackTrace? stackTrace,
                        ) => Container(color: bandaColor),
                  ),
                  Container(color: bandaColor.withValues(alpha: 0.78)),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: bandaColor == AppColors.accentCrimson
                                    ? AppColors.primaryNavy
                                    : AppColors.accentCrimson,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                materia.clave,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                materia.campusNombre,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: Colors.white.withValues(alpha: 0.92),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const Icon(
                              Icons.arrow_forward,
                              size: 16,
                              color: Colors.white,
                            ),
                          ],
                        ),
                        Text(
                          materia.nombre,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            height: 1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Wrap(
                    spacing: 12,
                    runSpacing: 6,
                    children: <Widget>[
                      _MetaChip(
                        icon: Icons.school_outlined,
                        label: '${materia.creditos} creditos',
                        color: textSecondary,
                      ),
                      if (materia.periodoSemestral.isNotEmpty)
                        _MetaChip(
                          icon: Icons.calendar_today_outlined,
                          label: 'Periodo ${materia.periodoSemestral}',
                          color: textSecondary,
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          materia.tieneCupoDisponible
                              ? 'Cupo disponible'
                              : 'Cupo agotado',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: estadoCupoColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${materia.lugaresDisponibles} de ${materia.cupoMaximo}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: materia.porcentajeDisponibilidad,
                      minHeight: 6,
                      backgroundColor: mutedSurface,
                      color: estadoCupoColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Etiqueta compacta de metadato academico con icono y texto sin desbordar
class _MetaChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _MetaChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color),
        ),
      ],
    );
  }
}
