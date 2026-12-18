import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_exception.dart';
import '../models/empresa.dart';

/// Consulta la empresa del usuario autenticado (perfiles -> empresas).
/// Solo se piden columnas permitidas; jamás `lucode_*`.
class EmpresaRepository {
  EmpresaRepository([SupabaseClient? cliente])
    : _db = cliente ?? Supabase.instance.client;

  final SupabaseClient _db;

  Future<Empresa> obtenerMiEmpresa() async {
    final usuario = _db.auth.currentUser;
    if (usuario == null) {
      throw const AppException('Sesión no válida. Inicia sesión de nuevo.');
    }
    try {
      final perfil = await _db
          .from(Tablas.perfiles)
          .select('empresa_id')
          .eq('id', usuario.id)
          .maybeSingle();
      if (perfil == null) {
        throw const AppException(
          'Tu usuario no tiene una empresa asignada. Contacta al administrador.',
        );
      }
      final fila = await _db
          .from(Tablas.empresas)
          .select('id, razon_social, nombre_comercial, ruc, direccion')
          .eq('id', perfil['empresa_id'] as String)
          .maybeSingle();
      if (fila == null) {
        throw const AppException('No se encontró la empresa asociada.');
      }
      return Empresa.desdeMapa(fila);
    } catch (e) {
      throw AppException.desde(e);
    }
  }
}
