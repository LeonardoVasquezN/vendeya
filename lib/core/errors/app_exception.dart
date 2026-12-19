import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/guardia_suscripcion.dart';

/// Error de aplicación con mensaje listo para mostrar al usuario.
class AppException implements Exception {
  const AppException(this.mensaje);

  final String mensaje;

  /// Traduce errores de Supabase/red a mensajes en español.
  factory AppException.desde(Object error) {
    if (error is AppException) return error;
    if (error is AuthException) {
      final msg = error.message.toLowerCase();
      if (msg.contains('invalid login credentials')) {
        return const AppException('Correo o contraseña incorrectos.');
      }
      if (msg.contains('email not confirmed')) {
        return const AppException('Debes confirmar tu correo antes de ingresar.');
      }
      if (msg.contains('rate limit') || error.statusCode == '429') {
        return const AppException('Demasiados intentos. Espera un momento.');
      }
      return AppException('No se pudo iniciar sesión: ${error.message}');
    }
    if (error is PostgrestException) {
      if (GuardiaSuscripcion.esErrorDeVencimiento(error.message)) {
        // La BD bloqueó la escritura: la app vuelve a verificar y bloquea.
        GuardiaSuscripcion.avisar();
        return const AppException(
          'Tu suscripción ha vencido. Renueva tu plan para continuar.',
        );
      }
      if (error.code == '42501' || error.code == 'PGRST301') {
        return const AppException('No tienes permiso para ver estos datos.');
      }
      return AppException('Error al consultar datos: ${error.message}');
    }
    if (error is SocketException) {
      return const AppException('Sin conexión a internet.');
    }
    return const AppException('Ocurrió un error inesperado. Intenta de nuevo.');
  }

  @override
  String toString() => mensaje;
}
