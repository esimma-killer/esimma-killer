// Pago institucional simulado devuelto por /api/v1/pagos
class PagoApiModel {
  final String folio;
  final String alumnoMatricula;
  final double monto;
  final String concepto;
  final String estatus;
  final bool estaAprobado;
  final String referenciaBancaria;
  final String fechaCreacion;
  final String? motivoRechazo;

  const PagoApiModel({
    required this.folio,
    required this.alumnoMatricula,
    required this.monto,
    required this.concepto,
    required this.estatus,
    required this.estaAprobado,
    required this.referenciaBancaria,
    required this.fechaCreacion,
    this.motivoRechazo,
  });

  // Construye el pago desde la respuesta de FastAPI sin datos sensibles
  factory PagoApiModel.fromJson(Map<String, dynamic> json) {
    return PagoApiModel(
      folio: (json['folio'] ?? '').toString().trim(),
      alumnoMatricula: (json['alumno_matricula'] ?? '').toString().trim(),
      monto: (json['monto'] as num?)?.toDouble() ?? 0,
      concepto: (json['concepto'] ?? '').toString().trim(),
      estatus: (json['estatus'] ?? '').toString().trim(),
      estaAprobado: json['esta_aprobado'] == true,
      referenciaBancaria: (json['referencia_bancaria'] ?? '').toString().trim(),
      fechaCreacion: (json['fecha_creacion'] ?? '').toString().trim(),
      motivoRechazo: json['motivo_rechazo']?.toString(),
    );
  }

  // Etiqueta visible del estado del pago
  String get estatusEtiqueta {
    final String normalizado = estatus.trim().toUpperCase();
    if (normalizado.isEmpty) {
      return estaAprobado ? 'Aprobado' : 'Rechazado';
    }
    switch (normalizado) {
      case 'APROBADO':
        return 'Aprobado';
      case 'RECHAZADO':
        return 'Rechazado';
      default:
        return estatus;
    }
  }
}
