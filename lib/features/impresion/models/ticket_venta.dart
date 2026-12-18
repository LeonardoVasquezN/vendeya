import '../../clientes/models/cliente.dart';
import '../../empresa/models/empresa.dart';
import '../../ventas/models/item_carrito.dart';
import '../../ventas/models/tipos_venta.dart';
import '../../ventas/models/venta_registrada.dart';

/// Línea ya "congelada" del ticket.
class TicketItem {
  const TicketItem({
    required this.cantidad,
    required this.descripcion,
    required this.precioUnitario,
    required this.subtotal,
  });

  final int cantidad;
  final String descripcion;
  final double precioUnitario;
  final double subtotal;
}

/// Snapshot inmutable de una venta para imprimir/reimprimir.
/// No depende del carrito: se puede reimprimir sin generar otra venta.
class TicketVenta {
  const TicketVenta({
    required this.empresa,
    required this.tipo,
    required this.correlativo,
    required this.fecha,
    required this.items,
    required this.total,
    required this.formaPago,
    this.cliente,
    this.hashSunat,
  });

  final Empresa empresa;
  final TipoComprobante tipo;
  final String correlativo;
  final DateTime fecha;
  final List<TicketItem> items;
  final double total;
  final FormaPago formaPago;

  /// null = público general (no se imprime).
  final Cliente? cliente;

  /// `lucode_hash` del comprobante electrónico; null = no se imprime
  /// (notas de venta o boletas aún no aceptadas).
  final String? hashSunat;

  /// Copia del ticket con el hash SUNAT (para reimprimir tras emitir).
  TicketVenta conHash(String? hash) => TicketVenta(
        empresa: empresa,
        tipo: tipo,
        correlativo: correlativo,
        fecha: fecha,
        items: items,
        total: total,
        formaPago: formaPago,
        cliente: cliente,
        hashSunat: hash,
      );

  /// Arma el ticket desde el resultado de la venta y el carrito vigente.
  factory TicketVenta.desdeVenta({
    required Empresa empresa,
    required VentaRegistrada venta,
    required List<ItemCarrito> items,
    required FormaPago formaPago,
    required Cliente? cliente,
    required DateTime fecha,
  }) => TicketVenta(
    empresa: empresa,
    tipo: venta.tipo,
    correlativo: venta.correlativo,
    fecha: fecha,
    total: venta.total,
    formaPago: formaPago,
    cliente: cliente,
    items: [
      for (final i in items)
        TicketItem(
          cantidad: i.cantidad,
          descripcion: i.producto.nombre,
          precioUnitario: i.precioUnitario,
          subtotal: i.subtotal,
        ),
    ],
  );
}
