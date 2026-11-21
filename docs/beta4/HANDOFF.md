# HANDOFF — Ariel OS Beta 4

**Actualizado 2026-11-21 (America/Chicago) por Claude Opus 5.5.** Rama `w2/identity-people-relations` (W2). Alojado `lgobfwjdtdnbwcarnlil` con 001–014. **Beta 3 intacto.**

## 1. Qué quedó hecho y verificado

- [VERIFIED] Repositorio cambiado a **privado** el 2026-11-20 a petición del propietario (confirmado por la API de GitHub: `private=true`).

- [VERIFIED] **Bloque 1 cerrado** (sin cambios en esta rama): `sql/001`–`011` canónicas, alojado idéntico byte a byte, aceptación de tres ubicaciones ficticias PASS en [CI PG17 #44817069840](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44817069840) y en alojado. [Evidencia](evidence/2026-11-20-hosted-canonical-rebuild.md). Reset auditado en [archivo/PR #33](../../archive/hosted-beta4-pre-canonical-reset-2026-11-20/README.md); incidentes anteriores en [HISTORY](HISTORY.md).
- [VERIFIED — ALOJADO] **Bloque 2, primer cruce real:** una conversación de ChatGPT capturó un evento ficticio; Claude lo interpretó desde otra sesión. Criterios 1–3 **PASS**: evento intacto, claim en Juniper Court / LAB-A / Heater West, pendiente `verify_flow` con alcance completo, replay `DUPLICATE`. [Evidencia](evidence/2026-11-20-b2-chatgpt-to-claude-hosted.md). Escrituras alojadas: solo dos interpretaciones `claude:b2:heater-filter:r1/r2` y sus efectos automáticos.
- [VERIFIED — LOCAL PG16] `sql/012_confirmation_inbox.sql` + `tests/b2/confirmation_inbox_smoke.sql`: 10/10 PASS (envelope, wait, idempotencia, supersede, respuesta, identidad, detección por servidor de alias de equipo y de unidad, sin preguntas falsas para alias único o etiqueta desconocida, inbox); regresión completa F0–F5 + 012 + tres ubicaciones PASS. Pruebas de mutación: sin el trigger de clasificación, sin el validador o sin la detección por servidor, las pruebas fallan como deben.
- [VERIFIED — CI PG17] [Run #44849925221](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44849925221): ambos jobs PASS (cadena limpia 001–012 y regresión F0–F5 + 012).
- [VERIFIED — ALOJADO] **012 aplicada** como `canonical_012_confirmation_inbox`; **paridad 12/12 byte a byte** con `sql/`. Prueba de la bandeja ejecutada en alojado con reversión por centinela: todas las aserciones PASS y cero residuos. [Evidencia](evidence/2026-11-20-hosted-012-confirmation-inbox.md).

- [VERIFIED — LOCAL PG16] **W1:** `sql/013_multi_fact_items.sql` (varios hechos tipados por captura, aplicación atómica, pendientes por ítem, pregunta `SERVER` por ítem, recibos con `work_claim_count`) y `sql/014_agent_bootstrap.sql` (`public.ariel_os_probe()` → `foundation.bootstrap()`, solo lectura). `tests/w1/multifact_bootstrap_smoke.sql`: 7 bloques PASS, en cadena limpia 001–014 y en la regresión histórica completa. Mutaciones (sin validador, sin reintento por ítem, sin pregunta por ítem, aplicando solo un ítem): cada una falla como debe. La regresión encontró que el bootstrap ocultaba eventos recientes tras 20 antiguos; corregido (lo más reciente primero, con totales).
- [VERIFIED — CI PG17] [Run #44856193617](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44856193617): ambos jobs PASS con 001–014.
- [VERIFIED — ALOJADO] **013 y 014 aplicadas**; **paridad 14/14**; claims existentes con `item_key='main'`; prueba W1 en alojado PASS con reversión por centinela y cero residuos. [Evidencia](evidence/2026-11-21-hosted-w1.md).

- [VERIFIED — LOCAL PG16] **W2:** `sql/015_identity_people_relations.sql` (persona y organización; teléfono/correo normalizados como llaves fuertes; relaciones afirmadas append-only con evidencia, base y vigencia; propuestas decididas por el propietario con evento `owner_confirmation`; unidad desconocida en Work → propuesta automática; grafo `graph_edge` + `neighbors` acotado a profundidad 3; bootstrap con contrato de identidad y propuestas abiertas). `tests/w2/identity_graph_smoke.sql`: 9 bloques PASS en cadena limpia 001–015 y en la regresión histórica completa. 5 mutaciones detectadas. La prueba reveló un error propio: llamadas con efectos dentro de un mismo `OR` (el orden de evaluación no está garantizado); corregido en la prueba.

## 2. Qué quedó a medias

- La detección por servidor cubre alias compartidos solo en interpretaciones versionadas. Las capturas con `raw_payload.work` y sin interpretación no abren pregunta: siguen el camino histórico `WAITING_IDENTITY`. Un alias único **no** se resuelve automáticamente; eso requeriría una regla aprobada.
- La pregunta original de la revisión 1 alojada no se migra a la bandeja (el evento ya está `DONE`).


- **W2 no aplicado en alojado** hasta aprobar el PR. La 015 reemplaza `entity_kind_check`, `entity_parent_shape` y `entity_scoped_unique` (nombres verificados en alojado); conviene tener la app de Supabase abierta para la confirmación de sentencias destructivas.
- Un **alias único** (que nombra a una sola entidad) sigue sin pregunta ni propuesta: el evento espera en `WAITING_IDENTITY` hasta que un agente envíe la revisión con el nombre real. No se resuelve en automático (B2-03/W2-01).
- Las capturas con `raw_payload.work` y sin interpretación no generan propuestas: solo las interpretaciones versionadas.

## 3. Siguiente paso exacto

0. Aprobar el PR de W2 → fusionar → aplicar 015 en alojado (con la app de Supabase a mano) → paridad 15/15 → prueba W2 con reversión por centinela.

1. ~~Criterio 4 del Bloque 2~~ **PASS 2026-11-21** ([evidencia](evidence/2026-11-21-b2-criterion4-context-free-agent.md)); Bloque 2 cerrado. El probe no se cambia: detenerse antes del bootstrap es Progressive Retrieval (B2-03).
2. Opcional, para probar la bandeja de punta a punta: desde ChatGPT, capturar un evento ficticio que diga solo «el calentador» en LAB-A y comprobar que otro agente encuentra la pregunta en `confirmation_inbox()`.
3. Siguiente gate: **W3** (trabajos, número de ticket, estado externo, hipótesis, pendientes tipados). Requiere instrucción explícita del propietario.
4. Datos y direcciones reales siguen **bloqueados** hasta autorización expresa separada.
