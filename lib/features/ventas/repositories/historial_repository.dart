import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';
import '../models/tipos_venta.dart';
import '../models/venta_historial.dart';

/// Filtro de fecha del historial.
enum FiltroFecha {
  hoy('Hoy'),
  ayer('Ayer'),
  ultimos7('Últimos 7 días'),
  todos('Todos');

  const FiltroFecha(this.etiqueta);

  final String etiqueta;

  /// Rango [desde, hasta) en hora local; null = sin límite.
  (DateTime?, DateTime?) rango([DateTime? ahora]) {
    final n = ahora ?? DateTime.now();
    final hoyInicio = DateTime(n.year, n.month, n.day);
    switch (this) {
      case FiltroFecha.hoy:
        return (hoyInicio, null);
      case FiltroFecha.ayer:
        return (hoyInicio.subtract(const Duration(days: 1)), hoyInicio);
      case FiltroFecha.ultimos7:
        return (hoyInicio.subtract(const Duration(days: 6)), null);
      case FiltroFecha.todos:
        return (null, null);
    }
  }
}

/// Lectura del historial y anulación de notas de venta.
/// Todas las consultas filtran por `empresa_id` (además de RLS).
class HistorialRepository {
  HistorialRepository([SupabaseClient? cliente])
      : _db = cliente ?? Supabase.instance.client;

  final SupabaseClient _db;

  static const tamanoPagina = 50;

  Future<List<VentaHistorial>> listar({
    required String empresaId,
    required FiltroFecha fecha,
    TipoComprobante? tipo,
    FormaPago? formaPago,
    int desde = 0,
  }) async {
    try {
      var q = _db
          .from('ventas')
          .select(VentaHistorial.columnas)
          .eq('empresa_id', empresaId);
      final (ini, fin) = fecha.rango();
      if (ini != null) q = q.gte('fecha_emision', ini.toUtc().toIso8601String());
      if (fin != null) q = q.lt('fecha_emision', fin.toUtc().toIso8601String());
      if (tipo != null) q = q.eq('tipo_comprobante', tipo.valor);
      if (formaPago != null) q = q.eq('forma_pago', formaPago.valor);
      final filas = await q
          .order('fecha_emision', ascending: false)
          .range(desde, desde + tamanoPagina - 1);
      return [
        for (final f in filas)
          VentaHistorial.desdeMapa(Map<String, dynamic>.from(f)),
      ];
    } catch (e) {
      throw AppException.desde(e);
    }
  }

  Future<List<ItemVentaHistorial>> items({
    required String empresaId,
    required String ventaId,
  }) async {
    try {
      final filas = await _db
          .from('venta_detalle')
          .select('descripcion, cantidad, precio_unitario, subtotal')
          .eq('empresa_id', empresaId)
          .eq('venta_id', ventaId);
      return [
        for (final f in filas)
          ItemVentaHistorial.desdeMapa(Map<String, dynamic>.from(f)),
      ];
    } catch (e) {
      throw AppException.desde(e);
    }
  }

  /// Marca la nota de venta como ANULADA. No borra la fila ni toca el
  /// correlativo. Solo actúa si sigue siendo NOTA_VENTA y EMITIDA.
  Future<void> anularNotaVenta({
    required String empresaId,
    required String ventaId,
  }) async {
    try {
      final filas = await _db
          .from('ventas')
          .update({'estado': 'ANULADA'})
          .eq('id', ventaId)
          .eq('empresa_id', empresaId)
          .eq('tipo_comprobante', TipoComprobante.notaVenta.valor)
          .eq('estado', 'EMITIDA')
          .select('id');
      if (filas.isEmpty) {
        throw const AppException(
            'No se pudo anular: la venta ya estaba anulada o no es una nota de venta.');
      }
    } catch (e) {
      throw AppException.desde(e);
    }
  }
}
