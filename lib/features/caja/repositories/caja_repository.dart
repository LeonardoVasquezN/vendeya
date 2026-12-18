import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';
import '../../ventas/models/tipos_venta.dart';
import '../models/resumen_caja.dart';

/// Lectura de las ventas de un día para armar el resumen de caja.
/// Filtra siempre por `empresa_id` (además de RLS).
class CajaRepository {
  CajaRepository([SupabaseClient? cliente])
    : _db = cliente ?? Supabase.instance.client;

  final SupabaseClient _db;

  static const _tamanoPagina = 1000;

  Future<ResumenCaja> resumenDelDia({
    required String empresaId,
    required DateTime dia,
  }) async {
    final ini = DateTime(dia.year, dia.month, dia.day);
    final fin = DateTime(dia.year, dia.month, dia.day + 1);
    try {
      final filas = <Map<String, dynamic>>[];
      var desde = 0;
      while (true) {
        final pagina = await _db
            .from('ventas')
            .select('tipo_comprobante, forma_pago, total, estado, estado_sunat')
            .eq('empresa_id', empresaId)
            .gte('fecha_emision', ini.toUtc().toIso8601String())
            .lt('fecha_emision', fin.toUtc().toIso8601String())
            .order('fecha_emision')
            .range(desde, desde + _tamanoPagina - 1);
        filas.addAll(pagina.map((f) => Map<String, dynamic>.from(f)));
        if (pagina.length < _tamanoPagina) break;
        desde += _tamanoPagina;
      }
      return _agregar(ini, filas);
    } catch (e) {
      throw AppException.desde(e);
    }
  }

  /// Suma en céntimos enteros para no acumular error de punto flotante.
  ResumenCaja _agregar(DateTime dia, List<Map<String, dynamic>> filas) {
    var totalCent = 0;
    var cantidad = 0;
    var anuladas = 0;
    var pendientes = 0;
    var conError = 0;
    var rechazadas = 0;
    final pagoCent = <FormaPago, int>{};
    final porTipo = <TipoComprobante, int>{};

    for (final f in filas) {
      if (f['estado'] == 'ANULADA') {
        anuladas++;
        continue;
      }
      final cent = ((f['total'] as num) * 100).round();
      totalCent += cent;
      cantidad++;

      for (final p in FormaPago.values) {
        if (p.valor == f['forma_pago']) {
          pagoCent[p] = (pagoCent[p] ?? 0) + cent;
        }
      }
      for (final t in TipoComprobante.values) {
        if (t.valor == f['tipo_comprobante']) {
          porTipo[t] = (porTipo[t] ?? 0) + 1;
          if (t != TipoComprobante.notaVenta) {
            if (f['estado_sunat'] == 'PENDIENTE') pendientes++;
            if (f['estado_sunat'] == 'ERROR') conError++;
            if (f['estado_sunat'] == 'RECHAZADA') rechazadas++;
          }
        }
      }
    }

    return ResumenCaja(
      fecha: dia,
      total: totalCent / 100,
      cantidadVentas: cantidad,
      porPago: {for (final e in pagoCent.entries) e.key: e.value / 100},
      cantidadPorTipo: porTipo,
      anuladas: anuladas,
      sunatPendientes: pendientes,
      sunatConError: conError,
      sunatRechazadas: rechazadas,
    );
  }
}
