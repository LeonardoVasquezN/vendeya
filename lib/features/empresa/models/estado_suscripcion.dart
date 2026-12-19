/// Estado del plan y del consumo mensual de comprobantes electrónicos
/// (solo lectura; lo calcula `obtener_estado_suscripcion` en el servidor).
class EstadoSuscripcion {
  const EstadoSuscripcion({
    required this.inicioCiclo,
    required this.finCiclo,
    required this.fechaRenovacion,
    required this.emitidosMes,
    required this.limiteMes,
    required this.planVenceEl,
    required this.suscripcionVencida,
    required this.limiteAlcanzado,
  });

  final DateTime inicioCiclo;
  final DateTime finCiclo;
  final DateTime fechaRenovacion;
  final int emitidosMes;
  final int limiteMes;
  final DateTime planVenceEl;
  final bool suscripcionVencida;
  final bool limiteAlcanzado;

  /// Avance 0..1 del consumo mensual.
  double get progreso =>
      limiteMes <= 0 ? 1 : (emitidosMes / limiteMes).clamp(0.0, 1.0);

  /// Hay bloqueo de comprobantes electrónicos (la Nota de venta sigue libre).
  bool get bloqueaElectronicos => suscripcionVencida || limiteAlcanzado;

  /// Motivo legible del bloqueo (null si no hay).
  String? get motivoBloqueo {
    if (suscripcionVencida) {
      return 'Tu suscripción venció. No puedes emitir comprobantes '
          'electrónicos; la Nota de venta sigue disponible.';
    }
    if (limiteAlcanzado) {
      return 'Alcanzaste el límite mensual de comprobantes electrónicos '
          '($limiteMes). La Nota de venta sigue disponible.';
    }
    return null;
  }

  // Las fechas llegan como 'YYYY-MM-DD' (sin hora): se leen como fecha local.
  static DateTime _fecha(Object? v) {
    final p = (v as String).split('-');
    return DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
  }

  factory EstadoSuscripcion.desdeMapa(Map<String, dynamic> m) =>
      EstadoSuscripcion(
        inicioCiclo: _fecha(m['inicio_ciclo_actual']),
        finCiclo: _fecha(m['fin_ciclo_actual']),
        fechaRenovacion: _fecha(m['fecha_renovacion']),
        emitidosMes: (m['emitidos_mes'] as num).toInt(),
        limiteMes: (m['limite_mes'] as num).toInt(),
        planVenceEl: _fecha(m['plan_vence_el']),
        suscripcionVencida: m['suscripcion_vencida'] as bool,
        limiteAlcanzado: m['limite_alcanzado'] as bool,
      );
}
