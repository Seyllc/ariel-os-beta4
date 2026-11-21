# Beta 4 alojado — reconstrucción canónica y tres ubicaciones ficticias

**Verificado 2026-11-20 en America/Chicago / 2026-11-21 UTC.** Proyecto **Ariel OS Beta 4** `lgobfwjdtdnbwcarnlil`, PostgreSQL **17.12**, US East 2. **Beta 3 no tocado**. Este documento es evidencia posterior al reset, no autorización para datos reales.

## Fuente de verdad y respaldo previo

- [PR #32](https://github.com/Seyllc/ariel-os-beta4/pull/32): código canónico integrado en `main`, commit `94bb0fdc3b5ba0d1038d2755708772b24ce3ca38`; `sql/001–011` y `tests/acceptance/three_fictional_locations.sql` son las únicas fuentes del despliegue.
- [CI #44817069840](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44817069840): dos PostgreSQL 17 recién creados, reconstrucción completa 001–011 y regresión histórica F0–F5, ambos jobs **PASS** con aceptación sintética 2+1.
- [PR #33](https://github.com/Seyllc/ariel-os-beta4/pull/33) archivó ANTES del reset el catálogo de 16 tablas, 45 rutinas, 41 triggers, 44 índices, 127 columnas, 113 constraints y las 14 migraciones antiguas: [snapshot](../../../archive/hosted-beta4-pre-canonical-reset-2026-11-20/README.md). No contiene las filas originales ni es un pg_dump completo.
- Preflight alojado: 23/23 Foundation events marcados `synthetic=true`, 0 usuarios Auth, 0 objetos Storage, 1 bucket de laboratorio privado vacío, 0 Edge Functions, 0 ramas. Ninguna propiedad/dirección real fue introducida en esta prueba.

## Reset auditado

1. Primera migración de cleanup rechazada por trigger nativo `storage.protect_delete`; se verificó el rollback completo (**23 eventos, cuatro esquemas, 14 migraciones y bucket intactos**).
2. Un segundo cleanup sujeto a las mismas precondiciones eliminó `intake`, `work`, `identity`, `foundation` y el único bucket de prueba vacío. Como operación excepcional, se estableció temporalmente `storage.allow_delete_query=true` dentro del bloque que elimina el bucket, y `false` al finalizar; no se cambió configuración global ni se ignoró la comprobación de 0 objetos. [Script auditado en archive](../../../archive/hosted-beta4-pre-canonical-reset-2026-11-20/reset-guard-and-drop.sql). Esta vía excepcional no es una técnica general de Storage.
3. Se retiró del historial la fila técnica `beta4_reset_synthetic_lab_for_canonical_rebuild`, versión `20261121002419`. Antes de instalar, se confirmó **0 esquemas de piloto, 0 bucket y 0 migraciones**. Los 23 eventos sintéticos experimentales fueron eliminados deliberadamente.

## Instalación 001–011 y comparación textual

| Versión alojada | Nombre |
|---|---|
| 20261121002509 | canonical_001_foundation |
| 20261121002518 | canonical_002_identity_work |
| 20261121002526 | canonical_003_event_queue |
| 20261121002539 | canonical_004_identity_retry |
| 20261121002547 | canonical_005_interpretations |
| 20261121002556 | canonical_006_work_dispatch |
| 20261121002610 | canonical_007_followups |
| 20261121002618 | canonical_008_corrections |
| 20261121002626 | canonical_009_operational_safety |
| 20261121002640 | canonical_010_identity_aliases |
| 20261121002649 | canonical_011_claim_state_as_of |

**Comparación independiente:** las 11 filas `supabase_migrations.schema_migrations.statements[1]` son **exactamente iguales, byte por byte**, a cada `sql/001–011` obtenido del commit indicado. Se descartó cualquier tabla/función `pilot_*`, esquema `intake` y bucket de prueba; el historial contiene solo esas once migraciones.

## Aceptación alojada y lectura posterior

Se ejecutó el archivo original `tests/acceptance/three_fictional_locations.sql`, Git blob `16b613c79b8580ccfffb6a1a01536d31b58f6462`, a través de la conexión al proyecto Beta 4; la ejecución **terminó sin errores**. Se comprobaron después, mediante nuevas consultas independientes:

- Jerarquía: `Fictional Juniper Court` con `LAB-A` (2 equipos) y `LAB-B` (1 equipo); `Fictional Mesa House` con `LAB-C` (1 equipo). Solo etiquetas ficticias.
- Alias `Water heater` dentro de `LAB-A`: estado **AMBIGUOUS**, exactamente **2 candidatos diferentes** (`Heater East`, `Heater West`); ninguna selección implícita.
- **8 Foundation events, 8/8 synthetic, 8 Work claims**, 2 pendientes, 1 closure válida, 2 `work.claim_review` y 1 operación de cierre cruzado rechazada con SQLSTATE `22023`, recibo `REJECTED / PENDING_OPERATION_REJECTED`.
- Historiales por activo: `Heater East=3`, `Heater West=0`, `Wall Panel LAB-B=2`, `Stove Fixture LAB-C=3`, sin contaminación entre sitios.
- Estado actual del calentador corregido: `current_action=tighten_fitting`, `current_state=DISPUTED`, 1 contradicción activa. Consulta `work.claim_state_at` justo antes de la corrección devuelve `replace_valve / ORIGINAL` y la fila raíz sigue `replace_valve`; la fuente y la corrección son evidencia separada.
- Dos pendientes: verificar temperatura del calentador, **abierto**; verificar sequedad del panel, **cerrado una sola vez**. Intento de cierre desde otra propiedad rechazado sin borrar fuente.
- Tras la aceptación: **11 migraciones, 0 `pilot_*`, 0 `intake`, 0 buckets Storage, 0 objetos Storage**, sin otras escrituras.

**Seguridad:** Security Advisor reportó únicamente 12 INFO `rls_enabled_no_policy` para tablas internas deliberadamente cerradas, sin alertas graves; Health Advisor sin hallazgos.

## Decisión

**PASS — Bloque 1 cerrado**. Beta 4 alojado y GitHub tienen **una única cadena reproducible**, probada en CI y con el mismo escenario en alojado. Esto demuestra estructura y lógica de los fixtures, **no** el canal automático desde ChatGPT Android ni funcionamiento con datos reales. Siguiente bloque separado: comunicación normal desde ChatGPT → conector Supabase → interpretación por otro agente con contenido todavía ficticio. Datos reales requieren autorización expresa posterior.
