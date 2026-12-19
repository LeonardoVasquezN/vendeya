import 'package:flutter/material.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/guardia_suscripcion.dart';
import '../../auth/repositories/auth_repository.dart';
import '../../empresa/models/estado_suscripcion.dart';
import '../../empresa/repositories/empresa_repository.dart';
import '../screens/suscripcion_vencida_screen.dart';

/// Deja pasar a [child] solo si la suscripción está vigente; si venció,
/// reemplaza TODA la navegación por la pantalla de bloqueo.
///
/// Verifica al entrar, al volver a la app (puede cruzar la medianoche de
/// Lima) y cuando la BD rechaza una escritura por vencimiento. Si la
/// consulta falla (red), no bloquea la UI: la base de datos ya impide las
/// escrituras con el plan vencido.
class SuscripcionGate extends StatefulWidget {
  const SuscripcionGate({super.key, required this.child});

  final Widget child;

  @override
  State<SuscripcionGate> createState() => _SuscripcionGateState();
}

class _SuscripcionGateState extends State<SuscripcionGate>
    with WidgetsBindingObserver {
  final _empresas = EmpresaRepository();
  final _auth = AuthRepository();

  bool _verificandoInicial = true;
  bool _verificando = false;
  EstadoSuscripcion? _vencida;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    GuardiaSuscripcion.vencimientoDetectado.addListener(_verificar);
    _verificar();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    GuardiaSuscripcion.vencimientoDetectado.removeListener(_verificar);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    if (estado == AppLifecycleState.resumed) _verificar();
  }

  /// Consulta el plan. Devuelve true si está vigente (o no se pudo saber).
  Future<bool> _verificar() async {
    if (_verificando) return _vencida == null;
    _verificando = true;
    EstadoSuscripcion? estado;
    try {
      final empresa = await _empresas.obtenerMiEmpresa();
      estado = await _empresas.obtenerEstadoSuscripcion(empresa.id);
    } on AppException {
      estado = null; // sin dato: no se bloquea la UI (la BD sí protege)
    }
    _verificando = false;
    if (!mounted) return estado?.suscripcionVencida != true;

    final vencida = estado?.suscripcionVencida == true;
    if (vencida) {
      // Cierra POS, Caja, etc. que estuvieran abiertas sobre el Home.
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
    setState(() {
      _verificandoInicial = false;
      // Si falló la consulta se conserva el último estado conocido.
      if (estado != null) _vencida = vencida ? estado : null;
    });
    return !vencida;
  }

  @override
  Widget build(BuildContext context) {
    if (_verificandoInicial) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final v = _vencida;
    if (v != null) {
      return SuscripcionVencidaScreen(
        fechaVencimiento: v.planVenceEl,
        onVerificar: _verificar,
        onCerrarSesion: () async {
          try {
            await _auth.cerrarSesion();
          } on AppException catch (e) {
            if (!mounted) return;
            // ignore: use_build_context_synchronously
            ScaffoldMessenger.maybeOf(context)
                ?.showSnackBar(SnackBar(content: Text(e.mensaje)));
          }
        },
      );
    }
    return widget.child;
  }
}
