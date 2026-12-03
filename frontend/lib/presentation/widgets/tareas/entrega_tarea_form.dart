import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../domain/entities/tarea_models.dart';
import '../../../domain/exceptions/tareas_exception.dart';
import 'tareas_visuals.dart';

// Formulario de entrega de una tarea con confirmacion y hash de integridad
class EntregaTareaForm extends StatefulWidget {
  final TareaApiModel tarea;
  final Future<EntregaApiModel> Function(String archivoUrl, String contenido)
  onEntregar;
  final ValueChanged<EntregaApiModel> onExito;
  final VoidCallback? onCerrar;

  const EntregaTareaForm({
    super.key,
    required this.tarea,
    required this.onEntregar,
    required this.onExito,
    this.onCerrar,
  });

  @override
  State<EntregaTareaForm> createState() => _EntregaTareaFormState();
}

class _EntregaTareaFormState extends State<EntregaTareaForm> {
  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _contenidoController = TextEditingController();

  bool _cargando = false;
  String _error = '';
  EntregaApiModel? _entrega;

  @override
  void dispose() {
    _urlController.dispose();
    _contenidoController.dispose();
    super.dispose();
  }

  // Envia la entrega y muestra el hash devuelto por el repositorio
  Future<void> _enviar() async {
    if (_cargando || _entrega != null) {
      return;
    }

    final String url = _urlController.text.trim();
    final String contenido = _contenidoController.text.trim();
    if (url.isEmpty && contenido.isEmpty) {
      setState(() {
        _error = 'Agrega una URL o el contenido de la entrega.';
      });
      return;
    }

    setState(() {
      _cargando = true;
      _error = '';
    });

    try {
      final EntregaApiModel entrega = await widget.onEntregar(url, contenido);
      if (!mounted) {
        return;
      }
      setState(() {
        _cargando = false;
        _entrega = entrega;
      });
      widget.onExito(entrega);
    } on TareasException catch (excepcion) {
      if (!mounted) {
        return;
      }
      setState(() {
        _cargando = false;
        _error = excepcion.message;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _cargando = false;
        _error = 'No fue posible registrar la entrega. Intenta nuevamente.';
      });
    }
  }

  // Cierra el formulario desde el boton o desde el padre
  void _cerrar() {
    if (widget.onCerrar != null) {
      widget.onCerrar!();
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;

    return Card(
      key: const Key('entrega-tarea-form'),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: _entrega == null
            ? _construirFormulario(context, theme, isDark)
            : _construirConfirmacion(theme),
      ),
    );
  }

  // Formulario editable de URL y contenido
  Widget _construirFormulario(
    BuildContext context,
    ThemeData theme,
    bool isDark,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Icon(
              Icons.upload_file_outlined,
              color: theme.colorScheme.primary,
              size: 22,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Entregar tarea',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          widget.tarea.titulo,
          style: theme.textTheme.bodySmall?.copyWith(
            color: isDark
                ? AppColors.darkTextSecondary
                : AppColors.lightTextSecondary,
          ),
        ),
        const SizedBox(height: 18),
        TextField(
          key: const Key('entrega-url-field'),
          controller: _urlController,
          enabled: !_cargando,
          keyboardType: TextInputType.url,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.next,
          decoration: decoracionCampoTareas(
            context,
            'URL del archivo (opcional)',
            hint: 'https://...',
            icono: Icons.link_outlined,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('entrega-contenido-field'),
          controller: _contenidoController,
          enabled: !_cargando,
          minLines: 4,
          maxLines: 6,
          textInputAction: TextInputAction.newline,
          decoration: decoracionCampoTareas(
            context,
            'Contenido o comentario',
            etiquetaArriba: true,
            hint: 'Escribe el contenido de tu entrega',
            icono: Icons.notes_outlined,
          ),
        ),
        if (_error.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          Text(
            _error,
            key: const Key('entrega-error-text'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.statusError,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          height: 44,
          child: FilledButton(
            key: const Key('entrega-submit-button'),
            onPressed: _cargando ? null : _enviar,
            style: FilledButton.styleFrom(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            child: _cargando
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text(
                    'Registrar entrega',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            key: const Key('entrega-cancel-button'),
            onPressed: _cargando ? null : _cerrar,
            child: const Text('Cancelar'),
          ),
        ),
      ],
    );
  }

  // Confirmacion posterior con el hash de la entrega
  Widget _construirConfirmacion(ThemeData theme) {
    final EntregaApiModel entrega = _entrega!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Icon(
          Icons.check_circle_outline,
          color: AppColors.statusActive,
          size: 32,
        ),
        const SizedBox(height: 10),
        Text(
          'Entrega registrada',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Tu entrega quedo guardada con el siguiente identificador de integridad.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.brightness == Brightness.dark
                ? AppColors.darkTextSecondary
                : AppColors.lightTextSecondary,
          ),
        ),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: theme.brightness == Brightness.dark
                ? AppColors.darkSurfaceMuted
                : AppColors.lightSurfaceMuted,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: theme.brightness == Brightness.dark
                  ? AppColors.darkBorder
                  : AppColors.lightBorder,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'ID de entrega',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              SelectableText(
                entrega.idEntrega,
                key: const Key('entrega-id-text'),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Hash de integridad',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              SelectableText(
                entrega.hashSha256,
                key: const Key('entrega-hash-text'),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          height: 44,
          child: FilledButton(
            key: const Key('entrega-cerrar-button'),
            onPressed: _cerrar,
            style: FilledButton.styleFrom(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            child: const Text('Cerrar'),
          ),
        ),
      ],
    );
  }
}
