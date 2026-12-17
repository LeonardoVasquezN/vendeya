import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../home/screens/home_screen.dart';
import '../repositories/auth_repository.dart';
import 'login_screen.dart';

/// Muestra Login u Home según exista sesión.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final _repo = AuthRepository();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: _repo.cambios,
      builder: (context, _) {
        return _repo.sesionActual == null
            ? const LoginScreen()
            : const HomeScreen();
      },
    );
  }
}
