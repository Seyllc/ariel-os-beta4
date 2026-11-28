# HANDOFF — Ariel OS Beta 4

**Actualizado 2026-11-28 (America/Chicago) por Claude Opus 5.5.** `main` = `863bc90` (PR #67, auditoría de sincronización). Rama `fix/044-045-calendar-done-unnumbered-checks`: gates **W9** (044) y **FN2** (045), cierre de pendientes antes de Therapy T2. **044 y 045 NO aplicadas en alojado** hasta autorización del propietario. El HANDOFF anterior, íntegro, está en [HISTORY](HISTORY.md#2026-11-28--handoff-previo-íntegro-2026-11-20-a-2026-11-27).

Arranque de agentes: `select public.ariel_os_probe();` → `select foundation.index();` → `foundation.index('<dominio>')` solo para el dominio que toca la conversación.

## 1. Qué quedó hecho y verificado

- [VERIFIED — LOCAL PG16; CI PG17 en el PR] **W9 (044):** una visita DONE mueve su evento de calendario a la ventana real; la historia registrada como DONE no va al calendario; `work.realign_done_calendar()` corrige tareas atascadas. Falla sin el cambio a `apply_visit`. Ver DECISIONS W9-01.
- [VERIFIED — LOCAL PG16; CI PG17 en el PR] **FN2 (045):** cheques sin número en una misma captura se distinguen por monto. Sin 045 la prueba reproduce el error real del 2026-11-25. Ver DECISIONS FN2-01.
- Local: cadena limpia 191 PASS, regresión por etapas 217 PASS, 0 errores.
- [VERIFIED — ALOJADO + GOOGLE CALENDAR] Red Sky: el evento del 23 nov (visita CANCELLED) se borró de Calendar con autorización del propietario y su tarea DELETE tiene recibo DONE. Cola de calendario: queda 1 (Teasley, la corrige 044).
- [VERIFIED — ALOJADO + LOCAL PG16] **Paridad repo ↔ Supabase** (`lgobfwjdtdnbwcarnlil`): 43 migraciones en los dos lados. 001–038 idénticas byte a byte. 040–043 difieren solo en comentarios o el salto de línea final; 039 tiene otra redacción. **Esquema vivo idéntico** a una base limpia construida desde `sql/`: 184 funciones, 896 columnas, 26 vistas, 159 triggers y 78 tablas con RLS (huella por tipo de objeto). [Evidencia](evidence/2026-11-28-sync-audit.md).
- [VERIFIED — LOCAL PG16; CI PG17 en el PR] **Pruebas nuevas:**
  - `tests/p5/rls_all_tables_smoke.sql` (**P5**): toda tabla de los esquemas registrados en `foundation.domain` tiene RLS; incluye una prueba de mutación. Falla sin `sql/041`.
  - `tests/t1/pilot_therapy_smoke.sql` (**T1P**): W6 cubre Therapy, autorización registrada una vez, R1/R2 lo dicen, reaplicar 043 no cambia nada, un evento W6 abre un episodio. Falla sin `sql/043`.
  - `tests/office_tools/test_invoice_tools.py`: 15 pruebas de `invoice_pdf.py` e `invoice_email.py`, con paridad contra `office.invoice_email_body` en las facturas ficticias de la cadena limpia.
- [VERIFIED] **Defecto corregido:** `tools/office/invoice_email.py` decía «PAID» en una factura de $0; la base dice «NO CHARGE» desde 040 (O10-01). Ahora coinciden byte a byte en las 27 facturas ficticias. La prueba de paridad falla sin la corrección.
- [VERIFIED — LOCAL PG16] **CI:** la regresión por etapas ahora aplica `sql/043`. Los dos trabajos corren T1P y P5; el de cadena limpia corre las pruebas de facturas. Local: cadena limpia 181 PASS, regresión por etapas 207 PASS, 0 errores. El CI sigue corriendo solo en PR (el propietario no lo quiere en `main` por ahora).
- [VERIFIED — ALOJADO, solo lectura] P5 y T1P (partes de lectura): 78 tablas, ninguna sin RLS; W6 = work, identity, office, finance, therapy; R1 y R2 correctos.
- [VERIFIED] README y ROADMAP alineados con el estado real.
- [VERIFIED] **PR #11 cerrado** sin fusionar (3AB, superado por la reconstrucción canónica). No quedan PR abiertos salvo el de esta rama.
- [VERIFIED] Reglas del dominio Therapy guardadas en alojado (11, scope `therapy`, 2026-11-27 19:53 CST).

## 2. Qué quedó a medias

- **32 ramas fusionadas de más de una semana sin borrar:** el propietario lo autorizó, pero esta sesión no tiene permiso para borrar ramas en GitHub (403). La lista está en la [evidencia](evidence/2026-11-28-sync-audit.md#3-ramas-y-pr); las borra el propietario.
- **Finance, registros del 2026-11-25:** con 045 la regla queda corregida, pero los tres cheques siguen como un solo pago repartido entre las tres facturas (el primero, registrado aparte, se anuló). Corregirlos a un cheque por factura espera autorización del propietario (dinero). La rama `claude/office-invoice-feedback-2026-11-24` queda resuelta por FN2-01 y W7-01/W9-01.
- **INV-00105** (313 Magnolia Dr, $0): borrador en Gmail desde el 27 nov; el propietario la envía (2026-11-28). Después: `office.record_invoice_sent` y archivo en Drive (regla `drive_archive`).
- `office.invoice_status` muestra `RELEASED` también en las facturas pagadas: el estado es de liberación; el pago está en `finance.invoice_balance`. No es un error, pero confunde al leerlo.
- **Cola de calendario:** Teasley (diagnóstico DONE 17:03–17:24) sigue con la tarea vieja de 17:00–19:00 hasta aplicar 044; después la cola pide crear el evento con la hora real.
- Criterios de estabilidad de Work (W7-01): propuestos, no adoptados.
- Cobertura: 179 de 262 funciones se llaman por nombre en las pruebas; casi todo lo demás son triggers y ayudantes que se ejercitan de forma indirecta.
- Riesgo aceptado P-E2E-03b-R1: sin gateway por agente; quien tenga el conector MCP lee y escribe todo. Las tablas están revocadas para `anon`/`authenticated`.
- Supabase avisa: `foundation.capability.counter` y `about_fn` usan `regprocedure`, que impide `pg_upgrade`. Sin decisión.
- Antigüedad de saldos solo por *Billed To*; `DECISION` con quién decide en texto libre; procedencia `confirmed` sin asignar.

## 3. Siguiente paso exacto

1. Con autorización del propietario: fusionar el PR de esta rama, aplicar 044 y 045 en alojado (paridad + W9/FN2 en alojado con reversión), ejecutar la cola de calendario (Teasley) y, si lo autoriza, rehacer los cheques del 2026-11-25 como uno por factura.
2. **Therapy T2** (intervención + aplicación con momento de conciencia `DESPUES`/`DURANTE`/`ANTES`), antes de escribir SQL:
   - El propietario elige cuáles de las 10 definiciones de Beta 3 (`therapy.interventions`, todas `active`) se copian. Según THERAPY_V1, una intervención es una herramienta del propietario; `comparative_hypothesis_refinement`, `mechanism_discrimination_protocol` y `session_structure` parecen protocolos del agente.
   - Beta 3 solo tiene `label` y `purpose` (3 sin `purpose`); «en qué consiste» se completa con el propietario o queda vacío.
   - Después: `sql/044`, `tests/t2/`, CI, aplicar con autorización y copiar las definiciones de base a base, fuera de Git.
