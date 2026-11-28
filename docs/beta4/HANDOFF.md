# HANDOFF — Ariel OS Beta 4

**Actualizado 2026-11-28 (America/Chicago) por Claude Opus 5.5.** `main` = `cfd63c0` (PR #66, Therapy T1). Rama `chore/sync-audit-2026-11-28`: auditoría de sincronización, sin migraciones. El HANDOFF anterior, íntegro, está en [HISTORY](HISTORY.md#2026-11-28--handoff-previo-íntegro-2026-11-20-a-2026-11-27).

Arranque de agentes: `select public.ariel_os_probe();` → `select foundation.index();` → `foundation.index('<dominio>')` solo para el dominio que toca la conversación.

## 1. Qué quedó hecho y verificado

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
- **Finance, cheques sin número en una misma captura:** la regla de duplicados (`finance.record_payment`) trata como el mismo pago cualquier cheque sin número del mismo pagador y del mismo evento. Los tres cheques del 2026-11-25 quedaron como un solo pago repartido entre las tres facturas (el primero, registrado aparte, se anuló), en vez de un cheque por factura. Reporte y dos propuestas sin aprobar en la rama `claude/office-invoice-feedback-2026-11-24` (sin PR).
- **INV-00105** (313 Magnolia Dr, $0): liberada, sin hito `SUBMITTED`. Si ya se envió, falta `office.record_invoice_sent` y el archivo en Drive (regla `drive_archive`).
- `office.invoice_status` muestra `RELEASED` también en las facturas pagadas: el estado es de liberación; el pago está en `finance.invoice_balance`. No es un error, pero confunde al leerlo.
- **Cola de calendario:** 3 tareas, 1 recibo, 2 pendientes (un DELETE del 2026-11-23 y el UPSERT viejo del diagnóstico de Teasley). Una visita que pasa de CONFIRMED a DONE no anula su tarea pendiente.
- Criterios de estabilidad de Work (W7-01): propuestos, no adoptados.
- Cobertura: 179 de 262 funciones se llaman por nombre en las pruebas; casi todo lo demás son triggers y ayudantes que se ejercitan de forma indirecta.
- Riesgo aceptado P-E2E-03b-R1: sin gateway por agente; quien tenga el conector MCP lee y escribe todo. Las tablas están revocadas para `anon`/`authenticated`.
- Supabase avisa: `foundation.capability.counter` y `about_fn` usan `regprocedure`, que impide `pg_upgrade`. Sin decisión.
- Antigüedad de saldos solo por *Billed To*; `DECISION` con quién decide en texto libre; procedencia `confirmed` sin asignar.

## 3. Siguiente paso exacto

1. El propietario revisa y fusiona el PR de `chore/sync-audit-2026-11-28` (CI PG17 en el PR).
2. **Therapy T2** (intervención + aplicación con momento de conciencia `DESPUES`/`DURANTE`/`ANTES`), antes de escribir SQL:
   - El propietario elige cuáles de las 10 definiciones de Beta 3 (`therapy.interventions`, todas `active`) se copian. Según THERAPY_V1, una intervención es una herramienta del propietario; `comparative_hypothesis_refinement`, `mechanism_discrimination_protocol` y `session_structure` parecen protocolos del agente.
   - Beta 3 solo tiene `label` y `purpose` (3 sin `purpose`); «en qué consiste» se completa con el propietario o queda vacío.
   - Después: `sql/044`, `tests/t2/`, CI, aplicar con autorización y copiar las definiciones de base a base, fuera de Git.
3. Decidir qué hacer con la regla de cheques sin número (punto 1 de la sección 2).
