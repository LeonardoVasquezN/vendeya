import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/formato.dart';
import '../models/estado_suscripcion.dart';

/// "Plan y comprobantes": consumo mensual y vigencia (solo lectura).
class TarjetaPlan extends StatelessWidget {
  const TarjetaPlan({super.key, required this.estado, this.error});

  final EstadoSuscripcion? estado;

  /// Mensaje si no se pudo cargar el estado.
  final String? error;

  static Color colorProgreso(double p) {
    if (p >= 1) return AppColors.error;
    if (p >= 0.8) return AppColors.advertencia;
    return AppColors.exito;
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final e = estado;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.superficie,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borde),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Plan y comprobantes', style: tema.titleMedium),
          const SizedBox(height: 12),
          if (e == null)
            Text(
              error ?? 'No se pudo cargar el plan.',
              style: tema.bodyMedium?.copyWith(color: AppColors.textoSecundario),
            )
          else ...[
            Text(
              '${e.emitidosMes} / ${e.limiteMes} comprobantes este mes',
              style: tema.bodyLarge?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: e.progreso,
                minHeight: 8,
                backgroundColor: AppColors.borde,
                color: colorProgreso(e.progreso),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Se renueva el ${_ddmm(e.fechaRenovacion)}',
              style: tema.bodySmall?.copyWith(color: AppColors.textoSecundario),
            ),
            const SizedBox(height: 2),
            Text(
              e.suscripcionVencida
                  ? 'Plan vencido el ${FormatoFecha.fecha(e.planVenceEl)}'
                  : 'Plan vigente hasta ${FormatoFecha.fecha(e.planVenceEl)}',
              style: tema.bodySmall?.copyWith(
                color: e.suscripcionVencida
                    ? AppColors.error
                    : AppColors.textoSecundario,
              ),
            ),
            if (e.motivoBloqueo != null) ...[
              const SizedBox(height: 8),
              Text(
                e.motivoBloqueo!,
                style: tema.bodySmall?.copyWith(color: AppColors.error),
              ),
            ],
          ],
        ],
      ),
    );
  }

  static String _ddmm(DateTime f) =>
      '${f.day.toString().padLeft(2, '0')}/${f.month.toString().padLeft(2, '0')}';
}
