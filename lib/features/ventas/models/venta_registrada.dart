import 'tipos_venta.dart';

/// Resultado de `registrar_venta`.
class VentaRegistrada {
  const VentaRegistrada({
    required this.id,
    required this.tipo,
    required this.correlativo,
    required this.total,
    required this.yaExistia,
  });

  final String id;
  final TipoComprobante tipo;
  final String correlativo;
  final double total;

  /// true si era un reintento y se devolvió la venta ya guardada.
  final bool yaExistia;

  factory VentaRegistrada.desdeMapa(Map<String, dynamic> m) => VentaRegistrada(
        id: m['venta_id'] as String,
        tipo: TipoComprobante.desdeValor(m['tipo_comprobante'] as String),
        correlativo: m['correlativo_completo'] as String,
        total: (m['total'] as num).toDouble(),
        yaExistia: m['ya_existia'] as bool? ?? false,
      );
}
