# Auditoría de sincronización — 2026-11-28

Autorización del propietario: 2026-11-28 17:08 CST (auditoría) y 17:17 CST (acciones; DECISIONS AUD-01). Agente: Claude Opus 5.5. Base de comparación: `main` = `cfd63c0` y Supabase Beta 4 `lgobfwjdtdnbwcarnlil`. En alojado solo se hicieron lecturas.

## 1. Migraciones: repo ↔ alojado

- 43 archivos en `sql/` y 43 filas en `supabase_migrations.schema_migrations`.
- md5 del texto (archivo contra `statements` unidos): **001–038 idénticos**.
- 039–043 difieren en el texto:
  - 040: igual sin el encabezado de comentarios.
  - 041 (= alojado `canonical_039_enable_rls_all_domain_tables`): igual salvo la línea de comentario «Every new domain table…» y el encabezado.
  - 042 y 043: igual salvo el salto de línea final.
  - 039: la versión alojada es otra redacción (aplicada antes de Git, O10-01).
- **Huella del esquema vivo** (md5 por tipo de objeto, orden `C`), alojado contra una base limpia PG16 construida con `sql/001`–`043`:

| Tipo | Objetos | Alojado = local |
|---|---|---|
| Funciones (`pg_get_functiondef`) | 184 | sí |
| Columnas (tipo, default, nulabilidad) | 896 | sí |
| Vistas | 26 | sí |
| Triggers | 159 | sí |
| Tablas con RLS | 78 | sí |

Conclusión: sin deriva. Las diferencias de texto no cambian el esquema.

## 2. Pruebas

- Los dos trabajos del CI, reproducidos en PG16 local sobre clúster nuevo: cadena limpia y regresión por etapas, 0 errores.
- Antes de esta rama: la regresión por etapas no aplicaba 043; ninguna prueba verificaba la RLS ni el piloto con Therapy; `tools/office` no tenía pruebas.
- Pruebas agregadas:
  - **P5** `tests/p5/rls_all_tables_smoke.sql`: falla sin `sql/041` (lista las tablas sin RLS); prueba de mutación interna.
  - **T1P** `tests/t1/pilot_therapy_smoke.sql`: falla sin `sql/043`.
  - `tests/office_tools/test_invoice_tools.py`: 15 pruebas. Sin la corrección de «NO CHARGE», 3 fallan (estados y paridad con la base en INV-00124 ficticia).
- Resultado local con esta rama: cadena limpia 181 PASS, regresión por etapas 207 PASS, Python 15/15 con paridad en las 27 facturas ficticias.
- Alojado, solo lectura: 78 tablas de dominio, ninguna sin RLS; W6 = work, identity, office, finance, therapy; una sola ampliación a therapy registrada; R1 y R2 correctos.
- Cobertura por nombre: 179 de 262 funciones aparecen en las pruebas; el resto son sobre todo triggers y ayudantes internos, ejercitados de forma indirecta.

## 3. Ramas y PR

- Antes: 67 ramas, 66 PR, 1 abierto (#11).
- **PR #11 cerrado sin fusionar** (comentario en el PR).
- **Ramas fusionadas con más de una semana (último commit antes de 2026-11-21 17:17 CST): 32. NO BORRADAS:** esta sesión no tiene permiso para borrar ramas (la API de GitHub responde 403 y `git push --delete` se corta). Las borra el propietario. Se quedan las 23 fusionadas más recientes, `main`, la rama del #11, `claude/office-invoice-feedback-2026-11-24` (sin PR, con un reporte de Finance pendiente) y las 9 ramas viejas con PR cerrado sin fusionar.

Ramas por borrar:

- `audit/f0-f5-readiness-20261120`
- `b2/confirmation-inbox`
- `chore/beta4-hosted-canonical-reset-20261120`
- `chore/beta4-hosted-rebuild-canonical-20261120`
- `design/tramo-2a-authority-identity`
- `design/tramo-2c-identity-foundation-20261114`
- `diagnostic/tramo-2b-ingest-readonly-20261114`
- `docs/3a-3ab-postmerge-handoff-20261114`
- `docs/b2-criterion4`
- `docs/b4-single-owner-shared-domains-20261120`
- `docs/beta4-rename-admin-office-20261120`
- `docs/close-2b-postmerge-handoff-20261114`
- `docs/f0-hardening-evidence-after-integration-20261120`
- `docs/integrate-beta4-design-handoff-20261120`
- `docs/prepare-codex-tramo-3a-20261114`
- `docs/tramo-1-codex-20261111`
- `docs/tramo-2c-postmerge-handoff-20261114`
- `docs/work-v1-design`
- `feat/b4-controlled-conversation-capture-identity-20261120`
- `feat/b4-domain-privacy-recovery-20261120`
- `feat/beta4-private-intake-receipts-20261120`
- `feat/f4-pending-followups-20261120`
- `feat/f5-claim-corrections-20261120`
- `fix/beta4-f4-scope-f5-semantic-receipts-20261120`
- `impl/tramo-3a-foundation-identity`
- `refactor/clean-migrations-three-properties-20261120`
- `w1/bootstrap-multifact`
- `w2/identity-people-relations`
- `w3a/jobs`
- `w3b/typed-facts`
- `w4/visits`
- `w5/hours`

## 4. Documentos

- README: decía «estado 2026-11-19», sin SQL desplegado; reescrito con el estado real.
- HANDOFF: avisos sobre el título, dos secciones 1 y un siguiente paso ya cumplido (#64, #66, reglas del modo terapeuta). Archivado literal en HISTORY y reescrito con tres secciones.
- ROADMAP: «W6 no iniciado» y «Bloque 3 bloqueado» contradecían el estado real; Therapy sin tabla de gates. Corregido.

## 5. Therapy T2: qué falta

- Beta 3 `therapy.interventions`: 10 filas, todas `active`, 9 tipos; columnas `label`, `intervention_type`, `application_context` (con `purpose` en 7). No hay «en qué consiste».
- Decisión pendiente del propietario: cuáles se copian (algunas parecen protocolos del agente, no herramientas del propietario).
- Después: `sql/044`, `tests/t2/`, CI, autorización para aplicar y copia de base a base, fuera de Git. Todavía no hay episodios reales.
