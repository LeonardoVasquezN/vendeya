import '../../ventas/models/tipos_venta.dart';

/// Serie de comprobantes de la empresa (solo lectura en la app).
class SerieComprobante {
  const SerieComprobante({
    required this.tipo,
    required this.serie,
    required this.ultimoCorrelativo,
    required this.activa,
  });

  /// Valor crudo del esquema (incluye NOTA_CREDITO / GUIA_REMISION).
  final String tipo;
  final String serie;
  final int ultimoCorrelativo;
  final bool activa;

  /// Etiqueta legible; si el tipo aún no tiene UI, se muestra el valor crudo.
  String get etiquetaTipo {
    for (final t in TipoComprobante.values) {
      if (t.valor == tipo) return t.etiqueta;
    }
    return switch (tipo) {
      'NOTA_CREDITO' => 'Nota de crédito',
      'GUIA_REMISION' => 'Guía de remisión',
      _ => tipo,
    };
  }

  factory SerieComprobante.desdeMapa(Map<String, dynamic> m) =>
      SerieComprobante(
        tipo: m['tipo_comprobante'] as String,
        serie: m['serie'] as String,
        ultimoCorrelativo: m['ultimo_correlativo'] as int,
        activa: m['activo'] as bool,
      );
}
