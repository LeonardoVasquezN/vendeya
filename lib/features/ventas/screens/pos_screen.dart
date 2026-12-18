import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/campo_busqueda.dart';
import '../../../core/widgets/estado_mensaje.dart';
import '../controllers/venta_controller.dart';
import '../models/venta_registrada.dart';
import '../widgets/item_carrito_tile.dart';
import '../widgets/panel_cobro.dart';
import '../widgets/producto_resultado_tile.dart';
import '../widgets/venta_confirmada.dart';

/// Nueva venta (POS): buscar, armar carrito y cobrar.
class PosScreen extends StatefulWidget {
  const PosScreen({super.key});

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  final _ctrl = VentaController();
  final _busqueda = TextEditingController();
  // true mientras el campo de búsqueda tiene el foco.
  bool _enfocado = false;

  @override
  void initState() {
    super.initState();
    _ctrl.iniciar();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _busqueda.dispose();
    super.dispose();
  }

  void _nueva() {
    // Al mostrarse la confirmación el campo se destruye con el foco puesto y
    // nunca avisa que lo perdió: se reinicia aquí para no bloquear el "atrás".
    FocusManager.instance.primaryFocus?.unfocus();
    _enfocado = false;
    _busqueda.clear();
    _ctrl.buscar('');
    _ctrl.nuevaVenta();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _ctrl,
      builder: (context, _) {
        final venta = _ctrl.resultado;
        // En la confirmación no existe el buscador: ignora un foco obsoleto.
        final enfocado = _enfocado && venta == null;
        return PopScope(
          // No salir por accidente con una venta a medio armar.
          canPop: (_ctrl.items.isEmpty || venta != null) && !enfocado,
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop) return;
            // Primero se cierra el buscador (vuelve al carrito).
            if (enfocado) {
              FocusScope.of(context).unfocus();
              return;
            }
            final salir = await showDialog<bool>(
              context: context,
              builder: (c) => AlertDialog(
                title: const Text('¿Descartar la venta?'),
                content: const Text('El carrito se perderá.'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(c).pop(false),
                    child: const Text('Seguir'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(c).pop(true),
                    child: const Text('Descartar'),
                  ),
                ],
              ),
            );
            if (salir == true && context.mounted) {
              _ctrl.nuevaVenta();
              Navigator.of(context).pop();
            }
          },
          child: Scaffold(
            appBar: AppBar(title: const Text('Nueva venta')),
            body: SafeArea(child: _cuerpo(venta)),
          ),
        );
      },
    );
  }

  Widget _cuerpo(VentaRegistrada? venta) {
    if (venta != null) {
      return VentaConfirmada(
        venta: venta,
        ticket: _ctrl.ticket,
        onNueva: _nueva,
        onSalir: () => Navigator.of(context).pop(),
      );
    }
    if (_ctrl.cargando) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_ctrl.errorCarga != null) {
      return EstadoMensaje(
        icono: LucideIcons.circleAlert,
        color: AppColors.error,
        mensaje: _ctrl.errorCarga!,
        accionTexto: 'Reintentar',
        accionIcono: LucideIcons.refreshCw,
        onAccion: _ctrl.iniciar,
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Focus(
            onFocusChange: (f) => setState(() => _enfocado = f),
            child: CampoBusqueda(
              controlador: _busqueda,
              hint: 'Buscar producto',
              onCambio: _ctrl.buscar,
            ),
          ),
        ),
        // Catálogo completo si: carrito vacío, hay texto o el buscador tiene
        // el foco. Si no, se muestra el carrito.
        Expanded(
          child: (_ctrl.buscando || _ctrl.items.isEmpty || _enfocado)
              ? _resultados()
              : _carrito(),
        ),
        PanelCobro(ctrl: _ctrl),
      ],
    );
  }

  Widget _resultados() {
    final lista = _ctrl.resultados;
    if (lista.isEmpty) {
      return EstadoMensaje(
        icono: LucideIcons.packageSearch,
        mensaje: _ctrl.buscando
            ? 'No hay productos activos con ese nombre'
            : 'No tienes productos activos. Créalos en Productos.',
      );
    }
    return ListView.builder(
      itemCount: lista.length,
      itemBuilder: (_, i) => ProductoResultadoTile(
        producto: lista[i],
        enCarrito: _ctrl.cantidadEnCarrito(lista[i]),
        onTap: () => _ctrl.agregar(lista[i]),
      ),
    );
  }

  Widget _carrito() {
    if (_ctrl.items.isEmpty) {
      return const EstadoMensaje(
        icono: LucideIcons.shoppingCart,
        mensaje: 'Busca un producto para agregarlo al carrito',
      );
    }
    return ListView.builder(
      itemCount: _ctrl.items.length,
      itemBuilder: (_, i) {
        final item = _ctrl.items[i];
        return ItemCarritoTile(
          key: ObjectKey(item),
          item: item,
          onCantidad: (d) => _ctrl.cambiarCantidad(item, d),
          onQuitar: () => _ctrl.quitar(item),
          onPrecio: (p) => _ctrl.cambiarPrecio(item, p),
        );
      },
    );
  }
}
