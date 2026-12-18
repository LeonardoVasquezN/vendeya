import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/utils/formato.dart';
import '../../../core/widgets/estado_mensaje.dart';
import '../../empresa/models/empresa.dart';
import '../../empresa/repositories/empresa_repository.dart';
import '../../impresion/models/ticket_venta.dart';
import '../../impresion/screens/configurar_impresora_screen.dart';
import '../../impresion/services/impresora_service.dart';
import '../models/venta_historial.dart';
import '../repositories/historial_repository.dart';
import '../services/facturacion_service.dart';
import '../widgets/badge_estado.dart';
import '../widgets/estilos_pos.dart';

/// Detalle de una venta guardada: reimpresión y anulación de notas de venta.
class VentaDetalleScreen extends StatefulWidget {
  const VentaDetalleScreen({
    super.key,
    required this.venta,
    required this.onActualizada,
  });

  final VentaHistorial venta;

  /// Avisa al historial cuando la venta cambia (p. ej. se anuló).
  final void Function(VentaHistorial) onActualizada;

  @override
  State<VentaDetalleScreen> createState() => _VentaDetalleScreenState();
}

class _VentaDetalleScreenState extends State<VentaDetalleScreen> {
  final _repo = HistorialRepository();
  final _empresas = EmpresaRepository();
  final _facturacion = FacturacionService();

  late VentaHistorial _venta = widget.venta;
  Empresa? _empresa;
  List<ItemVentaHistorial>? _items;
  String? _error;
  bool _cargando = true;
  bool _imprimiendo = false;
  bool _anulando = false;
  bool _enviandoSunat = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final empresa = _empresa ?? await _empresas.obtenerMiEmpresa();
      final items = await _repo.items(empresaId: empresa.id, ventaId: _venta.id);
      if (!mounted) return;
      setState(() {
        _empresa = empresa;
        _items = items;
        _cargando = false;
      });
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.mensaje;
        _cargando = false;
      });
    }
  }

  void _aviso(String texto, {SnackBarAction? accion}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(texto), action: accion));
  }

  /// Reimprime con los datos guardados (fecha real de la BD). No crea venta.
  Future<void> _reimprimir() async {
    final empresa = _empresa;
    final items = _items;
    if (_imprimiendo || empresa == null || items == null) return;
    setState(() => _imprimiendo = true);
    final v = _venta;
    final ticket = TicketVenta(
      empresa: empresa,
      tipo: v.tipo,
      correlativo: v.correlativo,
      fecha: v.fechaEmision,
      total: v.total,
      formaPago: v.formaPago,
      cliente: v.cliente,
      // Solo comprobantes ya aceptados llevan hash en el pie.
      hashSunat: v.estadoSunat == 'ACEPTADA' ? v.lucodeHash : null,
      items: [
        for (final i in items)
          TicketItem(
            cantidad: i.cantidad.round(),
            descripcion: i.descripcion,
            precioUnitario: i.precioUnitario,
            subtotal: i.subtotal,
          ),
      ],
    );
    try {
      await ImpresoraService.instancia.imprimirTicketVenta(ticket);
    } on AppException catch (e) {
      if (mounted) {
        _aviso(
          e.mensaje,
          accion: SnackBarAction(
            label: 'Configurar',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const ConfigurarImpresoraScreen(),
              ),
            ),
          ),
        );
      }
    }
    if (mounted) setState(() => _imprimiendo = false);
  }

  /// Envía o reintenta a SUNAT. No toca la venta ni su correlativo.
  Future<void> _enviarSunat() async {
    if (_enviandoSunat || !_venta.puedeEnviarSunat) return;
    setState(() => _enviandoSunat = true);
    try {
      final r = await _facturacion.emitir(_venta.id);
      final actualizada = _venta.conSunat(
        r.estadoSunat,
        hash: r.hash,
        enlacePdf: r.enlacePdf,
        mensaje: r.mensaje,
      );
      widget.onActualizada(actualizada);
      if (!mounted) return;
      setState(() => _venta = actualizada);
      _aviso(
        r.aceptada
            ? '${actualizada.correlativo} aceptada por SUNAT.'
            : (r.mensaje ?? 'SUNAT: ${r.estadoSunat}'),
      );
    } on AppException catch (e) {
      if (mounted) _aviso(e.mensaje);
    }
    if (mounted) setState(() => _enviandoSunat = false);
  }

  Future<void> _anular() async {
    final empresa = _empresa;
    if (_anulando || empresa == null || !_venta.puedeAnularse) return;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Anular venta'),
        content: Text(
          '¿Seguro que deseas anular ${_venta.correlativo}? '
          'Esta acción no se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Anular'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;
    setState(() => _anulando = true);
    try {
      await _repo.anularNotaVenta(empresaId: empresa.id, ventaId: _venta.id);
      final actualizada = _venta.conEstado('ANULADA');
      widget.onActualizada(actualizada);
      if (!mounted) return;
      setState(() => _venta = actualizada);
      _aviso('${actualizada.correlativo} anulada.');
    } on AppException catch (e) {
      if (mounted) _aviso(e.mensaje);
    }
    if (mounted) setState(() => _anulando = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_venta.correlativo)),
      body: _cuerpo(),
    );
  }

  Widget _cuerpo() {
    if (_cargando) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return EstadoMensaje(
        icono: LucideIcons.circleAlert,
        color: AppColors.error,
        mensaje: _error!,
        accionTexto: 'Reintentar',
        accionIcono: LucideIcons.refreshCw,
        onAccion: _cargar,
      );
    }
    final tema = Theme.of(context).textTheme;
    final v = _venta;
    final items = _items!;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(_empresa!.nombreVisible, style: tema.titleMedium),
              if (_empresa!.ruc?.trim().isNotEmpty ?? false)
                Text('RUC ${_empresa!.ruc!.trim()}',
                    style: tema.bodySmall
                        ?.copyWith(color: AppColors.textoSecundario)),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(v.tipo.etiqueta, style: tema.bodyMedium),
                  ),
                  BadgeEstado(estado: v.estadoVisible),
                ],
              ),
              const SizedBox(height: 4),
              Text(v.correlativo, style: tema.headlineMedium?.merge(cifras)),
              const SizedBox(height: 16),
              _Dato('Fecha', FormatoFecha.fecha(v.fechaEmision)),
              _Dato('Hora', FormatoFecha.hora(v.fechaEmision)),
              _Dato('Cliente', v.cliente?.nombre ?? 'Público general'),
              if (v.cliente != null &&
                  v.cliente!.documentoVisible != v.cliente!.tipoDocumento.etiqueta)
                _Dato('Documento', v.cliente!.documentoVisible),
              _Dato('Pago', v.formaPago.etiqueta),
              _Dato('Estado', v.estado),
              if (v.estadoSunat != null) _Dato('Estado SUNAT', v.estadoSunat!),
              if (v.esElectronico &&
                  (v.estadoSunat == 'ACEPTADA' || v.estadoSunat == 'RECHAZADA')) ...[
                if (v.lucodeHash?.isNotEmpty ?? false)
                  _Dato('Hash', v.lucodeHash!),
                if (v.mensajeSunat?.isNotEmpty ?? false)
                  _Dato('Mensaje', v.mensajeSunat!),
              ],
              const SizedBox(height: 16),
              const Divider(height: 1, color: AppColors.borde),
              for (final i in items) _LineaItem(item: i),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Total', style: tema.titleMedium),
                  Text(Formato.moneda(v.total),
                      style: tema.headlineMedium?.merge(cifras)),
                ],
              ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 52,
                  child: FilledButton.icon(
                    onPressed: _imprimiendo ? null : _reimprimir,
                    icon: _imprimiendo
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(LucideIcons.printer, size: 20),
                    label: const Text('Reimprimir ticket'),
                  ),
                ),
                if (v.puedeEnviarSunat) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 52,
                    child: OutlinedButton.icon(
                      onPressed: _enviandoSunat ? null : _enviarSunat,
                      icon: _enviandoSunat
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(LucideIcons.send, size: 20),
                      label: const Text('Enviar / Reintentar SUNAT'),
                    ),
                  ),
                ],
                ..._accionAnular(),
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _accionAnular() {
    final v = _venta;
    if (v.anulada) return const [];
    if (v.puedeAnularse) {
      return [
        const SizedBox(height: 8),
        SizedBox(
          height: 52,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.error,
              side: const BorderSide(color: AppColors.error),
            ),
            onPressed: _anulando ? null : _anular,
            icon: _anulando
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(LucideIcons.ban, size: 20),
            label: const Text('Anular venta'),
          ),
        ),
      ];
    }
    return [
      const SizedBox(height: 12),
      Text(
        'Las boletas/facturas se anulan mediante nota de crédito o '
        'comunicación de baja desde SUNAT.',
        textAlign: TextAlign.center,
        style: Theme.of(context)
            .textTheme
            .bodySmall
            ?.copyWith(color: AppColors.textoSecundario),
      ),
    ];
  }
}

class _Dato extends StatelessWidget {
  const _Dato(this.etiqueta, this.valor);

  final String etiqueta;
  final String valor;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 104,
            child: Text(etiqueta,
                style: tema.bodyMedium
                    ?.copyWith(color: AppColors.textoSecundario)),
          ),
          Expanded(child: Text(valor, style: tema.bodyMedium?.merge(cifras))),
        ],
      ),
    );
  }
}

class _LineaItem extends StatelessWidget {
  const _LineaItem({required this.item});

  final ItemVentaHistorial item;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.borde)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.descripcion, style: tema.bodyLarge),
                Text(
                  '${Formato.cantidad(item.cantidad)} x '
                  '${Formato.moneda(item.precioUnitario)}',
                  style: tema.bodySmall
                      ?.merge(cifras)
                      .copyWith(color: AppColors.textoSecundario),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(Formato.moneda(item.subtotal),
              style: tema.bodyLarge?.merge(cifras)),
        ],
      ),
    );
  }
}
