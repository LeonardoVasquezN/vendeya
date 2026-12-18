/// Estado de un turno de caja (valores del esquema).
enum EstadoSesion { abierta, cerrada }

enum TipoMovimiento {
  ingreso('INGRESO', 'Ingreso'),
  egreso('EGRESO', 'Egreso');

  const TipoMovimiento(this.valor, this.etiqueta);

  final String valor;
  final String etiqueta;
}

double _num(Object? v) => (v as num).toDouble();
double? _numNulo(Object? v) => v == null ? null : (v as num).toDouble();

/// Turno de caja (`caja_sesiones`).
class CajaSesion {
  const CajaSesion({
    required this.id,
    required this.fechaApertura,
    required this.montoInicial,
    required this.estado,
    this.fechaCierre,
    this.esperado,
    this.contado,
    this.diferencia,
  });

  static const columnas =
      'id, fecha_apertura, monto_inicial, fecha_cierre, '
      'monto_efectivo_esperado, monto_efectivo_contado, diferencia, estado';

  final String id;
  final DateTime fechaApertura;
  final double montoInicial;
  final EstadoSesion estado;
  final DateTime? fechaCierre;
  final double? esperado;
  final double? contado;

  /// contado - esperado: positivo = sobrante, negativo = faltante.
  final double? diferencia;

  bool get abierta => estado == EstadoSesion.abierta;

  factory CajaSesion.desdeMapa(Map<String, dynamic> m) => CajaSesion(
    id: m['id'] as String,
    fechaApertura: DateTime.parse(m['fecha_apertura'] as String).toLocal(),
    montoInicial: _num(m['monto_inicial']),
    estado: m['estado'] == 'ABIERTA'
        ? EstadoSesion.abierta
        : EstadoSesion.cerrada,
    fechaCierre: m['fecha_cierre'] == null
        ? null
        : DateTime.parse(m['fecha_cierre'] as String).toLocal(),
    esperado: _numNulo(m['monto_efectivo_esperado']),
    contado: _numNulo(m['monto_efectivo_contado']),
    diferencia: _numNulo(m['diferencia']),
  );
}

/// Ingreso o egreso de efectivo (`caja_movimientos`).
class MovimientoCaja {
  const MovimientoCaja({
    required this.tipo,
    required this.monto,
    required this.motivo,
    required this.fecha,
  });

  static const columnas = 'tipo, monto, motivo, created_at';

  final TipoMovimiento tipo;
  final double monto;
  final String motivo;
  final DateTime fecha;

  factory MovimientoCaja.desdeMapa(Map<String, dynamic> m) => MovimientoCaja(
    tipo: m['tipo'] == 'INGRESO'
        ? TipoMovimiento.ingreso
        : TipoMovimiento.egreso,
    monto: _num(m['monto']),
    motivo: m['motivo'] as String,
    fecha: DateTime.parse(m['created_at'] as String).toLocal(),
  );
}

/// Turno abierto con sus movimientos y el efectivo esperado calculado.
class TurnoActual {
  const TurnoActual({
    required this.sesion,
    required this.movimientos,
    required this.ventasEfectivo,
  });

  final CajaSesion sesion;
  final List<MovimientoCaja> movimientos;

  /// Ventas EMITIDAS en EFECTIVO desde la apertura.
  final double ventasEfectivo;

  double get ingresos => _suma(TipoMovimiento.ingreso);
  double get egresos => _suma(TipoMovimiento.egreso);

  double _suma(TipoMovimiento t) {
    var cent = 0;
    for (final m in movimientos) {
      if (m.tipo == t) cent += (m.monto * 100).round();
    }
    return cent / 100;
  }

  /// monto_inicial + ventas en efectivo + ingresos - egresos.
  double get esperado => calcularEsperado(
    inicial: sesion.montoInicial,
    ventasEfectivo: ventasEfectivo,
    ingresos: ingresos,
    egresos: egresos,
  );

  static double calcularEsperado({
    required double inicial,
    required double ventasEfectivo,
    required double ingresos,
    required double egresos,
  }) {
    final cent =
        (inicial * 100).round() +
        (ventasEfectivo * 100).round() +
        (ingresos * 100).round() -
        (egresos * 100).round();
    return cent / 100;
  }
}
