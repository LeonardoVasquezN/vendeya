-- =====================================================================
-- VendeYa · Fase 3 · Venta idempotente y transaccional
-- Ejecutar completo en el SQL Editor de Supabase (es re-ejecutable).
-- Añade: ventas.idempotency_key (UNIQUE por empresa) y la RPC
-- public.registrar_venta(...), que guarda cabecera + detalle en UNA
-- sola transacción. No toca columnas lucode_*.
-- =====================================================================

-- 1. Clave de idempotencia ---------------------------------------------
alter table public.ventas add column if not exists idempotency_key uuid;

do $$
begin
  if not exists (
    select 1 from pg_constraint
     where conname = 'ventas_empresa_idempotency_key_uq'
       and conrelid = 'public.ventas'::regclass
  ) then
    alter table public.ventas
      add constraint ventas_empresa_idempotency_key_uq
      unique (empresa_id, idempotency_key);
  end if;
end $$;

-- 2. RPC transaccional --------------------------------------------------
-- SECURITY INVOKER: RLS sigue aplicando. La empresa sale de
-- public.mi_empresa_id() (usuario autenticado), nunca del cliente.
-- Nombre, costo y serie se leen en el servidor; Flutter solo envía
-- producto_id, cantidad y precio_unitario. El correlativo se obtiene
-- con siguiente_correlativo(). Un reintento con la misma clave devuelve
-- la venta ya registrada (ya_existia = true) sin crear otra.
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
