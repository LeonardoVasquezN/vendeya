import 'package:flutter/foundation.dart';

/// Aviso global de "suscripción vencida" detectado fuera del arranque
/// (p. ej. el plan vence con la app abierta y la BD rechaza una escritura).
/// `SuscripcionGate` escucha este valor y vuelve a verificar.
class GuardiaSuscripcion {
  GuardiaSuscripcion._();

  static final ValueNotifier<int> vencimientoDetectado = ValueNotifier(0);

  static const fragmentoMensaje = 'suscripción ha vencido';

  static bool esErrorDeVencimiento(String mensaje) =>
      mensaje.toLowerCase().contains(fragmentoMensaje);

  static void avisar() => vencimientoDetectado.value++;
}
