import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';
import '../models/turno_caja.dart';

/// Turnos de caja (`caja_sesiones`) y sus movimientos (`caja_movimientos`).
/// Todas las consultas filtran por `empresa_id` (además de RLS).
class TurnoRepository {
  TurnoRepository([SupabaseClient? cliente])
    : _db = cliente ?? Supabase.instance.client;

  final SupabaseClient _db;

  static const _tamanoPagina = 1000;

  /// Turno abierto de la empresa, con movimientos y ventas en efectivo.
  Future<TurnoActual?> turnoAbierto(String empresaId) async {
    try {
      final fila = await _db
          .from('caja_sesiones')
          .select(CajaSesion.columnas)
          .eq('empresa_id', empresaId)
          .eq('estado', 'ABIERTA')
          .maybeSingle();
      if (fila == null) return null;
      final sesion = CajaSesion.desdeMapa(Map<String, dynamic>.from(fila));
      final movs = await _movimientos(empresaId, sesion.id);
      final ventas = await _ventasEfectivo(
        empresaId,
        desde: sesion.fechaApertura,
        hasta: null,
      );
      return TurnoActual(
        sesion: sesion,
        movimientos: movs,
        ventasEfectivo: ventas,
      );
    } catch (e) {
      throw AppException.desde(e);
    }
  }

  /// Turnos abiertos ese día (para el reporte). Orden cronológico.
  Future<List<CajaSesion>> sesionesDelDia(
    String empresaId,
    DateTime dia,
  ) async {
    final ini = DateTime(dia.year, dia.month, dia.day);
    final fin = DateTime(dia.year, dia.month, dia.day + 1);
    try {
      final filas = await _db
          .from('caja_sesiones')
          .select(CajaSesion.columnas)
          .eq('empresa_id', empresaId)
          .gte('fecha_apertura', ini.toUtc().toIso8601String())
          .lt('fecha_apertura', fin.toUtc().toIso8601String())
          .order('fecha_apertura');
      return [
        for (final f in filas)
          CajaSesion.desdeMapa(Map<String, dynamic>.from(f)),
      ];
    } catch (e) {
      throw AppException.desde(e);
    }
  }

  Future<void> abrir({
    required String empresaId,
    required double montoInicial,
  }) async {
    try {
      await _db.from('caja_sesiones').insert({
        'empresa_id': empresaId,
        'monto_inicial': montoInicial,
      });
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        throw const AppException('Ya hay una caja abierta.');
      }
      throw AppException.desde(e);
    } catch (e) {
      throw AppException.desde(e);
    }
  }

  Future<void> registrarMovimiento({
    required String empresaId,
    required String sesionId,
    required TipoMovimiento tipo,
    required double monto,
    required String motivo,
  }) async {
    try {
      await _db.from('caja_movimientos').insert({
        'empresa_id': empresaId,
        'sesion_id': sesionId,
        'tipo': tipo.valor,
        'monto': monto,
        'motivo': motivo.trim(),
      });
    } catch (e) {
      throw AppException.desde(e);
    }
  }

  /// Cierra el turno recalculando el esperado con datos frescos del servidor.
  /// Solo actúa si el turno sigue ABIERTO (un reintento no lo cierra dos veces).
  Future<CajaSesion> cerrar({
    required String empresaId,
    required String sesionId,
    required double contado,
  }) async {
    try {
      final actual = await turnoAbierto(empresaId);
      if (actual == null || actual.sesion.id != sesionId) {
        throw const AppException('Esta caja ya fue cerrada.');
      }
      final esperado = actual.esperado;
      final diferencia =
          ((contado * 100).round() - (esperado * 100).round()) / 100;
      final filas = await _db
          .from('caja_sesiones')
          .update({
            'estado': 'CERRADA',
            'fecha_cierre': DateTime.now().toUtc().toIso8601String(),
            'monto_efectivo_esperado': esperado,
            'monto_efectivo_contado': contado,
            'diferencia': diferencia,
          })
          .eq('id', sesionId)
          .eq('empresa_id', empresaId)
          .eq('estado', 'ABIERTA')
          .select(CajaSesion.columnas);
      if (filas.isEmpty) {
        throw const AppException('Esta caja ya fue cerrada.');
      }
      return CajaSesion.desdeMapa(Map<String, dynamic>.from(filas.first));
    } catch (e) {
      throw AppException.desde(e);
    }
  }

  Future<List<MovimientoCaja>> _movimientos(
    String empresaId,
    String sesionId,
  ) async {
    final filas = await _db
        .from('caja_movimientos')
        .select(MovimientoCaja.columnas)
        .eq('empresa_id', empresaId)
        .eq('sesion_id', sesionId)
        .order('created_at');
    return [
      for (final f in filas)
        MovimientoCaja.desdeMapa(Map<String, dynamic>.from(f)),
    ];
  }

  /// Suma de ventas EMITIDAS en EFECTIVO desde [desde], en céntimos enteros.
  Future<double> _ventasEfectivo(
    String empresaId, {
    required DateTime desde,
    DateTime? hasta,
  }) async {
    var cent = 0;
    var inicio = 0;
    while (true) {
      var q = _db
          .from('ventas')
          .select('total')
          .eq('empresa_id', empresaId)
          .eq('forma_pago', 'EFECTIVO')
          .eq('estado', 'EMITIDA')
          .gte('fecha_emision', desde.toUtc().toIso8601String());
      if (hasta != null) {
        q = q.lte('fecha_emision', hasta.toUtc().toIso8601String());
      }
      final pagina = await q
          .order('fecha_emision')
          .range(inicio, inicio + _tamanoPagina - 1);
      for (final f in pagina) {
        cent += ((f['total'] as num) * 100).round();
      }
      if (pagina.length < _tamanoPagina) break;
      inicio += _tamanoPagina;
    }
    return cent / 100;
  }
}
