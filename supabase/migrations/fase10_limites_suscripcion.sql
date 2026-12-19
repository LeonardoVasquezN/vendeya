-- =====================================================================
-- VendeYa · Fase 10 · Límites mensuales de comprobantes y vigencia de plan
-- Re-ejecutable. NO se aplica automáticamente: revísala y ejecútala tú
-- en el SQL Editor de Supabase.
--
-- Reglas:
--  * NOTA_VENTA no cuenta ni se bloquea (documento interno).
--  * Cuenta todo documento enviado a Lucode/SUNAT (tipo <> 'NOTA_VENTA'),
--    INCLUSO si luego quedó ANULADA: Lucode cobra cada documento enviado.
--  * "Enviado" = estado_sunat ACEPTADA, RECHAZADA o PENDIENTE, o ERROR
--    cuando Lucode pudo haberlo procesado (timeout/red = http_status 0, o
--    5xx). Un ERROR con HTTP 4xx (Lucode lo rechazó antes de procesarlo)
--    y los comprobantes sin intento de envío (estado_sunat NULL) NO cuentan.
--  * Ciclo mensual en hora de Lima, aniversario de dia_inicio_ciclo. Si el
--    mes no tiene ese día, se usa el último día del mes (31 ene -> 28/29 feb
--    -> 31 mar). Sin cron ni resets: la ventana se calcula al consultar.
--  * El plan (plan_vence_el) puede ser mensual o anual; el límite siempre
--    es mensual.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Columnas en empresas
-- ---------------------------------------------------------------------
alter table public.empresas
  add column if not exists limite_comprobantes_mes integer not null default 100;

alter table public.empresas
  add column if not exists dia_inicio_ciclo date not null
    default (now() at time zone 'America/Lima')::date;

alter table public.empresas
  add column if not exists plan_vence_el date not null
    default ((now() at time zone 'America/Lima')::date + interval '1 month')::date;

comment on column public.empresas.limite_comprobantes_mes is
  'Máximo de comprobantes electrónicos por ciclo mensual. Solo lo cambia el administrador de VendeYa (service_role).';
comment on column public.empresas.dia_inicio_ciclo is
  'Fecha de contratación; su día define el aniversario mensual del ciclo (zona America/Lima).';
comment on column public.empresas.plan_vence_el is
  'Último día de vigencia del plan (mensual o anual). Pasado ese día se bloquea la emisión electrónica.';

-- ---------------------------------------------------------------------
-- 2. Permisos: authenticated solo LEE estas columnas
--    (el UPDATE por columna ya está limitado a razon_social, etc.; se
--    revoca explícitamente por si algún grant previo las incluyó)
-- ---------------------------------------------------------------------
revoke update (limite_comprobantes_mes, dia_inicio_ciclo, plan_vence_el)
  on public.empresas from authenticated, anon;

grant select (limite_comprobantes_mes, dia_inicio_ciclo, plan_vence_el)
  on public.empresas to authenticated;

-- ---------------------------------------------------------------------
-- 3. Estado de suscripción
-- ---------------------------------------------------------------------
create or replace function public.obtener_estado_suscripcion(p_empresa_id uuid)
returns table (
  inicio_ciclo_actual  date,
  fin_ciclo_actual     date,
  fecha_renovacion     date,
  emitidos_mes         integer,
  limite_mes           integer,
  plan_vence_el        date,
  suscripcion_vencida  boolean,
  limite_alcanzado     boolean
)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_hoy      date := (now() at time zone 'America/Lima')::date;
  v_ini      date;
  v_limite   integer;
  v_vence    date;
  v_meses    integer;
  v_inicio   date;
  v_proximo  date;
  v_emitidos integer;
begin
  -- Solo service_role (Edge Functions) o un usuario de esa misma empresa.
  if coalesce(auth.role(), '') <> 'service_role'
     and p_empresa_id is distinct from public.mi_empresa_id() then
    raise exception 'Empresa no encontrada';
  end if;

  select e.dia_inicio_ciclo, e.limite_comprobantes_mes, e.plan_vence_el
    into v_ini, v_limite, v_vence
    from public.empresas e
   where e.id = p_empresa_id;

  if not found then
    raise exception 'Empresa no encontrada';
  end if;

  -- Meses completos entre la contratación y hoy (0 si aún no empieza).
  v_meses := greatest(
    (extract(year from v_hoy)::int - extract(year from v_ini)::int) * 12
    + (extract(month from v_hoy)::int - extract(month from v_ini)::int),
    0
  );

  -- "fecha + N meses" de Postgres ajusta al último día del mes y, al partir
  -- siempre de la fecha original, vuelve al día 31 cuando el mes lo tiene.
  v_inicio := (v_ini + make_interval(months => v_meses))::date;
  if v_inicio > v_hoy then
    v_meses  := v_meses - 1;
    v_inicio := (v_ini + make_interval(months => v_meses))::date;
  end if;
  v_proximo := (v_ini + make_interval(months => v_meses + 1))::date;

  -- Ventana [inicio, próximo) en hora de Lima.
  select count(*)::int
    into v_emitidos
    from public.ventas v
   where v.empresa_id = p_empresa_id
     and v.tipo_comprobante <> 'NOTA_VENTA'
     -- NO se filtra por estado ANULADA: el documento ya fue enviado.
     and (
       v.estado_sunat in ('ACEPTADA', 'RECHAZADA', 'PENDIENTE')
       or (
         v.estado_sunat = 'ERROR'
         and not coalesce(
           (v.lucode_respuesta ->> 'http_status') ~ '^4[0-9]{2}$', false
         )
       )
     )
     and v.fecha_emision >= (v_inicio::timestamp  at time zone 'America/Lima')
     and v.fecha_emision <  (v_proximo::timestamp at time zone 'America/Lima');

  return query select
    v_inicio,
    (v_proximo - 1),
    v_proximo,
    v_emitidos,
    v_limite,
    v_vence,
    (v_hoy > v_vence),
    (v_emitidos >= v_limite);
end;
$$;

revoke all on function public.obtener_estado_suscripcion(uuid) from public;
grant execute on function public.obtener_estado_suscripcion(uuid)
  to authenticated, service_role;
