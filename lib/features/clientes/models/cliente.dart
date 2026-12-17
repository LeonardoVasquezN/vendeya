/// Tipos de documento permitidos por el esquema.
enum TipoDocumento {
  dni('DNI', 'DNI'),
  ruc('RUC', 'RUC'),
  sinDoc('SIN_DOC', 'Sin documento');

  const TipoDocumento(this.valor, this.etiqueta);

  final String valor;
  final String etiqueta;

  static TipoDocumento desdeValor(String? v) => TipoDocumento.values
      .firstWhere((t) => t.valor == v, orElse: () => TipoDocumento.sinDoc);
}

/// Cliente de la empresa.
class Cliente {
  const Cliente({
    required this.id,
    required this.tipoDocumento,
    required this.nombre,
    this.numeroDocumento,
    this.telefono,
  });

  final String id;
  final TipoDocumento tipoDocumento;
  final String? numeroDocumento;
  final String nombre;
  final String? telefono;

  /// Ej.: "DNI 12345678" o "Sin documento".
  String get documentoVisible {
    final n = numeroDocumento?.trim() ?? '';
    return n.isEmpty ? tipoDocumento.etiqueta : '${tipoDocumento.valor} $n';
  }

  factory Cliente.desdeMapa(Map<String, dynamic> m) => Cliente(
        id: m['id'] as String,
        tipoDocumento: TipoDocumento.desdeValor(m['tipo_documento'] as String?),
        numeroDocumento: m['numero_documento'] as String?,
        nombre: m['nombre'] as String,
        telefono: m['telefono'] as String?,
      );
}
