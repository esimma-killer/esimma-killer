import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../domain/entities/tarea_models.dart';

// Color discreto asociado al estado visual de una tarea
Color colorEstadoTarea(
  EstadoTarea estado, {
  Brightness brightness = Brightness.light,
}) {
  switch (estado) {
    case EstadoTarea.pendiente:
      return AppColors.statusWarningFor(brightness);
    case EstadoTarea.entregada:
      return AppColors.secondaryBlue;
    case EstadoTarea.calificada:
      return AppColors.statusActiveFor(brightness);
    case EstadoTarea.vencida:
      return AppColors.statusErrorFor(brightness);
  }
}

// Icono sobrio asociado al estado visual de una tarea
IconData iconoEstadoTarea(EstadoTarea estado) {
  switch (estado) {
    case EstadoTarea.pendiente:
      return Icons.assignment_outlined;
    case EstadoTarea.entregada:
      return Icons.upload_file_outlined;
    case EstadoTarea.calificada:
      return Icons.verified_outlined;
    case EstadoTarea.vencida:
      return Icons.event_busy_outlined;
  }
}

// Formatea fecha y hora sin dependencias externas
String formatearFechaTarea(DateTime fecha) {
  final DateTime local = fecha.toLocal();
  final String dia = local.day.toString().padLeft(2, '0');
  final String mes = local.month.toString().padLeft(2, '0');
  final String hora = local.hour.toString().padLeft(2, '0');
  final String minuto = local.minute.toString().padLeft(2, '0');
  return '$dia/$mes/${local.year} $hora:$minuto';
}

// Genera campos planos consistentes con el login y el resto de la app
InputDecoration decoracionCampoTareas(
  BuildContext context,
  String etiqueta, {
  String? hint,
  IconData? icono,
  bool etiquetaArriba = false,
}) {
  final ThemeData theme = Theme.of(context);
  final bool isDark = theme.brightness == Brightness.dark;
  final Color borde = isDark ? AppColors.darkBorder : AppColors.lightBorder;
  final Color fondo = isDark
      ? AppColors.darkSurfaceMuted
      : AppColors.lightSurfaceMuted;

  OutlineInputBorder bordeCon(Color color, {double width = 1}) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(6),
      borderSide: BorderSide(color: color, width: width),
    );
  }

  return InputDecoration(
    labelText: etiqueta,
    hintText: hint,
    alignLabelWithHint: etiquetaArriba,
    prefixIcon: icono == null ? null : Icon(icono),
    filled: true,
    fillColor: fondo,
    border: bordeCon(borde),
    enabledBorder: bordeCon(borde),
    focusedBorder: bordeCon(theme.colorScheme.primary, width: 1.5),
  );
}
