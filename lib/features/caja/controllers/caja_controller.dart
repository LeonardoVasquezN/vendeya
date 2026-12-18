import 'package:flutter/foundation.dart';

import '../../../core/errors/app_exception.dart';
import '../../empresa/models/empresa.dart';
import '../../empresa/repositories/empresa_repository.dart';
import '../../impresion/services/impresora_service.dart';
import '../models/resumen_caja.dart';
import '../models/turno_caja.dart';
import '../repositories/caja_repository.dart';
import '../repositories/turno_repository.dart';
import '../services/reporte_caja.dart';

/// Estado de la pantalla de caja: fecha elegida, resumen de ventas, turno
/// de caja (apertura/cierre) y acciones de impresión y reporte.
class CajaController extends ChangeNotifier {
  CajaController({
    CajaRepository? repo,
    TurnoRepository? turnos,
    EmpresaRepository? empresas,
    ImpresoraService? impresora,
  }) : _repo = repo ?? CajaRepository(),
       _turnos = turnos ?? TurnoRepository(),
       _empresas = empresas ?? EmpresaRepository(),
       _impresora = impresora ?? ImpresoraService.instancia;

  final CajaRepository _repo;
  final TurnoRepository _turnos;
  final EmpresaRepository _empresas;
  final ImpresoraService _impresora;

  Empresa? _empresa;
  DateTime fecha = _hoy();
  ResumenCaja? resumen;
  List<CajaSesion> sesionesDelDia = const [];
  bool cargando = false;
  bool imprimiendo = false;
  String? error;

  // Turno de caja (independiente de la fecha elegida)
  TurnoActual? turno;
  bool cargandoTurno = false;
  bool operandoTurno = false;
  String? errorTurno;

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

  Future<Empresa> _obtenerEmpresa() async =>
      _empresa ??= await _empresas.obtenerMiEmpresa();

  /// Recarga el resumen de la fecha elegida y el turno.
  Future<void> cargar() async {
    final gen = ++_generacion;
    cargando = true;
    error = null;
    notifyListeners();
    try {
      final e = await _obtenerEmpresa();
      final r = await _repo.resumenDelDia(empresaId: e.id, dia: fecha);
      List<CajaSesion> sesiones;
      try {
        sesiones = await _turnos.sesionesDelDia(e.id, fecha);
      } on AppException {
        sesiones = const []; // el reporte sigue sin la parte de caja
      }
      if (gen != _generacion) return;
      resumen = r;
      sesionesDelDia = sesiones;
    } on AppException catch (e) {
      if (gen != _generacion) return;
      resumen = null;
      error = e.mensaje;
    }
    cargando = false;
    notifyListeners();
    await cargarTurno();
  }

  Future<void> cargarTurno() async {
    cargandoTurno = true;
    errorTurno = null;
    notifyListeners();
    try {
      final e = await _obtenerEmpresa();
      turno = await _turnos.turnoAbierto(e.id);
    } on AppException catch (e) {
      errorTurno = e.mensaje;
    }
    cargandoTurno = false;
    notifyListeners();
  }

  /// Ejecuta una operación de turno bloqueando reintentos simultáneos.
  /// Devuelve un mensaje de error o null si salió bien.
  Future<String?> _operar(
    Future<void> Function(String empresaId) accion,
  ) async {
    if (operandoTurno) return null;
    operandoTurno = true;
    notifyListeners();
    String? mensaje;
    try {
      final e = await _obtenerEmpresa();
      await accion(e.id);
    } on AppException catch (ex) {
      mensaje = ex.mensaje;
    }
    operandoTurno = false;
    notifyListeners();
    // Refresca siempre: así un "ya hay una caja abierta" se refleja en pantalla.
    await cargarTurno();
    if (mensaje == null) await _refrescarSesiones();
    return mensaje;
  }

  Future<void> _refrescarSesiones() async {
    try {
      final e = await _obtenerEmpresa();
      sesionesDelDia = await _turnos.sesionesDelDia(e.id, fecha);
      notifyListeners();
    } on AppException {
      // no crítico
    }
  }

  Future<String?> abrirCaja(double montoInicial) =>
      _operar((id) => _turnos.abrir(empresaId: id, montoInicial: montoInicial));

  Future<String?> registrarMovimiento({
    required TipoMovimiento tipo,
    required double monto,
    required String motivo,
  }) {
    final sesion = turno?.sesion;
    if (sesion == null) return Future.value('No hay una caja abierta.');
    return _operar(
      (id) => _turnos.registrarMovimiento(
        empresaId: id,
        sesionId: sesion.id,
        tipo: tipo,
        monto: monto,
        motivo: motivo,
      ),
    );
  }

  /// Cierra la caja. [resultado] recibe el turno cerrado para mostrar la diferencia.
  Future<String?> cerrarCaja(
    double contado, {
    void Function(CajaSesion cerrada)? resultado,
  }) {
    final sesion = turno?.sesion;
    if (sesion == null) return Future.value('No hay una caja abierta.');
    return _operar((id) async {
      final cerrada = await _turnos.cerrar(
        empresaId: id,
        sesionId: sesion.id,
        contado: contado,
      );
      resultado?.call(cerrada);
    });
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

  /// Texto del reporte para compartir; null si aún no hay datos.
  String? textoReporte() {
    final r = resumen;
    final e = _empresa;
    if (r == null || e == null) return null;
    return ReporteCaja.texto(empresa: e, resumen: r, sesiones: sesionesDelDia);
  }
}
