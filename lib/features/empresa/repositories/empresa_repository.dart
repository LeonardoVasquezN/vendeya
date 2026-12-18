import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_exception.dart';
import '../models/empresa.dart';
import '../models/serie_comprobante.dart';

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

  /// Actualiza solo las columnas con permiso de UPDATE para el cliente
  /// (`razon_social`, `nombre_comercial`, `direccion`). El RUC y `lucode_*`
  /// no se pueden modificar desde la app.
  Future<Empresa> actualizar({
    required String id,
    required String razonSocial,
    String? nombreComercial,
    String? direccion,
  }) async {
    try {
      final filas = await _db
          .from(Tablas.empresas)
          .update({
            'razon_social': razonSocial.trim(),
            'nombre_comercial': _nulaSiVacio(nombreComercial),
            'direccion': _nulaSiVacio(direccion),
          })
          .eq('id', id)
          .select('id, razon_social, nombre_comercial, ruc, direccion');
      if (filas.isEmpty) {
        throw const AppException('No se pudo guardar la empresa.');
      }
      return Empresa.desdeMapa(Map<String, dynamic>.from(filas.first));
    } catch (e) {
      throw AppException.desde(e);
    }
  }

  /// Series de la empresa, solo lectura.
  Future<List<SerieComprobante>> listarSeries(String empresaId) async {
    try {
      final filas = await _db
          .from(Tablas.seriesComprobante)
          .select('tipo_comprobante, serie, ultimo_correlativo, activo')
          .eq('empresa_id', empresaId)
          .order('tipo_comprobante')
          .order('serie');
      return [
        for (final f in filas)
          SerieComprobante.desdeMapa(Map<String, dynamic>.from(f)),
      ];
    } catch (e) {
      throw AppException.desde(e);
    }
  }

  /// Edita solo `activo` y `ultimo_correlativo` de una serie de la empresa
  /// (únicas columnas con permiso de UPDATE para el cliente).
  Future<SerieComprobante> actualizarSerie({
    required String empresaId,
    required SerieComprobante serie,
    required bool activa,
    required int ultimoCorrelativo,
  }) async {
    try {
      final filas = await _db
          .from(Tablas.seriesComprobante)
          .update({'activo': activa, 'ultimo_correlativo': ultimoCorrelativo})
          .eq('empresa_id', empresaId)
          .eq('tipo_comprobante', serie.tipo)
          .eq('serie', serie.serie)
          .select('tipo_comprobante, serie, ultimo_correlativo, activo');
      if (filas.isEmpty) {
        throw const AppException('No se pudo actualizar la serie.');
      }
      return SerieComprobante.desdeMapa(Map<String, dynamic>.from(filas.first));
    } catch (e) {
      throw AppException.desde(e);
    }
  }

  String? _nulaSiVacio(String? s) {
    final v = s?.trim();
    return (v == null || v.isEmpty) ? null : v;
  }
}
