import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../empresa/models/estado_suscripcion.dart';
import '../../empresa/widgets/tarjeta_plan.dart';

/// Resumen compacto del consumo mensual de comprobantes (toca para ver
/// el detalle en "Mi empresa").
class ResumenPlan extends StatelessWidget {
  const ResumenPlan({super.key, required this.estado, required this.onTap});

  final EstadoSuscripcion estado;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Comprobantes del mes',
                    style: tema.bodySmall
                        ?.copyWith(color: AppColors.textoSecundario),
                  ),
                ),
                Text(
                  '${estado.emitidosMes} / ${estado.limiteMes}',
                  style: tema.bodySmall?.copyWith(
                    color: AppColors.textoPrincipal,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: estado.progreso,
                minHeight: 5,
                backgroundColor: AppColors.borde,
                color: TarjetaPlan.colorProgreso(estado.progreso),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
