import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/validadores.dart';
import '../models/producto.dart';
import '../repositories/producto_repository.dart';

/// Formulario de creación/edición de producto.
class ProductoFormScreen extends StatefulWidget {
  const ProductoFormScreen({super.key, this.producto});

  final Producto? producto;

  @override
  State<ProductoFormScreen> createState() => _ProductoFormScreenState();
}

class _ProductoFormScreenState extends State<ProductoFormScreen> {
  final _repo = ProductoRepository();
  final _form = GlobalKey<FormState>();
  late final _nombre = TextEditingController(text: widget.producto?.nombre);
  late final _compra = TextEditingController(
      text: widget.producto?.precioCompra.toStringAsFixed(2) ?? '0');
  late final _venta = TextEditingController(
      text: widget.producto?.precioVenta.toStringAsFixed(2));
  late bool _activo = widget.producto?.activo ?? true;
  bool _guardando = false;

  bool get _edita => widget.producto != null;

  @override
  void dispose() {
    _nombre.dispose();
    _compra.dispose();
    _venta.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (_guardando || !_form.currentState!.validate()) return;
    setState(() => _guardando = true);
    final nombre = _nombre.text.trim();
    final compra = Validadores.numero(_compra.text)!;
    final venta = Validadores.numero(_venta.text)!;
    try {
      if (_edita) {
        await _repo.actualizar(widget.producto!.id,
            nombre: nombre,
            precioCompra: compra,
            precioVenta: venta,
            activo: _activo);
      } else {
        await _repo.crear(
            nombre: nombre,
            precioCompra: compra,
            precioVenta: venta,
            activo: _activo);
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _guardando = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.mensaje)));
    }
  }

  static final _soloPrecio = [
    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_edita ? 'Editar producto' : 'Nuevo producto')),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextFormField(
                controller: _nombre,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'Nombre'),
                validator: (v) => (v ?? '').trim().isEmpty
                    ? 'Ingresa el nombre del producto'
                    : null,
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _compra,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: _soloPrecio,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                          labelText: 'Precio compra', prefixText: 'S/ '),
                      validator: (v) =>
                          Validadores.precio(v, campo: 'El precio de compra'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _venta,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: _soloPrecio,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _guardar(),
                      decoration: const InputDecoration(
                          labelText: 'Precio venta', prefixText: 'S/ '),
                      validator: (v) =>
                          Validadores.precio(v, campo: 'El precio de venta'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Activo'),
                subtitle: const Text('Los inactivos no se ofrecen al vender'),
                value: _activo,
                onChanged: (v) => setState(() => _activo = v),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _guardando ? null : _guardar,
                child: _guardando
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(
                            strokeWidth: 2.5, color: Colors.white))
                    : Text(_edita ? 'Guardar cambios' : 'Crear producto'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
