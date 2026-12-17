import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/widgets/campo_busqueda.dart';
import '../../../core/widgets/estado_mensaje.dart';
import '../models/producto.dart';
import '../repositories/producto_repository.dart';
import '../widgets/producto_tile.dart';
import 'producto_form_screen.dart';

/// Lista compacta de productos con búsqueda instantánea y filtro de activos.
class ProductosScreen extends StatefulWidget {
  const ProductosScreen({super.key});

  @override
  State<ProductosScreen> createState() => _ProductosScreenState();
}

class _ProductosScreenState extends State<ProductosScreen> {
  final _repo = ProductoRepository();
  final _busqueda = TextEditingController();

  List<Producto> _todos = const [];
  String _texto = '';
  bool _soloActivos = true;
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

  Future<void> _abrirForm([Producto? producto]) async {
    final guardado = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ProductoFormScreen(producto: producto)),
    );
    if (guardado == true) _cargar();
  }

  List<Producto> get _filtrados {
    final q = _texto.trim().toLowerCase();
    return _todos.where((p) {
      if (_soloActivos && !p.activo) return false;
      return q.isEmpty || p.nombre.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Productos')),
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
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Column(
              children: [
                CampoBusqueda(
                  controlador: _busqueda,
                  hint: 'Buscar producto',
                  onCambio: (v) => setState(() => _texto = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('Solo activos'),
                  value: _soloActivos,
                  onChanged: (v) => setState(() => _soloActivos = v),
                ),
              ],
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
        icono: LucideIcons.package,
        mensaje: _todos.isEmpty
            ? 'Aún no tienes productos.\nCrea el primero con “Nuevo”.'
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
          child: ProductoTile(
            producto: lista[i],
            onTap: () => _abrirForm(lista[i]),
          ),
        ),
      ),
    );
  }
}
