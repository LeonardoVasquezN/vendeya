import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_constants.dart';

/// Acceso a un módulo desde el Home.
class ModuloTile extends StatelessWidget {
  const ModuloTile({
    super.key,
    required this.icono,
    required this.titulo,
    required this.descripcion,
    required this.onTap,
    this.destacado = false,
  });

  final IconData icono;
  final String titulo;
  final String descripcion;
  final VoidCallback onTap;

  /// CTA principal: fondo azul sólido y contenido en blanco.
  final bool destacado;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final colorTexto = destacado ? Colors.white : null;
    return Material(
      color: destacado ? AppColors.primario : AppColors.fondo,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadios.tarjeta),
        side: BorderSide(
            color: destacado ? AppColors.primario : AppColors.borde),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Row(
            children: [
              Icon(icono,
                  size: 24, color: destacado ? Colors.white : AppColors.primario),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(titulo,
                        style: tema.titleMedium?.copyWith(color: colorTexto)),
                    Text(descripcion,
                        style: tema.bodySmall?.copyWith(
                            color: destacado ? Colors.white70 : null)),
                  ],
                ),
              ),
              Icon(LucideIcons.chevronRight,
                  size: 18,
                  color: destacado ? Colors.white : AppColors.textoSecundario),
            ],
          ),
        ),
      ),
    );
  }
}
