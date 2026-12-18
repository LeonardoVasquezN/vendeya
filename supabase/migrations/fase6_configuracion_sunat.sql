-- =====================================================================
-- VendeYa · Fase 6 · Configuración SUNAT / Lucode (APISUNAT v3)
-- Solo crea una tabla nueva (no modifica ni borra nada existente).
-- Es re-ejecutable. NO se aplica automáticamente: revísala y ejecútala
-- tú en el SQL Editor de Supabase.
--
-- Seguridad: la tabla tiene RLS activado SIN políticas y se revocan todos
-- los privilegios de anon/authenticated. Solo service_role (Edge Functions)
-- puede leerla o escribirla; Flutter jamás ve lucode_token.
-- =====================================================================

create table if not exists public.configuracion_sunat (
  -- 1 a 1 con empresas
  empresa_id     uuid primary key references public.empresas(id) on delete cascade,
  entorno_sunat  text not null default 'SANDBOX'
    check (entorno_sunat in ('SANDBOX','PRODUCCION')),
  -- URL completa del endpoint, ej. https://sandbox.apisunat.pe/api/v3/documents
  lucode_url     text not null
    check (lucode_url ~* '^https://'),
  -- SECRETO. Solo Edge Functions (service_role).
  lucode_token   text not null,
  ruc_emisor     text not null
    check (ruc_emisor ~ '^[0-9]{11}$'),
  updated_at     timestamptz not null default now()
);

comment on table  public.configuracion_sunat is 'Credenciales Lucode/APISUNAT por empresa. Solo service_role.';
comment on column public.configuracion_sunat.lucode_token is 'SECRETO. Nunca desde Flutter.';

-- updated_at automático (reutiliza public.set_updated_at() del esquema)
drop trigger if exists configuracion_sunat_set_updated_at on public.configuracion_sunat;
create trigger configuracion_sunat_set_updated_at
before update on public.configuracion_sunat
for each row execute function public.set_updated_at();

-- RLS: activado y sin políticas => anon/authenticated no ven ninguna fila.
alter table public.configuracion_sunat enable row level security;

-- Defensa en profundidad: sin privilegios de tabla para el cliente.
revoke all on public.configuracion_sunat from anon, authenticated;
grant all on public.configuracion_sunat to service_role;

-- ---------------------------------------------------------------------
-- Alta de una empresa (ejecutar a mano con service_role / SQL Editor;
-- reemplaza los valores). Ejemplo sandbox:
--
-- insert into public.configuracion_sunat
--   (empresa_id, entorno_sunat, lucode_url, lucode_token, ruc_emisor)
-- values
--   ('<uuid-empresa>', 'SANDBOX',
--    'https://sandbox.apisunat.pe/api/v3/documents',
--    '<token-sandbox>', '<ruc-11-digitos>')
-- on conflict (empresa_id) do update
--   set entorno_sunat = excluded.entorno_sunat,
--       lucode_url    = excluded.lucode_url,
--       lucode_token  = excluded.lucode_token,
--       ruc_emisor    = excluded.ruc_emisor;
-- ---------------------------------------------------------------------
