# HANDOFF — Ariel OS Beta 4

**Actualizado 2026-12-09 (America/Chicago) por ChatGPT, conciliación EDL1.1.** 060 (EU1) y 061 (B1) en `main` y alojado; PR #109 fusionado (`1d92ba9`), primer respaldo real en Drive y restauración probada tabla por tabla (evidencia de Claude). EDL1.1: PR #110 fusionado (`aea9d87`), criterios y validación aprobados; PR #111 (persistencia) y #112 (adaptador Work) fusionados. PORT-01 #107 reconciliado y pendiente de integración. PR #113 (062) fusionado, CI verde, alojado pendiente. EDL1.3 (063) en rama, validación pendiente.

Arranque de agentes: `select public.ariel_os_probe();` → `select foundation.index();` → `foundation.index('<dominio>')` solo para el dominio que toca la conversación.

## 1. Qué quedó hecho y verificado

- [VERIFIED — ALOJADO + CI PG17 + PARIDAD PG16 + RESTAURACIÓN LOCAL] **B1 (061): respaldo propio.** Llave de un solo uso → función Edge `ariel-os-backup` → todas las tablas de dominio en una instantánea con conteo y md5. Primer respaldo real (94 tablas, 5,046 filas) en Drive `Ariel OS / Backups`; restaurado en una base en blanco desde `sql/`: todas las tablas iguales. La restauración encontró un defecto propio (orden dependiente de la intercalación) corregido como parte 2 de 061. Procedimiento en [BACKUP](BACKUP.md); [evidencia](evidence/2026-12-09-b1-backup-hosted.md).

- [VERIFIED — LOCAL PG16] **EU1 (060):** una escritura en cualquier dominio salvo Work e Identity que cite un evento lo cierra (DONE + nota `USED`); `raw_payload.domains` mantiene abierta una captura mixta hasta que cada dominio declarado la usó; `needs_agent` ya no cuenta eventos usados; reconciliación de los ya usados. Cadena limpia 248 PASS y regresión por etapas 274 PASS, 0 errores; EU1 falla sin 060; W7 ajustado a las dos etapas. PAR-01 antes de 060: alojado = base limpia en `F_code`, `C`, `V`, `T`, `K`, `I`, `CONTRACTS`. Ver DECISIONS EU1-01.
- [VERIFIED — ALOJADO + CI PG17 + PARIDAD PG16] **EU1 aplicado** (`canonical_060_event_use_settles`): 46 triggers, 115 notas `USED`, quedan 18 eventos reales sin usar + 1 pregunta; EU1 PASS en alojado con reversión y cero residuos; PAR-01 antes/después coincide; CI PR #108 verde. [Evidencia](evidence/2026-12-09-eu1-hosted.md).

- [VERIFIED — USO W12] Reconciliación conversacional de 10 marcas: 10 decisiones CONFIRMED y bandeja `work.time_mark_inbox` vacía al cierre de la sesión. Dos con fuente histórica que incluía una cita y atribución de alcance por agente; ocho con una confirmación colectiva explícita. No verificación independiente de exactitud de horas ni alcance literal de la cita histórica. No es una prueba técnica EDL1.
- [VERIFIED — GIT; DECIDED — OWNER] [EDL1_DESIGN](EDL1_DESIGN.md): #106 y #110 fusionados, contrato de validación y criterios iniciales aprobados. PR #111 fusionado: modelo refinado de seis relaciones, evidencia múltiple y dedup por caso; revisión documental, no implementación. EDL1-01 en DECISIONS; sin SQL ni cambios a producción.

- [VERIFIED — ALOJADO SOLO LECTURA + PARIDAD PG16] **Auditoría de paridad 2026-12-08 (Claude):** `main` `3ce44ed` contra alojado: 59 archivos / 61 filas (054 en tres partes), `F_code`, `C`, `V`, `T`, `K`, `I`, `CONTRACTS` idénticos; `F` difiere solo en comentarios de 3 funciones; 0 tablas de dominio sin RLS; conector desplegado equivalente al del repo (NO VERIFICADO byte por byte). Hueco (cerrado 2026-12-09 por B1): sin respaldo y restauración probados de los datos reales. [Evidencia](evidence/2026-12-08-parity-audit.md)
- [VERIFIED — ALOJADO + CI PG17 + PARIDAD PG16] **W12 (059)** aplicado y fusionado [PR #103](https://github.com/Seyllc/ariel-os-beta4/pull/103). Contrato AJ-01 alineado: reportes directos con procedencia MESSAGE_TIME, ETA pendiente, confirmación estructurada en una llamada con recibo verificable. CI #134 verde, PAR-01 antes/después coincide, W12 PASS alojado con reversión y sin residuos. [Evidencia](evidence/2026-12-08-w12-hosted.md). No se alteraron horas históricas.

- [VERIFIED — ALOJADO + LOCAL PG16] **Historial alojado conciliado (2026-12-06):** 6 filas de `schema_migrations` renombradas para que cada `canonical_NNN_` corresponda a `sql/NNN_*.sql` (041, 039, 040 y las tres partes de 054); solo metadatos. Esquema vivo igual a una base limpia de `sql/001`–`058` en código de funciones, columnas, vistas, triggers, restricciones, índices y los 17 contratos; 4 funciones difieren solo en comentarios. Huella reutilizable en `tools/parity/schema_fingerprint.sql`; regla PAR-01 en `AGENTS.md`. [Evidencia](evidence/2026-12-06-hosted-history-reconcile.md).
- [VERIFIED — ALOJADO] **F4.2 (058) aplicado** 2026-12-05 con 🟢 del propietario: la respuesta de una captura todavía sin usar trae `next` con el paso que falta en el mismo turno. F42 PASS en alojado con reversión, cero residuos. [Evidencia](evidence/2026-12-05-f4-2-hosted.md). DECISIONS F4-03.
- [VERIFIED — ALOJADO] **F4.1 (057) aplicado** 2026-12-05 con 🟢 del propietario: el conector resuelve los nombres abreviados de los contratos, `contract` devuelve firmas exactas, lista `connector_extra` y guarda de desfase en CI. F41 PASS en alojado con reversión, cero residuos. [Evidencia](evidence/2026-12-05-f4-1-hosted.md). DECISIONS F4-02.
- [VERIFIED — ALOJADO] **Multiagente en uso real (2026-12-05):** llaves `claude` y `chatgpt`. ChatGPT entra por SQL con el conector de Supabase y la misma entrada `public.ariel_os_connector` (instrucciones personalizadas, ~1,200 caracteres). Primer día: 124 llamadas, 20 fallidas (origen de F4.1); 2 capturas de trabajo de ChatGPT aplicadas (Teasley: abanico del baño, boiler); 5 capturas personales de ChatGPT quedaron en `WAITING_INTERPRETATION`.
- [VERIFIED — ALOJADO] **F4 (056) aplicado** 2026-12-05 con 🟢 del propietario; F4C PASS en alojado con reversión, cero residuos; función `ariel-os-beta4-mcp` desplegada y respondiendo (`initialize`, `bootstrap`); llave `claude` emitida (no está en Git). [Evidencia](evidence/2026-12-05-f4-hosted.md).
- [VERIFIED — LOCAL PG16; CI PG17 verde, PR #94] **F4 (056):** una entrada `public.ariel_os_connector(key, action, args)` + función Edge delgada `ariel-os-beta4-mcp`. Llave de 64 hex solo como hash, revocable; `call` solo ejecuta funciones que nombra un contrato; `capture_event_internal` recibe el agent_id de la llave; errores como datos con sqlstate y hint; registro de llamadas sin argumentos. Local: cadena limpia 233 PASS, regresión por etapas 259 PASS, 0 errores; MCP de punta a punta contra la base local con PostgREST simulado; `deno check` limpio. Ver DECISIONS F4-01 y [CONNECTOR](CONNECTOR.md).
- [VERIFIED — ALOJADO] **AJ-01 (054):** candados solo ante ambigüedad real. Eventos de contexto se cierran por criterio del agente (DONE); `identity.register_clear` crea identidades sin propuesta cuando `identity.similar_entities` no encuentra nada parecido. AJ1 PASS en alojado.
- [VERIFIED — ALOJADO] **E1 (055) aplicado** 2026-12-05 12:35 CST con 🟢 del propietario en chat; `tests/e1` PASS en alojado con reversión y cero residuos. [Evidencia](evidence/2026-12-05-e1-hosted.md).
- [VERIFIED — LOCAL PG16; CI PG17 en el PR] **E1 (055):** revisión con trabajo/visita/ítems sobre un evento DONE → error 22023 con la salida; recibos dicen `WAITING_IDENTITY` / `IDENTITY_REJECTED` en vez de `RECORDED`; `event_attention` lista de inmediato una identidad rechazada. `tests/e1` falla sin 055 (`E1 FAIL: revision on a DONE event accepted and ignored`). Local: cadena limpia 226 PASS, regresión por etapas 252 PASS, 0 errores. Paridad previa: las 7 funciones tocadas eran idénticas (md5) entre alojado y una base limpia de `sql/`. Ver DECISIONS E1-01.
- [VERIFIED — ALOJADO] Datos reales del 2026-12-04 (W6): ventanas de Armando en 413 Candlelight DONE con 3 visitas (30 nov, 1 y 2 dic); sitio 413 Armstrong Street (casa de Armando) y unidad 1 aceptados por el propietario; trabajos aparte DONE: reparación de la mini excavadora (visita 29 nov, ~medio día) y alternador usado vendido como material (pendiente `set_alternator_price`); propuesta de equipo del alternador rechazada por el propietario.
- [VERIFIED] El conector MCP `SPM` (bootstrap `user-mcp-v2`) apunta a **Beta 3**, no a Beta 4: su identidad de dueño solo existe en `system_b2.user_mcp_access_v1` de Beta 3; por eso muestra Work congelado y `query_work` no enruta. Trabajar Beta 4 por Supabase hasta que se apunte el conector.

- [VERIFIED — CI PG17 + ALOJADO] **H2 (053):** noches de sueño reimportables sin duplicar y regímenes de medicamento versionados con quién los indicó; prueba H2 PASS en alojado con reversión.

- [VERIFIED — CI PG17 + ALOJADO] **X2 (052):** R1 como enrutador con presupuestos; reglas globales con nivel (5 núcleo en R1, 7 normales en `foundation.rules()`), `why` y retiro con motivo. R1 en alojado: 2,000 caracteres.

- [VERIFIED — CI PG17 + ALOJADO] **X1 (051):** R1 sin propósito por dominio y con líneas más cortas (3,717 → 2,960 en alojado); prueba de casos mixtos Work + Health PASS en alojado con reversión.

- [VERIFIED — CI PG17 + ALOJADO] **P1 (049 + 050):** dominio Personal (metas con historial de estado, gustos con historial, acontecimientos de vida con fecha aproximada y personas de Identity); W6 cubre personal; 4 reglas del dominio guardadas. Pruebas P1/P1P PASS en alojado con reversión.

- [VERIFIED — CI PG17 + ALOJADO] **H1 (047 + 048):** dominio Health (catálogo extensible, consumos sumables, antojos resistidos, dolor, escalas 0–10, resumen por día del propietario); W6 cubre health; 5 reglas del dominio guardadas; catálogo inicial con una sustancia. Pruebas H1/H1P PASS en alojado con reversión.

- [VERIFIED — CI PG17 + ALOJADO] **W10 (046):** visita tentativa → evento de todo el día («Tentativo · …», hora aproximada en el título), no aparta tiempo; al confirmarla el mismo evento pasa a tener hora; cancelada o sin fecha se borra. Local: cadena limpia 198 PASS, regresión por etapas 224 PASS. Ver DECISIONS W10-01.
- [VERIFIED — ALOJADO] **Restos sintéticos borrados:** 105 registros en 11 tablas (eventos del 2026-11-21, lugares ficticios y lo que colgaba de ellos). Ningún dato real dependía de ellos. Ver DECISIONS DATA-01.
- [VERIFIED — ALOJADO] **206 Craddock unidad 1:** termostato y triturador (garbage disposal) registrados como equipos (propuestas aceptadas por el propietario).
- [VERIFIED — ALOJADO + GMAIL + DRIVE] **INV-00105 enviada** 2026-11-28 17:38 CST (mensaje `1a2248619f1fe5cb`, PDF sha256 `9ceb8639…`), hito SUBMITTED y PDF archivado en Drive.
- [VERIFIED — GITHUB] Ramas: borradas las 43 viejas o sin fusionar (desde el navegador de la app de escritorio, con la sesión del propietario). Quedan `main` y 25 fusionadas de la última semana; 0 PR abiertos.
- [VERIFIED — CI PG17 + ALOJADO] **W9 (044):** una visita DONE mueve su evento de calendario a la ventana real; la historia registrada como DONE no va al calendario; `work.realign_done_calendar()` corrige tareas atascadas. Falla sin el cambio a `apply_visit`. Ver DECISIONS W9-01.
- [VERIFIED — CI PG17 + ALOJADO] **FN2 (045):** cheques sin número en una misma captura se distinguen por monto. Sin 045 la prueba reproduce el error real del 2026-11-25. Ver DECISIONS FN2-01.
- Local: cadena limpia 191 PASS, regresión por etapas 217 PASS, 0 errores. W9 y FN2 PASS en alojado con reversión y cero residuos.
- [VERIFIED — ALOJADO] **Cheques del 2026-11-25 rehechos** con autorización del propietario: un pago por factura (INV-00101, 00103, 00104), las tres PAID con saldo 0; el pago único quedó anulado con su motivo.
- [VERIFIED — ALOJADO] Bandejas en 0: `event_attention`, `calendar_queue`, `overdue_visits` (el evento de autorización de 042/043 se cerró como contexto).
- [VERIFIED — ALOJADO + GOOGLE CALENDAR] Red Sky: el evento del 23 nov (visita CANCELLED) se borró de Calendar con autorización del propietario y su tarea DELETE tiene recibo DONE. Teasley: evento creado con la hora real (17:03–17:24) y recibo DONE. Cola de calendario en 0.
- [VERIFIED — ALOJADO + LOCAL PG16] **Paridad repo ↔ Supabase en la auditoría, antes de 044–045** (`lgobfwjdtdnbwcarnlil`): 43 migraciones en los dos lados. 001–038 idénticas byte a byte. 040–043 difieren solo en comentarios o el salto de línea final; 039 tiene otra redacción. **Esquema vivo idéntico** a una base limpia construida desde `sql/`: 184 funciones, 896 columnas, 26 vistas, 159 triggers y 78 tablas con RLS (huella por tipo de objeto). [Evidencia](evidence/2026-11-28-sync-audit.md).
- [VERIFIED — LOCAL PG16; CI PG17 en el PR] **Pruebas nuevas:**
  - `tests/p5/rls_all_tables_smoke.sql` (**P5**): toda tabla de los esquemas registrados en `foundation.domain` tiene RLS; incluye una prueba de mutación. Falla sin `sql/041`.
  - `tests/t1/pilot_therapy_smoke.sql` (**T1P**): W6 cubre Therapy, autorización registrada una vez, R1/R2 lo dicen, reaplicar 043 no cambia nada, un evento W6 abre un episodio. Falla sin `sql/043`.
  - `tests/office_tools/test_invoice_tools.py`: 15 pruebas de `invoice_pdf.py` e `invoice_email.py`, con paridad contra `office.invoice_email_body` en las facturas ficticias de la cadena limpia.
- [VERIFIED] **Defecto corregido:** `tools/office/invoice_email.py` decía «PAID» en una factura de $0; la base dice «NO CHARGE» desde 040 (O10-01). Ahora coinciden byte a byte en las 27 facturas ficticias. La prueba de paridad falla sin la corrección.
- [VERIFIED — LOCAL PG16] **CI:** la regresión por etapas ahora aplica `sql/043`. Los dos trabajos corren T1P y P5; el de cadena limpia corre las pruebas de facturas. Local: cadena limpia 181 PASS, regresión por etapas 207 PASS, 0 errores. El CI sigue corriendo solo en PR (el propietario no lo quiere en `main` por ahora).
- [VERIFIED — ALOJADO, solo lectura] P5 y T1P (partes de lectura): 78 tablas, ninguna sin RLS; W6 = work, identity, office, finance, therapy; R1 y R2 correctos.
- [VERIFIED] README y ROADMAP alineados con el estado real.
- [VERIFIED] **PR #11 cerrado** sin fusionar (3AB, superado por la reconstrucción canónica). No quedan PR viejos abiertos.
- [VERIFIED] Reglas del dominio Therapy guardadas en alojado (11, scope `therapy`, 2026-11-27 19:53 CST).

- [VERIFIED — GIT + CI PG17 + PARIDAD LIMPIA PG16] 062, PR #113 fusionado (91d9ef0): EDL2 PASS en cadena limpia y por etapas; B1 RESTORE PASS (100 tablas, 3898 filas). Sin despliegue alojado.
- [PROPOSED — RAMA EDL1.3] 063: manifiesto de agrupación Work, reserva exclusiva, entrega declarada y aplicación trazable; respuesta literal independiente y decisiones W12 por item. CI pendiente. Sin graduación ni aplicación alojada.

## 2. Qué quedó a medias

- W12: la reconciliación histórica se realizó; no usar una nota de agente como autorización automática. Falta validar nuevas capturas directas y confirmaciones desde Claude, y verificación independiente de precisión de la muestra. EDL1.1 es solo diseño; criterios iniciales y validación aprobados. #112 documenta criterio y manifiesto del primer adaptador; EDL1.2 fusionado, no aplicado; EDL1.3 en rama. Falta validación y posterior EDL1.4.

- **Defecto W11 (sin corregir):** los pendientes se abren en el trigger de la interpretación aunque el evento quede en `WAITING_IDENTITY`; un reenvío del mismo mensaje (otro evento) los duplica. Además, `process_event` retiene todo el evento por un solo equipo sin registrar y nada se lo muestra al propietario al cargar si el agente no usa `foundation.index('work')`. [Rescatado de #86; NO VERIFICADO si sigue igual tras 054–058.]
- **Ver qué se escribe:** las capturas de materiales quedaron solo como texto (no `RESOURCE`) y no hay vista de lista de compras; el propietario la quiere diseñar (lista general, liga opcional al trabajo). [Rescatado de #86; NO VERIFICADO si sigue igual tras 054–058.]

- **18 eventos reales sin usar** (2026-12-09, tras EU1): 14 de trabajo (610A, Red Sky, 516 Candlelight, Teasley, 206 Craddock, Mark) y 4 de Therapy del 5–6 dic (solo con el propietario, Modo Terapeuta). Más 1 pregunta abierta (choque del 6 dic, sprayer de Yolitzi).
- [VERIFIED — LOCAL PG16] **054 (AJ-01) no construía en una base limpia**: `create extension pg_trgm with schema extensions` falla fuera de Supabase. Se agregó `create schema if not exists extensions;` (en alojado no cambia nada). W7 ajustado a AJ-01: cerrar como contexto un evento DONE es `DUPLICATE` desde 054 y error 22023 antes; la prueba acepta las dos etapas. `tests/aj1` lee el grafo real y no entra al CI (NO VERIFICADO en CI).
- [VERIFIED — ALOJADO] **Puente de sueño de punta a punta (manual), 2026-12-05:** el agente lee Health Connect desde la app de Claude en el teléfono (`SleepSessionRecord`) y escribe con `health.log_sleep(..., 'HEALTH_CONNECT', ...)`; 10 registros del 28 nov al 5 dic, un evento `health_connect` por registro. Defectos que el propietario dejó para el diseño de Health: `sleep_summary` cuenta cada bloque (siestas, fragmentos) como noche y su `min` es tiempo en cama, no tiempo dormido.
- **Precios de Armando sin decidir:** ventanas (3 días), reparación de la excavadora y alternador; el propietario aún no acuerda el pago.
- 5 revisiones reales antiguas con `NO_DOMAIN_EFFECT` (DECISIONS E1-01): trabajos y visitas existen; comparación campo por campo NO VERIFICADA.

- **Pendientes de Work reales abiertos (12):** 206 Craddock (5), 815C (2: número de parte y compra del inductor), Teasley (2: diagnóstico de la fuga, probablemente ya hecho, y regreso por la tina), Red Sky (reagendar), Magnolia (referencia de Buildium), Rolling Oaks (cubeta de pegamento).
- **Trabajo hecho sin factura:** Teasley (dos visitas DONE el 25 nov) y Rolling Oaks (piso de Stephen, tres visitas DONE). El propietario decide cuándo y si se facturan desde Beta 4.
- `office.invoice_status` muestra `RELEASED` también en las facturas pagadas: el estado es de liberación; el pago está en `finance.invoice_balance`. No es un error, pero confunde al leerlo.
- Criterios de estabilidad de Work (W7-01): propuestos, no adoptados.
- Cobertura: 179 de 262 funciones se llaman por nombre en las pruebas; casi todo lo demás son triggers y ayudantes que se ejercitan de forma indirecta.
- Riesgo aceptado P-E2E-03b-R1: sin gateway por agente; quien tenga el conector MCP lee y escribe todo. Las tablas están revocadas para `anon`/`authenticated`.
- Supabase avisa: `foundation.capability.counter` y `about_fn` usan `regprocedure`, que impide `pg_upgrade`. Sin decisión.
- Antigüedad de saldos solo por *Billed To*; `DECISION` con quién decide en texto libre; procedencia `confirmed` sin asignar.

## 3. Siguiente paso exacto

- B1: PR #109 ya fusionado. Decidir frecuencia y automatización del respaldo (tarea programada). Luego los 18 eventos reales: 14 de trabajo con el agente, 4 de Therapy con el propietario.

- W12: código, aplicación y pruebas alojadas PASS; 10 marcas históricas confirmadas y bandeja vacía al cierre de la sesión. Validar nuevas capturas y confirmaciones en conversación real desde Claude/ChatGPT.
- EDL1.3: validar 063 en CI, revisar recibos y seguridad de W12; autorización separada para fusionar y para aplicar 062/063 alojado con PAR-01 antes/después. No iniciar EDL1.4 sin cierre autorizado. #107 se deberá re-conciliar si main avanza; no perder PORT-01.

0. **F4 — En uso (Claude y ChatGPT).** Medir en `foundation.connector_call` la tasa de error desde 2026-12-05 22:45 CST (antes de F4.1: 20 de 124) y si las capturas nuevas terminan usadas en el mismo turno (F4.2). Los 5 eventos personales de ChatGPT del 2026-12-05 esperan interpretación con el propietario en Modo Terapeuta; no interpretarlos sin él.
0. **EDL1-01 — Reglas aprendidas**: propuesta de revisión de L1-01 (PR #88). Diseño físico y procedimiento en EDL1_DESIGN; 062 fusionado y 063 en revisión, con F4 como único conector.
0. **T2** (Therapy: intervenciones y aplicaciones; enlace con antojos de Health) y luego **P2** (Personal: rutinas y ayudas a otros). Un agente al arrancar lee R1 y, si la conversación es técnica u operativa, `foundation.rules()`. Pendiente menor: R1 mide 3,645 caracteres (objetivo P4: 3,000).
0. **Health/Personal v1 (aprobado, H0-01):** diseño conjunto con Therapy en [HEALTH_PERSONAL_V1](HEALTH_PERSONAL_V1.md), con respuestas del propietario a P-1…P-5. Orden decidido: Health primero. Faltan del propietario: medicamento y dolor desde H1/H2, app del reloj para el puente de sueño (resuelto 2026-12-05: Health Connect sí devuelve sesiones con fases). Sin SQL todavía.

1. Confirmar con hora y duración las visitas tentativas cuando el propietario las dé (610A domingo 29 ~10:00, 413 Candlelight y 815C lunes 30): el mismo evento de calendario pasa a tener hora.
2. **Therapy T2** (intervención + aplicación con momento de conciencia `DESPUES`/`DURANTE`/`ANTES`), antes de escribir SQL:
   - El propietario elige cuáles de las 10 definiciones de Beta 3 (`therapy.interventions`, todas `active`) se copian. Según THERAPY_V1, una intervención es una herramienta del propietario; `comparative_hypothesis_refinement`, `mechanism_discrimination_protocol` y `session_structure` parecen protocolos del agente.
   - Beta 3 solo tiene `label` y `purpose` (3 sin `purpose`); «en qué consiste» se completa con el propietario o queda vacío.
   - Después: `sql/044`, `tests/t2/`, CI, aplicar con autorización y copiar las definiciones de base a base, fuera de Git.
