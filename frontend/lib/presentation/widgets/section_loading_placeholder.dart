import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

// Marcador plano de carga inicial adaptable a movil, tablet y escritorio
class SectionLoadingPlaceholder extends StatelessWidget {
  final int itemCount;
  final String mensaje;

  const SectionLoadingPlaceholder({
    super.key,
    this.itemCount = 3,
    this.mensaje = 'Cargando informacion institucional...',
  });

  // Construye una tarjeta plana simulando bloques de contenido sin animaciones largas
  Widget _buildSkeletonCard(BuildContext context, Color muted, Color border) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: BorderSide(color: border, width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              height: 12,
              width: 88,
              decoration: BoxDecoration(
                color: muted,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 12),
            Container(
              height: 16,
              width: double.infinity,
              decoration: BoxDecoration(
                color: muted,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              height: 12,
              width: 160,
              decoration: BoxDecoration(
                color: muted,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 14),
            Container(
              height: 6,
              width: double.infinity,
              decoration: BoxDecoration(
                color: muted,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color muted = isDark
        ? AppColors.darkSurfaceMuted
        : AppColors.lightSurfaceMuted;
    final Color border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final int columns = constraints.maxWidth >= 980
            ? 3
            : (constraints.maxWidth >= 620 ? 2 : 1);
        final int total = itemCount < 1 ? 1 : itemCount;
        final List<Widget> rows = <Widget>[];

        for (int i = 0; i < total; i += columns) {
          final List<Widget> rowChildren = <Widget>[];
          for (int col = 0; col < columns; col++) {
            final int index = i + col;
            if (col > 0) {
              rowChildren.add(const SizedBox(width: 16));
            }
            if (index < total) {
              rowChildren.add(
                Expanded(child: _buildSkeletonCard(context, muted, border)),
              );
            } else {
              rowChildren.add(const Expanded(child: SizedBox.shrink()));
            }
          }
          if (i > 0) {
            rows.add(const SizedBox(height: 16));
          }
          rows.add(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: rowChildren,
            ),
          );
        }

        return Column(
          key: const Key('section-loading-placeholder'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.sync_outlined, size: 16, color: textSecondary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    mensaje,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ...rows,
          ],
        );
      },
    );
  }
}
