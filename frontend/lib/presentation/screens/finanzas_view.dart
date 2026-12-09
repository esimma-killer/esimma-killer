import 'package:flutter/material.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../data/repositories/api_portal_repository.dart';
import '../../domain/entities/pago_models.dart';
import '../../domain/entities/usuario_sesion.dart';
import '../../domain/exceptions/api_exception.dart';
import '../widgets/empty_state_card.dart';

// Vista de estado de cuenta, pago simulado e historial de movimientos
class FinanzasView extends StatefulWidget {
  final UsuarioSesion sesion;
  final ApiPortalRepository repository;

  const FinanzasView({
    super.key,
    required this.sesion,
    required this.repository,
  });

  @override
  State<FinanzasView> createState() => _FinanzasViewState();
}

class _FinanzasViewState extends State<FinanzasView> {
  final TextEditingController _montoController = TextEditingController(
    text: '2450',
  );
  final TextEditingController _referenciaController = TextEditingController(
    text: 'REF-BBVA-UAA-001',
  );

  String _concepto = 'Colegiatura';
  bool _cargando = true;
  bool _procesando = false;
  String? _error;
  List<PagoApiModel> _pagos = <PagoApiModel>[];

  static const List<String> _conceptos = <String>[
    'Colegiatura',
    'Inscripcion',
    'Servicios escolares',
    'Constancia de estudios',
  ];

  @override
  void initState() {
    super.initState();
    _cargarPagos();
  }

  @override
  void dispose() {
    _montoController.dispose();
    _referenciaController.dispose();
    super.dispose();
  }

  String get _matriculaUsuario {
    final String matricula = widget.sesion.matricula?.trim() ?? '';
    if (matricula.isNotEmpty) return matricula;
    return widget.sesion.correoInstitucional;
  }

  // Carga el historial de pagos del alumno autenticado
  Future<void> _cargarPagos() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final RespuestaApi<List<Map<String, dynamic>>> respuesta = await widget
          .repository
          .listarPagos(alumnoMatricula: _matriculaUsuario);
      if (!mounted) {
        return;
      }
      setState(() {
        _cargando = false;
        _pagos = respuesta.datos
            .map(PagoApiModel.fromJson)
            .where((PagoApiModel pago) => pago.folio.isNotEmpty)
            .toList();
      });
    } on ApiException catch (excepcion) {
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
        _error = 'No fue posible cargar el estado de cuenta.';
      });
    }
  }

  // Valida el formulario y ejecuta el pago simulado contra el backend
  Future<void> _pagar() async {
    if (_procesando) {
      return;
    }
    final double? monto = double.tryParse(
      _montoController.text.trim().replaceAll(',', ''),
    );
    final String referencia = _referenciaController.text.trim();

    if (monto == null || monto <= 0) {
      setState(() {
        _error = 'Escribe un monto mayor a cero.';
      });
      return;
    }
    if (referencia.isEmpty) {
      setState(() {
        _error = 'Escribe la referencia del pago.';
      });
      return;
    }

    final bool? confirmado = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Confirmar pago'),
          content: Text(
            'Concepto: $_concepto\n'
            'Monto: ${_formatearMoneda(monto)}\n'
            'Referencia: $referencia\n\n'
            'Este pago es una simulacion institucional, no se realizan cargos reales.',
          ),
          actions: <Widget>[
            TextButton(
              key: const Key('pago-cancel-button'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              key: const Key('pago-confirm-button'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Pagar ahora'),
            ),
          ],
        );
      },
    );

    if (confirmado != true || !mounted) {
      return;
    }

    setState(() {
      _procesando = true;
      _error = null;
    });

    final String folio = 'PAG-${DateTime.now().millisecondsSinceEpoch}';
    try {
      final PagoApiModel pago = await widget.repository.procesarPago(
        folio: folio,
        alumnoMatricula: _matriculaUsuario,
        monto: monto,
        concepto: _concepto,
        referenciaBancaria: referencia,
        idCampus: widget.sesion.idCampus ?? 1,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _procesando = false;
      });
      await _cargarPagos();
      if (!mounted) {
        return;
      }
      await _mostrarResultado(pago);
    } on ApiException catch (excepcion) {
      if (!mounted) {
        return;
      }
      setState(() {
        _procesando = false;
      });
      await _mostrarResultado(
        PagoApiModel(
          folio: folio,
          alumnoMatricula: _matriculaUsuario,
          monto: monto,
          concepto: _concepto,
          estatus: 'RECHAZADO',
          estaAprobado: false,
          referenciaBancaria: referencia,
          fechaCreacion: '',
          motivoRechazo: excepcion.message,
        ),
      );
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _procesando = false;
      });
      await _mostrarResultado(
        PagoApiModel(
          folio: folio,
          alumnoMatricula: _matriculaUsuario,
          monto: monto,
          concepto: _concepto,
          estatus: 'RECHAZADO',
          estaAprobado: false,
          referenciaBancaria: referencia,
          fechaCreacion: '',
          motivoRechazo: 'No fue posible registrar el pago.',
        ),
      );
    }
  }

  // Resultado del pago con folio, estatus y motivo cuando aplica
  Future<void> _mostrarResultado(PagoApiModel pago) async {
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        final bool aprobado = pago.estaAprobado;
        final Brightness brightness = Theme.of(dialogContext).brightness;
        final Color colorEstado = aprobado
            ? AppColors.statusActiveFor(brightness)
            : AppColors.statusErrorFor(brightness);
        return AlertDialog(
          key: const Key('pago-resultado'),
          title: Row(
            children: <Widget>[
              Icon(
                aprobado ? Icons.check_circle_outline : Icons.error_outline,
                color: colorEstado,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(aprobado ? 'Pago aprobado' : 'Pago rechazado'),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Folio: ${pago.folio}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text('Concepto: ${pago.concepto}'),
              Text('Monto: ${_formatearMoneda(pago.monto)}'),
              Text('Estatus: ${pago.estatusEtiqueta}'),
              if (!aprobado && pago.motivoRechazo != null) ...<Widget>[
                const SizedBox(height: 10),
                Text(
                  pago.motivoRechazo!,
                  style: TextStyle(color: colorEstado),
                ),
              ],
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.statusWarningFor(
                    brightness,
                  ).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'SIMULADO',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: AppColors.statusWarningFor(brightness),
                  ),
                ),
              ),
            ],
          ),
          actions: <Widget>[
            FilledButton(
              key: const Key('pago-resultado-cerrar'),
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cerrar'),
            ),
          ],
        );
      },
    );
  }

  // Formato simple de moneda nacional sin dependencias externas
  String _formatearMoneda(double valor) {
    final String texto = valor.toStringAsFixed(2);
    final List<String> partes = texto.split('.');
    final String entero = partes.first;
    final StringBuffer buffer = StringBuffer();
    for (int i = 0; i < entero.length; i++) {
      if (i > 0 && (entero.length - i) % 3 == 0) {
        buffer.write(',');
      }
      buffer.write(entero[i]);
    }
    return '\$${buffer.toString()}.${partes.last} MXN';
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final double totalPagado = _pagos
        .where((PagoApiModel pago) => pago.estaAprobado)
        .fold<double>(
          0,
          (double total, PagoApiModel pago) => total + pago.monto,
        );

    return SingleChildScrollView(
      key: const Key('finanzas-view'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Finanzas',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Estado de cuenta, pagos en linea e historial de movimientos',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: <Widget>[
                  _ResumenFinanciero(
                    icono: Icons.account_balance_wallet_outlined,
                    etiqueta: 'Total pagado',
                    valor: _formatearMoneda(totalPagado),
                  ),
                  _ResumenFinanciero(
                    icono: Icons.receipt_long_outlined,
                    etiqueta: 'Movimientos aprobados',
                    valor:
                        '${_pagos.where((PagoApiModel pago) => pago.estaAprobado).length}',
                  ),
                  _ResumenFinanciero(
                    icono: Icons.pending_actions_outlined,
                    etiqueta: 'Pagos rechazados',
                    valor:
                        '${_pagos.where((PagoApiModel pago) => !pago.estaAprobado).length}',
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Card(
                key: const Key('pago-form-card'),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(
                        'Pago en linea',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Pago simulado para la demostracion institucional. No se realizan cargos reales.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: textSecondary,
                        ),
                      ),
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String>(
                        key: const Key('pago-concepto-field'),
                        initialValue: _concepto,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: 'Concepto',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        items: _conceptos
                            .map(
                              (String concepto) => DropdownMenuItem<String>(
                                value: concepto,
                                child: Text(concepto),
                              ),
                            )
                            .toList(growable: false),
                        onChanged: _procesando
                            ? null
                            : (String? value) {
                                if (value != null) {
                                  setState(() {
                                    _concepto = value;
                                  });
                                }
                              },
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        key: const Key('pago-monto-field'),
                        controller: _montoController,
                        enabled: !_procesando,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Monto',
                          prefixText: '\$ ',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        key: const Key('pago-referencia-field'),
                        controller: _referenciaController,
                        enabled: !_procesando,
                        decoration: InputDecoration(
                          labelText: 'Referencia bancaria',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ),
                      if (_error != null) ...<Widget>[
                        const SizedBox(height: 10),
                        Text(
                          _error!,
                          key: const Key('pago-error'),
                          style: TextStyle(
                            color: AppColors.statusErrorFor(theme.brightness),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      SizedBox(
                        height: 44,
                        child: FilledButton.icon(
                          key: const Key('pago-submit-button'),
                          onPressed: _procesando ? null : _pagar,
                          icon: _procesando
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.payments_outlined, size: 18),
                          label: Text(
                            _procesando ? 'Procesando...' : 'Pagar ahora',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          style: FilledButton.styleFrom(
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Text(
                'Historial de pagos',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              if (_cargando)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_error != null && _pagos.isEmpty)
                EmptyStateCard(
                  key: const Key('pagos-error'),
                  icon: Icons.cloud_off_outlined,
                  titulo: 'No se pudo cargar el estado de cuenta',
                  descripcion: _error!,
                  etiquetaAccion: 'Reintentar',
                  accionKey: const Key('pagos-retry-button'),
                  onAccion: _cargarPagos,
                )
              else if (_pagos.isEmpty)
                const EmptyStateCard(
                  key: Key('pagos-vacio'),
                  icon: Icons.receipt_long_outlined,
                  titulo: 'Sin movimientos registrados',
                  descripcion:
                      'Cuando realices un pago aparecera en este historial con su folio y estatus.',
                )
              else
                Column(
                  key: const Key('pagos-historial'),
                  children: _pagos
                      .map((PagoApiModel pago) => _PagoCard(pago: pago))
                      .toList(),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// Tarjeta de resumen del estado de cuenta
class _ResumenFinanciero extends StatelessWidget {
  final IconData icono;
  final String etiqueta;
  final String valor;

  const _ResumenFinanciero({
    required this.icono,
    required this.etiqueta,
    required this.valor,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    return Container(
      width: 250,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
        ),
      ),
      child: Row(
        children: <Widget>[
          Icon(icono, size: 22, color: theme.colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  valor,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  etiqueta,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.lightTextSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// Tarjeta de un movimiento del historial
class _PagoCard extends StatelessWidget {
  final PagoApiModel pago;

  const _PagoCard({required this.pago});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final Color color = pago.estaAprobado
        ? AppColors.statusActiveFor(theme.brightness)
        : AppColors.statusErrorFor(theme.brightness);

    return Card(
      key: ValueKey<String>('pago-card-${pago.folio}'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(
              pago.estaAprobado
                  ? Icons.check_circle_outline
                  : Icons.error_outline,
              color: color,
              size: 22,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    pago.concepto,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Folio ${pago.folio}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: textSecondary,
                    ),
                  ),
                  if (pago.motivoRechazo != null &&
                      pago.motivoRechazo!.isNotEmpty)
                    Text(
                      pago.motivoRechazo!,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.statusErrorFor(theme.brightness),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Text(
                  '\$${pago.monto.toStringAsFixed(2)}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    pago.estatusEtiqueta,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
