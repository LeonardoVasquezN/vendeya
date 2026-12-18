import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_exception.dart';
import '../../empresa/repositories/empresa_repository.dart';
import '../models/item_carrito.dart';
import '../models/tipos_venta.dart';
import '../models/venta_registrada.dart';

/// Error de red/transporte: la venta pudo o no haberse guardado; es seguro
/// reintentar con la MISMA clave de idempotencia.
class ErrorReintentable extends AppException {
  const ErrorReintentable(super.mensaje);
}

/// Acceso a ventas. El guardado es una sola RPC transaccional; la empresa
/// se resuelve en el servidor con `mi_empresa_id()`.
class VentaRepository {
  VentaRepository([SupabaseClient? cliente])
      : _db = cliente ?? Supabase.instance.client,
        _empresas = EmpresaRepository(cliente);

  final SupabaseClient _db;
  final EmpresaRepository _empresas;

  /// UUID v4 para la clave de idempotencia de una operación de venta.
  static String generarClave() {
    final r = Random.secure();
    final b = List<int>.generate(16, (_) => r.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    String h(int i) => b[i].toRadixString(16).padLeft(2, '0');
    final x = List.generate(16, h);
    return '${x.sublist(0, 4).join()}-${x.sublist(4, 6).join()}-'
        '${x.sublist(6, 8).join()}-${x.sublist(8, 10).join()}-'
        '${x.sublist(10).join()}';
  }

  Future<ComprobantesHabilitados> comprobantesHabilitados() async {
    try {
      final empresa = await _empresas.obtenerMiEmpresa();
      final fila = await _db
          .from(Tablas.empresas)
          .select('habilita_nota_venta, habilita_boleta, habilita_factura')
          .eq('id', empresa.id)
          .single();
      return ComprobantesHabilitados.desdeMapa(fila);
    } catch (e) {
      throw AppException.desde(e);
    }
  }

  Future<VentaRegistrada> registrar({
    required String claveIdempotencia,
    required TipoComprobante tipo,
    required FormaPago formaPago,
    required String? clienteId,
    required List<ItemCarrito> items,
  }) async {
    try {
      final r = await _db.rpc('registrar_venta', params: {
        'p_idempotency_key': claveIdempotencia,
        'p_tipo_comprobante': tipo.valor,
        'p_forma_pago': formaPago.valor,
        'p_cliente_id': clienteId,
        'p_items': items.map((i) => i.aJson()).toList(),
      });
      return VentaRegistrada.desdeMapa(Map<String, dynamic>.from(r as Map));
    } on PostgrestException catch (e) {
      // P0001 = validación de negocio lanzada por la RPC.
      if (e.code == 'P0001') throw AppException(e.message);
      if (e.code == '42501' || e.code == 'PGRST301') {
        throw const AppException('Sesión expirada o sin permiso. Reingresa.');
      }
      if (e.code == 'PGRST202') {
        throw const AppException(
            'Falta ejecutar la migración de la Fase 3 en Supabase.');
      }
      // Otros errores del servidor (5xx, timeouts del gateway): reintentable.
      throw ErrorReintentable('Error del servidor: ${e.message}');
    } on AuthException {
      throw const AppException('Sesión expirada. Inicia sesión de nuevo.');
    } catch (_) {
      throw const ErrorReintentable(
          'Sin conexión o respuesta incierta. Tu carrito se conservó; '
          'reintenta: no se duplicará la venta.');
    }
  }
}
