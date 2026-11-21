# Evidencia — Bloque 2 alojado: ChatGPT → Supabase → Claude (2026-11-20)

Proyecto `lgobfwjdtdnbwcarnlil`, esquema canónico 001–011. Todo el contenido es ficticio. Ejecutado por Claude Opus 5.5 vía el conector Supabase (rol `postgres`, agente **no verificado**). Beta 3 no se consultó ni se modificó.

## Criterio aprobado por el propietario (2026-11-20 19:02 CST, respuesta «Aprobado»)

PASS si: (1) el evento original de ChatGPT se interpreta desde otro agente sin editar el evento; (2) el claim de Work queda en la ubicación correcta y «verificar flujo» queda como pendiente; (3) reenviar la misma interpretación devuelve DUPLICATE sin efectos nuevos; (4) desde otra conversación se leen claim, pendiente y recibos.

## Hechos observados

| Paso | Resultado |
|---|---|
| Captura ChatGPT | evento `8aebcd5f-aa62-4b3b-ad9f-8a55249f4666`, `source_kind=chatgpt_conversation_explicit`, `source_channel=chatgpt_manual_connector`, agente `…f902`, texto «En el edificio ficticio cambié el filtro del calentador, pero falta verificar el flujo.», `WAITING_INTERPRETATION` |
| Ambigüedad | el texto no nombra sitio/unidad/equipo; LAB-A tiene dos calentadores con alias «Water heater». Pregunta inmediata al propietario: respuesta **«Dejarlo ambiguo»** |
| Revisión 1 (Claude) | `claude:b2:heater-filter:r1`, `RECORDED`, sin alcance; 0 claims, 0 pendientes; estado sigue `WAITING_INTERPRETATION` |
| Replay r1 | mismo `interpretation_id`, `DUPLICATE`, 1 sola interpretación |
| Respuesta del propietario | **«West»** (19:07 CST) |
| Revisión 2 (Claude) | `claude:b2:heater-filter:r2`, `RECORDED`; evento `DONE` (3 intentos); claim `fe0b3f14-da9c-4768-9dba-d9e926805b2c` en Fictional Juniper Court / LAB-A / Heater West, `replace_filter`; pendiente `verify_flow` `e9401950-e4a0-47c6-a655-bced42cfdace` con alcance completo |
| Totales | 9 claims, 3 pendientes, 1 `pending_failure` (el rechazo intencional preexistente de la aceptación) |

## Veredicto

Criterios 1, 2 y 3: **PASS**. Criterio 4: **NO VERIFICADO** (requiere lectura desde otra conversación sin contexto).

## Defecto estructural encontrado

Tras la revisión 1, el evento quedó en `WAITING_INTERPRETATION`, indistinguible de un evento que ningún agente tocó. La pregunta para el propietario solo existía dentro del JSON de la interpretación: no había bandeja compartida durable (incumple la confirmación híbrida de CORE/DECISIONS). Además, un pendiente creado en una revisión sin alcance habría quedado sin ubicación para siempre (`work.pending` es único por evento + clave). Corrección propuesta: `sql/012_confirmation_inbox.sql`, PR `b2/confirmation-inbox`.
