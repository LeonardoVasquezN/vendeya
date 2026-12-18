import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/formato.dart';
import '../../../core/errors/app_exception.dart';
import '../../impresion/models/ticket_venta.dart';
import '../../impresion/screens/configurar_impresora_screen.dart';
import '../../impresion/services/impresora_service.dart';
import '../models/tipos_venta.dart';
import '../models/venta_historial.dart';
import '../models/venta_registrada.dart';
import '../services/facturacion_service.dart';
import 'badge_estado.dart';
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
  final _facturacion = FacturacionService();
  bool _imprimiendo = false;
  bool _enviando = false;

  // Estado SUNAT local: una venta recién registrada arranca PENDIENTE.
  String _estadoSunat = 'PENDIENTE';
  String? _mensajeSunat;
  late TicketVenta? _ticket = widget.ticket;

  VentaRegistrada get venta => widget.venta;

  bool get _esElectronico => venta.tipo != TipoComprobante.notaVenta;
  bool get _puedeEnviar =>
      _esElectronico && (_estadoSunat == 'PENDIENTE' || _estadoSunat == 'ERROR');

  EstadoVisible get _estadoVisible => switch (_estadoSunat) {
        'ACEPTADA' => EstadoVisible.emitida,
        'RECHAZADA' => EstadoVisible.rechazada,
        'ERROR' => EstadoVisible.error,
        _ => EstadoVisible.pendiente,
      };

  /// Envía/reintenta a SUNAT. Solo cambia el estado SUNAT: la venta ya está
  /// guardada y el ticket sigue disponible pase lo que pase.
  Future<void> _enviarSunat() async {
    if (_enviando || !_puedeEnviar) return;
    setState(() {
      _enviando = true;
      _mensajeSunat = null;
    });
    try {
      final r = await _facturacion.emitir(venta.id);
      if (!mounted) return;
      setState(() {
        _estadoSunat = r.estadoSunat;
        _mensajeSunat = r.mensaje;
        if (r.aceptada) _ticket = _ticket?.conHash(r.hash);
      });
    } on AppException catch (e) {
      if (mounted) setState(() => _mensajeSunat = e.mensaje);
    }
    if (mounted) setState(() => _enviando = false);
  }

  /// Imprime sin tocar la venta: un fallo solo muestra un aviso.
  Future<void> _imprimir() async {
    final t = _ticket;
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
          if (_esElectronico) ..._seccionSunat(tema),
          const SizedBox(height: 32),
          SizedBox(
            height: 52,
            child: OutlinedButton.icon(
              onPressed: (_imprimiendo || _ticket == null)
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

  List<Widget> _seccionSunat(TextTheme tema) {
    final conFalla = _estadoSunat == 'RECHAZADA' || _estadoSunat == 'ERROR';
    return [
      const SizedBox(height: 20),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('SUNAT  ',
              style: tema.bodyMedium?.copyWith(color: AppColors.textoSecundario)),
          BadgeEstado(estado: _estadoVisible),
        ],
      ),
      if (_mensajeSunat != null) ...[
        const SizedBox(height: 8),
        Text(
          _mensajeSunat!,
          textAlign: TextAlign.center,
          style: tema.bodySmall?.copyWith(
            color: conFalla ? AppColors.error : AppColors.textoSecundario,
          ),
        ),
      ],
      if (_puedeEnviar) ...[
        const SizedBox(height: 12),
        SizedBox(
          height: 52,
          child: FilledButton.icon(
            onPressed: _enviando ? null : _enviarSunat,
            icon: _enviando
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    _estadoSunat == 'ERROR'
                        ? LucideIcons.refreshCw
                        : LucideIcons.send,
                    size: 20,
                  ),
            label: Text(
              _estadoSunat == 'ERROR' ? 'Reintentar SUNAT' : 'Enviar a SUNAT',
            ),
          ),
        ),
      ],
    ];
  }
}
