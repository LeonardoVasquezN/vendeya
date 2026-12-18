import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/utils/formato.dart';
import '../../../core/utils/validadores.dart';
import '../controllers/caja_controller.dart';
import '../models/turno_caja.dart';
import '../services/reporte_caja.dart';

/// Sección "Turno / Caja": abrir, ingresos/egresos y cierre con arqueo.
class PanelTurno extends StatelessWidget {
  const PanelTurno({super.key, required this.controller});

  final CajaController controller;

  CajaController get _c => controller;

  void _aviso(BuildContext context, String texto) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  Future<void> _abrir(BuildContext context) async {
    final r = await showDialog<_Entrada>(
      context: context,
      builder: (_) => const _DialogoMonto(
        titulo: 'Abrir caja',
        etiquetaMonto: 'Efectivo inicial',
        textoBoton: 'Abrir caja',
        permiteCero: true,
      ),
    );
    if (r == null || !context.mounted) return;
    final error = await _c.abrirCaja(r.monto);
    if (!context.mounted) return;
    _aviso(context, error ?? 'Caja abierta.');
  }

  Future<void> _movimiento(BuildContext context, TipoMovimiento tipo) async {
    final r = await showDialog<_Entrada>(
      context: context,
      builder: (_) => _DialogoMonto(
        titulo: 'Registrar ${tipo.etiqueta.toLowerCase()}',
        etiquetaMonto: 'Monto',
        textoBoton: 'Registrar',
        pedirMotivo: true,
      ),
    );
    if (r == null || !context.mounted) return;
    final error = await _c.registrarMovimiento(
      tipo: tipo,
      monto: r.monto,
      motivo: r.motivo,
    );
    if (!context.mounted) return;
    _aviso(context, error ?? '${tipo.etiqueta} registrado.');
  }

  Future<void> _cerrar(BuildContext context) async {
    final turno = _c.turno;
    if (turno == null) return;
    final r = await showDialog<_Entrada>(
      context: context,
      builder: (_) => _DialogoMonto(
        titulo: 'Cerrar caja',
        etiquetaMonto: 'Efectivo contado',
        textoBoton: 'Cerrar caja',
        permiteCero: true,
        esperado: turno.esperado,
      ),
    );
    if (r == null || !context.mounted) return;
    CajaSesion? cerrada;
    final error = await _c.cerrarCaja(r.monto, resultado: (s) => cerrada = s);
    if (!context.mounted) return;
    if (error != null) {
      _aviso(context, error);
      return;
    }
    final s = cerrada;
    if (s == null) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Caja cerrada'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Esperado: ${Formato.moneda(s.esperado ?? 0)}'),
            Text('Contado: ${Formato.moneda(s.contado ?? 0)}'),
            const SizedBox(height: 8),
            Text(
              ReporteCaja.descripcionDiferencia(s.diferencia ?? 0),
              style: Theme.of(ctx).textTheme.titleMedium,
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Listo'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final turno = _c.turno;

    Widget contenido;
    if (turno == null && _c.cargandoTurno) {
      contenido = const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (turno == null && _c.errorTurno != null) {
      contenido = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _c.errorTurno!,
            style: tema.bodyMedium?.copyWith(color: AppColors.error),
          ),
          TextButton.icon(
            onPressed: _c.cargarTurno,
            icon: const Icon(LucideIcons.refreshCw, size: 18),
            label: const Text('Reintentar'),
          ),
        ],
      );
    } else if (turno == null) {
      contenido = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'No hay una caja abierta.',
            style: tema.bodyMedium?.copyWith(color: AppColors.textoSecundario),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _c.operandoTurno ? null : () => _abrir(context),
            icon: const Icon(LucideIcons.lockOpen, size: 20),
            label: const Text('Abrir caja'),
          ),
        ],
      );
    } else {
      contenido = _TurnoAbierto(
        turno: turno,
        ocupado: _c.operandoTurno,
        onIngreso: () => _movimiento(context, TipoMovimiento.ingreso),
        onEgreso: () => _movimiento(context, TipoMovimiento.egreso),
        onCerrar: () => _cerrar(context),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.superficie,
        borderRadius: BorderRadius.circular(AppRadios.tarjeta),
        border: Border.all(color: AppColors.borde),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  turno == null ? 'Turno de caja' : 'Caja abierta',
                  style: tema.titleMedium,
                ),
              ),
              if (turno != null)
                Text(
                  'desde ${FormatoFecha.hora(turno.sesion.fechaApertura)}',
                  style: tema.bodySmall,
                ),
            ],
          ),
          const SizedBox(height: 12),
          contenido,
        ],
      ),
    );
  }
}

class _TurnoAbierto extends StatelessWidget {
  const _TurnoAbierto({
    required this.turno,
    required this.ocupado,
    required this.onIngreso,
    required this.onEgreso,
    required this.onCerrar,
  });

  final TurnoActual turno;
  final bool ocupado;
  final VoidCallback onIngreso;
  final VoidCallback onEgreso;
  final VoidCallback onCerrar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final cifras = const [FontFeature.tabularFigures()];

    Widget fila(String e, double v, {bool fuerte = false, String signo = ''}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  e,
                  style: fuerte ? tema.titleMedium : tema.bodyMedium,
                ),
              ),
              Text(
                '$signo${Formato.moneda(v)}',
                style: (fuerte ? tema.titleMedium : tema.bodyMedium)?.copyWith(
                  fontFeatures: cifras,
                ),
              ),
            ],
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        fila('Monto inicial', turno.sesion.montoInicial),
        fila('Ventas en efectivo', turno.ventasEfectivo, signo: '+ '),
        fila('Ingresos', turno.ingresos, signo: '+ '),
        fila('Egresos', turno.egresos, signo: '- '),
        const Divider(height: 16, color: AppColors.borde),
        fila('Efectivo esperado', turno.esperado, fuerte: true),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: ocupado ? null : onIngreso,
                icon: const Icon(LucideIcons.circleArrowDown, size: 18),
                label: const Text('Ingreso'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: ocupado ? null : onEgreso,
                icon: const Icon(LucideIcons.circleArrowUp, size: 18),
                label: const Text('Egreso'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: ocupado ? null : onCerrar,
          icon: const Icon(LucideIcons.lock, size: 20),
          label: const Text('Cerrar caja'),
        ),
        if (turno.movimientos.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('Movimientos', style: tema.titleSmall),
          for (final m in turno.movimientos)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  Text(FormatoFecha.hora(m.fecha), style: tema.bodySmall),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      m.motivo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tema.bodyMedium,
                    ),
                  ),
                  Text(
                    '${m.tipo == TipoMovimiento.ingreso ? '+' : '-'} '
                    '${Formato.moneda(m.monto)}',
                    style: tema.bodyMedium?.copyWith(fontFeatures: cifras),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

/// Resultado del diálogo: monto y (opcional) motivo.
class _Entrada {
  const _Entrada(this.monto, this.motivo);

  final double monto;
  final String motivo;
}

/// Pide un monto (y opcionalmente un motivo). Con [esperado] muestra la
/// diferencia (sobrante/faltante) en vivo contra lo contado.
class _DialogoMonto extends StatefulWidget {
  const _DialogoMonto({
    required this.titulo,
    required this.etiquetaMonto,
    required this.textoBoton,
    this.pedirMotivo = false,
    this.permiteCero = false,
    this.esperado,
  });

  final String titulo;
  final String etiquetaMonto;
  final String textoBoton;
  final bool pedirMotivo;
  final bool permiteCero;
  final double? esperado;

  @override
  State<_DialogoMonto> createState() => _DialogoMontoState();
}

class _DialogoMontoState extends State<_DialogoMonto> {
  final _form = GlobalKey<FormState>();
  final _monto = TextEditingController();
  final _motivo = TextEditingController();

  @override
  void dispose() {
    _monto.dispose();
    _motivo.dispose();
    super.dispose();
  }

  String? _validarMonto(String? v) {
    final error = Validadores.precio(v, campo: 'El monto');
    if (error != null) return error;
    if (!widget.permiteCero && Validadores.numero(v)! <= 0) {
      return 'Debe ser mayor a 0';
    }
    return null;
  }

  void _aceptar() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(
      context,
      _Entrada(Validadores.numero(_monto.text)!, _motivo.text.trim()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final esperado = widget.esperado;
    final contado = Validadores.precio(_monto.text) == null
        ? Validadores.numero(_monto.text)
        : null;
    return AlertDialog(
      title: Text(widget.titulo),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (esperado != null) ...[
              Text('Efectivo esperado: ${Formato.moneda(esperado)}'),
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: _monto,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              decoration: InputDecoration(
                labelText: widget.etiquetaMonto,
                prefixText: 'S/ ',
              ),
              validator: _validarMonto,
              onChanged: (_) => setState(() {}),
            ),
            if (widget.pedirMotivo) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _motivo,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Motivo'),
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Ingresa el motivo' : null,
              ),
            ],
            if (esperado != null && contado != null) ...[
              const SizedBox(height: 12),
              Text(
                ReporteCaja.descripcionDiferencia(
                  ((contado * 100).round() - (esperado * 100).round()) / 100,
                ),
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _aceptar, child: Text(widget.textoBoton)),
      ],
    );
  }
}
