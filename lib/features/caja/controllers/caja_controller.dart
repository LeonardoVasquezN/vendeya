import 'package:flutter/foundation.dart';

import '../../../core/errors/app_exception.dart';
import '../../empresa/models/empresa.dart';
import '../../empresa/repositories/empresa_repository.dart';
import '../../impresion/services/impresora_service.dart';
import '../models/resumen_caja.dart';
import '../repositories/caja_repository.dart';

/// Estado de la pantalla de caja: fecha elegida, resumen y estado de impresión.
class CajaController extends ChangeNotifier {
  CajaController({
    CajaRepository? repo,
    EmpresaRepository? empresas,
    ImpresoraService? impresora,
  }) : _repo = repo ?? CajaRepository(),
       _empresas = empresas ?? EmpresaRepository(),
       _impresora = impresora ?? ImpresoraService.instancia;

  final CajaRepository _repo;
  final EmpresaRepository _empresas;
  final ImpresoraService _impresora;

  Empresa? _empresa;
  DateTime fecha = _hoy();
  ResumenCaja? resumen;
  bool cargando = false;
  bool imprimiendo = false;
  String? error;

  /// Descarta respuestas de una carga anterior si cambió la fecha.
  int _generacion = 0;

  static DateTime _hoy() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  bool get esHoy => fecha == _hoy();
  bool get esAyer => fecha == _hoy().subtract(const Duration(days: 1));

  Future<void> elegirFecha(DateTime nueva) {
    fecha = DateTime(nueva.year, nueva.month, nueva.day);
    return cargar();
  }

  Future<void> cargar() async {
    final gen = ++_generacion;
    cargando = true;
    error = null;
    notifyListeners();
    try {
      _empresa ??= await _empresas.obtenerMiEmpresa();
      final r = await _repo.resumenDelDia(empresaId: _empresa!.id, dia: fecha);
      if (gen != _generacion) return;
      resumen = r;
    } on AppException catch (e) {
      if (gen != _generacion) return;
      resumen = null;
      error = e.mensaje;
    }
    cargando = false;
    notifyListeners();
  }

  /// Imprime el resumen cargado. Devuelve un mensaje de error o null si salió bien.
  Future<String?> imprimir() async {
    final r = resumen;
    final e = _empresa;
    if (imprimiendo || r == null || e == null) return null;
    imprimiendo = true;
    notifyListeners();
    try {
      await _impresora.imprimirResumenCaja(r, e);
      return null;
    } on AppException catch (ex) {
      return ex.mensaje;
    } finally {
      imprimiendo = false;
      notifyListeners();
    }
  }
}
