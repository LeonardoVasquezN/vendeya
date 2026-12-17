/// Formateo de valores para mostrar en UI.
class Formato {
  Formato._();

  static String moneda(num valor) => 'S/ ${valor.toStringAsFixed(2)}';
}
