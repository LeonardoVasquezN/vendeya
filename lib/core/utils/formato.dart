/// Formateo de valores para mostrar en UI.
class Formato {
  Formato._();

  static String moneda(num valor) => 'S/ ${valor.toStringAsFixed(2)}';

  /// Cantidad sin ceros sobrantes: 2 -> "2", 1.5 -> "1.5".
  static String cantidad(num valor) => valor == valor.roundToDouble()
      ? valor.toInt().toString()
      : valor.toStringAsFixed(2);
}

/// Formato de fechas (hora local) para la UI.
class FormatoFecha {
  FormatoFecha._();

  static String _d(int n) => n.toString().padLeft(2, '0');

  static String fecha(DateTime f) => '${_d(f.day)}/${_d(f.month)}/${f.year}';

  static String hora(DateTime f) => '${_d(f.hour)}:${_d(f.minute)}';

  static String fechaHora(DateTime f) => '${fecha(f)} ${hora(f)}';
}
