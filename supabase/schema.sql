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
