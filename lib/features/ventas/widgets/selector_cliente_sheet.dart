import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/widgets/campo_busqueda.dart';
import '../../../core/widgets/estado_mensaje.dart';
import '../../clientes/models/cliente.dart';
import '../../clientes/repositories/cliente_repository.dart';

/// Resultado del selector: `cliente == null` = sin cliente / clientes varios.
class SeleccionCliente {
  const SeleccionCliente(this.cliente);
  final Cliente? cliente;
}

Future<SeleccionCliente?> elegirCliente(BuildContext context) =>
    showModalBottomSheet<SeleccionCliente>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.fondo,
      builder: (_) => const _SelectorClienteSheet(),
    );

class _SelectorClienteSheet extends StatefulWidget {
  const _SelectorClienteSheet();

  @override
  State<_SelectorClienteSheet> createState() => _SelectorClienteSheetState();
}

class _SelectorClienteSheetState extends State<_SelectorClienteSheet> {
  final _repo = ClienteRepository();
  final _busqueda = TextEditingController();
  List<Cliente> _todos = [];
  String _q = '';
  bool _cargando = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _busqueda.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final r = await _repo.listar();
      if (!mounted) return;
      setState(() {
        _todos = r;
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

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final lista = _todos
        .where((c) =>
            c.nombre.toLowerCase().contains(q) ||
            (c.numeroDocumento ?? '').contains(q))
        .toList();
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.8,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: CampoBusqueda(
              controlador: _busqueda,
              hint: 'Buscar cliente por nombre o documento',
              onCambio: (v) => setState(() => _q = v.trim()),
            ),
          ),
          ListTile(
            leading: const Icon(LucideIcons.userRound,
                color: AppColors.textoSecundario),
            title: const Text('Clientes varios (sin cliente)'),
            onTap: () =>
                Navigator.of(context).pop(const SeleccionCliente(null)),
          ),
          const Divider(height: 1),
          Expanded(
            child: _cargando
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? EstadoMensaje(
                        icono: LucideIcons.circleAlert,
                        color: AppColors.error,
                        mensaje: _error!,
                        accionTexto: 'Reintentar',
                        accionIcono: LucideIcons.refreshCw,
                        onAccion: _cargar)
                    : lista.isEmpty
                        ? const EstadoMensaje(
                            icono: LucideIcons.users,
                            mensaje: 'Sin clientes que coincidan')
                        : ListView.separated(
                            itemCount: lista.length,
                            separatorBuilder: (_, _) =>
                                const Divider(height: 1),
                            itemBuilder: (_, i) {
                              final c = lista[i];
                              return ListTile(
                                title: Text(c.nombre),
                                subtitle: Text(c.documentoVisible),
                                onTap: () => Navigator.of(context)
                                    .pop(SeleccionCliente(c)),
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }
}
