import '../../../core/utils/formato.dart';
import '../../empresa/models/empresa.dart';
import '../../ventas/models/tipos_venta.dart';
import '../models/resumen_caja.dart';
import '../models/turno_caja.dart';

/// Arma el texto del reporte de caja para compartir (p. ej. WhatsApp).
/// Es solo texto: no se guarda nada en la base de datos.
class ReporteCaja {
  ReporteCaja._();

  static String texto({
    required Empresa empresa,
    required ResumenCaja resumen,
    List<CajaSesion> sesiones = const [],
  }) {
    final b = StringBuffer()
      ..writeln('*${empresa.nombreVisible}*')
      ..writeln('Resumen de caja - ${FormatoFecha.fecha(resumen.fecha)}')
      ..writeln()
      ..writeln('*Total vendido: ${Formato.moneda(resumen.total)}*')
      ..writeln('Ventas: ${resumen.cantidadVentas}');

    if (resumen.porPago.isNotEmpty) {
      b
        ..writeln()
        ..writeln('*Forma de pago*');
      for (final p in FormaPago.values) {
        final m = resumen.porPago[p];
        if (m != null) b.writeln('- ${p.etiqueta}: ${Formato.moneda(m)}');
      }
    }

    b
      ..writeln()
      ..writeln('*Comprobantes*');
    for (final t in TipoComprobante.values) {
      final c = resumen.cantidadPorTipo[t];
      if (c != null) b.writeln('- ${t.etiqueta}: $c');
    }
    b.writeln('- Anuladas (no suman): ${resumen.anuladas}');

    if (resumen.haySunatPorRevisar) {
      b
        ..writeln()
        ..writeln('*SUNAT por revisar*');
      if (resumen.sunatPendientes > 0) {
        b.writeln('- Pendientes: ${resumen.sunatPendientes}');
      }
      if (resumen.sunatConError > 0) {
        b.writeln('- Con error: ${resumen.sunatConError}');
      }
      if (resumen.sunatRechazadas > 0) {
        b.writeln('- Rechazadas: ${resumen.sunatRechazadas}');
      }
    }

    for (final s in sesiones) {
      b
        ..writeln()
        ..writeln('*Caja*')
        ..writeln(
          '- Apertura ${FormatoFecha.hora(s.fechaApertura)}: '
          '${Formato.moneda(s.montoInicial)}',
        );
      if (s.abierta) {
        b.writeln('- Estado: abierta');
      } else {
        b
          ..writeln(
            '- Cierre ${FormatoFecha.hora(s.fechaCierre!)}: '
            'esperado ${Formato.moneda(s.esperado ?? 0)}, '
            'contado ${Formato.moneda(s.contado ?? 0)}',
          )
          ..writeln('- ${descripcionDiferencia(s.diferencia ?? 0)}');
      }
    }
    return b.toString().trimRight();
  }

  /// "Cuadra", "Sobrante S/ x" o "Faltante S/ x".
  static String descripcionDiferencia(double d) {
    if (d.abs() < 0.005) return 'Caja cuadrada';
    return d > 0
        ? 'Sobrante ${Formato.moneda(d)}'
        : 'Faltante ${Formato.moneda(-d)}';
  }
}
