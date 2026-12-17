import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_exception.dart';
import '../../empresa/repositories/empresa_repository.dart';
import '../models/producto.dart';

/// Acceso a `productos`. RLS limita por empresa; además se filtra por
/// `empresa_id` de forma explícita.
class ProductoRepository {
  ProductoRepository([SupabaseClient? cliente])
      : _db = cliente ?? Supabase.instance.client,
        _empresas = EmpresaRepository(cliente);

  final SupabaseClient _db;
  final EmpresaRepository _empresas;
  String? _empresaId;

  Future<String> _empresa() async =>
      _empresaId ??= (await _empresas.obtenerMiEmpresa()).id;

  static const _columnas = 'id, nombre, precio_compra, precio_venta, activo';

  Future<List<Producto>> listar() async {
    try {
      final empresaId = await _empresa();
      final filas = await _db
          .from(Tablas.productos)
          .select(_columnas)
          .eq('empresa_id', empresaId)
          .order('nombre');
      return filas.map(Producto.desdeMapa).toList();
    } catch (e) {
      throw AppException.desde(e);
    }
  }

  Future<void> crear({
    required String nombre,
    required double precioCompra,
    required double precioVenta,
    required bool activo,
  }) async {
    try {
      final empresaId = await _empresa();
      await _db.from(Tablas.productos).insert({
        'empresa_id': empresaId,
        'nombre': nombre,
        'precio_compra': precioCompra,
        'precio_venta': precioVenta,
        'activo': activo,
      });
    } catch (e) {
      throw AppException.desde(e);
    }
  }

  Future<void> actualizar(
    String id, {
    required String nombre,
    required double precioCompra,
    required double precioVenta,
    required bool activo,
  }) async {
    try {
      final empresaId = await _empresa();
      await _db
          .from(Tablas.productos)
          .update({
            'nombre': nombre,
            'precio_compra': precioCompra,
            'precio_venta': precioVenta,
            'activo': activo,
          })
          .eq('id', id)
          .eq('empresa_id', empresaId);
    } catch (e) {
      throw AppException.desde(e);
    }
  }
}
