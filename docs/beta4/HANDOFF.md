# HANDOFF — Ariel OS Beta 4

**Actualizado 2026-11-21 (America/Chicago) por Claude Opus 5.5.** W1 fusionado (PR #37) y aplicado en alojado `lgobfwjdtdnbwcarnlil`. **Beta 3 intacto.**

## 1. Qué quedó hecho y verificado

- [VERIFIED] **Bloque 1 cerrado** (sin cambios en esta rama): `sql/001`–`011` canónicas, alojado idéntico byte a byte, aceptación de tres ubicaciones ficticias PASS en [CI PG17 #44817069840](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44817069840) y en alojado. [Evidencia](evidence/2026-11-20-hosted-canonical-rebuild.md). Reset auditado en [archivo/PR #33](../../archive/hosted-beta4-pre-canonical-reset-2026-11-20/README.md); incidentes anteriores en [HISTORY](HISTORY.md).
- [VERIFIED — ALOJADO] **Bloque 2, primer cruce real:** una conversación de ChatGPT capturó un evento ficticio; Claude lo interpretó desde otra sesión. Criterios 1–3 **PASS**: evento intacto, claim en Juniper Court / LAB-A / Heater West, pendiente `verify_flow` con alcance completo, replay `DUPLICATE`. [Evidencia](evidence/2026-11-20-b2-chatgpt-to-claude-hosted.md). Escrituras alojadas: solo dos interpretaciones `claude:b2:heater-filter:r1/r2` y sus efectos automáticos.
- [VERIFIED — LOCAL PG16] `sql/012_confirmation_inbox.sql` + `tests/b2/confirmation_inbox_smoke.sql`: 10/10 PASS (envelope, wait, idempotencia, supersede, respuesta, identidad, detección por servidor de alias de equipo y de unidad, sin preguntas falsas para alias único o etiqueta desconocida, inbox); regresión completa F0–F5 + 012 + tres ubicaciones PASS. Pruebas de mutación: sin el trigger de clasificación, sin el validador o sin la detección por servidor, las pruebas fallan como deben.
- [VERIFIED — CI PG17] [Run #44849925221](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44849925221): ambos jobs PASS (cadena limpia 001–012 y regresión F0–F5 + 012).
- [VERIFIED — ALOJADO] **012 aplicada** como `canonical_012_confirmation_inbox`; **paridad 12/12 byte a byte** con `sql/`. Prueba de la bandeja ejecutada en alojado con reversión por centinela: todas las aserciones PASS y cero residuos. [Evidencia](evidence/2026-11-20-hosted-012-confirmation-inbox.md).

- [VERIFIED — LOCAL PG16] **W1:** `sql/013_multi_fact_items.sql` (varios hechos tipados por captura, aplicación atómica, pendientes por ítem, pregunta `SERVER` por ítem, recibos con `work_claim_count`) y `sql/014_agent_bootstrap.sql` (`public.ariel_os_probe()` → `foundation.bootstrap()`, solo lectura). `tests/w1/multifact_bootstrap_smoke.sql`: 7 bloques PASS, en cadena limpia 001–014 y en la regresión histórica completa. Mutaciones (sin validador, sin reintento por ítem, sin pregunta por ítem, aplicando solo un ítem): cada una falla como debe. La regresión encontró que el bootstrap ocultaba eventos recientes tras 20 antiguos; corregido (lo más reciente primero, con totales).
- [VERIFIED — CI PG17] [Run #44856193617](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44856193617): ambos jobs PASS con 001–014.
- [VERIFIED — ALOJADO] **013 y 014 aplicadas**; **paridad 14/14**; claims existentes con `item_key='main'`; prueba W1 en alojado PASS con reversión por centinela y cero residuos. [Evidencia](evidence/2026-11-21-hosted-w1.md).

## 2. Qué quedó a medias

- **Criterio 4 del Bloque 2 NO VERIFICADO:** leer desde otra conversación, sin contexto, `work.current_claims('Fictional Juniper Court','LAB-A','Heater West')`, `work.pending_list(...)` y `work.operational_receipts('8aebcd5f-aa62-4b3b-ad9f-8a55249f4666')`.
- La detección por servidor cubre alias compartidos solo en interpretaciones versionadas. Las capturas con `raw_payload.work` y sin interpretación no abren pregunta: siguen el camino histórico `WAITING_IDENTITY`. Un alias único **no** se resuelve automáticamente; eso requeriría una regla aprobada.
- La pregunta original de la revisión 1 alojada no se migra a la bandeja (el evento ya está `DONE`).
- El repositorio se sirve como **público** en GitHub, aunque AGENTS/CODEX_START dicen «privado». Verificar la intención del propietario.


## 3. Siguiente paso exacto


1. Cerrar el criterio 4 del Bloque 2 desde **otra conversación sin contexto** (ChatGPT o un Claude nuevo): instrucción única «conéctate a Supabase `lgobfwjdtdnbwcarnlil` y ejecuta `select public.ariel_os_probe();`». Debe llegar sola a `foundation.bootstrap()` y encontrar el pendiente `verify_flow` de Heater West.
2. Siguiente gate: **W2** (personas, compañías, identificadores fuertes, propuestas de identidad nueva en la bandeja). Requiere instrucción explícita del propietario.
2. Opcional, para probar la bandeja de punta a punta: desde ChatGPT, capturar un evento ficticio que diga solo «el calentador» en LAB-A y comprobar que otro agente encuentra la pregunta en `confirmation_inbox()`.
3. Revisar y aprobar [WORK_V1](WORK_V1.md); el primer gate propuesto es W1 (bootstrap + interpretación multi-hecho).
4. Datos y direcciones reales siguen **bloqueados** hasta autorización expresa separada.
