-- =====================================================================
-- VendeYa · Fase 9 · Series de comprobantes en solo lectura
-- Re-ejecutable. NO se aplica automáticamente: revísala y ejecútala tú
-- en el SQL Editor de Supabase.
--
-- Objetivo: el cliente (rol authenticated) solo puede LEER las series.
-- Los correlativos solo cambian mediante siguiente_correlativo().
--
-- Detalle importante: siguiente_correlativo() era SECURITY INVOKER y por eso
-- necesitaba UPDATE para el usuario. Al revocar ese permiso, se pasa a
-- SECURITY DEFINER (corre con los privilegios del dueño de la función),
-- validando dentro que la empresa solicitada sea la del usuario
-- (o que la llamada venga de service_role, p. ej. Edge Functions).
-- registrar_venta() no se modifica: sigue llamando a siguiente_correlativo().
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. siguiente_correlativo(): ahora SECURITY DEFINER con validación
--    de empresa (misma firma y mismo comportamiento para el llamador).
-- ---------------------------------------------------------------------
create or replace function public.siguiente_correlativo(
  p_empresa_id uuid,
  p_tipo       text,
  p_serie      text
)
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  v_numero int;
begin
  -- Solo service_role (Edge Functions) o un usuario de esa misma empresa.
  if coalesce(auth.role(), '') <> 'service_role'
     and p_empresa_id is distinct from public.mi_empresa_id() then
    raise exception 'Serie % (%) no existe, está inactiva o no pertenece a la empresa', p_serie, p_tipo;
  end if;

  update public.series_comprobante
     set ultimo_correlativo = ultimo_correlativo + 1
   where empresa_id       = p_empresa_id
     and tipo_comprobante = p_tipo
     and serie            = p_serie
     and activo
  returning ultimo_correlativo into v_numero;

  if v_numero is null then
    raise exception 'Serie % (%) no existe, está inactiva o no pertenece a la empresa', p_serie, p_tipo;
  end if;

  return v_numero;
end;
$$;

revoke all on function public.siguiente_correlativo(uuid, text, text) from public;
grant execute on function public.siguiente_correlativo(uuid, text, text) to authenticated, service_role;

-- ---------------------------------------------------------------------
-- 2. series_comprobante: solo SELECT para authenticated
--    (se revocan tanto el UPDATE de tabla como el de columnas de fase 8)
-- ---------------------------------------------------------------------
revoke insert, update, delete on public.series_comprobante from authenticated;
revoke update (activo, ultimo_correlativo) on public.series_comprobante from authenticated;
revoke all on public.series_comprobante from anon;

grant select on public.series_comprobante to authenticated;
