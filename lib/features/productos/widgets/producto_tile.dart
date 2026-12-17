import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/formato.dart';
import '../models/producto.dart';

/// Fila compacta de producto: nombre, costo y precio de venta.
class ProductoTile extends StatelessWidget {
  const ProductoTile({super.key, required this.producto, required this.onTap});

  final Producto producto;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final atenuado = !producto.activo;
    final colorTexto =
        atenuado ? AppColors.textoSecundario : AppColors.textoPrincipal;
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
                  Text(producto.nombre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tema.titleMedium?.copyWith(color: colorTexto)),
                  const SizedBox(height: 2),
                  Text(
                    atenuado
                        ? 'Inactivo · Costo ${Formato.moneda(producto.precioCompra)}'
                        : 'Costo ${Formato.moneda(producto.precioCompra)}',
                    style: tema.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(Formato.moneda(producto.precioVenta),
                style: tema.titleMedium?.copyWith(color: colorTexto)),
            const SizedBox(width: 4),
            const Icon(LucideIcons.chevronRight,
                size: 18, color: AppColors.textoSecundario),
          ],
        ),
      ),
    );
  }
}
