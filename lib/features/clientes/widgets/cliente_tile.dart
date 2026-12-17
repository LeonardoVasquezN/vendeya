import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../models/cliente.dart';

/// Fila compacta de cliente: nombre, documento y teléfono.
class ClienteTile extends StatelessWidget {
  const ClienteTile({super.key, required this.cliente, required this.onTap});

  final Cliente cliente;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final tel = cliente.telefono?.trim() ?? '';
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(cliente.nombre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tema.titleMedium),
                  const SizedBox(height: 2),
                  Text(
                    tel.isEmpty
                        ? cliente.documentoVisible
                        : '${cliente.documentoVisible} · $tel',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tema.bodySmall,
                  ),
                ],
              ),
            ),
            const Icon(LucideIcons.chevronRight,
                size: 18, color: AppColors.textoSecundario),
          ],
        ),
      ),
    );
  }
}
