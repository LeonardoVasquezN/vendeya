import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/formato.dart';
import '../controllers/venta_controller.dart';
import '../models/tipos_venta.dart';
import 'estilos_pos.dart';
import 'selector_cliente_sheet.dart';

/// Panel inferior: cliente, comprobante, pago, total y botón de cobrar.
class PanelCobro extends StatelessWidget {
  const PanelCobro({super.key, required this.ctrl});

  final VentaController ctrl;

  Future<void> _elegirCliente(BuildContext context) async {
    final sel = await elegirCliente(context);
    if (sel != null) ctrl.elegirCliente(sel.cliente);
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final bloqueo = ctrl.motivoBloqueo;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(
        color: AppColors.superficie,
        border: Border(top: BorderSide(color: AppColors.borde)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (ctrl.avisoSuscripcion != null) ...[
            _AvisoPlan(mensaje: ctrl.avisoSuscripcion!),
            const SizedBox(height: 8),
          ],
          InkWell(
            onTap: ctrl.procesando ? null : () => _elegirCliente(context),
            borderRadius: BorderRadius.circular(8),
            child: Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: AppColors.fondo,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.borde),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.userRound,
                      size: 18, color: AppColors.textoSecundario),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      ctrl.cliente?.nombre ?? 'Clientes varios',
                      overflow: TextOverflow.ellipsis,
                      style: tema.bodyLarge,
                    ),
                  ),
                  const Icon(LucideIcons.chevronDown,
                      size: 18, color: AppColors.textoSecundario),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<TipoComprobante>(
                  key: ValueKey('tipo-${ctrl.tipo.valor}'),
                  initialValue: ctrl.tipo,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Comprobante'),
                  items: [
                    for (final t in ctrl.tiposDisponibles)
                      DropdownMenuItem(value: t, child: Text(t.etiqueta)),
                  ],
                  onChanged: ctrl.procesando
                      ? null
                      : (t) => t == null ? null : ctrl.elegirTipo(t),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<FormaPago>(
                  key: ValueKey('pago-${ctrl.formaPago.valor}'),
                  initialValue: ctrl.formaPago,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Pago'),
                  items: [
                    for (final f in FormaPago.values)
                      DropdownMenuItem(value: f, child: Text(f.etiqueta)),
                  ],
                  onChanged: ctrl.procesando
                      ? null
                      : (f) => f == null ? null : ctrl.elegirPago(f),
                ),
              ),
            ],
          ),
          if (ctrl.errorCobro != null) ...[
            const SizedBox(height: 8),
            Text(ctrl.errorCobro!,
                style: tema.bodySmall?.copyWith(color: AppColors.error)),
          ] else if (bloqueo != null &&
              bloqueo != ctrl.avisoSuscripcion &&
              ctrl.items.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(bloqueo,
                style:
                    tema.bodySmall?.copyWith(color: AppColors.textoSecundario)),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Total · ${ctrl.unidades} u.', style: tema.bodySmall),
                    Text(Formato.moneda(ctrl.total),
                        style: tema.headlineMedium?.merge(cifras)),
                  ],
                ),
              ),
              SizedBox(
                height: 52,
                child: FilledButton.icon(
                  // El tema fija ancho infinito; dentro de un Row hay que acotarlo.
                  style: FilledButton.styleFrom(
                      minimumSize: const Size(140, 52)),
                  onPressed: ctrl.puedeCobrar ? ctrl.cobrar : null,
                  icon: ctrl.procesando
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : const Icon(LucideIcons.check, size: 20),
                  label: Text(ctrl.procesando
                      ? 'Procesando…'
                      : (ctrl.errorCobro != null ? 'Reintentar' : 'Cobrar')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Aviso de plan vencido / límite alcanzado (la Nota de venta sigue libre).
class _AvisoPlan extends StatelessWidget {
  const _AvisoPlan({required this.mensaje});

  final String mensaje;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.fondo,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.advertencia),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(LucideIcons.triangleAlert,
              size: 18, color: AppColors.advertencia),
          const SizedBox(width: 8),
          Expanded(
            child: Text(mensaje,
                style: tema.bodySmall
                    ?.copyWith(color: AppColors.textoPrincipal)),
          ),
        ],
      ),
    );
  }
}
