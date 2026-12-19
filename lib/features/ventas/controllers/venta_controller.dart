import 'package:flutter/foundation.dart';

import '../../../core/errors/app_exception.dart';
import '../../clientes/models/cliente.dart';
import '../../empresa/models/empresa.dart';
import '../../empresa/models/estado_suscripcion.dart';
import '../../empresa/repositories/empresa_repository.dart';
import '../../impresion/models/ticket_venta.dart';
import '../../productos/models/producto.dart';
import '../../productos/repositories/producto_repository.dart';
import '../models/item_carrito.dart';
import '../models/tipos_venta.dart';
import '../models/venta_registrada.dart';
import '../repositories/venta_repository.dart';

/// Estado y reglas de la pantalla POS (sin lógica de negocio en widgets).
class VentaController extends ChangeNotifier {
  VentaController({
    ProductoRepository? productos,
    VentaRepository? ventas,
    EmpresaRepository? empresas,
  }) : _productosRepo = productos ?? ProductoRepository(),
       _ventasRepo = ventas ?? VentaRepository(),
       _empresasRepo = empresas ?? EmpresaRepository();

  final ProductoRepository _productosRepo;
  final VentaRepository _ventasRepo;
  final EmpresaRepository _empresasRepo;
  Empresa? _empresa;

  /// Plan y consumo mensual; null si no se pudo consultar (el servidor
  /// igual valida al emitir).
  EstadoSuscripcion? suscripcion;

  // Catálogo
  List<Producto> _productos = [];
  bool cargando = true;
  String? errorCarga;
  String _consulta = '';

  // Venta en curso
  final List<ItemCarrito> items = [];
  Cliente? cliente; // null = clientes varios / sin cliente
  TipoComprobante tipo = TipoComprobante.notaVenta;
  FormaPago formaPago = FormaPago.efectivo;
  List<TipoComprobante> tiposDisponibles = TipoComprobante.values;

  // Guardado idempotente
  String? _clave;
  bool procesando = false;
  String? errorCobro;
  VentaRegistrada? resultado;

  /// Snapshot para imprimir/reimprimir la venta ya guardada (null si no se
  /// pudo cargar la empresa).
  TicketVenta? ticket;

  Future<void> iniciar() async {
    cargando = true;
    errorCarga = null;
    notifyListeners();
    try {
      final r = await Future.wait([
        _productosRepo.listar(),
        _ventasRepo.comprobantesHabilitados(),
      ]);
      // La empresa solo sirve para el ticket: su falla no bloquea vender.
      try {
        _empresa = await _empresasRepo.obtenerMiEmpresa();
      } on AppException {
        _empresa = null;
      }
      await refrescarSuscripcion();
      _productos = (r[0] as List<Producto>).where((p) => p.activo).toList()
        ..sort(
          (a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()),
        );
      final hab = r[1] as ComprobantesHabilitados;
      if (hab.tipos.isNotEmpty) {
        tiposDisponibles = hab.tipos;
        if (!tiposDisponibles.contains(tipo)) tipo = tiposDisponibles.first;
      }
    } on AppException catch (e) {
      errorCarga = e.mensaje;
    }
    cargando = false;
    notifyListeners();
  }

  /// Consulta el plan; una falla no bloquea la venta.
  Future<void> refrescarSuscripcion() async {
    final e = _empresa;
    if (e == null) return;
    try {
      suscripcion = await _empresasRepo.obtenerEstadoSuscripcion(e.id);
    } on AppException {
      suscripcion = null;
    }
  }

  /// Aviso si el comprobante elegido es electrónico y el plan lo bloquea.
  String? get avisoSuscripcion =>
      tipo == TipoComprobante.notaVenta ? null : suscripcion?.motivoBloqueo;

  // ---- Búsqueda ----
  void buscar(String q) {
    _consulta = q.trim().toLowerCase();
    notifyListeners();
  }

  bool get buscando => _consulta.isNotEmpty;

  List<Producto> get resultados => _productos
      .where((p) => p.nombre.toLowerCase().contains(_consulta))
      .toList();

  int cantidadEnCarrito(Producto p) {
    for (final i in items) {
      if (i.producto.id == p.id) return i.cantidad;
    }
    return 0;
  }

  // ---- Carrito (todo cambio invalida la clave pendiente) ----
  void _cambio() {
    _clave = null;
    errorCobro = null;
    notifyListeners();
  }

  void agregar(Producto p) {
    if (procesando) return;
    final existentes = items.where((e) => e.producto.id == p.id);
    if (existentes.isEmpty) {
      items.add(ItemCarrito(producto: p));
    } else if (existentes.first.cantidad < 9999) {
      existentes.first.cantidad++;
    }
    _cambio();
  }

  void cambiarCantidad(ItemCarrito item, int delta) {
    if (procesando) return;
    final n = item.cantidad + delta;
    if (n <= 0) {
      items.remove(item);
    } else if (n <= 9999) {
      item.cantidad = n;
    }
    _cambio();
  }

  void quitar(ItemCarrito item) {
    if (procesando) return;
    items.remove(item);
    _cambio();
  }

  void cambiarPrecio(ItemCarrito item, double precio) {
    if (procesando) return;
    item.precioUnitario = redondear2(precio);
    _cambio();
  }

  void elegirCliente(Cliente? c) {
    if (procesando) return;
    cliente = c;
    _cambio();
  }

  void elegirTipo(TipoComprobante t) {
    if (procesando) return;
    tipo = t;
    _cambio();
  }

  void elegirPago(FormaPago f) {
    if (procesando) return;
    formaPago = f;
    _cambio();
  }

  double get total =>
      redondear2(items.fold<double>(0, (s, i) => s + i.subtotal));

  int get unidades => items.fold<int>(0, (s, i) => s + i.cantidad);

  /// Motivo por el que no se puede cobrar (null si es válido).
  String? get motivoBloqueo {
    if (items.isEmpty) return 'Agrega al menos un producto';
    if (avisoSuscripcion != null) return avisoSuscripcion;
    if (tipo == TipoComprobante.factura &&
        cliente?.tipoDocumento != TipoDocumento.ruc) {
      return 'La factura requiere un cliente con RUC';
    }
    for (final i in items) {
      if (i.precioUnitario < 0 || i.cantidad <= 0) {
        return 'Revisa cantidades y precios';
      }
    }
    return null;
  }

  bool get puedeCobrar => !procesando && motivoBloqueo == null;

  /// Cobra. Reutiliza la misma clave en reintentos mientras el carrito no
  /// cambie; si falla, conserva el carrito y la clave.
  Future<void> cobrar() async {
    if (!puedeCobrar) return;
    procesando = true;
    errorCobro = null;
    final clave = _clave ??= VentaRepository.generarClave();
    notifyListeners();
    try {
      resultado = await _ventasRepo.registrar(
        claveIdempotencia: clave,
        tipo: tipo,
        formaPago: formaPago,
        clienteId: cliente?.id,
        items: List.of(items),
      );
      _clave = null;
      _armarTicket();
      await refrescarSuscripcion();
    } on AppException catch (e) {
      errorCobro = e.mensaje;
      // Error de negocio: se corregirá la venta, la clave ya no aplica.
      if (e is! ErrorReintentable) _clave = null;
    }
    procesando = false;
    notifyListeners();
  }

  void _armarTicket() {
    final r = resultado, e = _empresa;
    if (r == null || e == null) return;
    ticket = TicketVenta.desdeVenta(
      empresa: e,
      venta: r,
      items: items,
      formaPago: formaPago,
      cliente: cliente,
      fecha: DateTime.now(),
    );
  }

  /// Limpia todo para una nueva venta (nueva clave).
  void nuevaVenta() {
    items.clear();
    cliente = null;
    formaPago = FormaPago.efectivo;
    _clave = null;
    errorCobro = null;
    resultado = null;
    ticket = null;
    notifyListeners();
  }
}
