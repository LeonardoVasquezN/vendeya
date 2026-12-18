import '../../clientes/models/cliente.dart';
import 'tipos_venta.dart';

/// Estado visible de una venta en el historial.
enum EstadoVisible { emitida, anulada, pendiente, rechazada, error }

/// Venta guardada, tal como está en Supabase (cabecera + cliente).
class VentaHistorial {
  const VentaHistorial({
    required this.id,
    required this.tipo,
    required this.correlativo,
    required this.formaPago,
    required this.total,
    required this.estado,
    required this.fechaEmision,
    this.estadoSunat,
    this.lucodeHash,
    this.lucodeEnlacePdf,
    this.mensajeSunat,
    this.cliente,
  });

  final String id;
  final TipoComprobante tipo;
  final String correlativo;
  final FormaPago formaPago;
  final double total;

  /// `EMITIDA` o `ANULADA` (columna `estado`).
  final String estado;

  /// `PENDIENTE`, `ACEPTADA`, `RECHAZADA`, `ERROR` o null (notas de venta).
  final String? estadoSunat;

  /// Hash y PDF devueltos por Lucode (columnas `lucode_*`).
  final String? lucodeHash;
  final String? lucodeEnlacePdf;

  /// Mensaje de `lucode_respuesta` (solo ese campo; el JSON completo con
  /// xml/cdr es pesado y no se descarga en el listado).
  final String? mensajeSunat;

  /// Fecha real guardada en la BD, en hora local.
  final DateTime fechaEmision;

  /// null = público general.
  final Cliente? cliente;

  /// Columnas a pedir a `ventas` (incluye el cliente embebido).
  static const columnas = 'id, tipo_comprobante, correlativo_completo, '
      'forma_pago, total, estado, estado_sunat, fecha_emision, '
      'lucode_hash, lucode_enlace_pdf, '
      'mensaje_sunat:lucode_respuesta->>mensaje, '
      'clientes(id, tipo_documento, numero_documento, nombre, telefono)';

  bool get anulada => estado == 'ANULADA';

  /// Solo las notas de venta se anulan directamente desde la app.
  bool get puedeAnularse => tipo == TipoComprobante.notaVenta && !anulada;

  EstadoVisible get estadoVisible {
    if (anulada) return EstadoVisible.anulada;
    switch (estadoSunat) {
      case 'PENDIENTE':
        return EstadoVisible.pendiente;
      case 'RECHAZADA':
        return EstadoVisible.rechazada;
      case 'ERROR':
        return EstadoVisible.error;
      default:
        return EstadoVisible.emitida;
    }
  }

  /// Boleta/factura: se envía a SUNAT (las notas de venta no).
  bool get esElectronico => tipo != TipoComprobante.notaVenta;

  /// Se puede enviar o reintentar a SUNAT.
  bool get puedeEnviarSunat =>
      esElectronico &&
      !anulada &&
      (estadoSunat == 'PENDIENTE' || estadoSunat == 'ERROR');

  VentaHistorial conEstado(String nuevoEstado) => VentaHistorial(
        id: id,
        tipo: tipo,
        correlativo: correlativo,
        formaPago: formaPago,
        total: total,
        estado: nuevoEstado,
        estadoSunat: estadoSunat,
        lucodeHash: lucodeHash,
        lucodeEnlacePdf: lucodeEnlacePdf,
        mensajeSunat: mensajeSunat,
        fechaEmision: fechaEmision,
        cliente: cliente,
      );

  /// Copia con el resultado de un envío a SUNAT.
  VentaHistorial conSunat(
    String nuevoEstadoSunat, {
    String? hash,
    String? enlacePdf,
    String? mensaje,
  }) =>
      VentaHistorial(
        id: id,
        tipo: tipo,
        correlativo: correlativo,
        formaPago: formaPago,
        total: total,
        estado: estado,
        estadoSunat: nuevoEstadoSunat,
        lucodeHash: hash,
        lucodeEnlacePdf: enlacePdf,
        mensajeSunat: mensaje,
        fechaEmision: fechaEmision,
        cliente: cliente,
      );

  factory VentaHistorial.desdeMapa(Map<String, dynamic> m) {
    final c = m['clientes'];
    return VentaHistorial(
      id: m['id'] as String,
      tipo: TipoComprobante.desdeValor(m['tipo_comprobante'] as String),
      correlativo: m['correlativo_completo'] as String,
      formaPago: FormaPago.values.firstWhere(
        (f) => f.valor == m['forma_pago'],
        orElse: () => FormaPago.efectivo,
      ),
      total: (m['total'] as num).toDouble(),
      estado: m['estado'] as String,
      estadoSunat: m['estado_sunat'] as String?,
      lucodeHash: m['lucode_hash'] as String?,
      lucodeEnlacePdf: m['lucode_enlace_pdf'] as String?,
      mensajeSunat: m['mensaje_sunat'] as String?,
      fechaEmision: DateTime.parse(m['fecha_emision'] as String).toLocal(),
      cliente: c is Map ? Cliente.desdeMapa(Map<String, dynamic>.from(c)) : null,
    );
  }
}

/// Línea de `venta_detalle` (snapshot de lo vendido).
class ItemVentaHistorial {
  const ItemVentaHistorial({
    required this.descripcion,
    required this.cantidad,
    required this.precioUnitario,
    required this.subtotal,
  });

  final String descripcion;
  final double cantidad;
  final double precioUnitario;
  final double subtotal;

  factory ItemVentaHistorial.desdeMapa(Map<String, dynamic> m) =>
      ItemVentaHistorial(
        descripcion: m['descripcion'] as String,
        cantidad: (m['cantidad'] as num).toDouble(),
        precioUnitario: (m['precio_unitario'] as num).toDouble(),
        subtotal: (m['subtotal'] as num).toDouble(),
      );
}
