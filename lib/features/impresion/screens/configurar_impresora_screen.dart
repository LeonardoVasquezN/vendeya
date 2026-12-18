import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/errors/app_exception.dart';
import '../services/impresora_service.dart';

/// Configurar impresora: emparejadas, conectar, ancho de papel y prueba.
class ConfigurarImpresoraScreen extends StatefulWidget {
  const ConfigurarImpresoraScreen({super.key});

  @override
  State<ConfigurarImpresoraScreen> createState() =>
      _ConfigurarImpresoraScreenState();
}

class _ConfigurarImpresoraScreenState extends State<ConfigurarImpresoraScreen> {
  final _servicio = ImpresoraService.instancia;

  List<ImpresoraBt> _lista = [];
  ImpresoraBt? _guardada;
  AnchoPapel _ancho = AnchoPapel.mm58;
  bool _conectada = false;
  bool _cargando = true;
  bool _ocupado = false; // conectando o imprimiendo
  String? _mac; // impresora en proceso de conexión
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      _ancho = await _servicio.ancho();
      _guardada = await _servicio.impresoraGuardada();
      _conectada = await _servicio.estaConectada();
      _lista = await _servicio.listarEmparejadas();
    } on AppException catch (e) {
      _error = e.mensaje;
    }
    if (!mounted) return;
    setState(() => _cargando = false);
  }

  void _aviso(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  Future<void> _conectar(ImpresoraBt i) async {
    if (_ocupado) return;
    setState(() {
      _ocupado = true;
      _mac = i.mac;
    });
    try {
      await _servicio.conectar(i);
      _guardada = i;
      _conectada = true;
      if (mounted) _aviso('Conectada a ${i.nombre}');
    } on AppException catch (e) {
      if (mounted) _aviso(e.mensaje);
    }
    if (!mounted) return;
    setState(() {
      _ocupado = false;
      _mac = null;
    });
  }

  Future<void> _desconectar() async {
    if (_ocupado) return;
    await _servicio.desconectar();
    if (!mounted) return;
    setState(() => _conectada = false);
  }

  Future<void> _cambiarAncho(AnchoPapel a) async {
    await _servicio.guardarAncho(a);
    if (mounted) setState(() => _ancho = a);
  }

  Future<void> _probar() async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    try {
      await _servicio.imprimirPrueba();
      _conectada = await _servicio.estaConectada();
    } on AppException catch (e) {
      if (mounted) _aviso(e.mensaje);
    }
    if (!mounted) return;
    setState(() => _ocupado = false);
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Configurar impresora')),
      body: SafeArea(
        child: _cargando
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text('Ancho de papel', style: tema.titleMedium),
                  const SizedBox(height: 8),
                  SegmentedButton<AnchoPapel>(
                    showSelectedIcon: false,
                    segments: [
                      for (final a in AnchoPapel.values)
                        ButtonSegment(
                          value: a,
                          label: Text('${a.etiqueta} · ${a.columnas} car.'),
                        ),
                    ],
                    selected: {_ancho},
                    onSelectionChanged: (s) => _cambiarAncho(s.first),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Impresoras emparejadas',
                          style: tema.titleMedium,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Actualizar',
                        onPressed: _ocupado ? null : _cargar,
                        icon: const Icon(LucideIcons.refreshCw, size: 20),
                      ),
                    ],
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        _error!,
                        style: tema.bodyMedium?.copyWith(
                          color: AppColors.error,
                        ),
                      ),
                    )
                  else if (_lista.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'No hay dispositivos. Empareja la PT-280 primero en '
                        'Ajustes > Bluetooth del teléfono.',
                        style: tema.bodyMedium?.copyWith(
                          color: AppColors.textoSecundario,
                        ),
                      ),
                    ),
                  for (final i in _lista) _fila(i),
                  const SizedBox(height: 24),
                  SizedBox(
                    height: 52,
                    child: FilledButton.icon(
                      onPressed: (_ocupado || _guardada == null)
                          ? null
                          : _probar,
                      icon: const Icon(LucideIcons.printer, size: 20),
                      label: const Text('Imprimir prueba'),
                    ),
                  ),
                  if (_conectada)
                    TextButton(
                      onPressed: _ocupado ? null : _desconectar,
                      child: const Text('Desconectar'),
                    ),
                ],
              ),
      ),
    );
  }

  Widget _fila(ImpresoraBt i) {
    final esActual = _guardada?.mac == i.mac;
    final conectada = esActual && _conectada;
    final conectando = _mac == i.mac;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        LucideIcons.printer,
        color: conectada ? AppColors.primario : AppColors.textoSecundario,
      ),
      title: Text(i.nombre),
      subtitle: Text(
        conectada
            ? 'Conectada · ${i.mac}'
            : esActual
            ? 'Predeterminada · ${i.mac}'
            : i.mac,
        style: const TextStyle(color: AppColors.textoSecundario),
      ),
      trailing: conectando
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : conectada
          ? const Icon(LucideIcons.check, color: AppColors.primario)
          : TextButton(
              onPressed: _ocupado ? null : () => _conectar(i),
              child: const Text('Conectar'),
            ),
    );
  }
}
