-- =====================================================================
-- VendeYa · Fase 10b · Bloqueo TOTAL por suscripción vencida
-- Re-ejecutable. NO se aplica automáticamente: revísala y ejecútala tú
-- en el SQL Editor de Supabase. Requiere haber aplicado fase10.
--
-- Cuando hoy (America/Lima) > empresas.plan_vence_el, el rol authenticated
-- ya NO puede escribir nada de su empresa (ni saltándose la app):
--   * RPCs de negocio: registrar_venta() y siguiente_correlativo() fallan
--     con 'Tu suscripción ha vencido...'.
--   * RLS: INSERT/UPDATE/DELETE exigen mi_suscripcion_vigente().
-- Siguen accesibles (solo lectura): SELECT en empresas y demás tablas, y
-- obtener_estado_suscripcion(), para que la app muestre la pantalla de
-- bloqueo. service_role (Edge Functions, admin) no se ve afectado.
-- El admin reactiva el negocio actualizando plan_vence_el desde Supabase.
--
-- Nota: la anulación de notas de venta es un UPDATE directo sobre ventas
-- (no hay RPC anular_venta), por lo que queda cubierta por la RLS.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Helper: ¿la suscripción de mi empresa sigue vigente?
--    Sin empresa asignada => false.
-- ---------------------------------------------------------------------
create or replace function public.mi_suscripcion_vigente()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select (now() at time zone 'America/Lima')::date <= e.plan_vence_el
       from public.empresas e
      where e.id = public.mi_empresa_id()),
    false);
$$;

revoke all on function public.mi_suscripcion_vigente() from public;
grant execute on function public.mi_suscripcion_vigente() to authenticated, service_role;

-- ---------------------------------------------------------------------
-- 2. registrar_venta(): misma definición de fase 3 + validación inicial.
--    (SECURITY INVOKER, como antes.)
-- ---------------------------------------------------------------------
create or replace function public.registrar_venta(
  p_idempotency_key  uuid,
  p_tipo_comprobante text,
  p_forma_pago       text,
  p_cliente_id       uuid,
  p_items            jsonb
)
returns jsonb
language plpgsql
as $$
declare
  v_empresa     uuid := public.mi_empresa_id();
  v_existente   public.ventas%rowtype;
  v_habilitado  boolean;
  v_tipo_doc    text;
  v_serie       text;
  v_numero      int;
  v_venta_id    uuid := gen_random_uuid();
  v_total       numeric(12,2);
  v_lineas      int;
  v_validas     int;
  v_correlativo text;
begin
  if auth.uid() is null or v_empresa is null then
    raise exception 'Sesión no válida o usuario sin empresa asignada';
  end if;
  if not public.mi_suscripcion_vigente() then
    raise exception 'Tu suscripción ha vencido. Renueva tu plan para continuar.';
  end if;
  if p_idempotency_key is null then
    raise exception 'Falta la clave de idempotencia';
  end if;

  -- Serializa reintentos simultáneos de la misma operación.
  perform pg_advisory_xact_lock(
    hashtextextended(v_empresa::text || p_idempotency_key::text, 0));

  select * into v_existente
    from public.ventas
   where empresa_id = v_empresa and idempotency_key = p_idempotency_key;

  if found then
    return jsonb_build_object(
      'venta_id',             v_existente.id,
      'tipo_comprobante',     v_existente.tipo_comprobante,
      'serie',                v_existente.serie,
      'numero',               v_existente.numero,
      'correlativo_completo', v_existente.correlativo_completo,
      'forma_pago',           v_existente.forma_pago,
      'total',                v_existente.total,
      'ya_existia',           true);
  end if;

  -- Validaciones de cabecera
  if p_tipo_comprobante not in ('NOTA_VENTA','BOLETA','FACTURA') then
    raise exception 'Tipo de comprobante no soportado: %', p_tipo_comprobante;
  end if;
  if p_forma_pago not in ('EFECTIVO','YAPE','PLIN','TARJETA','TRANSFERENCIA') then
    raise exception 'Forma de pago no válida: %', p_forma_pago;
  end if;

  select case p_tipo_comprobante
           when 'NOTA_VENTA' then habilita_nota_venta
           when 'BOLETA'     then habilita_boleta
           when 'FACTURA'    then habilita_factura
         end
    into v_habilitado
    from public.empresas where id = v_empresa;
  if not coalesce(v_habilitado, false) then
    raise exception 'El comprobante % no está habilitado para tu empresa', p_tipo_comprobante;
  end if;

  if p_cliente_id is not null then
    select tipo_documento into v_tipo_doc
      from public.clientes
     where id = p_cliente_id and empresa_id = v_empresa;
    if not found then
      raise exception 'El cliente no existe o no pertenece a tu empresa';
    end if;
  end if;
  if p_tipo_comprobante = 'FACTURA' and coalesce(v_tipo_doc, '') <> 'RUC' then
    raise exception 'La factura requiere un cliente con RUC';
  end if;

  -- Validaciones de ítems
  if p_items is null or jsonb_typeof(p_items) <> 'array'
     or jsonb_array_length(p_items) = 0 or jsonb_array_length(p_items) > 200 then
    raise exception 'La venta debe tener entre 1 y 200 ítems';
  end if;

  if exists (
    select 1
      from jsonb_to_recordset(p_items)
           as x(producto_id uuid, cantidad numeric, precio_unitario numeric)
     where x.producto_id is null
        or x.cantidad is null or x.cantidad <= 0
        or x.cantidad <> round(x.cantidad, 2) or x.cantidad > 9999999
        or x.precio_unitario is null or x.precio_unitario < 0
        or x.precio_unitario <> round(x.precio_unitario, 2)
        or x.precio_unitario > 9999999
  ) then
    raise exception 'Hay ítems con cantidad o precio no válidos';
  end if;

  select count(*), count(p.id),
         coalesce(sum(round(x.cantidad * x.precio_unitario, 2)), 0)
    into v_lineas, v_validas, v_total
    from jsonb_to_recordset(p_items)
         as x(producto_id uuid, cantidad numeric, precio_unitario numeric)
    left join public.productos p
           on p.id = x.producto_id and p.empresa_id = v_empresa and p.activo;

  if v_validas <> v_lineas then
    raise exception 'Hay productos inexistentes o inactivos en el carrito';
  end if;
  if v_total > 99999999.99 then
    raise exception 'El total excede el máximo permitido';
  end if;

  -- Serie activa y correlativo atómico
  select serie into v_serie
    from public.series_comprobante
   where empresa_id = v_empresa
     and tipo_comprobante = p_tipo_comprobante
     and activo
   order by serie
   limit 1;
  if v_serie is null then
    raise exception 'No hay una serie activa para %', p_tipo_comprobante;
  end if;

  v_numero := public.siguiente_correlativo(v_empresa, p_tipo_comprobante, v_serie);

  insert into public.ventas (
    id, empresa_id, cliente_id, tipo_comprobante, serie, numero,
    forma_pago, total, estado, estado_sunat, idempotency_key
  ) values (
    v_venta_id, v_empresa, p_cliente_id, p_tipo_comprobante, v_serie, v_numero,
    p_forma_pago, v_total, 'EMITIDA',
    case when p_tipo_comprobante = 'NOTA_VENTA' then null else 'PENDIENTE' end,
    p_idempotency_key
  )
  returning correlativo_completo into v_correlativo;

  insert into public.venta_detalle (
    empresa_id, venta_id, producto_id, descripcion, cantidad,
    precio_unitario, precio_compra_snapshot, subtotal
  )
  select v_empresa, v_venta_id, p.id, p.nombre, x.cantidad,
         x.precio_unitario, p.precio_compra,
         round(x.cantidad * x.precio_unitario, 2)
    from jsonb_to_recordset(p_items)
         as x(producto_id uuid, cantidad numeric, precio_unitario numeric)
    join public.productos p
      on p.id = x.producto_id and p.empresa_id = v_empresa;

  return jsonb_build_object(
    'venta_id',             v_venta_id,
    'tipo_comprobante',     p_tipo_comprobante,
    'serie',                v_serie,
    'numero',               v_numero,
    'correlativo_completo', v_correlativo,
    'forma_pago',           p_forma_pago,
    'total',                v_total,
    'ya_existia',           false);
end;
$$;

revoke all on function public.registrar_venta(uuid, text, text, uuid, jsonb) from public;
grant execute on function public.registrar_venta(uuid, text, text, uuid, jsonb)
  to authenticated;

-- ---------------------------------------------------------------------
-- 3. siguiente_correlativo(): es SECURITY DEFINER y ejecutable por
--    authenticated, así que también valida vigencia (service_role exento).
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
  if coalesce(auth.role(), '') <> 'service_role' then
    if p_empresa_id is distinct from public.mi_empresa_id() then
      raise exception 'Serie % (%) no existe, está inactiva o no pertenece a la empresa', p_serie, p_tipo;
    end if;
    if not public.mi_suscripcion_vigente() then
      raise exception 'Tu suscripción ha vencido. Renueva tu plan para continuar.';
    end if;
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
-- 4. RLS: SELECT sigue por empresa; escrituras exigen suscripción vigente.
--    Se reemplaza cada política "FOR ALL" por cuatro por operación.
--    (Los privilegios por tabla/columna de fases anteriores no cambian.)
-- ---------------------------------------------------------------------
drop policy if exists series_comprobante_all on public.series_comprobante;
drop policy if exists series_comprobante_select on public.series_comprobante;
drop policy if exists series_comprobante_insert on public.series_comprobante;
drop policy if exists series_comprobante_update on public.series_comprobante;
drop policy if exists series_comprobante_delete on public.series_comprobante;
create policy series_comprobante_select on public.series_comprobante
  for select to authenticated
  using (empresa_id = public.mi_empresa_id());
create policy series_comprobante_insert on public.series_comprobante
  for insert to authenticated
  with check (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente());
create policy series_comprobante_update on public.series_comprobante
  for update to authenticated
  using (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente())
  with check (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente());
create policy series_comprobante_delete on public.series_comprobante
  for delete to authenticated
  using (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente());

drop policy if exists perfiles_all on public.perfiles;
drop policy if exists perfiles_select on public.perfiles;
drop policy if exists perfiles_insert on public.perfiles;
drop policy if exists perfiles_update on public.perfiles;
drop policy if exists perfiles_delete on public.perfiles;
create policy perfiles_select on public.perfiles
  for select to authenticated
  using (empresa_id = public.mi_empresa_id());
create policy perfiles_insert on public.perfiles
  for insert to authenticated
  with check (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente());
create policy perfiles_update on public.perfiles
  for update to authenticated
  using (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente())
  with check (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente());
create policy perfiles_delete on public.perfiles
  for delete to authenticated
  using (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente());

drop policy if exists productos_all on public.productos;
drop policy if exists productos_select on public.productos;
drop policy if exists productos_insert on public.productos;
drop policy if exists productos_update on public.productos;
drop policy if exists productos_delete on public.productos;
create policy productos_select on public.productos
  for select to authenticated
  using (empresa_id = public.mi_empresa_id());
create policy productos_insert on public.productos
  for insert to authenticated
  with check (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente());
create policy productos_update on public.productos
  for update to authenticated
  using (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente())
  with check (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente());
create policy productos_delete on public.productos
  for delete to authenticated
  using (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente());

drop policy if exists clientes_all on public.clientes;
drop policy if exists clientes_select on public.clientes;
drop policy if exists clientes_insert on public.clientes;
drop policy if exists clientes_update on public.clientes;
drop policy if exists clientes_delete on public.clientes;
create policy clientes_select on public.clientes
  for select to authenticated
  using (empresa_id = public.mi_empresa_id());
create policy clientes_insert on public.clientes
  for insert to authenticated
  with check (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente());
create policy clientes_update on public.clientes
  for update to authenticated
  using (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente())
  with check (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente());
create policy clientes_delete on public.clientes
  for delete to authenticated
  using (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente());

drop policy if exists ventas_all on public.ventas;
drop policy if exists ventas_select on public.ventas;
drop policy if exists ventas_insert on public.ventas;
drop policy if exists ventas_update on public.ventas;
drop policy if exists ventas_delete on public.ventas;
create policy ventas_select on public.ventas
  for select to authenticated
  using (empresa_id = public.mi_empresa_id());
create policy ventas_insert on public.ventas
  for insert to authenticated
  with check (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente());
create policy ventas_update on public.ventas
  for update to authenticated
  using (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente())
  with check (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente());
create policy ventas_delete on public.ventas
  for delete to authenticated
  using (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente());

drop policy if exists venta_detalle_all on public.venta_detalle;
drop policy if exists venta_detalle_select on public.venta_detalle;
drop policy if exists venta_detalle_insert on public.venta_detalle;
drop policy if exists venta_detalle_update on public.venta_detalle;
drop policy if exists venta_detalle_delete on public.venta_detalle;
create policy venta_detalle_select on public.venta_detalle
  for select to authenticated
  using (empresa_id = public.mi_empresa_id());
create policy venta_detalle_insert on public.venta_detalle
  for insert to authenticated
  with check (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente());
create policy venta_detalle_update on public.venta_detalle
  for update to authenticated
  using (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente())
  with check (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente());
create policy venta_detalle_delete on public.venta_detalle
  for delete to authenticated
  using (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente());

drop policy if exists caja_sesiones_all on public.caja_sesiones;
drop policy if exists caja_sesiones_select on public.caja_sesiones;
drop policy if exists caja_sesiones_insert on public.caja_sesiones;
drop policy if exists caja_sesiones_update on public.caja_sesiones;
drop policy if exists caja_sesiones_delete on public.caja_sesiones;
create policy caja_sesiones_select on public.caja_sesiones
  for select to authenticated
  using (empresa_id = public.mi_empresa_id());
create policy caja_sesiones_insert on public.caja_sesiones
  for insert to authenticated
  with check (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente());
create policy caja_sesiones_update on public.caja_sesiones
  for update to authenticated
  using (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente())
  with check (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente());
create policy caja_sesiones_delete on public.caja_sesiones
  for delete to authenticated
  using (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente());

drop policy if exists caja_movimientos_all on public.caja_movimientos;
drop policy if exists caja_movimientos_select on public.caja_movimientos;
drop policy if exists caja_movimientos_insert on public.caja_movimientos;
drop policy if exists caja_movimientos_update on public.caja_movimientos;
drop policy if exists caja_movimientos_delete on public.caja_movimientos;
create policy caja_movimientos_select on public.caja_movimientos
  for select to authenticated
  using (empresa_id = public.mi_empresa_id());
create policy caja_movimientos_insert on public.caja_movimientos
  for insert to authenticated
  with check (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente());
create policy caja_movimientos_update on public.caja_movimientos
  for update to authenticated
  using (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente())
  with check (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente());
create policy caja_movimientos_delete on public.caja_movimientos
  for delete to authenticated
  using (empresa_id = public.mi_empresa_id() and public.mi_suscripcion_vigente());

-- empresas: SELECT intacto (la app necesita saber que venció).
-- UPDATE (razon_social, nombre_comercial, direccion, flags habilita_*)
-- solo con suscripción vigente.
drop policy if exists empresas_update on public.empresas;
create policy empresas_update on public.empresas
  for update to authenticated
  using (id = public.mi_empresa_id() and public.mi_suscripcion_vigente())
  with check (id = public.mi_empresa_id() and public.mi_suscripcion_vigente());
