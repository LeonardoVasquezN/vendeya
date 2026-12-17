/// Producto del catálogo (sin imágenes ni stock).
class Producto {
  const Producto({
    required this.id,
    required this.nombre,
    required this.precioCompra,
    required this.precioVenta,
    required this.activo,
  });

  final String id;
  final String nombre;
  final double precioCompra;
  final double precioVenta;
  final bool activo;

  factory Producto.desdeMapa(Map<String, dynamic> m) => Producto(
        id: m['id'] as String,
        nombre: m['nombre'] as String,
        precioCompra: (m['precio_compra'] as num).toDouble(),
        precioVenta: (m['precio_venta'] as num).toDouble(),
        activo: m['activo'] as bool,
      );
}
