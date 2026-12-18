import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/formato.dart';
import '../models/venta_registrada.dart';
import 'estilos_pos.dart';

/// Confirmación tras registrar la venta.
class VentaConfirmada extends StatelessWidget {
  const VentaConfirmada({
    super.key,
    required this.venta,
    required this.onNueva,
    required this.onSalir,
  });

  final VentaRegistrada venta;
  final VoidCallback onNueva;
  final VoidCallback onSalir;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(LucideIcons.circleCheck,
              size: 48, color: AppColors.primario),
          const SizedBox(height: 16),
          Text('Venta registrada',
              textAlign: TextAlign.center, style: tema.headlineMedium),
          const SizedBox(height: 4),
          Text(venta.tipo.etiqueta,
              textAlign: TextAlign.center,
              style:
                  tema.bodyMedium?.copyWith(color: AppColors.textoSecundario)),
          const SizedBox(height: 16),
          Text(venta.correlativo,
              textAlign: TextAlign.center,
              style: tema.titleLarge?.merge(cifras)),
          const SizedBox(height: 4),
          Text(Formato.moneda(venta.total),
              textAlign: TextAlign.center,
              style: tema.headlineMedium?.merge(cifras)),
          const SizedBox(height: 32),
          SizedBox(
            height: 52,
            child: FilledButton.icon(
              onPressed: onNueva,
              icon: const Icon(LucideIcons.plus, size: 20),
              label: const Text('Nueva venta'),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(onPressed: onSalir, child: const Text('Volver al inicio')),
        ],
      ),
    );
  }
}
