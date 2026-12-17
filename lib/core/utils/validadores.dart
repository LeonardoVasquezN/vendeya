/// Validadores de formularios.
class Validadores {
  Validadores._();

  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static String? email(String? valor) {
    final v = valor?.trim() ?? '';
    if (v.isEmpty) return 'Ingresa tu correo';
    if (!_email.hasMatch(v)) return 'Correo no válido';
    return null;
  }

  static String? contrasena(String? valor) {
    final v = valor ?? '';
    if (v.isEmpty) return 'Ingresa tu contraseña';
    if (v.length < 6) return 'Mínimo 6 caracteres';
    return null;
  }

  /// Convierte texto (admite coma decimal) a número; null si no es válido.
  static double? numero(String? valor) =>
      double.tryParse((valor ?? '').trim().replaceAll(',', '.'));

  /// Precio obligatorio: numérico, >= 0 y dentro de numeric(10,2).
  static String? precio(String? valor, {String campo = 'El precio'}) {
    if ((valor ?? '').trim().isEmpty) return '$campo es obligatorio';
    final n = numero(valor);
    if (n == null || n.isNaN || n.isInfinite) return 'Ingresa un número válido';
    if (n < 0) return 'No puede ser negativo';
    if (n > 99999999.99) return 'Monto demasiado grande';
    if (!RegExp(r'^\d+([.,]\d{1,2})?$').hasMatch(valor!.trim())) {
      return 'Máximo 2 decimales';
    }
    return null;
  }

  /// Valida número de documento según tipo (`DNI`, `RUC`, `SIN_DOC`).
  static String? documento(String tipo, String? valor) {
    final v = valor?.trim() ?? '';
    switch (tipo) {
      case 'DNI':
        if (!RegExp(r'^\d{8}$').hasMatch(v)) return 'El DNI debe tener 8 dígitos';
        return null;
      case 'RUC':
        if (!RegExp(r'^\d{11}$').hasMatch(v)) return 'El RUC debe tener 11 dígitos';
        return null;
      default:
        return null;
    }
  }

  /// Teléfono opcional: 7 a 15 dígitos (admite +, espacios y guiones).
  static String? telefonoOpcional(String? valor) {
    final v = valor?.trim() ?? '';
    if (v.isEmpty) return null;
    if (!RegExp(r'^[+\d][\d\s-]*$').hasMatch(v)) return 'Teléfono no válido';
    final digitos = v.replaceAll(RegExp(r'\D'), '').length;
    if (digitos < 7 || digitos > 15) return 'Teléfono no válido';
    return null;
  }
}
