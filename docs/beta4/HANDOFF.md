# HANDOFF — Ariel OS Beta 4

**Actualizado 2026-12-02 (America/Chicago) por Claude Opus 5.5.** `main` incluye H2 (053, PR #84), **aplicado en alojado** ([evidencia](evidence/2026-12-02-hosted-h2.md)): Health registra noches y medicamento. Siguiente: T2, luego P2.

Arranque de agentes: `select public.ariel_os_probe();` → `select foundation.index();` → `foundation.index('<dominio>')` solo para el dominio que toca la conversación.

## 1. Qué quedó hecho y verificado

- [VERIFIED — ALOJADO + GOOGLE CALENDAR] **Limpieza de Work 2026-12-02 (Claude Opus 5.5, sin SQL nuevo; ver DECISIONS W11-01):** 3 propuestas de equipo aprobadas (Furnace 281 N. Houston, Air handler 206 Craddock, Washer 610A) → se procesaron los eventos retenidos y se creó `clearriver/1788636`; `buildium/1784265` CANCELLED como duplicado de `clearriver/1784265`; diagnósticos de Craddock cerrados y reparaciones abiertas como pendientes; 4 pendientes duplicados de 281 cerrados; visitas v2 de 610A y 815C pasan a PROPOSED sin fecha (regreso para la reparación) y sus eventos tentativos se borraron de Calendar con recibo; Candlelight v1 (30 nov) DONE sin horas; recuperado el evento perdido del 1 dic de Candlelight. Reglas Work nuevas: `clearriver_ticket_system`, `invoice_after_repair`, `capture_every_work_statement`. Bandejas: propuestas 0, confirmaciones 0, `event_attention` 0, cola de calendario 0.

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

## 2. Qué quedó a medias

- **Pendientes de Work reales abiertos:** ver `work.pending_list('OPEN')`; el detalle cambió el 2026-12-02 (W11-01). Teasley `diagnose_shower_leak` sigue abierto a propósito: falta la tapa del panel de acceso.
- **Defecto W11 (sin corregir):** los pendientes se abren en el trigger de la interpretación aunque el evento quede en `WAITING_IDENTITY`; un reenvío del mismo mensaje (otro evento) los duplica. Además, `process_event` retiene todo el evento por un solo equipo sin registrar y nada se lo muestra al propietario al cargar si el agente no usa `foundation.index('work')`.
- **Ver qué se escribe:** las capturas de materiales quedaron solo como texto (no `RESOURCE`) y no hay vista de lista de compras; el propietario la quiere diseñar (lista general, liga opcional al trabajo).
- **Trabajo hecho sin factura:** Teasley (dos visitas DONE el 25 nov) y Rolling Oaks (piso de Stephen, tres visitas DONE). El propietario decide cuándo y si se facturan desde Beta 4.
- El contador `needs_agent` de `foundation.index('foundation')` cuenta eventos en espera ya usados o cerrados como contexto; `event_attention` sí los descuenta. Corregir el contador.
- `office.invoice_status` muestra `RELEASED` también en las facturas pagadas: el estado es de liberación; el pago está en `finance.invoice_balance`. No es un error, pero confunde al leerlo.
- Criterios de estabilidad de Work (W7-01): propuestos, no adoptados.
- Cobertura: 179 de 262 funciones se llaman por nombre en las pruebas; casi todo lo demás son triggers y ayudantes que se ejercitan de forma indirecta.
- Riesgo aceptado P-E2E-03b-R1: sin gateway por agente; quien tenga el conector MCP lee y escribe todo. Las tablas están revocadas para `anon`/`authenticated`.
- Supabase avisa: `foundation.capability.counter` y `about_fn` usan `regprocedure`, que impide `pg_upgrade`. Sin decisión.
- Antigüedad de saldos solo por *Billed To*; `DECISION` con quién decide en texto libre; procedencia `confirmed` sin asignar.

## 3. Siguiente paso exacto

0. **T2** (Therapy: intervenciones y aplicaciones; enlace con antojos de Health) y luego **P2** (Personal: rutinas y ayudas a otros). Un agente al arrancar lee R1 y, si la conversación es técnica u operativa, `foundation.rules()`. Pendiente menor: R1 mide 3,645 caracteres (objetivo P4: 3,000).
0. **Health/Personal v1 (aprobado, H0-01):** diseño conjunto con Therapy en [HEALTH_PERSONAL_V1](HEALTH_PERSONAL_V1.md), con respuestas del propietario a P-1…P-5. Orden decidido: Health primero. Faltan del propietario: medicamento y dolor desde H1/H2, app del reloj para el puente de sueño (Health Connect devolvió 0 sesiones). Sin SQL todavía.

1. **W11** (rama nueva): pendientes solo cuando el evento se procesa, o deduplicados por trabajo + clave; propuestas de identidad abiertas visibles en `foundation.index('work')`. Prueba que reproduzca el caso de 281 (reenvío con equipo sin registrar). Después: diseño de lista de compras sobre `RESOURCE`.
2. **Therapy T2** (intervención + aplicación con momento de conciencia `DESPUES`/`DURANTE`/`ANTES`), antes de escribir SQL:
   - El propietario elige cuáles de las 10 definiciones de Beta 3 (`therapy.interventions`, todas `active`) se copian. Según THERAPY_V1, una intervención es una herramienta del propietario; `comparative_hypothesis_refinement`, `mechanism_discrimination_protocol` y `session_structure` parecen protocolos del agente.
   - Beta 3 solo tiene `label` y `purpose` (3 sin `purpose`); «en qué consiste» se completa con el propietario o queda vacío.
   - Después: `sql/044`, `tests/t2/`, CI, aplicar con autorización y copiar las definiciones de base a base, fuera de Git.
