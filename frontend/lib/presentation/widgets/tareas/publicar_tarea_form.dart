import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../domain/entities/tarea_models.dart';
import '../../../domain/exceptions/tareas_exception.dart';
import 'tareas_empty_state.dart';
import 'tareas_visuals.dart';

// Formulario docente para publicar una tarea en una materia existente
class PublicarTareaForm extends StatefulWidget {
  final List<TareaApiModel> tareas;
  final int idCampus;
  final Future<TareaApiModel> Function(TareaDraft borrador) onPublicar;
  final ValueChanged<TareaApiModel> onPublicada;

  const PublicarTareaForm({
    super.key,
    required this.tareas,
    required this.idCampus,
    required this.onPublicar,
    required this.onPublicada,
  });

  @override
  State<PublicarTareaForm> createState() => _PublicarTareaFormState();
}

class _PublicarTareaFormState extends State<PublicarTareaForm> {
  final TextEditingController _tituloController = TextEditingController();
  final TextEditingController _descripcionController = TextEditingController();
  final TextEditingController _fechaController = TextEditingController();
  final TextEditingController _ponderacionController = TextEditingController();

  late final Map<String, String> _materias;
  String? _materiaSeleccionada;
  bool _cargando = false;
  String _error = '';
  TareaApiModel? _publicada;

  @override
  void initState() {
    super.initState();
    _materias = <String, String>{
      for (final TareaApiModel tarea in widget.tareas)
        tarea.materiaClave: tarea.materiaNombre,
    };
    _materiaSeleccionada = _materias.keys.isEmpty ? null : _materias.keys.first;
    _fechaController.text = _formatearFecha(
      DateTime.now().add(const Duration(days: 7)),
    );
  }

  @override
  void dispose() {
    _tituloController.dispose();
    _descripcionController.dispose();
    _fechaController.dispose();
    _ponderacionController.dispose();
    super.dispose();
  }

  // Publica la tarea y muestra confirmacion sin cerrar el modulo
  Future<void> _publicar() async {
    if (_cargando || _publicada != null) {
      return;
    }
    final String titulo = _tituloController.text.trim();
    final DateTime? fecha = _parsearFecha(_fechaController.text.trim());
    final double? ponderacion = double.tryParse(
      _ponderacionController.text.trim(),
    );

    if (_materiaSeleccionada == null) {
      setState(() {
        _error = 'Selecciona una materia.';
      });
      return;
    }
    if (titulo.isEmpty) {
      setState(() {
        _error = 'El titulo de la tarea es obligatorio.';
      });
      return;
    }
    if (titulo.length > 200) {
      setState(() {
        _error = 'El titulo no puede superar 200 caracteres.';
      });
      return;
    }
    if (_descripcionController.text.trim().length > 2000) {
      setState(() {
        _error = 'La descripcion no puede superar 2000 caracteres.';
      });
      return;
    }
    if (fecha == null || !fecha.isAfter(DateTime.now())) {
      setState(() {
        _error = 'Escribe una fecha futura valida con formato dd/mm/aaaa.';
      });
      return;
    }
    if (ponderacion == null || ponderacion <= 0 || ponderacion > 100) {
      setState(() {
        _error = 'La ponderacion debe ser un numero entre 1 y 100.';
      });
      return;
    }
    final double ponderacionAcumulada = widget.tareas
        .where(
          (TareaApiModel tarea) =>
              tarea.materiaClave == _materiaSeleccionada,
        )
        .fold<double>(
          0,
          (double total, TareaApiModel tarea) => total + tarea.ponderacion,
        );
    if (ponderacionAcumulada + ponderacion > 100.0001) {
      setState(() {
        _error =
            'La materia ya tiene ${ponderacionAcumulada.toStringAsFixed(0)}% '
            'de ponderacion. La suma no puede superar 100%.';
      });
      return;
    }

    setState(() {
      _cargando = true;
      _error = '';
    });

    try {
      final TareaApiModel tarea = await widget.onPublicar(
        TareaDraft(
          materiaClave: _materiaSeleccionada!,
          materiaNombre: _materias[_materiaSeleccionada!] ?? '',
          titulo: titulo,
          descripcion: _descripcionController.text.trim(),
          fechaLimite: fecha,
          ponderacion: ponderacion,
          idCampus: widget.idCampus,
        ),
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _cargando = false;
        _publicada = tarea;
      });
      widget.onPublicada(tarea);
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
        _error = 'No fue posible publicar la tarea.';
      });
    }
  }

  // Abre el selector de fecha y escribe el formato dd/mm/aaaa
  Future<void> _seleccionarFecha() async {
    final DateTime? fecha = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 7)),
      firstDate: DateTime.now().add(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (fecha != null) {
      _fechaController.text = _formatearFecha(fecha);
    }
  }

  // Formatea una fecha como dd/mm/aaaa
  String _formatearFecha(DateTime fecha) {
    final String dia = fecha.day.toString().padLeft(2, '0');
    final String mes = fecha.month.toString().padLeft(2, '0');
    return '$dia/$mes/${fecha.year}';
  }

  // Convierte dd/mm/aaaa a una fecha limite al final del dia
  DateTime? _parsearFecha(String valor) {
    final List<String> partes = valor.split('/');
    if (partes.length != 3) {
      return null;
    }
    final int? dia = int.tryParse(partes[0]);
    final int? mes = int.tryParse(partes[1]);
    final int? anio = int.tryParse(partes[2]);
    if (dia == null || mes == null || anio == null) {
      return null;
    }
    final DateTime fecha = DateTime(anio, mes, dia, 23, 59);
    if (fecha.day != dia || fecha.month != mes || fecha.year != anio) {
      return null;
    }
    return fecha;
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    if (_materias.isEmpty) {
      return const TareasEmptyState(
        key: Key('publicar-sin-materias'),
        icono: Icons.school_outlined,
        titulo: 'No hay materias disponibles',
        mensaje: 'No se pueden publicar tareas sin una materia asociada.',
      );
    }

    if (_publicada != null) {
      return Card(
        key: const Key('publicar-exito'),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.check_circle_outline,
                color: AppColors.statusActiveFor(theme.brightness),
                size: 34,
              ),
              const SizedBox(height: 10),
              Text(
                'Tarea publicada',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _publicada!.titulo,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              OutlinedButton(
                key: const Key('publicar-otra-button'),
                onPressed: () {
                  setState(() {
                    _publicada = null;
                    _tituloController.clear();
                    _descripcionController.clear();
                    _ponderacionController.clear();
                  });
                },
                child: const Text('Publicar otra tarea'),
              ),
            ],
          ),
        ),
      );
    }

    return Card(
      key: const Key('publicar-tarea-form'),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'Publicar tarea',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Agrega una actividad a una de tus materias.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.brightness == Brightness.dark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
              ),
            ),
            const SizedBox(height: 18),
            DropdownButtonFormField<String>(
              key: const Key('publicar-materia-field'),
              initialValue: _materiaSeleccionada,
              isExpanded: true,
              decoration: decoracionCampoTareas(
                context,
                'Materia',
                icono: Icons.school_outlined,
              ),
              items: _materias.entries
                  .map(
                    (MapEntry<String, String> entry) =>
                        DropdownMenuItem<String>(
                          value: entry.key,
                          child: Text('${entry.key} - ${entry.value}'),
                        ),
                  )
                  .toList(growable: false),
              onChanged: _cargando
                  ? null
                  : (String? value) {
                      setState(() {
                        _materiaSeleccionada = value;
                      });
                    },
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('publicar-titulo-field'),
              controller: _tituloController,
              enabled: !_cargando,
              textInputAction: TextInputAction.next,
              decoration: decoracionCampoTareas(
                context,
                'Titulo',
                hint: 'Ej. Practica 02: Transacciones',
                icono: Icons.title,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('publicar-descripcion-field'),
              controller: _descripcionController,
              enabled: !_cargando,
              minLines: 3,
              maxLines: 5,
              decoration: decoracionCampoTareas(
                context,
                'Descripcion',
                etiquetaArriba: true,
                icono: Icons.notes_outlined,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: TextField(
                    key: const Key('publicar-fecha-field'),
                    controller: _fechaController,
                    enabled: !_cargando,
                    keyboardType: TextInputType.datetime,
                    decoration: decoracionCampoTareas(
                      context,
                      'Fecha limite',
                      hint: 'dd/mm/aaaa',
                      icono: Icons.calendar_today_outlined,
                    ).copyWith(
                      suffixIcon: IconButton(
                        onPressed: _cargando ? null : _seleccionarFecha,
                        tooltip: 'Elegir fecha',
                        icon: const Icon(Icons.event_outlined),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    key: const Key('publicar-ponderacion-field'),
                    controller: _ponderacionController,
                    enabled: !_cargando,
                    keyboardType: TextInputType.number,
                    decoration: decoracionCampoTareas(
                      context,
                      'Ponderacion (%)',
                      icono: Icons.percent_outlined,
                    ),
                  ),
                ),
              ],
            ),
            if (_error.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              Text(
                _error,
                key: const Key('publicar-error-text'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.statusErrorFor(theme.brightness),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 18),
            SizedBox(
              height: 44,
              child: FilledButton(
                key: const Key('publicar-submit-button'),
                onPressed: _cargando ? null : _publicar,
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
                        'Publicar tarea',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
