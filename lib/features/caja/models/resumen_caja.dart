import '../../ventas/models/tipos_venta.dart';

/// Totales de un día de ventas. Los montos solo incluyen ventas EMITIDAS;
/// las ANULADAS se cuentan aparte.
class ResumenCaja {
  const ResumenCaja({
    required this.fecha,
    required this.total,
    required this.cantidadVentas,
    required this.porPago,
    required this.cantidadPorTipo,
    required this.anuladas,
    required this.sunatPendientes,
    required this.sunatConError,
    required this.sunatRechazadas,
  });

  /// Día consultado (medianoche local).
  final DateTime fecha;
  final double total;
  final int cantidadVentas;
  final Map<FormaPago, double> porPago;
  final Map<TipoComprobante, int> cantidadPorTipo;
  final int anuladas;

  /// Boletas/facturas emitidas con `estado_sunat = PENDIENTE`.
  final int sunatPendientes;

  /// Boletas/facturas emitidas con `estado_sunat = ERROR`.
  final int sunatConError;

  /// Boletas/facturas emitidas con `estado_sunat = RECHAZADA`.
  final int sunatRechazadas;

  bool get haySunatPorRevisar =>
      sunatPendientes > 0 || sunatConError > 0 || sunatRechazadas > 0;

  bool get sinVentas => cantidadVentas == 0 && anuladas == 0;
}
