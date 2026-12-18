import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/errors/app_exception.dart';
import '../models/serie_comprobante.dart';

/// Guarda los cambios de una serie; lanza [AppException] si falla.
typedef GuardarSerie = Future<SerieComprobante> Function(
  bool activa,
  int ultimoCorrelativo,
);

/// Modal para activar/desactivar una serie y ajustar su último correlativo.
/// Devuelve la serie actualizada, o null si no hubo cambios o se canceló.
Future<SerieComprobante?> mostrarEditorSerie(
  BuildContext context, {
  required SerieComprobante serie,
  required GuardarSerie guardar,
}) {
  return showModalBottomSheet<SerieComprobante>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _EditorSerie(serie: serie, guardar: guardar),
  );
}

class _EditorSerie extends StatefulWidget {
  const _EditorSerie({required this.serie, required this.guardar});

  final SerieComprobante serie;
  final GuardarSerie guardar;

  @override
  State<_EditorSerie> createState() => _EditorSerieState();
}

class _EditorSerieState extends State<_EditorSerie> {
  final _form = GlobalKey<FormState>();
  late final _correlativo = TextEditingController(
    text: widget.serie.ultimoCorrelativo.toString(),
  );
  late bool _activa = widget.serie.activa;
  bool _guardando = false;
  String? _error;

  @override
  void dispose() {
    _correlativo.dispose();
    super.dispose();
  }

  Future<bool> _confirmarCorrelativo(int nuevo) async {
    final actual = widget.serie.ultimoCorrelativo;
    final menor = nuevo < actual;
    final serie = widget.serie.serie;
    final siguiente = (nuevo + 1).toString().padLeft(6, '0');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cambiar correlativo'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'El último correlativo pasará de $actual a $nuevo. '
              'El próximo comprobante de la serie $serie saldrá como '
              '$serie-$siguiente.',
            ),
            if (menor) ...[
              const SizedBox(height: 12),
              const Text(
                'Atención: el nuevo número es menor al actual. Si ya '
                'emitiste comprobantes con números mayores, el sistema '
                'intentará repetir un número: la venta fallará o SUNAT '
                'podría rechazar el comprobante.',
                style: TextStyle(color: Color(0xFFDC2626)),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(menor ? 'Cambiar de todos modos' : 'Confirmar'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _guardar() async {
    if (_guardando || !_form.currentState!.validate()) return;
    final nuevo = int.parse(_correlativo.text.trim());
    final cambioCorrelativo = nuevo != widget.serie.ultimoCorrelativo;
    if (!cambioCorrelativo && _activa == widget.serie.activa) {
      Navigator.of(context).pop();
      return;
    }
    if (cambioCorrelativo && !await _confirmarCorrelativo(nuevo)) return;
    if (!mounted) return;
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      final actualizada = await widget.guardar(_activa, nuevo);
      if (!mounted) return;
      Navigator.of(context).pop(actualizada);
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = e.mensaje;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${widget.serie.etiquetaTipo} · ${widget.serie.serie}',
              style: tema.titleMedium,
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Serie activa'),
              subtitle: const Text('Si está inactiva no se podrá emitir.'),
              value: _activa,
              onChanged: _guardando ? null : (v) => setState(() => _activa = v),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _correlativo,
              enabled: !_guardando,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(9),
              ],
              decoration: const InputDecoration(
                labelText: 'Último correlativo emitido',
                helperText: 'El próximo comprobante será este número + 1.',
              ),
              validator: (v) =>
                  (v ?? '').trim().isEmpty ? 'Ingresa un número' : null,
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: Color(0xFFDC2626))),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _guardando ? null : _guardar,
              child: Text(_guardando ? 'Guardando...' : 'Guardar'),
            ),
          ],
        ),
      ),
    );
  }
}
