import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/formato.dart';
import '../../../core/errors/app_exception.dart';
import '../../impresion/models/ticket_venta.dart';
import '../../impresion/screens/configurar_impresora_screen.dart';
import '../../impresion/services/impresora_service.dart';
import '../models/venta_registrada.dart';
import 'estilos_pos.dart';

/// Confirmación tras registrar la venta.
class VentaConfirmada extends StatefulWidget {
  const VentaConfirmada({
    super.key,
    required this.venta,
    required this.ticket,
    required this.onNueva,
    required this.onSalir,
  });

  final VentaRegistrada venta;

  /// null si no se pudo cargar la empresa: no se puede imprimir.
  final TicketVenta? ticket;
  final VoidCallback onNueva;
  final VoidCallback onSalir;

  @override
  State<VentaConfirmada> createState() => _VentaConfirmadaState();
}

class _VentaConfirmadaState extends State<VentaConfirmada> {
  bool _imprimiendo = false;

  VentaRegistrada get venta => widget.venta;

  /// Imprime sin tocar la venta: un fallo solo muestra un aviso.
  Future<void> _imprimir() async {
    final t = widget.ticket;
    if (_imprimiendo || t == null) return;
    setState(() => _imprimiendo = true);
    final msg = ScaffoldMessenger.of(context);
    try {
      await ImpresoraService.instancia.imprimirTicketVenta(t);
    } on AppException catch (e) {
      msg
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(e.mensaje),
            action: SnackBarAction(
              label: 'Configurar',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const ConfigurarImpresoraScreen(),
                ),
              ),
            ),
          ),
        );
    }
    if (mounted) setState(() => _imprimiendo = false);
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(
            LucideIcons.circleCheck,
            size: 48,
            color: AppColors.primario,
          ),
          const SizedBox(height: 16),
          Text(
            'Venta registrada',
            textAlign: TextAlign.center,
            style: tema.headlineMedium,
          ),
          const SizedBox(height: 4),
          Text(
            venta.tipo.etiqueta,
            textAlign: TextAlign.center,
            style: tema.bodyMedium?.copyWith(color: AppColors.textoSecundario),
          ),
          const SizedBox(height: 16),
          Text(
            venta.correlativo,
            textAlign: TextAlign.center,
            style: tema.titleLarge?.merge(cifras),
          ),
          const SizedBox(height: 4),
          Text(
            Formato.moneda(venta.total),
            textAlign: TextAlign.center,
            style: tema.headlineMedium?.merge(cifras),
          ),
          const SizedBox(height: 32),
          SizedBox(
            height: 52,
            child: OutlinedButton.icon(
              onPressed: (_imprimiendo || widget.ticket == null)
                  ? null
                  : _imprimir,
              icon: _imprimiendo
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(LucideIcons.printer, size: 20),
              label: const Text('Imprimir ticket'),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 52,
            child: FilledButton.icon(
              onPressed: widget.onNueva,
              icon: const Icon(LucideIcons.plus, size: 20),
              label: const Text('Nueva venta'),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: widget.onSalir,
            child: const Text('Volver al inicio'),
          ),
        ],
      ),
    );
  }
}
