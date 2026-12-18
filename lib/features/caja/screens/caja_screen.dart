import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/formato.dart';
import '../../../core/widgets/estado_mensaje.dart';
import '../../ventas/models/tipos_venta.dart';
import '../controllers/caja_controller.dart';
import '../models/resumen_caja.dart';
import '../widgets/panel_turno.dart';

/// Resumen de caja de un día: turno de caja, total, desglose por pago y por
/// comprobante.
class CajaScreen extends StatefulWidget {
  const CajaScreen({super.key});

  @override
  State<CajaScreen> createState() => _CajaScreenState();
}

class _CajaScreenState extends State<CajaScreen> {
  final _c = CajaController();

  @override
  void initState() {
    super.initState();
    _c.cargar();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _elegirDelCalendario() async {
    final hoy = DateTime.now();
    final elegida = await showDatePicker(
      context: context,
      initialDate: _c.fecha,
      firstDate: DateTime(2020),
      lastDate: DateTime(hoy.year, hoy.month, hoy.day),
    );
    if (elegida != null) _c.elegirFecha(elegida);
  }

  Future<void> _imprimir() async {
    final error = await _c.imprimir();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(error ?? 'Resumen enviado a la impresora.')),
    );
  }

  Future<void> _compartir() async {
    final texto = _c.textoReporte();
    if (texto == null) return;
    await SharePlus.instance.share(ShareParams(text: texto));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Caja')),
      body: ListenableBuilder(
        listenable: _c,
        builder: (context, _) => Column(
          children: [
            _SelectorFecha(controller: _c, onCalendario: _elegirDelCalendario),
            const Divider(height: 1, color: AppColors.borde),
            Expanded(child: _cuerpo()),
          ],
        ),
      ),
      bottomNavigationBar: ListenableBuilder(
        listenable: _c,
        builder: (context, _) {
          if (_c.resumen == null) return const SizedBox.shrink();
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _c.imprimiendo ? null : _imprimir,
                      icon: const Icon(LucideIcons.printer, size: 20),
                      label: Text(
                        _c.imprimiendo ? 'Imprimiendo...' : 'Imprimir',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _compartir,
                      icon: const Icon(LucideIcons.share2, size: 20),
                      label: const Text('Compartir reporte'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _cuerpo() {
    if (_c.cargando && _c.resumen == null && _c.turno == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final r = _c.resumen;
    return RefreshIndicator(
      onRefresh: _c.cargar,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          PanelTurno(controller: _c),
          const SizedBox(height: 24),
          if (_c.error != null)
            EstadoMensaje(
              icono: LucideIcons.circleAlert,
              color: AppColors.error,
              mensaje: _c.error!,
              accionTexto: 'Reintentar',
              accionIcono: LucideIcons.refreshCw,
              onAccion: _c.cargar,
            )
          else if (r != null)
            ..._resumen(r),
        ],
      ),
    );
  }

  List<Widget> _resumen(ResumenCaja r) {
    return [
      _Total(resumen: r),
      if (r.sinVentas)
        const Padding(
          padding: EdgeInsets.only(top: 32),
          child: EstadoMensaje(
            icono: LucideIcons.receipt,
            mensaje: 'No hay ventas en esta fecha.',
          ),
        )
      else ...[
        const SizedBox(height: 24),
        _Seccion(
          titulo: 'Forma de pago',
          filas: [
            for (final p in FormaPago.values)
              if (r.porPago[p] != null)
                _Fila(p.etiqueta, Formato.moneda(r.porPago[p]!)),
          ],
        ),
        const SizedBox(height: 24),
        _Seccion(
          titulo: 'Comprobantes',
          filas: [
            for (final t in TipoComprobante.values)
              if (r.cantidadPorTipo[t] != null)
                _Fila(t.etiqueta, '${r.cantidadPorTipo[t]}'),
            _Fila('Anuladas (no suman)', '${r.anuladas}'),
          ],
        ),
        if (r.haySunatPorRevisar) ...[
          const SizedBox(height: 24),
          _Seccion(
            titulo: 'SUNAT por revisar',
            filas: [
              if (r.sunatPendientes > 0)
                _Fila('Pendientes', '${r.sunatPendientes}'),
              if (r.sunatConError > 0)
                _Fila(
                  'Con error',
                  '${r.sunatConError}',
                  color: AppColors.error,
                ),
              if (r.sunatRechazadas > 0)
                _Fila(
                  'Rechazadas',
                  '${r.sunatRechazadas}',
                  color: AppColors.error,
                ),
            ],
          ),
        ],
      ],
    ];
  }
}

class _SelectorFecha extends StatelessWidget {
  const _SelectorFecha({required this.controller, required this.onCalendario});

  final CajaController controller;
  final VoidCallback onCalendario;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final otra = !c.esHoy && !c.esAyer;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        children: [
          ChoiceChip(
            label: const Text('Hoy'),
            selected: c.esHoy,
            onSelected: (_) => c.elegirFecha(DateTime.now()),
          ),
          const SizedBox(width: 8),
          ChoiceChip(
            label: const Text('Ayer'),
            selected: c.esAyer,
            onSelected: (_) =>
                c.elegirFecha(DateTime.now().subtract(const Duration(days: 1))),
          ),
          const SizedBox(width: 8),
          ChoiceChip(
            avatar: const Icon(LucideIcons.calendar, size: 16),
            label: Text(otra ? FormatoFecha.fecha(c.fecha) : 'Fecha'),
            selected: otra,
            onSelected: (_) => onCalendario(),
          ),
        ],
      ),
    );
  }
}

class _Total extends StatelessWidget {
  const _Total({required this.resumen});

  final ResumenCaja resumen;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Total vendido', style: tema.bodySmall),
        const SizedBox(height: 4),
        Text(
          Formato.moneda(resumen.total),
          style: tema.headlineLarge?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${resumen.cantidadVentas} ventas',
          style: tema.bodyMedium?.copyWith(color: AppColors.textoSecundario),
        ),
      ],
    );
  }
}

class _Fila {
  const _Fila(this.etiqueta, this.valor, {this.color});

  final String etiqueta;
  final String valor;
  final Color? color;
}

class _Seccion extends StatelessWidget {
  const _Seccion({required this.titulo, required this.filas});

  final String titulo;
  final List<_Fila> filas;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(titulo, style: tema.titleMedium),
        const SizedBox(height: 4),
        for (final f in filas) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                Expanded(child: Text(f.etiqueta, style: tema.bodyLarge)),
                Text(
                  f.valor,
                  style: tema.bodyLarge?.copyWith(
                    color: f.color,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.borde),
        ],
      ],
    );
  }
}
