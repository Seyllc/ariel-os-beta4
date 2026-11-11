# HANDOFF — Ariel OS Beta 4

**Actualizado:** 2026-11-11. **Estado:** bootstrap documental y auditoría de consistencia publicados en `Seyllc/ariel-os-beta4` (`main`). **Tramo 1 sigue ABIERTO**: falta validación progresiva de fuentes/políticas en el entorno de Codex. No existe implementación Beta 4.

## 1. Qué quedó hecho y verificado

- Repositorio privado `Seyllc/ariel-os-beta4`, rama `main`, accesible con permisos de escritura a la conexión de GitHub: verificado mediante `mcp__GitHub__get_repo`. El acceso y push desde Codex **no se han probado**.
- `docs/beta4/CORE.md` v1.0: **primer documento rector formal de todo Ariel OS**, no exclusivamente Beta 4; aprobado por el propietario y publicado. Commit de publicación inicial `bedeac1bcc2d466b177f31052efb1ad94e4ce52f`; su encabezado fue aclarado sin cambiar la visión conceptual (commit `a4fbabb5ce8f72910d8bf1ffbc6924d16989bd36`).
- El paquete aportado `ariel-os-beta4-bootstrap.zip` contiene ocho archivos: `README.md`, `CODEX_START.md`, `AGENTS.md`, `docs/beta4/HANDOFF.md`, `docs/beta4/DECISIONS.md`, `docs/beta4/FUNCTIONAL_REQUIREMENTS.md`, `docs/beta4/SOURCES.md`, `docs/beta4/ROADMAP.md`. Se inspeccionó el inventario ZIP.
- Los **nueve archivos** (incluido CORE) están publicados; `README.md` y `CODEX_START.md` fueron corregidos para **leer/actualizar** `SOURCES`, `ROADMAP` y `HANDOFF` en vez de crearlos desde cero.
- El propietario autorizó correcciones tras auditoría documental. `FUNCTIONAL_REQUIREMENTS.md` incorpora `FR-ROUTE` (enrutamiento contextual multidominio) y `FR-RETRIEVAL` (recuperación contextual progresiva), con casos de prueba. Se diferenció incidente técnico operativo de los tres resultados semánticos de ingesta en `FR-ING-08`.
- `DECISIONS.md` incorpora `B4-D11` y `B4-D12` para estas capacidades y la colaboración con Git. `AGENTS.md`, `CODEX_START.md` y `ROADMAP.md` exigen ramas por tarea, revisiones antes de integrar, preservación de fuentes y trabajo por tramos. `ROADMAP.md` especifica **actualizar**, no recrear, `DECISIONS.md` en Tramo 2.
- `SOURCES.md` contiene procedencia del paquete y registro de auditoría. La publicación documental y sus cambios se verificaron por contenido/commit en GitHub.
- No se ejecutaron migraciones SQL, pruebas de Runtime, despliegues ni migración de datos reales. No se escribieron datos intencionalmente en Supabase Beta 3 ni se modificó `Seyllc/SSPM-OS`.

## 2. Qué quedó a medias

- **Tramo 1 sin cerrar:** Codex todavía debe verificar acceso a repo/branch/push y ejecutar en Supabase Beta 3 (solo lectura) `public.ariel_os_probe()`, `public.ariel_os_bootstrap_r0()`, y recuperación selectiva de `write_policy`, `checkpoint_policy`, `deep_source_policy`, `fallback_policy`.
- Pendiente de Codex: cotejar fuentes y títulos de arquitectura/decisiones, etiquetar evidencia en `SOURCES.md`, documentar conflictos comprobados y completar handoff del tramo.
- Los **contratos** `FR-ROUTE`/`FR-RETRIEVAL` están documentados pero no implementados ni probados; su diseño físico corresponde al Tramo 2 y su implementación a fases posteriores.
- Pendientes de diseño: algoritmo y umbrales de retrieval, contratos concretos por dominio, modelo de estado técnico de incidentes, timeouts, políticas B+, monitorización y autorizaciones. No inferir aprobación de parámetros por la existencia del CORE.
- El bootstrap documental fue subido a `main` con autorización explícita del propietario; la regla para el **trabajo posterior** es rama dedicada + revisión antes de fusionar.

## 3. Siguiente paso exacto

1. Codex lee `docs/beta4/CORE.md`, `AGENTS.md`, `CODEX_START.md`, `docs/beta4/DECISIONS.md`, `docs/beta4/FUNCTIONAL_REQUIREMENTS.md`, `docs/beta4/SOURCES.md`, `docs/beta4/ROADMAP.md` y este HANDOFF.
2. Verifica que `Seyllc/ariel-os-beta4` es privado, rama `main` y permisos de **su conexión**. Abre una rama propia, por ejemplo `docs/tramo-1-codex`. **No recrear archivos publicados ni hacer push directo a `main`.**
3. Usa Supabase Beta 3 **solo lectura** para `public.ariel_os_probe()`, `public.ariel_os_bootstrap_r0()` y las cuatro políticas, sin exportar payloads sensibles.
4. Completa fuentes y discrepancias verificadas, actualiza este HANDOFF, ejecuta verificaciones documentales y commit/push a su rama, registrando SHA y evidencia. Solicita revisión antes de integrar a `main`.
5. **Detente al cerrar Tramo 1.** No iniciar Tramo 2, implementar SQL ni escribir en Beta 3 sin autorización nueva.

**Criterio de cierre de Tramo 1:** fuentes/políticas verificadas y registradas, remoto/push de Codex comprobado, inconsistencias documentadas, HANDOFF vigente, PR o revisión listos. Nunca informar PASS sin evidencia.
