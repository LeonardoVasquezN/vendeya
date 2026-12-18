import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';

/// Resultado de enviar un comprobante a SUNAT (vía Edge Function).
class ResultadoSunat {
  const ResultadoSunat({
    required this.estadoSunat,
    this.hash,
    this.enlacePdf,
    this.mensaje,
  });

  /// `ACEPTADA`, `RECHAZADA` o `ERROR`.
  final String estadoSunat;
  final String? hash;
  final String? enlacePdf;
  final String? mensaje;

  bool get aceptada => estadoSunat == 'ACEPTADA';

  factory ResultadoSunat.desdeMapa(Map<String, dynamic> m) => ResultadoSunat(
        estadoSunat: m['estado_sunat'] as String? ?? 'ERROR',
        hash: m['lucode_hash'] as String?,
        enlacePdf: m['lucode_enlace_pdf'] as String?,
        mensaje: m['mensaje'] as String?,
      );
}

/// Envía boletas/facturas a SUNAT. Lucode se consume solo desde la Edge
/// Function `emitir-comprobante`: Flutter nunca ve URL ni token.
class FacturacionService {
  FacturacionService([SupabaseClient? cliente])
      : _db = cliente ?? Supabase.instance.client;

  final SupabaseClient _db;

  /// Emite (o reintenta) el comprobante. No crea ventas ni correlativos.
  /// Lanza [AppException] si la función no pudo procesar la solicitud; un
  /// rechazo o error de SUNAT llega como [ResultadoSunat] normal.
  Future<ResultadoSunat> emitir(String ventaId) async {
    try {
      final r = await _db.functions.invoke(
        'emitir-comprobante',
        body: {'venta_id': ventaId},
      );
      final datos = r.data;
      if (datos is Map) {
        return ResultadoSunat.desdeMapa(Map<String, dynamic>.from(datos));
      }
      throw const AppException('Respuesta inesperada del servidor.');
    } on FunctionException catch (e) {
      final d = e.details;
      final msg = d is Map ? d['error'] as String? : null;
      throw AppException(msg ?? 'No se pudo enviar a SUNAT (${e.status}).');
    } catch (e) {
      if (e is AppException) rethrow;
      throw const AppException(
        'No se pudo contactar al servidor. Revisa tu conexión y reintenta.',
      );
    }
  }
}
