import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/widgets/campo_busqueda.dart';
import '../../../core/widgets/estado_mensaje.dart';
import '../models/cliente.dart';
import '../repositories/cliente_repository.dart';
import '../widgets/cliente_tile.dart';
import 'cliente_form_screen.dart';

/// Lista compacta de clientes con búsqueda por nombre o documento.
class ClientesScreen extends StatefulWidget {
  const ClientesScreen({super.key});

  @override
  State<ClientesScreen> createState() => _ClientesScreenState();
}

class _ClientesScreenState extends State<ClientesScreen> {
  final _repo = ClienteRepository();
  final _busqueda = TextEditingController();

  List<Cliente> _todos = const [];
  String _texto = '';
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
      final lista = await _repo.listar();
      if (!mounted) return;
      setState(() {
        _todos = lista;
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

  Future<void> _abrirForm([Cliente? cliente]) async {
    final guardado = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ClienteFormScreen(cliente: cliente)),
    );
    if (guardado == true) _cargar();
  }

  List<Cliente> get _filtrados {
    final q = _texto.trim().toLowerCase();
    if (q.isEmpty) return _todos;
    return _todos.where((c) {
      return c.nombre.toLowerCase().contains(q) ||
          (c.numeroDocumento ?? '').contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Clientes')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _abrirForm(),
        elevation: 0,
        backgroundColor: AppColors.primario,
        foregroundColor: Colors.white,
        icon: const Icon(LucideIcons.plus),
        label: const Text('Nuevo'),
      ),
      body: Column(
        children: [
          Container(
            color: AppColors.fondo,
            padding: const EdgeInsets.all(16),
            child: CampoBusqueda(
              controlador: _busqueda,
              hint: 'Buscar por nombre o documento',
              onCambio: (v) => setState(() => _texto = v),
            ),
          ),
          const Divider(),
          Expanded(child: _contenido()),
        ],
      ),
    );
  }

  Widget _contenido() {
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
    final lista = _filtrados;
    if (lista.isEmpty) {
      return EstadoMensaje(
        icono: LucideIcons.users,
        mensaje: _todos.isEmpty
            ? 'Aún no tienes clientes.\nCrea el primero con “Nuevo”.'
            : 'Sin resultados.',
      );
    }
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView.separated(
        padding: const EdgeInsets.only(bottom: 88),
        itemCount: lista.length,
        separatorBuilder: (_, _) => const Divider(),
        itemBuilder: (_, i) => Container(
          color: AppColors.fondo,
          child: ClienteTile(
            cliente: lista[i],
            onTap: () => _abrirForm(lista[i]),
          ),
        ),
      ),
    );
  }
}
