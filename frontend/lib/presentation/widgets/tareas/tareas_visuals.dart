import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../domain/entities/tarea_models.dart';

// Color discreto asociado al estado visual de una tarea
Color colorEstadoTarea(EstadoTarea estado) {
  switch (estado) {
    case EstadoTarea.pendiente:
      return AppColors.statusWarning;
    case EstadoTarea.entregada:
      return AppColors.secondaryBlue;
    case EstadoTarea.calificada:
      return AppColors.statusActive;
    case EstadoTarea.vencida:
      return AppColors.statusError;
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
