import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../data/repositories/api_portal_repository.dart';
import '../../domain/entities/usuario_sesion.dart';
import '../widgets/course_participants_list.dart';

// Pantalla de detalle academico de una materia y sus participantes
class CourseDetailScreen extends StatelessWidget {
  final MateriaApiModel materia;
  final List<InscripcionApiModel> participantes;
  final UsuarioSesion sesion;
  final bool desdeCache;

  const CourseDetailScreen({
    super.key,
    required this.materia,
    required this.participantes,
    required this.sesion,
    this.desdeCache = false,
  });

  // Construye la tarjeta principal con metadatos academicos, cupo y prerrequisitos
  Widget _buildInfoAcademica(BuildContext context) {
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
    final Color estadoCupoColor = materia.tieneCupoDisponible
        ? AppColors.statusActive
        : AppColors.statusError;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: BorderSide(color: borderColor, width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.secondaryBlue
                        : AppColors.primaryNavy,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    materia.clave,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.accentCrimson.withValues(
                      alpha: isDark ? 0.24 : 0.12,
                    ),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '${materia.campusNombre} - Shard ${materia.idCampus}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: isDark
                          ? AppColors.darkTextPrimary
                          : AppColors.accentCrimson,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (desdeCache)
                  Container(
                    key: const Key('course-detail-cache-chip'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.statusWarning.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: AppColors.statusWarning,
                        width: 1,
                      ),
                    ),
                    child: const Text(
                      'Datos en cache',
                      style: TextStyle(
                        color: AppColors.statusWarning,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              materia.nombre,
              key: const Key('course-detail-title'),
              style: theme.textTheme.headlineSmall?.copyWith(
                color: textPrimary,
                fontWeight: FontWeight.w800,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 20),
            Divider(height: 1, color: borderColor),
            const SizedBox(height: 16),
            Text(
              'Informacion academica',
              style: theme.textTheme.titleSmall?.copyWith(
                color: textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (BuildContext context, BoxConstraints box) {
                final bool dosColumnas = box.maxWidth >= 460;
                final List<Widget> datos = <Widget>[
                  _DetailDatum(
                    etiqueta: 'Creditos',
                    valor: '${materia.creditos}',
                  ),
                  _DetailDatum(
                    etiqueta: 'Periodo semestral',
                    valor: materia.periodoSemestral.isNotEmpty
                        ? materia.periodoSemestral
                        : 'No especificado',
                  ),
                  _DetailDatum(etiqueta: 'Campus', valor: materia.campusNombre),
                  _DetailDatum(
                    etiqueta: 'Disponibilidad',
                    valor: materia.tieneCupoDisponible
                        ? 'Con cupo disponible'
                        : 'Sin cupo disponible',
                    valorColor: estadoCupoColor,
                  ),
                ];

                if (!dosColumnas) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (int i = 0; i < datos.length; i++) ...<Widget>[
                        if (i > 0) const SizedBox(height: 10),
                        datos[i],
                      ],
                    ],
                  );
                }

                return Column(
                  children: <Widget>[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(child: datos[0]),
                        const SizedBox(width: 12),
                        Expanded(child: datos[1]),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(child: datos[2]),
                        const SizedBox(width: 12),
                        Expanded(child: datos[3]),
                      ],
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 20),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: mutedSurface,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: borderColor, width: 1),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'Capacidad del grupo',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: textPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${materia.lugaresDisponibles} libres / ${materia.cupoMaximo} total',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: estadoCupoColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: materia.porcentajeDisponibilidad,
                      minHeight: 8,
                      backgroundColor: borderColor.withValues(alpha: 0.45),
                      color: estadoCupoColor,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Inscritos actuales: ${materia.cupoActual} de ${materia.cupoMaximo}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Prerrequisitos',
              style: theme.textTheme.titleSmall?.copyWith(
                color: textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            if (materia.prerrequisitos.isEmpty)
              Text(
                'Sin prerrequisitos registrados para esta materia.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: textSecondary,
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: materia.prerrequisitos
                    .map(
                      (String pre) => Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: mutedSurface,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: borderColor, width: 1),
                        ),
                        child: Text(
                          pre,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color borderColor = isDark
        ? AppColors.darkBorder
        : AppColors.lightBorder;
    final Color headerBg = isDark
        ? AppColors.darkSurface
        : AppColors.primaryNavy;
    final Color headerFg = isDark ? AppColors.darkTextPrimary : Colors.white;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: headerBg,
        foregroundColor: headerFg,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          'Detalle de materia · ${materia.clave}',
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleMedium?.copyWith(
            color: headerFg,
            fontWeight: FontWeight.w700,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(
            height: 1,
            color: isDark ? borderColor : AppColors.darkNavyFooter,
          ),
        ),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double width = constraints.maxWidth;
            final bool isDesktop = width >= 1024;
            final double horizontalPadding = width < 700
                ? 16
                : (width < 1024 ? 24 : 32);

            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: 20,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1520),
                  child: isDesktop
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Expanded(
                              flex: 6,
                              child: _buildInfoAcademica(context),
                            ),
                            const SizedBox(width: 24),
                            Expanded(
                              flex: 5,
                              child: CourseParticipantsList(
                                participantes: participantes,
                                sesion: sesion,
                              ),
                            ),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            _buildInfoAcademica(context),
                            const SizedBox(height: 16),
                            CourseParticipantsList(
                              participantes: participantes,
                              sesion: sesion,
                            ),
                          ],
                        ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

// Bloque plano etiqueta-valor para los metadatos de la materia
class _DetailDatum extends StatelessWidget {
  final String etiqueta;
  final String valor;
  final Color? valorColor;

  const _DetailDatum({
    required this.etiqueta,
    required this.valor,
    this.valorColor,
  });

  @override
  Widget build(BuildContext context) {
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

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: mutedSurface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: borderColor, width: 1),
      ),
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
          const SizedBox(height: 4),
          Text(
            valor,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: valorColor ?? textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
