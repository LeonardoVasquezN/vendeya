/// Tipos de comprobante que emite el POS (valores del esquema).
enum TipoComprobante {
  notaVenta('NOTA_VENTA', 'Nota de venta'),
  boleta('BOLETA', 'Boleta'),
  factura('FACTURA', 'Factura');

  const TipoComprobante(this.valor, this.etiqueta);

  final String valor;
  final String etiqueta;

  static TipoComprobante desdeValor(String v) => TipoComprobante.values
      .firstWhere((t) => t.valor == v, orElse: () => TipoComprobante.notaVenta);
}

/// Formas de pago permitidas por el esquema.
enum FormaPago {
  efectivo('EFECTIVO', 'Efectivo'),
  yape('YAPE', 'Yape'),
  plin('PLIN', 'Plin'),
  tarjeta('TARJETA', 'Tarjeta'),
  transferencia('TRANSFERENCIA', 'Transferencia');

  const FormaPago(this.valor, this.etiqueta);

  final String valor;
  final String etiqueta;
}

/// Comprobantes habilitados para la empresa (flags `habilita_*`).
class ComprobantesHabilitados {
  const ComprobantesHabilitados({
    required this.notaVenta,
    required this.boleta,
    required this.factura,
  });

  final bool notaVenta;
  final bool boleta;
  final bool factura;

  List<TipoComprobante> get tipos => [
        if (notaVenta) TipoComprobante.notaVenta,
        if (boleta) TipoComprobante.boleta,
        if (factura) TipoComprobante.factura,
      ];

  factory ComprobantesHabilitados.desdeMapa(Map<String, dynamic> m) =>
      ComprobantesHabilitados(
        notaVenta: m['habilita_nota_venta'] as bool? ?? false,
        boleta: m['habilita_boleta'] as bool? ?? false,
        factura: m['habilita_factura'] as bool? ?? false,
      );
}
