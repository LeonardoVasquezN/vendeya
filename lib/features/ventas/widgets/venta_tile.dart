import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/formato.dart';
import '../models/venta_historial.dart';
import 'badge_estado.dart';
import 'estilos_pos.dart';

/// Fila compacta de una venta en el historial.
class VentaTile extends StatelessWidget {
  const VentaTile({super.key, required this.venta, required this.onTap});

  final VentaHistorial venta;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final secundario =
        tema.bodySmall?.copyWith(color: AppColors.textoSecundario);
    final tachado = venta.anulada ? TextDecoration.lineThrough : null;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(venta.correlativo,
                      style: tema.titleMedium?.merge(cifras)),
                  const SizedBox(height: 2),
                  Text(
                    '${FormatoFecha.fechaHora(venta.fechaEmision)} · '
                    '${venta.tipo.etiqueta}',
                    style: secundario?.merge(cifras),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    venta.cliente?.nombre ?? 'Público general',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tema.bodyMedium,
                  ),
                  Text(venta.formaPago.etiqueta, style: secundario),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  Formato.moneda(venta.total),
                  style: tema.titleMedium
                      ?.merge(cifras)
                      .copyWith(decoration: tachado),
                ),
                const SizedBox(height: 6),
                BadgeEstado(estado: venta.estadoVisible),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
