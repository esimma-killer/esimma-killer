import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../domain/entities/tarea_models.dart';
import '../../../domain/exceptions/tareas_exception.dart';
import 'tareas_visuals.dart';

// Formulario docente para calificar una entrega con retroalimentacion
class CalificarEntregaForm extends StatefulWidget {
  final TareaApiModel tarea;
  final EntregaApiModel entrega;
  final Future<TareaApiModel> Function(double nota, String retroalimentacion)
  onCalificar;
  final ValueChanged<TareaApiModel> onCalificada;

  const CalificarEntregaForm({
    super.key,
    required this.tarea,
    required this.entrega,
    required this.onCalificar,
    required this.onCalificada,
  });

  @override
  State<CalificarEntregaForm> createState() => _CalificarEntregaFormState();
}

class _CalificarEntregaFormState extends State<CalificarEntregaForm> {
  final TextEditingController _notaController = TextEditingController();
  final TextEditingController _feedbackController = TextEditingController();

  bool _cargando = false;
  String _error = '';
  TareaApiModel? _calificada;

  @override
  void initState() {
    super.initState();
    final double? nota = widget.tarea.calificacion;
    if (nota != null) {
      _notaController.text = nota.toStringAsFixed(1);
    }
    if (widget.tarea.retroalimentacion != null) {
      _feedbackController.text = widget.tarea.retroalimentacion!;
    }
  }

  @override
  void dispose() {
    _notaController.dispose();
    _feedbackController.dispose();
    super.dispose();
  }

  // Valida y registra la calificacion de la entrega
  Future<void> _calificar() async {
    if (_cargando || _calificada != null) {
      return;
    }
    final double? nota = double.tryParse(_notaController.text.trim());
    if (nota == null || nota < 0 || nota > 10) {
      setState(() {
        _error = 'La calificacion debe ser un numero entre 0 y 10.';
      });
      return;
    }

    setState(() {
      _cargando = true;
      _error = '';
    });

    try {
      final TareaApiModel tarea = await widget.onCalificar(
        nota,
        _feedbackController.text.trim(),
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _cargando = false;
        _calificada = tarea;
      });
      widget.onCalificada(tarea);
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
        _error = 'No fue posible guardar la calificacion.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Card(
      key: const Key('calificar-entrega-form'),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: _calificada == null
            ? _construirFormulario(theme)
            : _construirConfirmacion(theme),
      ),
    );
  }

  // Formulario con datos de la entrega y campos de evaluacion
  Widget _construirFormulario(ThemeData theme) {
    final bool isDark = theme.brightness == Brightness.dark;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final Color puntualidadColor =
        widget.entrega.estadoPuntualidad == EstadoPuntualidad.aTiempo
        ? AppColors.statusActiveFor(theme.brightness)
        : AppColors.statusErrorFor(theme.brightness);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Icon(
              Icons.rate_review_outlined,
              color: theme.colorScheme.primary,
              size: 22,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Calificar entrega',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          widget.tarea.titulo,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${widget.tarea.materiaClave} - ${widget.tarea.materiaNombre}',
          style: theme.textTheme.bodySmall?.copyWith(color: textSecondary),
        ),
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            Icon(Icons.person_outline, size: 16, color: textSecondary),
            const SizedBox(width: 6),
            Text(
              'Alumno: ${widget.entrega.alumnoMatricula}',
              style: theme.textTheme.bodySmall?.copyWith(color: textSecondary),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: <Widget>[
            Icon(Icons.schedule_outlined, size: 16, color: textSecondary),
            const SizedBox(width: 6),
            Text(
              formatearFechaTarea(widget.entrega.fechaEntrega),
              style: theme.textTheme.bodySmall?.copyWith(color: textSecondary),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: puntualidadColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                widget.entrega.estadoPuntualidad.etiqueta,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: puntualidadColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        TextField(
          key: const Key('calificar-nota-field'),
          controller: _notaController,
          enabled: !_cargando,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: decoracionCampoTareas(
            context,
            'Calificacion (0-10)',
            hint: 'Ej. 9.5',
            icono: Icons.grade_outlined,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('calificar-feedback-field'),
          controller: _feedbackController,
          enabled: !_cargando,
          minLines: 3,
          maxLines: 5,
          decoration: decoracionCampoTareas(
            context,
            'Retroalimentacion',
            etiquetaArriba: true,
            icono: Icons.chat_outlined,
          ),
        ),
        if (_error.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          Text(
            _error,
            key: const Key('calificar-error-text'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.statusErrorFor(theme.brightness),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          height: 44,
          child: FilledButton(
            key: const Key('calificar-submit-button'),
            onPressed: _cargando ? null : _calificar,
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
                    'Guardar calificacion',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
          ),
        ),
      ],
    );
  }

  // Confirmacion breve despues de calificar
  Widget _construirConfirmacion(ThemeData theme) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(
          Icons.check_circle_outline,
          color: AppColors.statusActiveFor(theme.brightness),
          size: 32,
        ),
        const SizedBox(height: 10),
        Text(
          'Calificacion guardada',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _calificada!.calificacion == null
              ? widget.tarea.titulo
              : '${widget.tarea.titulo} | ${_calificada!.calificacion!.toStringAsFixed(1)}',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('calificar-cerrar-button'),
          onPressed: () => Navigator.of(context).pop(),
          style: FilledButton.styleFrom(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
            ),
          ),
          child: const Text('Cerrar'),
        ),
      ],
    );
  }
}
