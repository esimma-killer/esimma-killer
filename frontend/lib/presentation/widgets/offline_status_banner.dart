import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

// Banner plano y sobrio que indica modo fuera de linea con datos en cache
class OfflineStatusBanner extends StatelessWidget {
  final ValueListenable<bool> modoOfflineListenable;
  final VoidCallback onReintentar;

  const OfflineStatusBanner({
    super.key,
    required this.modoOfflineListenable,
    required this.onReintentar,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: modoOfflineListenable,
      builder: (BuildContext context, bool offline, Widget? child) {
        if (!offline) {
          return const SizedBox.shrink();
        }

        final bool isDark = Theme.of(context).brightness == Brightness.dark;
        final Color bgColor = isDark
            ? AppColors.darkSurfaceMuted
            : AppColors.topStripBackground;
        final Color borderColor = isDark
            ? AppColors.darkBorder
            : AppColors.lightBorder;
        final Color textColor = isDark
            ? AppColors.darkTextPrimary
            : AppColors.primaryNavy;

        return Material(
          color: bgColor,
          child: Container(
            key: const Key('offline-status-banner'),
            width: double.infinity,
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: borderColor, width: 1)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SafeArea(
              bottom: false,
              child: Row(
                children: <Widget>[
                  const Icon(
                    Icons.cloud_off_outlined,
                    size: 18,
                    color: AppColors.statusWarning,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Modo fuera de linea · Mostrando datos guardados en cache',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: textColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    key: const Key('offline-retry-button'),
                    onPressed: onReintentar,
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      side: BorderSide(color: borderColor),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    child: const Text('Reintentar'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
