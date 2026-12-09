import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

// Abre un enlace institucional en el navegador externo y ofrece copiarlo si falla
Future<void> abrirEnlaceExterno(BuildContext context, String url) async {
  bool abierto = false;
  try {
    abierto = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
  } catch (_) {
    abierto = false;
  }

  if (abierto || !context.mounted) {
    return;
  }

  await showDialog<void>(
    context: context,
    builder: (BuildContext dialogContext) {
      return AlertDialog(
        title: const Text('Abrir enlace institucional'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'No fue posible abrir el navegador. Puedes copiar la direccion:',
            ),
            const SizedBox(height: 12),
            SelectableText(
              url,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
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
