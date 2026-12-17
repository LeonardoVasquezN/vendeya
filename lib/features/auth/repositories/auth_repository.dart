import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';

/// Acceso a Supabase Auth.
class AuthRepository {
  AuthRepository([SupabaseClient? cliente])
      : _auth = (cliente ?? Supabase.instance.client).auth;

  final GoTrueClient _auth;

  Session? get sesionActual => _auth.currentSession;

  Stream<AuthState> get cambios => _auth.onAuthStateChange;

  Future<void> iniciarSesion(String email, String contrasena) async {
    try {
      await _auth.signInWithPassword(email: email.trim(), password: contrasena);
    } catch (e) {
      throw AppException.desde(e);
    }
  }

  Future<void> cerrarSesion() async {
    try {
      await _auth.signOut();
    } catch (e) {
      throw AppException.desde(e);
    }
  }
}
