// =====================================================================
// VendeYa · Edge Function `emitir-comprobante`
// Envía una BOLETA/FACTURA ya registrada a Lucode / APISUNAT (v3).
//
// Entrada : POST { "venta_id": "<uuid>" }  + header Authorization (JWT del usuario)
// Salida  : 200 { ok, estado_sunat, lucode_hash, lucode_enlace_pdf, mensaje }
//           4xx/5xx { ok:false, error }  (la venta NO se modifica)
//
// Seguridad:
//  - El JWT se valida con auth.getUser(); la empresa sale de `perfiles`,
//    nunca del body.
//  - lucode_token solo se lee aquí (service_role) y nunca se devuelve.
//  - Solo se actualizan columnas existentes de `ventas`:
//    estado_sunat, lucode_hash, lucode_enlace_pdf, lucode_respuesta.
//
// Despliegue: supabase functions deploy emitir-comprobante
// (SUPABASE_URL, SUPABASE_ANON_KEY y SUPABASE_SERVICE_ROLE_KEY ya las
// inyecta Supabase en las Edge Functions.)
// =====================================================================

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const TIPOS_ELECTRONICOS = ["BOLETA", "FACTURA"];
const ESTADOS_REINTENTABLES = ["PENDIENTE", "ERROR"];
const TASA_IGV = 0.18;
const TIMEOUT_LUCODE_MS = 25_000;

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

function responder(cuerpo: unknown, status = 200): Response {
  return new Response(JSON.stringify(cuerpo), {
    status,
    headers: { ...CORS, "Content-Type": "application/json" },
  });
}

const redondear2 = (n: number) => Math.round((n + Number.EPSILON) * 100) / 100;

// ---------------------------------------------------------------------
// Armado del payload APISUNAT v3 (formato validado en producción)
// ---------------------------------------------------------------------
// Los precios de VendeYa incluyen IGV; todo se trata como gravado 18 %.
function fechaLima(fechaIso: string): string {
  // en-CA formatea como YYYY-MM-DD.
  return new Intl.DateTimeFormat("en-CA", {
    timeZone: "America/Lima",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).format(new Date(fechaIso));
}

// deno-lint-ignore no-explicit-any
function datosCliente(cliente: any | null) {
  // Solo DNI ("1") y RUC ("6") están confirmados en producción.
  if (cliente?.tipo_documento === "DNI" || cliente?.tipo_documento === "RUC") {
    return {
      tipo: cliente.tipo_documento === "DNI" ? "1" : "6",
      numero: String(cliente.numero_documento),
      denominacion: String(cliente.nombre),
    };
  }
  // CONFIRMAR: boleta < S/ 700 sin cliente. Se usa "-" (catálogo 06,
  // clientes varios). Si APISUNAT exige otro valor, cambiarlo aquí.
  return {
    tipo: "-",
    numero: "-",
    denominacion: cliente?.nombre ? String(cliente.nombre) : "CLIENTES VARIOS",
  };
}

// deno-lint-ignore no-explicit-any
function armarPayload(venta: any, items: any[], cliente: any | null) {
  const c = datosCliente(cliente);
  return {
    documento: venta.tipo_comprobante === "BOLETA" ? "boleta" : "factura",
    serie: String(venta.serie), // ej. "B002"
    numero: Number(venta.numero), // entero sin ceros a la izquierda
    fecha_de_emision: fechaLima(venta.fecha_emision), // YYYY-MM-DD Lima
    moneda: "PEN",
    tipo_operacion: "0101",
    cliente_tipo_de_documento: c.tipo,
    cliente_numero_de_documento: c.numero,
    cliente_denominacion: c.denominacion,
    // La tabla clientes no guarda dirección.
    cliente_direccion: "-",
    items: items.map((i) => ({
      unidad_de_medida: "NIU",
      descripcion: String(i.descripcion),
      cantidad: String(i.cantidad),
      valor_unitario: (Number(i.precio_unitario) / (1 + TASA_IGV)).toFixed(6),
      porcentaje_igv: "18",
      codigo_tipo_afectacion_igv: "10",
      nombre_tributo: "IGV",
    })),
    total: Number(venta.total).toFixed(2),
  };
}

// Cadena del QR de SUNAT (se guarda dentro de lucode_respuesta).
// deno-lint-ignore no-explicit-any
function armarQrSunat(venta: any, config: any, cliente: any | null, hash: string) {
  const total = Number(venta.total);
  const igv = redondear2(total - total / (1 + TASA_IGV));
  const c = datosCliente(cliente);
  return [
    config.ruc_emisor,
    venta.tipo_comprobante === "BOLETA" ? "03" : "01",
    venta.serie,
    String(venta.numero),
    igv.toFixed(2),
    total.toFixed(2),
    fechaLima(venta.fecha_emision),
    c.tipo,
    c.numero,
    hash,
  ].join("|");
}

// ---------------------------------------------------------------------
// Interpretación de la respuesta (data.payload)
// ---------------------------------------------------------------------
// payload.estado: "ACEPTADO" | "PENDIENTE" | "RECHAZADO".
// `success: true` NO significa aceptación de SUNAT. Cualquier otra cosa
// (HTTP 400/401/422/5xx, sin payload, estado desconocido) => ERROR.
// deno-lint-ignore no-explicit-any
function interpretarRespuesta(httpStatus: number, json: any) {
  const p = json?.payload;
  const hash: string | null = p?.hash ?? null;
  const enlacePdf: string | null = p?.pdf?.ticket ?? null;
  const estadoLucode = String(p?.estado ?? "").toUpperCase();

  let estado: "ACEPTADA" | "RECHAZADA" | "PENDIENTE" | "ERROR" = "ERROR";
  if (httpStatus >= 200 && httpStatus < 300) {
    if (estadoLucode === "ACEPTADO") estado = "ACEPTADA";
    else if (estadoLucode === "RECHAZADO") estado = "RECHAZADA";
    else if (estadoLucode === "PENDIENTE") estado = "PENDIENTE";
  }

  const mensaje: string | null = p?.mensaje ?? p?.sunat_description ??
    json?.message ?? json?.error ??
    (estado === "ERROR" ? `Lucode respondió HTTP ${httpStatus}` : null);
  const codigo: string | null = p?.codigo ?? p?.sunat_responsecode ?? null;

  return { estado, hash, enlacePdf, codigo, mensaje };
}

// ---------------------------------------------------------------------
// Verificación antes de reintentar (ver README del flujo en CLAUDE.md §8)
// ---------------------------------------------------------------------
// TODO CONFIRMAR: APISUNAT v3 debe ofrecer una consulta de documento por
// serie+número (o por referencia). Ante un timeout/red NO sabemos si
// Lucode procesó el envío. Implementar aquí esa consulta y, si el
// documento ya existe, devolver su resultado en lugar de reenviar.
// Mientras no esté confirmada, devuelve null (= no se pudo verificar).
async function consultarDocumentoExistente(
  // deno-lint-ignore no-explicit-any
  _config: any,
  // deno-lint-ignore no-explicit-any
  _venta: any,
  // deno-lint-ignore no-explicit-any
): Promise<any | null> {
  return null;
}

// ---------------------------------------------------------------------
Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") {
    return responder({ ok: false, error: "Método no permitido" }, 405);
  }

  const url = Deno.env.get("SUPABASE_URL")!;
  const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

  // 1. Validar JWT del usuario ---------------------------------------
  const authHeader = req.headers.get("Authorization") ?? "";
  if (!authHeader.startsWith("Bearer ")) {
    return responder({ ok: false, error: "Sesión no válida" }, 401);
  }
  const clienteUsuario = createClient(url, anon, {
    global: { headers: { Authorization: authHeader } },
    auth: { persistSession: false },
  });
  const { data: u, error: errUsuario } = await clienteUsuario.auth.getUser();
  if (errUsuario || !u?.user) {
    return responder({ ok: false, error: "Sesión no válida" }, 401);
  }

  // 2. Body ----------------------------------------------------------
  let ventaId: string;
  try {
    ventaId = (await req.json())?.venta_id;
  } catch {
    return responder({ ok: false, error: "Body inválido" }, 400);
  }
  if (
    typeof ventaId !== "string" ||
    !/^[0-9a-f-]{36}$/i.test(ventaId)
  ) {
    return responder({ ok: false, error: "venta_id inválido" }, 400);
  }

  // 3. Lecturas con service_role, SIEMPRE filtradas por empresa ------
  const db = createClient(url, serviceKey, { auth: { persistSession: false } });

  const { data: perfil } = await db
    .from("perfiles")
    .select("empresa_id")
    .eq("id", u.user.id)
    .maybeSingle();
  if (!perfil?.empresa_id) {
    return responder({ ok: false, error: "Usuario sin empresa asignada" }, 403);
  }
  const empresaId: string = perfil.empresa_id;

  const { data: venta, error: errVenta } = await db
    .from("ventas")
    .select(
      "id, empresa_id, cliente_id, tipo_comprobante, serie, numero, " +
        "correlativo_completo, total, estado, estado_sunat, lucode_respuesta, fecha_emision",
    )
    .eq("id", ventaId)
    .eq("empresa_id", empresaId) // la venta debe ser de SU empresa
    .maybeSingle();
  if (errVenta) {
    return responder({ ok: false, error: "No se pudo leer la venta" }, 500);
  }
  if (!venta) {
    // Misma respuesta si no existe o es de otra empresa (no filtra info).
    return responder({ ok: false, error: "Venta no encontrada" }, 404);
  }

  // 4. Reglas de elegibilidad ---------------------------------------
  if (!TIPOS_ELECTRONICOS.includes(venta.tipo_comprobante)) {
    return responder(
      { ok: false, error: "Solo se emiten BOLETA y FACTURA a SUNAT" },
      422,
    );
  }
  if (venta.estado === "ANULADA") {
    return responder({ ok: false, error: "La venta está anulada" }, 422);
  }
  if (!ESTADOS_REINTENTABLES.includes(venta.estado_sunat ?? "")) {
    return responder(
      {
        ok: false,
        error: `El comprobante ya está ${venta.estado_sunat ?? "sin estado"}`,
      },
      409,
    );
  }

  // 4b. Suscripción y límite mensual (antes de llamar a Lucode) ------
  // Las NOTA_VENTA nunca llegan aquí. Un documento que ya cuenta en el
  // ciclo (reintento de PENDIENTE/ERROR enviado) no consume otro cupo.
  const { data: estadoRows, error: errEstado } = await db.rpc(
    "obtener_estado_suscripcion",
    { p_empresa_id: empresaId },
  );
  const estado = Array.isArray(estadoRows) ? estadoRows[0] : estadoRows;
  if (errEstado || !estado) {
    return responder(
      { ok: false, error: "No se pudo verificar tu plan. Intenta de nuevo." },
      500,
    );
  }
  if (estado.suscripcion_vencida) {
    return responder(
      {
        ok: false,
        codigo: "SUSCRIPCION_VENCIDA",
        error:
          `Tu suscripción venció el ${estado.plan_vence_el}. Renueva tu plan para emitir comprobantes electrónicos. Puedes seguir vendiendo con Nota de venta.`,
      },
      403,
    );
  }
  const httpPrevio = String(venta.lucode_respuesta?.http_status ?? "");
  const yaContada = venta.estado_sunat === "PENDIENTE" ||
    (venta.estado_sunat === "ERROR" && !/^4\d\d$/.test(httpPrevio));
  const cupoDisponible = yaContada
    ? estado.emitidos_mes <= estado.limite_mes
    : !estado.limite_alcanzado;
  if (!cupoDisponible) {
    return responder(
      {
        ok: false,
        codigo: "LIMITE_ALCANZADO",
        error:
          `Alcanzaste el límite de ${estado.limite_mes} comprobantes electrónicos de este mes. Se renueva el ${estado.fecha_renovacion}. Puedes seguir vendiendo con Nota de venta.`,
      },
      403,
    );
  }

  const [{ data: items }, { data: config }, clienteRes] = await Promise.all([
    db.from("venta_detalle")
      .select("descripcion, cantidad, precio_unitario, subtotal")
      .eq("venta_id", venta.id)
      .eq("empresa_id", empresaId),
    db.from("configuracion_sunat")
      .select("entorno_sunat, lucode_url, lucode_token, ruc_emisor")
      .eq("empresa_id", empresaId)
      .maybeSingle(),
    venta.cliente_id
      ? db.from("clientes")
        .select("tipo_documento, numero_documento, nombre")
        .eq("id", venta.cliente_id)
        .eq("empresa_id", empresaId)
        .maybeSingle()
      : Promise.resolve({ data: null }),
  ]);
  const cliente = clienteRes.data;

  if (!items || items.length === 0) {
    return responder({ ok: false, error: "La venta no tiene ítems" }, 422);
  }
  if (!config) {
    return responder(
      { ok: false, error: "La empresa no tiene configuración SUNAT" },
      422,
    );
  }

  // Validaciones de negocio SUNAT (no cambian el estado de la venta).
  if (venta.tipo_comprobante === "FACTURA" && cliente?.tipo_documento !== "RUC") {
    return responder(
      { ok: false, error: "La factura requiere un cliente con RUC" },
      422,
    );
  }
  if (
    venta.tipo_comprobante === "BOLETA" &&
    Number(venta.total) >= 700 &&
    cliente?.tipo_documento !== "DNI" &&
    cliente?.tipo_documento !== "RUC"
  ) {
    return responder(
      {
        ok: false,
        error: "Boletas desde S/ 700 requieren identificar al cliente (DNI)",
      },
      422,
    );
  }

  // 5. Verificar si Lucode ya procesó el envío anterior --------------
  // Si el estado es ERROR, un intento previo pudo haber llegado a Lucode
  // aunque nosotros no recibiéramos respuesta.
  let resultado: ReturnType<typeof interpretarRespuesta>;
  // deno-lint-ignore no-explicit-any
  let crudo: any = null;
  let httpStatus = 0;

  const previo = venta.estado_sunat === "ERROR"
    ? await consultarDocumentoExistente(config, venta)
    : null;

  if (previo) {
    httpStatus = previo.httpStatus ?? 200;
    crudo = previo.cuerpo;
    resultado = interpretarRespuesta(httpStatus, crudo);
  } else {
    // 6. Enviar a Lucode --------------------------------------------
    const payload = armarPayload(venta, items, cliente);
    try {
      const resp = await fetch(config.lucode_url, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${config.lucode_token}`, // CONFIRMAR esquema
        },
        body: JSON.stringify(payload),
        signal: AbortSignal.timeout(TIMEOUT_LUCODE_MS),
      });
      httpStatus = resp.status;
      const texto = await resp.text();
      try {
        crudo = JSON.parse(texto);
      } catch {
        crudo = { raw: texto.slice(0, 2000) };
      }
      resultado = interpretarRespuesta(httpStatus, crudo);
      // 400/401/422 y demás: se guarda la respuesta tal cual con ERROR.
    } catch (e) {
      // Timeout o red: NO sabemos si Lucode procesó la solicitud.
      // Se deja en ERROR (mismo serie/número); el reintento verificará
      // primero con consultarDocumentoExistente() y nunca genera un
      // correlativo nuevo.
      httpStatus = 0;
      crudo = {
        error_red: e instanceof Error ? e.message : String(e),
      };
      resultado = {
        estado: "ERROR",
        hash: null,
        enlacePdf: null,
        codigo: null,
        mensaje:
          "No se pudo confirmar con Lucode (red/timeout). Reintenta en unos instantes.",
      };
    }
  }

  // 7. Guardar solo columnas existentes de `ventas` ------------------
  // Guarda de concurrencia: solo si sigue en PENDIENTE/ERROR.
  const { data: actualizadas, error: errUpd } = await db
    .from("ventas")
    .update({
      estado_sunat: resultado.estado,
      lucode_hash: resultado.hash,
      lucode_enlace_pdf: resultado.enlacePdf,
      lucode_respuesta: {
        http_status: httpStatus,
        codigo: resultado.codigo,
        mensaje: resultado.mensaje,
        // Respuesta completa de Lucode (incluye xml y cdr).
        respuesta: crudo,
        qr_sunat: resultado.hash
          ? armarQrSunat(venta, config, cliente, resultado.hash)
          : null,
      },
    })
    .eq("id", venta.id)
    .eq("empresa_id", empresaId)
    .in("estado_sunat", ESTADOS_REINTENTABLES)
    .select("id");

  if (errUpd || !actualizadas?.length) {
    return responder(
      {
        ok: false,
        error:
          "Lucode respondió pero no se pudo guardar el resultado. Reintenta para sincronizar.",
      },
      500,
    );
  }

  // Nunca se devuelve el token ni la respuesta cruda completa.
  return responder({
    ok: resultado.estado === "ACEPTADA",
    estado_sunat: resultado.estado,
    lucode_hash: resultado.hash,
    lucode_enlace_pdf: resultado.enlacePdf,
    mensaje: resultado.mensaje,
  });
});
