# F0 — Resultado del primer experimento Foundation en PostgreSQL 17 (2026-11-19)

**Registro:** GitHub Actions [run #44581842950](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44581842950), job `135764265802` (*F0 isolated SQL assertions*). Estado final `completed` / `success`. **Commit probado:** `1c3a2f7321ea6a849bbecf5339dc007927e8bc7a` en PR #13, rama `feat/f0-foundation-event-baseline-20261119`.

**Entorno:** GitHub-hosted `ubuntu-24.04`, PostgreSQL `postgres:17` en servicio Docker descartable. Sólo fixtures sintéticos. Sin secretos, sin conexión al proyecto Supabase alojado. Archivo de salida `f0-foundation-pg17` publicado en el run (418 bytes según el inventario de artifacts). Las fuentes que produjeron el resultado son `experiments/f0/foundation.sql`, `tests/f0/foundation_smoke.sql` y workflow `.github/workflows/f0-foundation.yml`.

## Resultado observado — PASS acotado

El job ejecutó los comandos de creación de tres tablas, funciones y triggers, y terminó satisfactoriamente. El log contiene el siguiente mensaje originado por la única batería de aserciones `DO` de F0:

> `NOTICE: F0 PASS: 1 durable raw event, idempotent replay, conflict, immutable canon, 3 audit transitions, denied external role, forced RLS`

Cobertura expresamente ejecutada dentro del bloque:
- Evento sin propiedad ni unidad resuelta, fuente/transcripción/timestamp conservados y hash SHA-256 presente.
- Reintento con misma `source_kind/source_ref` y payload JSONB equivalente devuelve mismo evento `DUPLICATE`.
- Cambio de contenido con la misma fuente provoca `unique_violation`, en vez de crear un segundo evento. Evento fuente vacío no se admite.
- Inserción del evento encola el procesamiento `QUEUED` y crea una primera transición histórica en la misma transacción.
- Dos cambios de estado técnico a `PROCESSING` e `INCIDENT` producen tres transiciones acumuladas con estado previo/siguiente.
- UPDATE/DELETE contra historia de eventos y DELETE de transiciones o estado técnico rechazados.
- Rol ficticio sin acceso a schema/event/function; RLS y FORCE RLS activados en las tres tablas.

**Interpretación estricta:** esto es una **prueba de prototipo Foundation de F0 en PostgreSQL 17**, no una auditoría completa, prueba de carga/concurrencia, ni un P1 E2E. No valida todavía actor auténtico: la función interna exige un parámetro `p_verified_agent_id` inyectado por un backend que **aún no existe** y no tiene EXECUTE expuesto. En particular, no hay pruebas de credenciales, revocación, RLS con usuarios reales Supabase, gateway MCP, Storage, protección contra filtraciones indirectas, watch-dog, semántica APPLIED, ni Work.

## Estado real de Supabase

Proyecto dedicado creado previamente con autorización expresa del propietario: `lgobfwjdtdnbwcarnlil` (Ariel OS Beta 4, Seyll, Ohio `us-east-2`), PostgreSQL 17.12, `ACTIVE_HEALTHY`. **NO se ejecutó SQL en el proyecto alojado en esta prueba**. Inspección read-only al inicio de F0: no se observaron migraciones, funciones Edge ni tablas de aplicación `public`. Beta 3 `SSPM OS` (proyecto separado) no fue modificado.

## Qué sigue / restricciones

1. Analizar el diseño de seguridad: Auth del propietario, autenticación de agentes en gateway, concesiones contextuales y revocación, límites de RLS con service-role, y correctos roles de la base.
2. Generar **migración oficial Supabase mediante CLI** después de aprobación del prototipo y testearla en entorno local antes de desplegar; el archivo `experiments/f0/foundation.sql` **no es una migración**.
3. Probar carriles de error, reintentos técnicos, lease/watchdog y competencia real para no confundir éxito de captura con aplicación semántica.
4. Mantener PR #13 en `draft` hasta revisión e integración autorizadas; no ejecutar cambios cloud, migración de datos ni borrar Beta 3.

**Nota operativa del runner:** el log advierte sobre la retirada del runtime Node.js 20 en versiones antiguas de `actions/checkout` y `upload-artifact`; no afectó la prueba SQL de este run. Conviene fijar versiones actualizadas de Actions tras comprobación compatible.
