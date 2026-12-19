import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/formato.dart';
import '../../productos/models/producto.dart';
import 'estilos_pos.dart';

/// Producto del buscador: un toque lo agrega al carrito.
class ProductoResultadoTile extends StatelessWidget {
  const ProductoResultadoTile({
    super.key,
    required this.producto,
    required this.enCarrito,
    required this.onTap,
  });

  final Producto producto;
  final int enCarrito;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.borde))),
        child: Row(
          children: [
            Expanded(
              child: Text(producto.nombre,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: tema.titleMedium),
            ),
            const SizedBox(width: 12),
            Text(Formato.moneda(producto.precioVenta),
                style: tema.titleMedium?.merge(cifras)),
            const SizedBox(width: 12),
            Badge(
              isLabelVisible: enCarrito > 0,
              label: Text('$enCarrito', style: cifras),
              backgroundColor: AppColors.primario,
              textColor: Colors.white,
              child: Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: Color(0xFFDBEAFE),
                  shape: BoxShape.circle,
                ),
                child: const Icon(LucideIcons.plus,
                    size: 22, color: AppColors.primario),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
