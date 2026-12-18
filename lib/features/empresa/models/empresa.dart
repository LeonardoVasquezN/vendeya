/// Empresa del usuario. Nunca incluye campos `lucode_*`.
class Empresa {
  const Empresa({
    required this.id,
    required this.razonSocial,
    this.nombreComercial,
    this.ruc,
    this.direccion,
  });

  final String id;
  final String razonSocial;
  final String? nombreComercial;
  final String? ruc;
  final String? direccion;

  /// Nombre a mostrar: comercial si existe, si no la razón social.
  String get nombreVisible {
    final nc = nombreComercial?.trim();
    return (nc == null || nc.isEmpty) ? razonSocial : nc;
  }

  factory Empresa.desdeMapa(Map<String, dynamic> m) => Empresa(
    id: m['id'] as String,
    razonSocial: m['razon_social'] as String,
    nombreComercial: m['nombre_comercial'] as String?,
    ruc: m['ruc'] as String?,
    direccion: m['direccion'] as String?,
  );
}
