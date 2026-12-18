// =====================================================================
// VendeYa · Edge Function `consultar-documento`
// Consulta DNI / RUC en APISUNAT (API v1 de consultas) para autocompletar
// el formulario de cliente.
//
// Entrada : POST { "documento": "12345678", "tipo": "DNI" | "RUC" }
//           + header Authorization (JWT del usuario)
// Salida  : 200 { ok:true, nombre, direccion }
//           4xx/5xx { ok:false, error }
//
// Token:
//  1. Secret `APISUNAT_CONSULTA_TOKEN` (preferido).
//  2. Si no existe, `configuracion_sunat.lucode_token` de la empresa del
//     usuario (se lee con service_role). El token nunca se devuelve.
//
// Despliegue:
//   supabase secrets set APISUNAT_CONSULTA_TOKEN=<token>
//   supabase functions deploy consultar-documento
// (SUPABASE_URL, SUPABASE_ANON_KEY y SUPABASE_SERVICE_ROLE_KEY las inyecta
// Supabase automáticamente.)
// =====================================================================

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const BASE_URL = "https://dev.apisunat.pe/api/v1";
const TIMEOUT_MS = 15_000;

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function responder(cuerpo: unknown, status = 200): Response {
  return new Response(JSON.stringify(cuerpo), {
    status,
    headers: { ...CORS, "Content-Type": "application/json" },
  });
}

const error = (mensaje: string, status: number) =>
  responder({ ok: false, error: mensaje }, status);

// deno-lint-ignore no-explicit-any
function texto(v: any): string {
  return typeof v === "string" ? v.trim() : "";
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return error("Método no permitido", 405);

  const url = Deno.env.get("SUPABASE_URL")!;
  const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

  // 1. Sesión autenticada -------------------------------------------
  const authHeader = req.headers.get("Authorization") ?? "";
  if (!authHeader.startsWith("Bearer ")) return error("Sesión no válida", 401);
  const clienteUsuario = createClient(url, anon, {
    global: { headers: { Authorization: authHeader } },
    auth: { persistSession: false },
  });
  const { data: u, error: errUsuario } = await clienteUsuario.auth.getUser();
  if (errUsuario || !u?.user) return error("Sesión no válida", 401);

  // 2. Body ---------------------------------------------------------
  let documento = "";
  let tipo = "";
  try {
    const body = await req.json();
    documento = texto(body?.documento);
    tipo = texto(body?.tipo).toUpperCase();
  } catch {
    return error("Body inválido", 400);
  }
  if (tipo !== "DNI" && tipo !== "RUC") {
    return error("Tipo de documento no soportado (usa DNI o RUC)", 400);
  }
  if (tipo === "DNI" && !/^\d{8}$/.test(documento)) {
    return error("El DNI debe tener 8 dígitos", 400);
  }
  if (tipo === "RUC" && !/^\d{11}$/.test(documento)) {
    return error("El RUC debe tener 11 dígitos", 400);
  }

  // 3. Token --------------------------------------------------------
  let token = Deno.env.get("APISUNAT_CONSULTA_TOKEN")?.trim() ?? "";
  if (!token) {
    const db = createClient(url, serviceKey, { auth: { persistSession: false } });
    const { data: perfil } = await db
      .from("perfiles")
      .select("empresa_id")
      .eq("id", u.user.id)
      .maybeSingle();
    if (!perfil?.empresa_id) return error("Usuario sin empresa asignada", 403);
    const { data: config } = await db
      .from("configuracion_sunat")
      .select("lucode_token")
      .eq("empresa_id", perfil.empresa_id)
      .maybeSingle();
    token = texto(config?.lucode_token);
  }
  if (!token) {
    return error("La consulta de documentos no está configurada", 503);
  }

  // 4. Consulta a APISUNAT v1 --------------------------------------
  const ruta = tipo === "DNI"
    ? `${BASE_URL}/person/dni/${documento}`
    : `${BASE_URL}/business/ruc/${documento}`;

  let resp: Response;
  try {
    resp = await fetch(ruta, {
      method: "GET",
      headers: { Authorization: `Bearer ${token}`, Accept: "application/json" },
      signal: AbortSignal.timeout(TIMEOUT_MS),
    });
  } catch (e) {
    if (e instanceof DOMException && e.name === "TimeoutError") {
      return error("La consulta tardó demasiado. Intenta de nuevo.", 504);
    }
    return error("No se pudo conectar con el servicio de consulta", 502);
  }

  if (resp.status === 401 || resp.status === 403) {
    return error("Token de consulta inválido o sin permisos", 502);
  }
  if (resp.status === 404) {
    return error(`${tipo} no encontrado`, 404);
  }

  // deno-lint-ignore no-explicit-any
  let json: any = null;
  try {
    json = await resp.json();
  } catch {
    // se trata abajo como respuesta inválida
  }

  if (resp.status === 422 || resp.status === 400) {
    return error(texto(json?.message) || `${tipo} no válido`, 404);
  }
  if (resp.status !== 200 || json?.success !== true) {
    return error("Respuesta inválida del servicio de consulta", 502);
  }
  const p = json?.payload;
  if (!p || typeof p !== "object" || Array.isArray(p)) {
    return error("Respuesta inválida del servicio de consulta", 502);
  }

  // 5. Normalizar ---------------------------------------------------
  let nombre = "";
  let direccion = "";
  if (tipo === "DNI") {
    nombre = [p.nombres, p.apellido_paterno, p.apellido_materno]
      .map(texto)
      .filter((s) => s)
      .join(" ");
  } else {
    nombre = texto(p.razon_social);
    direccion = texto(p.direccion);
  }
  if (!nombre) return error(`${tipo} no encontrado`, 404);

  return responder({ ok: true, nombre, direccion });
});
