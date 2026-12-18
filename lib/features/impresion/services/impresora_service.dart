import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/errors/app_exception.dart';
import '../../caja/models/resumen_caja.dart';
import '../../clientes/models/cliente.dart';
import '../../empresa/models/empresa.dart';
import '../../ventas/models/tipos_venta.dart';
import '../models/ticket_venta.dart';

/// Ancho de papel soportado por la PT-280.
enum AnchoPapel {
  mm58(58, 32, PaperSize.mm58),
  mm80(80, 48, PaperSize.mm80);

  const AnchoPapel(this.mm, this.columnas, this.paperSize);

  final int mm;

  /// Caracteres por línea (fuente A).
  final int columnas;
  final PaperSize paperSize;

  String get etiqueta => '$mm mm';
}

/// Impresora ya emparejada en Android.
class ImpresoraBt {
  const ImpresoraBt({required this.nombre, required this.mac});

  final String nombre;
  final String mac;
}

/// Servicio de impresión térmica Bluetooth (ESC/POS). Independiente de la
/// venta: un fallo aquí nunca afecta una venta ya guardada, y la
/// reimpresión solo vuelve a enviar el [TicketVenta] ya congelado.
class ImpresoraService {
  ImpresoraService._();

  static final ImpresoraService instancia = ImpresoraService._();

  static const _kMac = 'impresora_mac';
  static const _kNombre = 'impresora_nombre';
  static const _kAncho = 'impresora_ancho_mm';

  CapabilityProfile? _perfil;
  bool _imprimiendo = false;

  // ---------------- Preferencias ----------------

  Future<ImpresoraBt?> impresoraGuardada() async {
    final p = await SharedPreferences.getInstance();
    final mac = p.getString(_kMac);
    if (mac == null) return null;
    return ImpresoraBt(nombre: p.getString(_kNombre) ?? mac, mac: mac);
  }

  Future<AnchoPapel> ancho() async {
    final p = await SharedPreferences.getInstance();
    return p.getInt(_kAncho) == 80 ? AnchoPapel.mm80 : AnchoPapel.mm58;
  }

  Future<void> guardarAncho(AnchoPapel a) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kAncho, a.mm);
  }

  Future<void> _guardarImpresora(ImpresoraBt i) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kMac, i.mac);
    await p.setString(_kNombre, i.nombre);
  }

  Future<void> olvidarImpresora() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_kMac);
    await p.remove(_kNombre);
    await desconectar();
  }

  // ---------------- Conexión ----------------

  /// Solicita los permisos Bluetooth de tiempo de ejecución (Android 12+).
  /// En Android <= 11 los permisos de manifiesto bastan y esto devuelve true.
  Future<void> _asegurarPermisos() async {
    final estados = await [
      Permission.bluetoothConnect,
      Permission.bluetoothScan,
    ].request();
    final denegado = estados.values.any((s) => !s.isGranted && !s.isLimited);
    // En Android <= 11 estos permisos se reportan como "denegados" aunque no
    // aplican; el plugin confirma el estado real.
    if (denegado && !await PrintBluetoothThermal.isPermissionBluetoothGranted) {
      throw const AppException(
        'Falta el permiso de Bluetooth. Actívalo en los ajustes de la app.',
      );
    }
  }

  Future<void> _asegurarBluetoothActivo() async {
    if (!await PrintBluetoothThermal.bluetoothEnabled) {
      throw const AppException('Activa el Bluetooth del teléfono.');
    }
  }

  /// Impresoras ya emparejadas en los ajustes de Bluetooth del teléfono.
  Future<List<ImpresoraBt>> listarEmparejadas() async {
    try {
      await _asegurarPermisos();
      await _asegurarBluetoothActivo();
      final lista = await PrintBluetoothThermal.pairedBluetooths;
      return [
        for (final b in lista) ImpresoraBt(nombre: b.name, mac: b.macAdress),
      ];
    } on AppException {
      rethrow;
    } catch (_) {
      throw const AppException('No se pudo leer los dispositivos Bluetooth.');
    }
  }

  Future<bool> estaConectada() async {
    try {
      return await PrintBluetoothThermal.connectionStatus;
    } catch (_) {
      return false;
    }
  }

  /// Conecta y, si funciona, recuerda la impresora como predeterminada.
  Future<void> conectar(ImpresoraBt impresora) async {
    try {
      await _asegurarPermisos();
      await _asegurarBluetoothActivo();
      if (await estaConectada()) await PrintBluetoothThermal.disconnect;
      final ok = await PrintBluetoothThermal.connect(
        macPrinterAddress: impresora.mac,
      );
      if (!ok) {
        throw const AppException(
          'No se pudo conectar. Verifica que la impresora esté encendida y cerca.',
        );
      }
      await _guardarImpresora(impresora);
    } on AppException {
      rethrow;
    } catch (_) {
      throw const AppException('Error al conectar con la impresora.');
    }
  }

  Future<void> desconectar() async {
    try {
      await PrintBluetoothThermal.disconnect;
    } catch (_) {}
  }

  /// Garantiza conexión: reutiliza la actual o reconecta la última guardada.
  Future<void> _asegurarConexion() async {
    if (await estaConectada()) return;
    final guardada = await impresoraGuardada();
    if (guardada == null) {
      throw const AppException(
        'No hay impresora configurada. Configúrala primero.',
      );
    }
    await conectar(guardada);
  }

  // ---------------- Impresión ----------------

  Future<void> imprimirTicketVenta(TicketVenta ticket) async {
    final a = await ancho();
    await _enviar(() => _armarTicket(ticket, a));
  }

  Future<void> imprimirResumenCaja(ResumenCaja resumen, Empresa empresa) async {
    final a = await ancho();
    await _enviar(() => _armarResumenCaja(resumen, empresa, a));
  }

  Future<void> imprimirPrueba() async {
    final a = await ancho();
    await _enviar(() => _armarPrueba(a));
  }

  Future<void> _enviar(Future<List<int>> Function() armar) async {
    if (_imprimiendo) {
      throw const AppException('Ya hay una impresión en curso.');
    }
    _imprimiendo = true;
    try {
      await _asegurarConexion();
      final bytes = await armar();
      var ok = await PrintBluetoothThermal.writeBytes(bytes);
      if (!ok) {
        // Conexión caída: un único reintento reconectando.
        await desconectar();
        await _asegurarConexion();
        ok = await PrintBluetoothThermal.writeBytes(bytes);
      }
      if (!ok) {
        throw const AppException(
          'La impresora no respondió. Revisa papel, batería y conexión.',
        );
      }
    } on AppException {
      rethrow;
    } catch (_) {
      throw const AppException('Error al imprimir. Intenta de nuevo.');
    } finally {
      _imprimiendo = false;
    }
  }

  Future<Generator> _generador(AnchoPapel a) async {
    _perfil ??= await CapabilityProfile.load();
    return Generator(a.paperSize, _perfil!);
  }

  Future<List<int>> _armarPrueba(AnchoPapel a) async {
    final g = await _generador(a);
    final n = a.columnas;
    return [
      ...g.reset(),
      ...g.text(
        'PRUEBA DE IMPRESION',
        styles: const PosStyles(align: PosAlign.center, bold: true),
      ),
      ...g.text(
        'Papel ${a.etiqueta} - $n columnas',
        styles: const PosStyles(align: PosAlign.center),
      ),
      ...g.text('-' * n),
      ...g.text(_regla(n)),
      ...g.text('VendeYa'),
      ...g.feed(3),
      ...g.cut(),
    ];
  }

  String _regla(int n) => List.generate(
    n,
    (i) => (i + 1) % 10 == 0 ? '${((i + 1) ~/ 10) % 10}' : '.',
  ).join();

  Future<List<int>> _armarResumenCaja(
    ResumenCaja r,
    Empresa e,
    AnchoPapel a,
  ) async {
    final g = await _generador(a);
    final n = a.columnas;
    const centro = PosStyles(align: PosAlign.center);
    final out = <int>[...g.reset()];

    void texto(String s, {PosStyles? estilo}) =>
        out.addAll(g.text(_limpiar(s), styles: estilo ?? const PosStyles()));

    for (final l in _envolver(e.nombreVisible.toUpperCase(), n)) {
      texto(l, estilo: centro.copyWith(bold: true));
    }
    if (_hay(e.ruc)) texto('RUC: ${e.ruc!.trim()}', estilo: centro);
    texto('-' * n);
    texto('RESUMEN DE CAJA', estilo: centro.copyWith(bold: true));
    texto(_fecha(r.fecha), estilo: centro);
    texto(
      'Impreso: ${_fecha(DateTime.now())} ${_hora(DateTime.now())}',
      estilo: centro,
    );
    texto('-' * n);

    out.addAll(
      g.text(
        _limpiar(_dosColumnas('TOTAL', 'S/ ${_monto(r.total)}', n)),
        styles: const PosStyles(bold: true),
      ),
    );
    texto(_dosColumnas('Ventas:', '${r.cantidadVentas}', n));
    texto('-' * n);

    texto('FORMA DE PAGO', estilo: const PosStyles(bold: true));
    for (final p in FormaPago.values) {
      final monto = r.porPago[p];
      if (monto != null) texto(_dosColumnas(p.etiqueta, _monto(monto), n));
    }
    texto('-' * n);

    texto('COMPROBANTES', estilo: const PosStyles(bold: true));
    for (final t in TipoComprobante.values) {
      final c = r.cantidadPorTipo[t];
      if (c != null) texto(_dosColumnas(t.etiqueta, '$c', n));
    }
    if (r.sunatPendientes > 0) {
      texto(_dosColumnas('SUNAT pendientes', '${r.sunatPendientes}', n));
    }
    if (r.sunatConError > 0) {
      texto(_dosColumnas('SUNAT con error', '${r.sunatConError}', n));
    }
    if (r.sunatRechazadas > 0) {
      texto(_dosColumnas('SUNAT rechazadas', '${r.sunatRechazadas}', n));
    }
    texto(_dosColumnas('Anuladas (no suman)', '${r.anuladas}', n));
    texto('-' * n);

    out
      ..addAll(g.feed(3))
      ..addAll(g.cut());
    return out;
  }

  Future<List<int>> _armarTicket(TicketVenta t, AnchoPapel a) async {
    final g = await _generador(a);
    final n = a.columnas;
    final centro = const PosStyles(align: PosAlign.center);
    final negrita = const PosStyles(bold: true);
    final out = <int>[...g.reset()];

    void texto(String s, {PosStyles? estilo}) =>
        out.addAll(g.text(_limpiar(s), styles: estilo ?? const PosStyles()));
    void lineas(String s, {PosStyles? estilo}) {
      for (final l in _envolver(s, n)) {
        texto(l, estilo: estilo);
      }
    }

    // Cabecera de empresa
    final e = t.empresa;
    for (final l in _envolver(e.nombreVisible.toUpperCase(), n)) {
      texto(l, estilo: centro.copyWith(bold: true));
    }
    if (e.nombreVisible != e.razonSocial) {
      for (final l in _envolver(e.razonSocial, n)) {
        texto(l, estilo: centro);
      }
    }
    if (_hay(e.ruc)) texto('RUC: ${e.ruc!.trim()}', estilo: centro);
    if (_hay(e.direccion)) {
      for (final l in _envolver(e.direccion!.trim(), n)) {
        texto(l, estilo: centro);
      }
    }
    texto('-' * n);

    // Comprobante
    texto(t.tipo.etiqueta.toUpperCase(), estilo: centro.copyWith(bold: true));
    texto(t.correlativo, estilo: centro.copyWith(bold: true));
    texto('-' * n);
    texto(_dosColumnas('Fecha:', _fecha(t.fecha), n));
    texto(_dosColumnas('Hora:', _hora(t.fecha), n));

    // Cliente (solo si no es público general)
    final c = t.cliente;
    if (c != null) {
      lineas('Cliente: ${c.nombre}');
      if (c.tipoDocumento != TipoDocumento.sinDoc && _hay(c.numeroDocumento)) {
        texto('${c.tipoDocumento.etiqueta}: ${c.numeroDocumento!.trim()}');
      }
    }
    texto('-' * n);

    // Ítems: descripción, luego "cant x precio" a la izquierda y subtotal a la derecha
    for (final i in t.items) {
      lineas(i.descripcion);
      texto(
        _dosColumnas(
          '${i.cantidad} x ${_monto(i.precioUnitario)}',
          _monto(i.subtotal),
          n,
        ),
      );
    }
    texto('-' * n);

    // Total y pago
    out.addAll(
      g.text(
        _limpiar(_dosColumnas('TOTAL', 'S/ ${_monto(t.total)}', n)),
        styles: negrita,
      ),
    );
    texto(_dosColumnas('Pago:', t.formaPago.etiqueta, n));
    texto('-' * n);

    // Pie SUNAT: solo si existe el hash (nunca en notas de venta).
    final hash = t.hashSunat?.trim();
    if (t.tipo != TipoComprobante.notaVenta &&
        hash != null &&
        hash.isNotEmpty) {
      texto('Hash:', estilo: centro);
      for (final l in _envolver(hash, n)) {
        texto(l, estilo: centro);
      }
      texto('-' * n);
    }

    texto('Gracias por su compra', estilo: centro);
    out
      ..addAll(g.feed(3))
      ..addAll(g.cut());
    return out;
  }

  // ---------------- Utilidades de formato ----------------

  bool _hay(String? s) => s != null && s.trim().isNotEmpty;

  String _monto(double v) => v.toStringAsFixed(2);

  String _fecha(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  String _hora(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  /// Izquierda y derecha en una línea de [n] columnas.
  String _dosColumnas(String izq, String der, int n) {
    final espacio = n - izq.length - der.length;
    if (espacio >= 1) return izq + ' ' * espacio + der;
    final max = n - der.length - 1;
    return '${izq.substring(0, max < 0 ? 0 : max)} $der';
  }

  /// Parte un texto en líneas de máximo [n] caracteres, respetando palabras.
  List<String> _envolver(String texto, int n) {
    final res = <String>[];
    var actual = '';
    for (var palabra in _limpiar(texto).split(RegExp(r'\s+'))) {
      if (palabra.isEmpty) continue;
      while (palabra.length > n) {
        if (actual.isNotEmpty) {
          res.add(actual);
          actual = '';
        }
        res.add(palabra.substring(0, n));
        palabra = palabra.substring(n);
      }
      if (actual.isEmpty) {
        actual = palabra;
      } else if (actual.length + 1 + palabra.length <= n) {
        actual = '$actual $palabra';
      } else {
        res.add(actual);
        actual = palabra;
      }
    }
    if (actual.isNotEmpty) res.add(actual);
    return res;
  }

  static const _acentos = {
    'á': 'a',
    'é': 'e',
    'í': 'i',
    'ó': 'o',
    'ú': 'u',
    'ü': 'u',
    'ñ': 'n',
    'Á': 'A',
    'É': 'E',
    'Í': 'I',
    'Ó': 'O',
    'Ú': 'U',
    'Ü': 'U',
    'Ñ': 'N',
  };

  /// La PT-280 usa una tabla de caracteres propia: se pasa a ASCII para no
  /// imprimir símbolos extraños.
  String _limpiar(String s) {
    final b = StringBuffer();
    for (final r in s.runes) {
      final ch = String.fromCharCode(r);
      final m = _acentos[ch] ?? ch;
      b.write(m.codeUnitAt(0) >= 32 && m.codeUnitAt(0) < 127 ? m : '?');
    }
    return b.toString();
  }
}
