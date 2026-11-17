# HANDOFF — Ariel OS Beta 4

**Estado 2026-11-17:** PR #10 3A fusionada en `main` mediante `c9d162a3e1eb63e0a8d4f8ee7910722850d9ed50`. El propietario autorizó empezar **solo código sintético 3AB**, posponiendo todas las pruebas de ejecución al siguiente tramo. Rama: `impl/tramo-3ab-event-lifecycle-20261117`. No hay autorización de merge de 3AB, Beta 3, Supabase real, datos reales ni 3B.

## 1. Qué quedó hecho y verificado

- [VERIFIED — GitHub] PR #10 está fusionada con B4-D13 (dos rutas de evidencia para crear identidades); referencia de integración arriba. Los resultados históricos 23 PASS/5 PARTIAL corresponden únicamente al código anterior `ef1afb8`.
- [VERIFIED — publicación, NO ejecución] Se escribió el borrador 3AB en `sql/004_event_foundation.sql`, `005_event_intake.sql`, `006_event_processing.sql` y [contrato propuesto](INTEGRATION_3AB_DRAFT.md). Permisos Work de evento distintos de Identity, almacenamiento y dedupe, claims, vinculación con Identity 3A, efecto Work exclusivamente sintético, recibos separados, reintentos, watchdog e incidentes. Solo se ha comprobado la publicación en GitHub.
- [DECIDED] Tramo 3AB se desarrolla en rama independiente; **no se aplicaron migraciones ni se ejecutaron pruebas**. No hay consultas a Beta 3 o fuentes reales. Los antecedentes del diseño se encuentran en [CODEX_3AB_START](CODEX_3AB_START.md) y [DECISIONS](DECISIONS.md).

## 2. Qué quedó a medias

- [NOT RUN] B4-D13 y **todos los escenarios de 3AB**, incluidos T2C-16/17 y T3AB-01–12. No se atribuyen resultados de la suite antigua a código actual.
- [PROPOSED] SQL 004–006, políticas físicas de eventos, lease, reintentos, idempotencia, niveles de incidente y Work fixture: todo requiere revisión y ejecución real en PostgreSQL 17 antes de fusionar.
- [NOT RUN] Supabase Auth/JWT/Data API, integración multiagente real y datos/producción. T2C-18/19 pertenecen a 3B.
- [UNKNOWN] Seguridad/transacciones/sintaxis real de las nuevas migraciones hasta la validación aislada. No declarar este borrador listo para producción.

## 3. Siguiente paso exacto

1. Abrir la PR de 3AB y comprobar HEAD/BASE. **No fusionar.** Verificar que no aparezcan cambios ajenos a esta rama.
2. Próximo tramo de uso: ejecutar **primero** suite 3A revisada con B4-D13, sobre PostgreSQL 17 nuevo en contenedor local aislado y con datos sintéticos. Corregir antes de continuar si hay fallos.
3. Aplicar migraciones 001–006 al mismo laboratorio nuevo o uno igualmente desechable, preparar/ejecutar pruebas T2C-16/17 y T3AB-01–12, seguridad, RLS, fallos, revocación, concurrencia y reintentos. Documentar SHA probado, resultados auténticos, cleanup y límites; actualizar PR de 3AB para revisión.
4. No acceder a Beta 3/SSPM-OS, no usar nube ni datos reales, no iniciar 3B. Merge solo tras nueva revisión y aprobación expresa.
