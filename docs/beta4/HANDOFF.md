# HANDOFF — Ariel OS Beta 4

**Actualizado 2026-11-20 (America/Chicago) por Claude Opus 5.5.** Rama `b2/confirmation-inbox`. Proyecto alojado **Ariel OS Beta 4** `lgobfwjdtdnbwcarnlil` (PostgreSQL 17.12). **Beta 3 intacto.**

## 1. Qué quedó hecho y verificado

- [VERIFIED] **Bloque 1 cerrado** (sin cambios en esta rama): `sql/001`–`011` canónicas, alojado idéntico byte a byte, aceptación de tres ubicaciones ficticias PASS en [CI PG17 #44817069840](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44817069840) y en alojado. [Evidencia](evidence/2026-11-20-hosted-canonical-rebuild.md). Reset auditado en [archivo/PR #33](../../archive/hosted-beta4-pre-canonical-reset-2026-11-20/README.md); incidentes anteriores en [HISTORY](HISTORY.md).
- [VERIFIED — ALOJADO] **Bloque 2, primer cruce real:** una conversación de ChatGPT capturó un evento ficticio; Claude lo interpretó desde otra sesión. Criterios 1–3 **PASS**: evento intacto, claim en Juniper Court / LAB-A / Heater West, pendiente `verify_flow` con alcance completo, replay `DUPLICATE`. [Evidencia](evidence/2026-11-20-b2-chatgpt-to-claude-hosted.md). Escrituras alojadas: solo dos interpretaciones `claude:b2:heater-filter:r1/r2` y sus efectos automáticos.
- [VERIFIED — LOCAL PG16] `sql/012_confirmation_inbox.sql` + `tests/b2/confirmation_inbox_smoke.sql`: 7/7 PASS (envelope, wait, idempotencia, supersede, respuesta, identidad, inbox); regresión completa F0–F5 + 012 + tres ubicaciones PASS. Pruebas de mutación: sin el trigger de clasificación y sin el validador, la prueba falla como debe.
- [VERIFIED — CI PG17] [Run #44849097964](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44849097964): ambos jobs PASS (cadena limpia 001–012 y regresión histórica F0–F5 + 012), PR [#35](https://github.com/Seyllc/ariel-os-beta4/pull/35).

## 2. Qué quedó a medias

- **Criterio 4 del Bloque 2 NO VERIFICADO:** leer desde otra conversación, sin contexto, `work.current_claims('Fictional Juniper Court','LAB-A','Heater West')`, `work.pending_list(...)` y `work.operational_receipts('8aebcd5f-aa62-4b3b-ad9f-8a55249f4666')`.
- **Migración 012 NO aplicada en alojado.** Hasta aplicarla, el alojado tiene 11 migraciones y una declaración ambigua seguiría viéndose como `WAITING_INTERPRETATION`.
- **012 no detecta ambigüedad por su cuenta:** depende de que el agente declare `scope_status='AMBIGUOUS'`. Un agente que envía el alias `Water heater` sigue cayendo en `WAITING_IDENTITY` sin pregunta en la bandeja. Pendiente de decidir si el servidor debe abrir la confirmación desde `identity.resolve_mention`.
- La pregunta original de la revisión 1 alojada no se migra a la bandeja (el evento ya está `DONE`).
- El repositorio se sirve como **público** en GitHub, aunque AGENTS/CODEX_START dicen «privado». Verificar la intención del propietario.

## 3. Siguiente paso exacto

1. El propietario revisa y aprueba PR #35 (CI PG17 ya PASS).
2. Con aprobación expresa del propietario: fusionar y aplicar en `lgobfwjdtdnbwcarnlil` **exactamente** el texto de `sql/012_confirmation_inbox.sql` como `canonical_012_confirmation_inbox`; comprobar paridad byte a byte de las 12 migraciones.
3. Cerrar el criterio 4 desde otra conversación. Datos y direcciones reales siguen **bloqueados** hasta autorización expresa separada.
