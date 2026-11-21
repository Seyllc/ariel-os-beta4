# Evidencia — 012 aplicada en Supabase Beta 4 alojado (2026-11-20)

Autorización del propietario: «Si» (19:26 CST) a la pregunta de aprobar PR #35, fusionar, aplicar 012 en alojado y verificar paridad. Ejecutado por Claude Opus 5.5 vía el conector Supabase. Beta 3 no se tocó.

## Aplicación

`apply_migration` con nombre `canonical_012_confirmation_inbox` y el texto exacto de `sql/012_confirmation_inbox.sql` (rama `b2/confirmation-inbox`). Resultado: `success`.

## Paridad byte a byte (12/12)

`supabase_migrations.schema_migrations`: 12 filas, cada una con un solo statement. Se compararon el SHA-256 y la longitud en bytes de `statements[1]` contra cada `sql/0NN_*.sql` del repositorio: **12/12 idénticos** (`diff` vacío).

| Migración | Bytes | SHA-256 |
|---|---|---|
| canonical_012_confirmation_inbox | 18951 | `b97e926158c263514cef219ff6048517ce0d6addf8277fa351db6e04197a6088` |

## Prueba funcional en alojado, sin residuos

Se ejecutaron en alojado todas las aserciones de `tests/b2/confirmation_inbox_smoke.sql`, sin los `raise notice` intermedios, en un solo bloque que termina con `raise exception 'HOSTED_ROLLBACK_SENTINEL'`. Así PostgreSQL revierte todos los datos ficticios que crea la prueba. El error devuelto fue exactamente el centinela, en la última línea del bloque: **todas las aserciones previas pasaron** (envelope, espera, idempotencia, supersede, respuesta, identidad, detección `SERVER` por alias de equipo y de unidad, sin preguntas falsas, bandeja no borrable).

Conteos posteriores: 9 eventos (`DONE:9`), 11 interpretaciones, 9 entidades, 2 alias, 9 claims, 3 pendientes, 0 confirmaciones, 0 entidades «Cedar». Idénticos a los de antes de la prueba.

CI PG17 de la misma rama: [run #44849925221](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44849925221), ambos jobs PASS.
