import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../models/venta_historial.dart';

/// Etiqueta plana (borde + texto) del estado de una venta.
class BadgeEstado extends StatelessWidget {
  const BadgeEstado({super.key, required this.estado});

  final EstadoVisible estado;

  (String, Color) get _datos => switch (estado) {
        EstadoVisible.emitida => ('EMITIDA', const Color(0xFF15803D)),
        EstadoVisible.anulada => ('ANULADA', AppColors.error),
        EstadoVisible.pendiente => ('PENDIENTE', const Color(0xFFB45309)),
        EstadoVisible.rechazada => ('RECHAZADA', AppColors.error),
        EstadoVisible.error => ('ERROR', AppColors.error),
      };

  @override
  Widget build(BuildContext context) {
    final (texto, color) = _datos;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        texto,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}
