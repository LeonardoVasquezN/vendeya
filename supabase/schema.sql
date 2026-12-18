-- =====================================================================
-- VendeYa · Esquema Supabase (PostgreSQL)
-- App POS multi-empresa (multi-tenant) · Flutter + Supabase
-- Comprobantes SUNAT vía Lucode (app.apisunat.pe) · Impresión térmica BT
--
-- Arranca con BOLETA y NOTA_VENTA. FACTURA, NOTA_CREDITO y GUIA_REMISION
-- ya están contempladas (CHECKs, flags por empresa, series) y se activan
-- por empresa sin migraciones destructivas.
--
-- Ejecutar completo en el SQL Editor de Supabase.
-- =====================================================================


-- =====================================================================
-- 1. TABLAS
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1.1 empresas (tenant raíz)
-- ---------------------------------------------------------------------
create table public.empresas (
  id                    uuid primary key default gen_random_uuid(),
  ruc                   text not null,
  razon_social          text not null,
  nombre_comercial      text,
  direccion             text,

  -- Credenciales Lucode.
  -- !! SEGURIDAD: lucode_api_url y lucode_token SOLO se leen desde Edge
  -- !! Functions con la clave service_role. NUNCA desde el cliente Flutter.
  -- !! Más abajo se revoca el acceso por columna al rol "authenticated".
  lucode_api_url        text,
  lucode_token          text,

  -- Módulos habilitados por empresa
  habilita_boleta         boolean not null default true,
  habilita_nota_venta     boolean not null default true,
  habilita_factura        boolean not null default false,
  habilita_nota_credito   boolean not null default false,
  habilita_guia_remision  boolean not null default false,

  activo                boolean not null default true,
  created_at            timestamptz not null default now()
);

comment on table  public.empresas is 'Empresas (tenants) de VendeYa.';
comment on column public.empresas.lucode_api_url is 'Solo Edge Functions (service_role). Nunca desde Flutter.';
comment on column public.empresas.lucode_token   is 'SECRETO. Solo Edge Functions (service_role). Nunca desde Flutter.';

-- ---------------------------------------------------------------------
-- 1.2 series_comprobante (correlativos por empresa/tipo/serie)
-- ---------------------------------------------------------------------
create table public.series_comprobante (
  id                  uuid primary key default gen_random_uuid(),
  empresa_id          uuid not null references public.empresas(id),
  tipo_comprobante    text not null
    check (tipo_comprobante in ('NOTA_VENTA','BOLETA','FACTURA','NOTA_CREDITO','GUIA_REMISION')),
  serie               text not null,               -- ej. NV01, B001, F001, BC01, T001
  ultimo_correlativo  int  not null default 0,
  activo              boolean not null default true,
  unique (empresa_id, tipo_comprobante, serie)
);

comment on table public.series_comprobante is 'Series y último correlativo emitido. Se incrementa solo con siguiente_correlativo().';

-- ---------------------------------------------------------------------
-- 1.3 perfiles (usuario <-> empresa; sin roles: todos son admin de su empresa)
-- ---------------------------------------------------------------------
create table public.perfiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  empresa_id  uuid not null references public.empresas(id),
  nombre      text,
  created_at  timestamptz not null default now()
);

create index perfiles_empresa_idx on public.perfiles (empresa_id);

-- ---------------------------------------------------------------------
-- 1.4 productos (sin imágenes, sin control de stock)
-- ---------------------------------------------------------------------
create table public.productos (
  id            uuid primary key default gen_random_uuid(),
  empresa_id    uuid not null references public.empresas(id),
  nombre        text not null,
  precio_compra numeric(10,2) not null default 0,
  precio_venta  numeric(10,2) not null,
  activo        boolean not null default true,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

-- Buscador rápido por nombre dentro de la empresa
create index productos_empresa_nombre_idx on public.productos (empresa_id, nombre);

-- ---------------------------------------------------------------------
-- 1.5 clientes
-- ---------------------------------------------------------------------
create table public.clientes (
  id               uuid primary key default gen_random_uuid(),
  empresa_id       uuid not null references public.empresas(id),
  tipo_documento   text not null default 'SIN_DOC'
    check (tipo_documento in ('DNI','RUC','SIN_DOC')),
  numero_documento text,
  nombre           text not null,
  telefono         text,
  created_at       timestamptz not null default now()
);

create index clientes_empresa_doc_idx    on public.clientes (empresa_id, numero_documento);
create index clientes_empresa_nombre_idx on public.clientes (empresa_id, nombre);

-- ---------------------------------------------------------------------
-- 1.6 ventas (comprobantes emitidos)
-- ---------------------------------------------------------------------
create table public.ventas (
  id                    uuid primary key default gen_random_uuid(),
  empresa_id            uuid not null references public.empresas(id),
  usuario_id            uuid not null default auth.uid() references auth.users(id),
  cliente_id            uuid references public.clientes(id),

  tipo_comprobante      text not null
    check (tipo_comprobante in ('NOTA_VENTA','BOLETA','FACTURA','NOTA_CREDITO','GUIA_REMISION')),
  serie                 text not null,
  numero                int  not null,
  -- Ej.: 'B001-000001'
  correlativo_completo  text generated always as (serie || '-' || lpad(numero::text, 6, '0')) stored,

  -- Listo para futuras Notas de Crédito (apunta a la venta original)
  venta_referencia_id   uuid references public.ventas(id),

  forma_pago            text not null
    check (forma_pago in ('EFECTIVO','YAPE','PLIN','TARJETA','TRANSFERENCIA')),
  total                 numeric(10,2) not null,
  estado                text not null default 'EMITIDA'
    check (estado in ('EMITIDA','ANULADA')),

  -- Lucode / SUNAT (nulos para NOTA_VENTA)
  estado_sunat          text
    check (estado_sunat in ('PENDIENTE','ACEPTADA','RECHAZADA','ERROR')),
  lucode_enlace_pdf     text,
  lucode_hash           text,
  lucode_respuesta      jsonb,

  fecha_emision         timestamptz not null default now(),

  -- Idempotencia: una operación de venta = una clave (generada en el cliente)
  idempotency_key       uuid,
  constraint ventas_empresa_idempotency_key_uq unique (empresa_id, idempotency_key),

  -- Un número nunca se repite dentro de la misma serie de la empresa
  unique (empresa_id, tipo_comprobante, serie, numero)
);

-- Filtros de "hoy" y rangos desde/hasta
create index ventas_empresa_fecha_idx      on public.ventas (empresa_id, fecha_emision desc);
create index ventas_empresa_tipo_fecha_idx on public.ventas (empresa_id, tipo_comprobante, fecha_emision desc);

-- ---------------------------------------------------------------------
-- 1.7 venta_detalle
-- ---------------------------------------------------------------------
create table public.venta_detalle (
  id                     uuid primary key default gen_random_uuid(),
  empresa_id             uuid not null references public.empresas(id),
  venta_id               uuid not null references public.ventas(id) on delete cascade,
  producto_id            uuid references public.productos(id),
  descripcion            text not null,                      -- snapshot del nombre
  cantidad               numeric(10,2) not null,
  precio_unitario        numeric(10,2) not null,             -- editable al vender
  precio_compra_snapshot numeric(10,2) not null default 0,
  subtotal               numeric(10,2) not null
);

create index venta_detalle_venta_idx on public.venta_detalle (venta_id);


-- =====================================================================
-- 2. FUNCIONES Y TRIGGERS
-- =====================================================================

-- Empresa del usuario autenticado. SECURITY DEFINER para poder leer
-- "perfiles" sin recursión de RLS.
create or replace function public.mi_empresa_id()
returns uuid
language sql
stable
security definer
set search_path = public
as $$
  select empresa_id from public.perfiles where id = auth.uid();
$$;

revoke all on function public.mi_empresa_id() from public;
grant execute on function public.mi_empresa_id() to authenticated, service_role;

-- Siguiente correlativo, atómico (el UPDATE bloquea la fila; sin colisiones).
-- SECURITY INVOKER: desde la app aplica RLS (solo la propia empresa);
-- desde Edge Functions con service_role funciona para cualquier empresa.
create or replace function public.siguiente_correlativo(
  p_empresa_id uuid,
  p_tipo       text,
  p_serie      text
)
returns int
language plpgsql
as $$
declare
  v_numero int;
begin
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

-- updated_at automático en productos
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

create trigger productos_set_updated_at
before update on public.productos
for each row execute function public.set_updated_at();


-- =====================================================================
-- 3. SEGURIDAD: RLS (aislamiento por empresa; sin roles)
-- =====================================================================

alter table public.empresas          enable row level security;
alter table public.series_comprobante enable row level security;
alter table public.perfiles          enable row level security;
alter table public.productos         enable row level security;
alter table public.clientes          enable row level security;
alter table public.ventas            enable row level security;
alter table public.venta_detalle     enable row level security;

-- empresas: el usuario ve y edita solo su empresa. Crear/borrar empresas
-- se hace con service_role (onboarding), nunca desde el cliente.
create policy empresas_select on public.empresas
  for select to authenticated
  using (id = public.mi_empresa_id());

create policy empresas_update on public.empresas
  for update to authenticated
  using (id = public.mi_empresa_id())
  with check (id = public.mi_empresa_id());

-- Tablas de negocio: acceso total a registros de la propia empresa
create policy series_comprobante_all on public.series_comprobante
  for all to authenticated
  using (empresa_id = public.mi_empresa_id())
  with check (empresa_id = public.mi_empresa_id());

create policy perfiles_all on public.perfiles
  for all to authenticated
  using (empresa_id = public.mi_empresa_id())
  with check (empresa_id = public.mi_empresa_id());

create policy productos_all on public.productos
  for all to authenticated
  using (empresa_id = public.mi_empresa_id())
  with check (empresa_id = public.mi_empresa_id());

create policy clientes_all on public.clientes
  for all to authenticated
  using (empresa_id = public.mi_empresa_id())
  with check (empresa_id = public.mi_empresa_id());

create policy ventas_all on public.ventas
  for all to authenticated
  using (empresa_id = public.mi_empresa_id())
  with check (empresa_id = public.mi_empresa_id());

create policy venta_detalle_all on public.venta_detalle
  for all to authenticated
  using (empresa_id = public.mi_empresa_id())
  with check (empresa_id = public.mi_empresa_id());

-- ---------------------------------------------------------------------
-- Secretos Lucode: el cliente (rol authenticated/anon) NO puede leer ni
-- escribir lucode_api_url / lucode_token. Se otorgan solo las demás
-- columnas. service_role (Edge Functions) conserva acceso total.
-- ---------------------------------------------------------------------
revoke all on public.empresas from anon, authenticated;

grant select (
  id, ruc, razon_social, nombre_comercial, direccion,
  habilita_boleta, habilita_nota_venta, habilita_factura,
  habilita_nota_credito, habilita_guia_remision,
  activo, created_at
) on public.empresas to authenticated;

grant update (
  razon_social, nombre_comercial, direccion
) on public.empresas to authenticated;


-- =====================================================================
-- 4. RPC DE VENTA IDEMPOTENTE (Fase 3)
-- (también en supabase/migrations/fase3_ventas_idempotentes.sql)
-- =====================================================================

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
