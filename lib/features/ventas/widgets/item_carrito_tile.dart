import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/formato.dart';
import '../../../core/utils/validadores.dart';
import '../models/item_carrito.dart';
import 'estilos_pos.dart';

/// Línea del carrito: cantidad +/-, precio editable y eliminar.
class ItemCarritoTile extends StatelessWidget {
  const ItemCarritoTile({
    super.key,
    required this.item,
    required this.onCantidad,
    required this.onQuitar,
    required this.onPrecio,
  });

  final ItemCarrito item;
  final ValueChanged<int> onCantidad;
  final VoidCallback onQuitar;
  final ValueChanged<double> onPrecio;

  Future<void> _editarPrecio(BuildContext context) async {
    final nuevo = await showDialog<double>(
      context: context,
      builder: (_) => _DialogoPrecio(inicial: item.precioUnitario),
    );
    if (nuevo != null) onPrecio(nuevo);
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.borde))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(item.producto.nombre,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: tema.titleMedium),
              ),
              IconButton(
                tooltip: 'Quitar',
                icon: const Icon(LucideIcons.trash2,
                    size: 20, color: AppColors.textoSecundario),
                onPressed: onQuitar,
              ),
            ],
          ),
          Row(
            children: [
              _BotonCantidad(
                  icono: LucideIcons.minus, onTap: () => onCantidad(-1)),
              SizedBox(
                width: 40,
                child: Text('${item.cantidad}',
                    textAlign: TextAlign.center,
                    style: tema.titleMedium?.merge(cifras)),
              ),
              _BotonCantidad(
                  icono: LucideIcons.plus, onTap: () => onCantidad(1)),
              const SizedBox(width: 12),
              InkWell(
                onTap: () => _editarPrecio(context),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('× ${Formato.moneda(item.precioUnitario)}',
                          style: tema.bodyMedium?.merge(cifras)),
                      const SizedBox(width: 6),
                      const Icon(LucideIcons.pencil,
                          size: 14, color: AppColors.primario),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(Formato.moneda(item.subtotal),
                    style: tema.titleMedium?.merge(cifras)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BotonCantidad extends StatelessWidget {
  const _BotonCantidad({required this.icono, required this.onTap});

  final IconData icono;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.fondo,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: AppColors.borde),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: SizedBox(width: 44, height: 44, child: Icon(icono, size: 20)),
      ),
    );
  }
}

class _DialogoPrecio extends StatefulWidget {
  const _DialogoPrecio({required this.inicial});

  final double inicial;

  @override
  State<_DialogoPrecio> createState() => _DialogoPrecioState();
}

class _DialogoPrecioState extends State<_DialogoPrecio> {
  final _form = GlobalKey<FormState>();
  late final _c =
      TextEditingController(text: widget.inicial.toStringAsFixed(2));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _aceptar() {
    if (!_form.currentState!.validate()) return;
    Navigator.of(context).pop(Validadores.numero(_c.text));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Precio unitario'),
      content: Form(
        key: _form,
        child: TextFormField(
          controller: _c,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
          ],
          style: cifras,
          decoration: const InputDecoration(prefixText: 'S/ '),
          validator: (v) => Validadores.precio(v),
          onFieldSubmitted: (_) => _aceptar(),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar')),
        FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(96, 44)),
            onPressed: _aceptar,
            child: const Text('Aplicar')),
      ],
    );
  }
}
