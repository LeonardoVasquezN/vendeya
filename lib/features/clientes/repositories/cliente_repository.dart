import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_exception.dart';
import '../../empresa/repositories/empresa_repository.dart';
import '../models/cliente.dart';

/// Acceso a `clientes`. RLS limita por empresa; además se filtra por
/// `empresa_id` de forma explícita.
class ClienteRepository {
  ClienteRepository([SupabaseClient? cliente])
      : _db = cliente ?? Supabase.instance.client,
        _empresas = EmpresaRepository(cliente);

  final SupabaseClient _db;
  final EmpresaRepository _empresas;
  String? _empresaId;

  Future<String> _empresa() async =>
      _empresaId ??= (await _empresas.obtenerMiEmpresa()).id;

  static const _columnas =
      'id, tipo_documento, numero_documento, nombre, telefono';

  Future<List<Cliente>> listar() async {
    try {
      final empresaId = await _empresa();
      final filas = await _db
          .from(Tablas.clientes)
          .select(_columnas)
          .eq('empresa_id', empresaId)
          .order('nombre');
      return filas.map(Cliente.desdeMapa).toList();
    } catch (e) {
      throw AppException.desde(e);
    }
  }

  /// Consulta DNI/RUC vía la Edge Function `consultar-documento` (el token
  /// de APISUNAT vive solo en el servidor). Devuelve nombre y dirección
  /// (esta última puede venir vacía).
  Future<({String nombre, String direccion})> consultarDocumento({
    required String tipo,
    required String documento,
  }) async {
    try {
      final r = await _db.functions.invoke(
        'consultar-documento',
        body: {'tipo': tipo, 'documento': documento},
      );
      final d = r.data;
      final nombre = d is Map ? (d['nombre'] as String?)?.trim() : null;
      if (nombre == null || nombre.isEmpty) {
        throw const AppException('Respuesta inesperada del servidor.');
      }
      final direccion = (d as Map)['direccion'] as String? ?? '';
      return (nombre: nombre, direccion: direccion.trim());
    } on FunctionException catch (e) {
      final det = e.details;
      final msg = det is Map ? det['error'] as String? : null;
      throw AppException(msg ?? 'No se pudo consultar el documento (${e.status}).');
    } catch (e) {
      throw AppException.desde(e);
    }
  }

  Map<String, dynamic> _datos(TipoDocumento tipo, String? numero,
          String nombre, String? telefono) =>
      {
        'tipo_documento': tipo.valor,
        'numero_documento': (tipo == TipoDocumento.sinDoc || (numero ?? '').isEmpty)
            ? null
            : numero,
        'nombre': nombre,
        'telefono': (telefono ?? '').isEmpty ? null : telefono,
      };

  Future<void> crear({
    required TipoDocumento tipo,
    String? numeroDocumento,
    required String nombre,
    String? telefono,
  }) async {
    try {
      final empresaId = await _empresa();
      await _db.from(Tablas.clientes).insert({
        'empresa_id': empresaId,
        ..._datos(tipo, numeroDocumento, nombre, telefono),
      });
    } catch (e) {
      throw AppException.desde(e);
    }
  }

  Future<void> actualizar(
    String id, {
    required TipoDocumento tipo,
    String? numeroDocumento,
    required String nombre,
    String? telefono,
  }) async {
    try {
      final empresaId = await _empresa();
      await _db
          .from(Tablas.clientes)
          .update(_datos(tipo, numeroDocumento, nombre, telefono))
          .eq('id', id)
          .eq('empresa_id', empresaId);
    } catch (e) {
      throw AppException.desde(e);
    }
  }
}
