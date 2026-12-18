import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/widgets/estado_mensaje.dart';
import '../models/empresa.dart';
import '../models/serie_comprobante.dart';
import '../repositories/empresa_repository.dart';
import '../widgets/editor_serie_sheet.dart';

/// Datos de la empresa (editables: razón social, nombre comercial y
/// dirección) y series de comprobantes en solo lectura.
class EmpresaScreen extends StatefulWidget {
  const EmpresaScreen({super.key});

  @override
  State<EmpresaScreen> createState() => _EmpresaScreenState();
}

class _EmpresaScreenState extends State<EmpresaScreen> {
  final _repo = EmpresaRepository();
  final _form = GlobalKey<FormState>();
  final _razon = TextEditingController();
  final _comercial = TextEditingController();
  final _direccion = TextEditingController();

  Empresa? _empresa;
  List<SerieComprobante> _series = const [];
  bool _cargando = true;
  bool _guardando = false;
  bool _huboCambios = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _razon.dispose();
    _comercial.dispose();
    _direccion.dispose();
    super.dispose();
  }

  void _rellenar(Empresa e) {
    _razon.text = e.razonSocial;
    _comercial.text = e.nombreComercial ?? '';
    _direccion.text = e.direccion ?? '';
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final e = await _repo.obtenerMiEmpresa();
      final series = await _repo.listarSeries(e.id);
      if (!mounted) return;
      _rellenar(e);
      setState(() {
        _empresa = e;
        _series = series;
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

  Future<void> _guardar() async {
    final actual = _empresa;
    if (_guardando || actual == null || !_form.currentState!.validate()) {
      return;
    }
    setState(() => _guardando = true);
    try {
      final nueva = await _repo.actualizar(
        id: actual.id,
        razonSocial: _razon.text,
        nombreComercial: _comercial.text,
        direccion: _direccion.text,
      );
      if (!mounted) return;
      _rellenar(nueva);
      setState(() {
        _empresa = nueva;
        _guardando = false;
        _huboCambios = true;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Datos guardados.')));
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _guardando = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.mensaje)));
    }
  }

  Future<void> _editarSerie(SerieComprobante serie) async {
    final empresa = _empresa;
    if (empresa == null) return;
    final nueva = await mostrarEditorSerie(
      context,
      serie: serie,
      guardar: (activa, ultimo) => _repo.actualizarSerie(
        empresaId: empresa.id,
        serie: serie,
        activa: activa,
        ultimoCorrelativo: ultimo,
      ),
    );
    if (nueva == null || !mounted) return;
    setState(() {
      _series = [
        for (final s in _series)
          (s.tipo == serie.tipo && s.serie == serie.serie) ? nueva : s,
      ];
    });
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Serie actualizada.')));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_huboCambios);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Mi empresa')),
        body: _cuerpo(),
      ),
    );
  }

  Widget _cuerpo() {
    if (_cargando) return const Center(child: CircularProgressIndicator());
    if (_error != null || _empresa == null) {
      return EstadoMensaje(
        icono: LucideIcons.circleAlert,
        color: AppColors.error,
        mensaje: _error ?? 'No se pudo cargar la empresa.',
        accionTexto: 'Reintentar',
        accionIcono: LucideIcons.refreshCw,
        onAccion: _cargar,
      );
    }
    final tema = Theme.of(context).textTheme;
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  initialValue: _empresa!.ruc ?? '',
                  readOnly: true,
                  enabled: false,
                  decoration: const InputDecoration(labelText: 'RUC'),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _razon,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: 'Razón social'),
                  validator: (v) => (v ?? '').trim().isEmpty
                      ? 'Ingresa la razón social'
                      : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _comercial,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Nombre comercial',
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _direccion,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(labelText: 'Dirección'),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _guardando ? null : _guardar,
                  child: Text(_guardando ? 'Guardando...' : 'Guardar'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),
          Text('Series de comprobantes', style: tema.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Toca una serie para activarla o ajustar su último correlativo.',
            style: tema.bodySmall,
          ),
          const SizedBox(height: 8),
          if (_series.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'No hay series configuradas.',
                style: tema.bodyMedium?.copyWith(
                  color: AppColors.textoSecundario,
                ),
              ),
            )
          else
            for (final s in _series) ...[
              _SerieTile(serie: s, onEditar: () => _editarSerie(s)),
              const Divider(height: 1, color: AppColors.borde),
            ],
        ],
      ),
    );
  }
}

class _SerieTile extends StatelessWidget {
  const _SerieTile({required this.serie, required this.onEditar});

  final SerieComprobante serie;
  final VoidCallback onEditar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return InkWell(
      onTap: onEditar,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(serie.etiquetaTipo, style: tema.bodyLarge),
                  Text(
                    'Serie ${serie.serie} · ${serie.activa ? 'Activa' : 'Inactiva'}',
                    style: tema.bodySmall?.copyWith(
                      color: serie.activa
                          ? AppColors.textoSecundario
                          : AppColors.error,
                    ),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('Último', style: tema.bodySmall),
                Text(
                  serie.ultimoCorrelativo.toString().padLeft(6, '0'),
                  style: tema.bodyLarge?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(width: 8),
            const Icon(
              LucideIcons.pencil,
              size: 18,
              color: AppColors.textoSecundario,
            ),
          ],
        ),
      ),
    );
  }
}
