import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/validadores.dart';
import '../models/cliente.dart';
import '../repositories/cliente_repository.dart';

/// Formulario de creación/edición de cliente.
class ClienteFormScreen extends StatefulWidget {
  const ClienteFormScreen({super.key, this.cliente});

  final Cliente? cliente;

  @override
  State<ClienteFormScreen> createState() => _ClienteFormScreenState();
}

class _ClienteFormScreenState extends State<ClienteFormScreen> {
  final _repo = ClienteRepository();
  final _form = GlobalKey<FormState>();
  late final _nombre = TextEditingController(text: widget.cliente?.nombre);
  late final _documento =
      TextEditingController(text: widget.cliente?.numeroDocumento);
  late final _telefono = TextEditingController(text: widget.cliente?.telefono);
  late TipoDocumento _tipo =
      widget.cliente?.tipoDocumento ?? TipoDocumento.dni;
  bool _guardando = false;
  bool _consultando = false;

  bool get _edita => widget.cliente != null;
  bool get _requiereDoc => _tipo != TipoDocumento.sinDoc;

  @override
  void dispose() {
    _nombre.dispose();
    _documento.dispose();
    _telefono.dispose();
    super.dispose();
  }

  void _cambiarTipo(TipoDocumento tipo) {
    setState(() {
      _tipo = tipo;
      if (tipo == TipoDocumento.sinDoc) _documento.clear();
    });
  }

  /// Consulta el documento y autocompleta el nombre. Si falla, el usuario
  /// puede escribir los datos a mano.
  Future<void> _consultar() async {
    if (_consultando || !_requiereDoc) return;
    final doc = _documento.text.trim();
    final largo = _tipo == TipoDocumento.dni ? 8 : 11;
    if (doc.length != largo) {
      _aviso('Ingresa los $largo dígitos del ${_tipo.valor} para consultar.');
      return;
    }
    final tipo = _tipo;
    setState(() => _consultando = true);
    try {
      final r = await _repo.consultarDocumento(
          tipo: tipo.valor, documento: doc);
      if (!mounted || tipo != _tipo || _documento.text.trim() != doc) return;
      setState(() {
        _nombre.text = r.nombre;
        _consultando = false;
      });
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _consultando = false);
      _aviso('${e.mensaje} Puedes escribir los datos manualmente.');
    }
  }

  void _aviso(String texto) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(texto)));

  Future<void> _guardar() async {
    if (_guardando || !_form.currentState!.validate()) return;
    setState(() => _guardando = true);
    final nombre = _nombre.text.trim();
    final doc = _documento.text.trim();
    final tel = _telefono.text.trim();
    try {
      if (_edita) {
        await _repo.actualizar(widget.cliente!.id,
            tipo: _tipo, numeroDocumento: doc, nombre: nombre, telefono: tel);
      } else {
        await _repo.crear(
            tipo: _tipo, numeroDocumento: doc, nombre: nombre, telefono: tel);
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_edita ? 'Editar cliente' : 'Nuevo cliente')),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SegmentedButton<TipoDocumento>(
                showSelectedIcon: false,
                segments: [
                  for (final t in TipoDocumento.values)
                    ButtonSegment(value: t, label: Text(t.etiqueta)),
                ],
                selected: {_tipo},
                onSelectionChanged: (s) => _cambiarTipo(s.first),
              ),
              const SizedBox(height: 16),
              if (_requiereDoc) ...[
                TextFormField(
                  controller: _documento,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(
                        _tipo == TipoDocumento.dni ? 8 : 11),
                  ],
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: 'N.º de ${_tipo.valor}',
                    counterText: '',
                    suffixIcon: _consultando
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: SizedBox(
                              width: 20,
                              height: 20,
                              child:
                                  CircularProgressIndicator(strokeWidth: 2.5),
                            ),
                          )
                        : IconButton(
                            tooltip: 'Consultar ${_tipo.valor}',
                            icon: const Icon(Icons.search),
                            onPressed: _consultar,
                          ),
                  ),
                  validator: (v) => Validadores.documento(_tipo.valor, v),
                ),
                const SizedBox(height: 16),
              ],
              TextFormField(
                controller: _nombre,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText:
                      _tipo == TipoDocumento.ruc ? 'Razón social' : 'Nombre',
                ),
                validator: (v) => (v ?? '').trim().isEmpty
                    ? 'Ingresa el nombre del cliente'
                    : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _telefono,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _guardar(),
                decoration:
                    const InputDecoration(labelText: 'Teléfono (opcional)'),
                validator: Validadores.telefonoOpcional,
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _guardando ? null : _guardar,
                child: _guardando
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(
                            strokeWidth: 2.5, color: Colors.white))
                    : Text(_edita ? 'Guardar cambios' : 'Crear cliente'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
