-- =====================================================================
-- VendeYa · Fase 8 · Edición de series + Apertura/Cierre de caja
-- Re-ejecutable. NO se aplica automáticamente: revísala y ejecútala tú
-- en el SQL Editor de Supabase.
--
-- No toca configuracion_sunat ni lucode_* (siguen sin acceso desde Flutter).
-- No modifica registrar_venta ni siguiente_correlativo.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. series_comprobante: permisos mínimos por columna
--    El cliente puede leer y editar solo `activo` y `ultimo_correlativo`.
--    (siguiente_correlativo() es SECURITY INVOKER y necesita UPDATE sobre
--    ultimo_correlativo; por eso se conserva ese permiso.)
--    La política RLS series_comprobante_all ya limita todo a mi_empresa_id().
-- ---------------------------------------------------------------------
revoke all on public.series_comprobante from anon;
revoke insert, update, delete on public.series_comprobante from authenticated;

grant select on public.series_comprobante to authenticated;
grant update (activo, ultimo_correlativo) on public.series_comprobante to authenticated;

-- El correlativo nunca puede ser negativo
do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'series_comprobante_ultimo_correlativo_chk'
  ) then
    alter table public.series_comprobante
      add constraint series_comprobante_ultimo_correlativo_chk
      check (ultimo_correlativo >= 0);
  end if;
end $$;

-- ---------------------------------------------------------------------
-- 2. empresas: permitir editar los flags habilita_* (además de lo ya
--    otorgado: razon_social, nombre_comercial, direccion).
--    lucode_api_url / lucode_token siguen SIN permisos para el cliente.
-- ---------------------------------------------------------------------
grant update (
  habilita_boleta, habilita_nota_venta, habilita_factura,
  habilita_nota_credito, habilita_guia_remision
) on public.empresas to authenticated;

-- ---------------------------------------------------------------------
-- 3. caja_sesiones (turnos de caja)
-- ---------------------------------------------------------------------
create table if not exists public.caja_sesiones (
  id                      uuid primary key default gen_random_uuid(),
  empresa_id              uuid not null references public.empresas(id),
  usuario_id              uuid not null default auth.uid() references auth.users(id),
  fecha_apertura          timestamptz not null default now(),
  monto_inicial           numeric(10,2) not null check (monto_inicial >= 0),
  fecha_cierre            timestamptz,
  monto_efectivo_esperado numeric(10,2),
  monto_efectivo_contado  numeric(10,2) check (monto_efectivo_contado >= 0),
  diferencia              numeric(10,2),   -- contado - esperado (+ sobrante / - faltante)
  estado                  text not null default 'ABIERTA'
    check (estado in ('ABIERTA','CERRADA')),
  notas                   text,
  -- Una sesión cerrada debe traer todos los datos del cierre
  constraint caja_sesiones_cierre_completo_chk check (
    estado = 'ABIERTA'
    or (fecha_cierre is not null
        and monto_efectivo_esperado is not null
        and monto_efectivo_contado  is not null
        and diferencia              is not null)
  ),
  -- Necesario para la FK compuesta de caja_movimientos
  unique (id, empresa_id)
);

-- Una sola caja abierta por empresa a la vez
create unique index if not exists caja_sesiones_una_abierta_uq
  on public.caja_sesiones (empresa_id) where estado = 'ABIERTA';

create index if not exists caja_sesiones_empresa_apertura_idx
  on public.caja_sesiones (empresa_id, fecha_apertura desc);

-- ---------------------------------------------------------------------
-- 4. caja_movimientos (ingresos / egresos de efectivo del turno)
-- ---------------------------------------------------------------------
create table if not exists public.caja_movimientos (
  id          uuid primary key default gen_random_uuid(),
  sesion_id   uuid not null,
  empresa_id  uuid not null references public.empresas(id),
  tipo        text not null check (tipo in ('INGRESO','EGRESO')),
  monto       numeric(10,2) not null check (monto > 0),
  motivo      text not null check (length(btrim(motivo)) > 0),
  created_at  timestamptz not null default now(),
  -- La sesión debe ser de la misma empresa
  foreign key (sesion_id, empresa_id)
    references public.caja_sesiones (id, empresa_id) on delete cascade
);

create index if not exists caja_movimientos_sesion_idx
  on public.caja_movimientos (sesion_id, created_at);

-- No se registran movimientos en una caja ya cerrada
create or replace function public.caja_movimiento_solo_abierta()
returns trigger
language plpgsql
as $$
begin
  if not exists (
    select 1 from public.caja_sesiones
    where id = new.sesion_id and empresa_id = new.empresa_id and estado = 'ABIERTA'
  ) then
    raise exception 'La caja no está abierta';
  end if;
  return new;
end;
$$;

drop trigger if exists caja_movimientos_solo_abierta on public.caja_movimientos;
create trigger caja_movimientos_solo_abierta
before insert on public.caja_movimientos
for each row execute function public.caja_movimiento_solo_abierta();

-- ---------------------------------------------------------------------
-- 5. RLS por empresa_id
-- ---------------------------------------------------------------------
alter table public.caja_sesiones   enable row level security;
alter table public.caja_movimientos enable row level security;

drop policy if exists caja_sesiones_all on public.caja_sesiones;
create policy caja_sesiones_all on public.caja_sesiones
  for all to authenticated
  using (empresa_id = public.mi_empresa_id())
  with check (empresa_id = public.mi_empresa_id());

drop policy if exists caja_movimientos_all on public.caja_movimientos;
create policy caja_movimientos_all on public.caja_movimientos
  for all to authenticated
  using (empresa_id = public.mi_empresa_id())
  with check (empresa_id = public.mi_empresa_id());

-- Privilegios mínimos: sin DELETE; los movimientos son inmutables.
revoke all on public.caja_sesiones, public.caja_movimientos from anon, authenticated;

grant select, insert on public.caja_sesiones to authenticated;
grant update (
  fecha_cierre, monto_efectivo_esperado, monto_efectivo_contado,
  diferencia, estado, notas
) on public.caja_sesiones to authenticated;

grant select, insert on public.caja_movimientos to authenticated;
