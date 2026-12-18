import '../../productos/models/producto.dart';

/// Redondeo a centavos sin errores de punto flotante acumulados.
double redondear2(double v) => (v * 100).round() / 100;

/// Línea del carrito: producto + cantidad + precio editable.
class ItemCarrito {
  ItemCarrito({required this.producto, this.cantidad = 1, double? precio})
      : precioUnitario = precio ?? producto.precioVenta;

  final Producto producto;
  int cantidad;
  double precioUnitario;

  double get subtotal => redondear2(cantidad * precioUnitario);

  /// Formato esperado por la RPC `registrar_venta`.
  Map<String, dynamic> aJson() => {
        'producto_id': producto.id,
        'cantidad': cantidad,
        'precio_unitario': precioUnitario,
      };
}
