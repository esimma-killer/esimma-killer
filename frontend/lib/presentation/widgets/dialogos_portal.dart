import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

// Dialogo unico de confirmacion de cierre de sesion reutilizado en todo el portal
Future<bool> confirmarCierreSesion(BuildContext context) async {
  final bool isDark = Theme.of(context).brightness == Brightness.dark;
  final Color borderColor = isDark
      ? AppColors.darkBorder
      : AppColors.lightBorder;

  final bool? confirmado = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) {
      return AlertDialog(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6),
          side: BorderSide(color: borderColor, width: 1),
        ),
        title: const Text('Cerrar sesion'),
        content: const Text(
          'Se cerrara tu sesion actual y se limpiaran los datos guardados en este dispositivo.',
        ),
        actions: <Widget>[
          TextButton(
            key: const Key('logout-cancel-button'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('logout-confirm-button'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              elevation: 0,
              backgroundColor: AppColors.statusError,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            child: const Text('Cerrar sesion'),
          ),
        ],
      );
    },
  );

  return confirmado ?? false;
}

// Aviso uniforme para acciones que aun no cuentan con un modulo disponible
Future<void> mostrarProximamente(BuildContext context, String accion) async {
  await showDialog<void>(
    context: context,
    builder: (BuildContext dialogContext) {
      return AlertDialog(
        key: const Key('proximamente-dialog'),
        title: const Text('Proximamente'),
        content: Text(
          'La opcion "$accion" estara disponible en una siguiente etapa. '
          'Mientras tanto puedes consultar Inicio, Cursos, Tareas, '
          'Inscripciones, Finanzas, Horario y Kardex en Aula Virtual.',
        ),
        actions: <Widget>[
          FilledButton(
            key: const Key('proximamente-cerrar-button'),
            onPressed: () => Navigator.of(dialogContext).pop(),
            style: FilledButton.styleFrom(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            child: const Text('Entendido'),
          ),
        ],
      );
    },
  );
}

// Aviso breve de contexto para acciones del portal que solo aplican al contenido publico
Future<void> mostrarAvisoPortal(
  BuildContext context, {
  required String titulo,
  required String mensaje,
}) async {
  await showDialog<void>(
    context: context,
    builder: (BuildContext dialogContext) {
      return AlertDialog(
        title: Text(titulo),
        content: Text(mensaje),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cerrar'),
          ),
        ],
      );
    },
  );
}
