import 'package:flutter/foundation.dart';

import '../../../core/errors/app_exception.dart';
import '../../empresa/repositories/empresa_repository.dart';
import '../models/tipos_venta.dart';
import '../models/venta_historial.dart';
import '../repositories/historial_repository.dart';

/// Estado del historial: filtros, paginación ("cargar más") y errores.
class HistorialController extends ChangeNotifier {
  HistorialController({HistorialRepository? repo, EmpresaRepository? empresas})
      : _repo = repo ?? HistorialRepository(),
        _empresas = empresas ?? EmpresaRepository();

  final HistorialRepository _repo;
  final EmpresaRepository _empresas;

  String? _empresaId;
  final List<VentaHistorial> ventas = [];

  FiltroFecha fecha = FiltroFecha.hoy;
  TipoComprobante? tipo;
  FormaPago? formaPago;

  bool cargando = false;
  bool cargandoMas = false;
  bool hayMas = false;
  String? error;

  /// Descarta respuestas de una carga anterior si cambió el filtro.
  int _generacion = 0;

  Future<void> cargar() async {
    final gen = ++_generacion;
    cargando = true;
    cargandoMas = false;
    error = null;
    ventas.clear();
    hayMas = false;
    notifyListeners();
    try {
      _empresaId ??= (await _empresas.obtenerMiEmpresa()).id;
      final pagina = await _repo.listar(
        empresaId: _empresaId!,
        fecha: fecha,
        tipo: tipo,
        formaPago: formaPago,
      );
      if (gen != _generacion) return;
      ventas.addAll(pagina);
      hayMas = pagina.length == HistorialRepository.tamanoPagina;
    } on AppException catch (e) {
      if (gen != _generacion) return;
      error = e.mensaje;
    }
    cargando = false;
    notifyListeners();
  }

  Future<void> cargarMas() async {
    if (cargando || cargandoMas || !hayMas || _empresaId == null) return;
    final gen = _generacion;
    cargandoMas = true;
    error = null;
    notifyListeners();
    try {
      final pagina = await _repo.listar(
        empresaId: _empresaId!,
        fecha: fecha,
        tipo: tipo,
        formaPago: formaPago,
        desde: ventas.length,
      );
      if (gen != _generacion) return;
      ventas.addAll(pagina);
      hayMas = pagina.length == HistorialRepository.tamanoPagina;
    } on AppException catch (e) {
      if (gen != _generacion) return;
      error = e.mensaje;
    }
    cargandoMas = false;
    notifyListeners();
  }

  void cambiarFiltros({
    FiltroFecha? fecha,
    (TipoComprobante?,)? tipo,
    (FormaPago?,)? formaPago,
  }) {
    if (fecha != null) this.fecha = fecha;
    if (tipo != null) this.tipo = tipo.$1;
    if (formaPago != null) this.formaPago = formaPago.$1;
    cargar();
  }

  /// Refleja en la lista una venta modificada (p. ej. anulada).
  void reemplazar(VentaHistorial actualizada) {
    final i = ventas.indexWhere((v) => v.id == actualizada.id);
    if (i == -1) return;
    ventas[i] = actualizada;
    notifyListeners();
  }
}
