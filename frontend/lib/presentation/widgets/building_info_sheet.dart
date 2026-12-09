import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../domain/entities/portal_models.dart';

// Ficha de informacion de un edificio del campus, legible en pantallas pequenas
class BuildingInfoSheet extends StatelessWidget {
  final EdificioMapaUaa edificio;
  final VoidCallback? onCerrar;

  const BuildingInfoSheet({super.key, required this.edificio, this.onCerrar});

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color primario = isDark
        ? AppColors.darkTextPrimary
        : AppColors.lightTextPrimary;
    final Color secundario = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final Color borde = isDark ? AppColors.darkBorder : AppColors.lightBorder;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.primaryNavy,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                edificio.codigo,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                edificio.nombre,
                style: TextStyle(
                  fontSize: 17,
                  height: 1.2,
                  fontWeight: FontWeight.w800,
                  color: primario,
                ),
              ),
            ),
            if (onCerrar != null)
              IconButton(
                tooltip: 'Cerrar informacion',
                visualDensity: VisualDensity.compact,
                onPressed: onCerrar,
                icon: const Icon(Icons.close, size: 20),
              ),
          ],
        ),
        if (edificio.zona.trim().isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(Icons.place_outlined, size: 16, color: secundario),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  edificio.zona,
                  style: TextStyle(fontSize: 12.5, color: secundario),
                ),
              ),
            ],
          ),
        ],
        Divider(height: 24, color: borde),
        if (edificio.tramitesServicios.trim().isNotEmpty)
          _SeccionInfo(
            icono: Icons.info_outline,
            titulo: 'Tramites y servicios',
            valor: edificio.tramitesServicios,
            colorTitulo: primario,
            colorValor: secundario,
          ),
        if (edificio.salonesReferencia.trim().isNotEmpty)
          _SeccionInfo(
            icono: Icons.meeting_room_outlined,
            titulo: 'Referencia',
            valor: edificio.salonesReferencia,
            colorTitulo: primario,
            colorValor: secundario,
          ),
      ],
    );
  }
}

// Bloque de informacion con titulo e icono reutilizado por la ficha del edificio
class _SeccionInfo extends StatelessWidget {
  final IconData icono;
  final String titulo;
  final String valor;
  final Color colorTitulo;
  final Color colorValor;

  const _SeccionInfo({
    required this.icono,
    required this.titulo,
    required this.valor,
    required this.colorTitulo,
    required this.colorValor,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(icono, size: 18, color: AppColors.secondaryBlue),
              const SizedBox(width: 8),
              Text(
                titulo,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: colorTitulo,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            valor,
            style: TextStyle(fontSize: 13, height: 1.35, color: colorValor),
          ),
        ],
      ),
    );
  }
}
