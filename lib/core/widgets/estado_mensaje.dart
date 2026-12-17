import 'package:flutter/material.dart';

import '../constants/app_colors.dart';

/// Mensaje centrado (vacío o error) con icono y acción opcional.
class EstadoMensaje extends StatelessWidget {
  const EstadoMensaje({
    super.key,
    required this.icono,
    required this.mensaje,
    this.color = AppColors.textoSecundario,
    this.accionTexto,
    this.accionIcono,
    this.onAccion,
  });

  final IconData icono;
  final String mensaje;
  final Color color;
  final String? accionTexto;
  final IconData? accionIcono;
  final VoidCallback? onAccion;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icono, size: 32, color: color),
            const SizedBox(height: 12),
            Text(mensaje,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge),
            if (accionTexto != null && onAccion != null) ...[
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: onAccion,
                icon: Icon(accionIcono, size: 18),
                label: Text(accionTexto!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
