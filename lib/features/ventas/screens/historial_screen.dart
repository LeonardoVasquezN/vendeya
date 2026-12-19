import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/estado_mensaje.dart';
import '../controllers/historial_controller.dart';
import '../models/tipos_venta.dart';
import '../repositories/historial_repository.dart';
import '../widgets/venta_tile.dart';
import 'venta_detalle_screen.dart';

/// Historial de ventas de la empresa (más recientes primero).
class HistorialScreen extends StatefulWidget {
  const HistorialScreen({super.key});

  @override
  State<HistorialScreen> createState() => _HistorialScreenState();
}

class _HistorialScreenState extends State<HistorialScreen> {
  final _c = HistorialController();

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

  Future<void> _abrir(int i) async {
    final venta = _c.ventas[i];
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => VentaDetalleScreen(
          venta: venta,
          onActualizada: _c.reemplazar,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Historial de ventas')),
      body: ListenableBuilder(
        listenable: _c,
        builder: (context, _) => Column(
          children: [
            _Filtros(controller: _c),
            const Divider(height: 1, color: AppColors.borde),
            Expanded(child: _cuerpo()),
          ],
        ),
      ),
    );
  }

  Widget _cuerpo() {
    if (_c.cargando) return const Center(child: CircularProgressIndicator());
    if (_c.error != null && _c.ventas.isEmpty) {
      return EstadoMensaje(
        icono: LucideIcons.circleAlert,
        color: AppColors.error,
        mensaje: _c.error!,
        accionTexto: 'Reintentar',
        accionIcono: LucideIcons.refreshCw,
        onAccion: _c.cargar,
      );
    }
    if (_c.ventas.isEmpty) {
      return const EstadoMensaje(
        icono: LucideIcons.receipt,
        mensaje: 'No hay ventas con estos filtros.',
      );
    }
    final hayPie = _c.hayMas || _c.error != null;
    return RefreshIndicator(
      onRefresh: _c.cargar,
      child: ListView.separated(
        itemCount: _c.ventas.length + (hayPie ? 1 : 0),
        separatorBuilder: (_, _) =>
            const Divider(height: 1, color: AppColors.borde),
        itemBuilder: (context, i) {
          if (i < _c.ventas.length) {
            return VentaTile(venta: _c.ventas[i], onTap: () => _abrir(i));
          }
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                if (_c.error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(_c.error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.error)),
                  ),
                _c.cargandoMas
                    ? const CircularProgressIndicator()
                    : OutlinedButton(
                        onPressed: _c.cargarMas,
                        child: const Text('Cargar más'),
                      ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Filtros extends StatelessWidget {
  const _Filtros({required this.controller});

  final HistorialController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final f in FiltroFecha.values) ...[
                  ChoiceChip(
                    label: Text(f.etiqueta),
                    selected: c.fecha == f,
                    onSelected: (_) => c.cambiarFiltros(fecha: f),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<TipoComprobante?>(
                  initialValue: c.tipo,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Comprobante',
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Todos')),
                    for (final t in TipoComprobante.values)
                      DropdownMenuItem(value: t, child: Text(t.valor)),
                  ],
                  onChanged: (v) => c.cambiarFiltros(tipo: (v,)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<FormaPago?>(
                  initialValue: c.formaPago,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Pago',
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Todos')),
                    for (final p in FormaPago.values)
                      DropdownMenuItem(value: p, child: Text(p.etiqueta)),
                  ],
                  onChanged: (v) => c.cambiarFiltros(formaPago: (v,)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
