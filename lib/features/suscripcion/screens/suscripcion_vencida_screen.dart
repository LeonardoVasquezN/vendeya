import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/formato.dart';

/// Bloqueo total: el plan venció. No ofrece forma de ir a otras pantallas.
class SuscripcionVencidaScreen extends StatefulWidget {
  const SuscripcionVencidaScreen({
    super.key,
    required this.fechaVencimiento,
    required this.onVerificar,
    required this.onCerrarSesion,
  });

  /// Último día de vigencia (`plan_vence_el`).
  final DateTime? fechaVencimiento;

  /// Vuelve a consultar el plan. true = ya vigente (el gate deja entrar).
  final Future<bool> Function() onVerificar;
  final Future<void> Function() onCerrarSesion;

  @override
  State<SuscripcionVencidaScreen> createState() =>
      _SuscripcionVencidaScreenState();
}

class _SuscripcionVencidaScreenState extends State<SuscripcionVencidaScreen> {
  bool _verificando = false;
  bool _saliendo = false;

  Future<void> _verificar() async {
    if (_verificando || _saliendo) return;
    setState(() => _verificando = true);
    final vigente = await widget.onVerificar();
    if (!mounted) return;
    setState(() => _verificando = false);
    if (!vigente) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Tu plan todavía figura como vencido.'),
          ),
        );
    }
  }

  Future<void> _salir() async {
    if (_verificando || _saliendo) return;
    setState(() => _saliendo = true);
    await widget.onCerrarSesion();
    if (mounted) setState(() => _saliendo = false);
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final f = widget.fechaVencimiento;
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Spacer(),
                const Icon(
                  LucideIcons.lock,
                  size: 48,
                  color: AppColors.error,
                ),
                const SizedBox(height: 24),
                Text(
                  'Tu suscripción ha vencido',
                  textAlign: TextAlign.center,
                  style: tema.headlineMedium,
                ),
                if (f != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Venció el ${FormatoFecha.fecha(f)}',
                    textAlign: TextAlign.center,
                    style: tema.bodyLarge
                        ?.copyWith(color: AppColors.textoSecundario),
                  ),
                ],
                const SizedBox(height: 16),
                Text(
                  'Para seguir usando VendeYa y acceder a tu negocio, '
                  'renueva tu plan con soporte.',
                  textAlign: TextAlign.center,
                  style: tema.bodyMedium
                      ?.copyWith(color: AppColors.textoSecundario),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: (_verificando || _saliendo) ? null : _verificar,
                  child: Text(
                    _verificando ? 'Verificando...' : 'Ya renové, verificar',
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: (_verificando || _saliendo) ? null : _salir,
                  child: const Text('Cerrar sesión'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
