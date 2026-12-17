# CLAUDE.md — VendeYa

## 1. Descripción del proyecto
**VendeYa** es una app móvil POS multi-empresa (multi-tenant) enfocada en **Android**, construida con **Flutter** y **Supabase (PostgreSQL)**. Está diseñada para ventas rápidas, emisión de comprobantes electrónicos SUNAT vía **Lucode (`app.apisunat.pe`)** e impresión térmica Bluetooth (**PT-280** 58mm/80mm ESC/POS).

## 2. Stack y comandos
- **Frontend:** Flutter (solo Android).
- **Backend / BD:** Supabase (PostgreSQL + Auth + RLS + Edge Functions).
- **Facturación electrónica:** Lucode (`app.apisunat.pe`) consumido exclusivamente desde **Edge Functions con `service_role`**.
- **Impresión:** Bluetooth térmico ESC/POS (PT-280).
- **Variables de entorno:** `.env` (ignorado en `.gitignore`; nunca hardcodear claves).
- **Comandos frecuentes:**
  - `flutter pub get`
  - `flutter analyze`
  - `flutter run`

## 3. Arquitectura y base de datos (`supabase/schema.sql`)
Multi-tenant con una sola base de datos y **Row Level Security (RLS)** estricto por `empresa_id` mediante `public.mi_empresa_id()`.

**7 tablas exactas (NO inventar tablas extra):**
1. `empresas` — Datos del negocio (`ruc`, `razon_social`, `nombre_comercial`, `direccion`), credenciales Lucode (`lucode_api_url`, `lucode_token`) y flags (`habilita_boleta`, `habilita_nota_venta`, `habilita_factura`, `habilita_nota_credito`, `habilita_guia_remision`).
2. `series_comprobante` — Control de correlativos por `empresa_id`, `tipo_comprobante` y `serie` (ej. `NV01`, `B001`, `F001`, `BC01`, `T001`).
3. `perfiles` — Vincula `auth.users(id)` con `empresa_id` (**sin columna `rol`**).
4. `productos` — `nombre`, `precio_compra`, `precio_venta`, `activo` (**sin imágenes, sin stock**).
5. `clientes` — `tipo_documento` (`DNI`, `RUC`, `SIN_DOC`), `numero_documento`, `nombre`, `telefono`.
6. `ventas` — Comprobantes emitidos (`NOTA_VENTA`, `BOLETA`, `FACTURA`, `NOTA_CREDITO`, `GUIA_REMISION`), `serie`, `numero`, `correlativo_completo`, `venta_referencia_id`, `forma_pago` (`EFECTIVO`, `YAPE`, `PLIN`, `TARJETA`, `TRANSFERENCIA`), `total`, `estado` (`EMITIDA`, `ANULADA`), campos SUNAT (`estado_sunat`, `lucode_enlace_pdf`, `lucode_hash`, `lucode_respuesta`) y `fecha_emision`.
7. `venta_detalle` — Snapshot de cada ítem vendido (`descripcion`, `cantidad`, `precio_unitario` editable al vender, `precio_compra_snapshot`, `subtotal`).

## 4. Reglas de negocio (obligatorias)
- **Sin roles:** Todo usuario autenticado dentro de una empresa es **admin** con acceso total únicamente a los registros de su propia empresa.
- **Sin inventario ni imágenes:** Los productos solo tienen nombre, precio de compra y precio de venta. No agregar stock, fotos, almacenes ni compras.
- **Sin módulos extra:** No implementar apertura/cierre de caja, bancos ni multi-rol.
- **Alcance inicial de comprobantes:** Arranca operando con **Boleta de Venta** y **Nota de Venta**; la UI debe respetar los flags `habilita_*` de `empresas` para escalar a Factura, Nota de Crédito y Guía de Remisión sin refactorizar.
- **Velocidad:** El flujo de venta debe permitir buscar productos rápido, editar cantidad y `precio_unitario` en el carrito, seleccionar o crear cliente rápido y cobrar/imprimir en pocos toques.

## 5. Seguridad (no negociable)
- **NUNCA** leer ni escribir `lucode_token` ni `lucode_api_url` desde Flutter (están bloqueados por columna en PostgreSQL).
- El consumo de la API de Lucode y cualquier actualización de credenciales de empresa se hace únicamente en **Supabase Edge Functions** con `service_role`.
- Para incrementar correlativos usar siempre la función RPC atómica `public.siguiente_correlativo(p_empresa_id, p_tipo, p_serie)`.
- Jamás desactivar RLS ni omitir filtros por `empresa_id`.

## 6. Estándares de diseño UI/UX
- **Estilo:** Minimalista, plano y comercial tipo SaaS moderno. **Evitar** diseños oscuros recargados, wireframes genéricos de IA, degradados, sombras excesivas, *pills* pastel y emojis como iconos (usar siempre **Material Symbols** o **Lucide**).
- **Layout:** Diseñar cada pantalla según su propósito (listas compactas y formularios claros); no convertir todas las vistas en dashboards ni encerrar todo en tarjetas.
- **Color primario:** `#2563EB` (azul limpio para acciones principales y acentos).
- **Fondos y superficies:** Claro (`#FFFFFF` / `#F8FAFC`), texto principal oscuro (`#0F172A`), texto secundario (`#64748B`), bordes sutiles (`#E2E8F0`).
- **Bordes y geometría:** Radios nítidos y modernos de **8px a 12px** (botones, inputs y cards).
- **Tipografía y densidad:** Jerarquía clara, números alineados (`tabularFigures` para precios y totales), mucho espacio respirable y áreas táctiles cómodas para uso rápido con una mano en Android.

## 7. Convenciones de código
- Idioma del código de negocio, UI y comentarios: **español**.
- Mantener widgets pequeños, reutilizables y separados por feature en `lib/`.
- Validar siempre con `flutter analyze` después de cambios importantes.
- No modificar `supabase/schema.sql` sin confirmación explícita.
- No hacer commits ni tocar `.env` salvo que se pida explícitamente.

## 8. Calidad, integridad y flujo de trabajo
- **Arquitectura:** Modular por *feature* en `lib/` (`models`, `services`, `repositories`, `screens`, `widgets`). Sin lógica de negocio en widgets; errores, constantes y tema centralizados.
- **Supabase:** Consultas centralizadas en repositorios/servicios, con manejo explícito de errores de red, auth y RLS.
- **Integridad de ventas (crítico):**
  - Bloquear doble pulsación/reintentos para no duplicar ventas.
  - **Idempotencia:** Generar el UUID de la venta antes de enviar al backend; los reintentos deben reutilizarlo para evitar duplicados más allá del bloqueo de botón.
  - Flujo desacoplado: **1)** registrar venta → **2)** emitir a Lucode (si aplica) → **3)** imprimir ticket. Un fallo de impresión nunca debe perder ni duplicar una venta ya guardada.
  - **Emisión Lucode:** Ante fallos de red, verificar si Lucode ya procesó la solicitud antes de reintentar. No marcar como aceptada sin confirmación ni generar un nuevo correlativo por un timeout.
  - Validar cantidades, `precio_unitario` y subtotales antes de guardar.
- **Configuración de empresa:** Incluir pantalla para editar `razon_social`, `nombre_comercial` y `direccion` (nunca `lucode_*`).
- **Impresión Bluetooth (PT-280):** Servicio independiente compatible con ESC/POS 58mm y 80mm. Soportar conectar/desconectar/reconectar, errores de dispositivo y **reimpresión** sin generar nueva venta.
- **Trabajo con Claude:**
  - Avanzar por fases/pantallas; no pasar a la siguiente sin validar la actual.
  - Leer archivos relacionados y `supabase/schema.sql` antes de editar. No inventar tablas, columnas ni RPCs.
  - Cambios puntuales (no reescribir archivos enteros si no es necesario).
  - Al terminar cada funcionalidad: correr `flutter analyze`, corregir errores y resumir archivos modificados + cómo probar.