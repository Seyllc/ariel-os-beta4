# HANDOFF — Ariel OS Beta 4

**Actualizado:** 2026-11-11, America/Chicago. **Estado:** investigación y documentación del Tramo 1 completadas por Codex; checkpoint pendiente de commit/push documental y PR. Rama `docs/tramo-1-codex-20261111`, base `main=583d80636c738e3963027793ca213391911cc9bc`. No existe implementación Beta 4 ni autorización para iniciar Tramo 2.

## 1. Qué quedó hecho y verificado

- [VERIFIED] Codex comprobó repositorio privado `Seyllc/ariel-os-beta4` y permisos pull/push por GitHub, clonó la base `583d80636c738e3963027793ca213391911cc9bc`, creó `docs/tramo-1-codex-20261111` y verificó su primer push con `git ls-remote`. No se reemplazó trabajo existente ni se publicó en `main`.
- [VERIFIED] Supabase `tfxgsndeaebctdatueox` accesible y ACTIVE_HEALTHY; probe v2 y bootstrap v2 ejecutados en ese orden. Recuperadas las cuatro políticas, 27 encabezados/sólo seis secciones arquitectónicas, metadata de 42 decisiones/sólo seis cuerpos y metadata de siete esquemas.
- [VERIFIED] Las 13 consultas Q00–Q12 usaron `BEGIN READ ONLY`, devolvieron `transaction_read_only=on` y terminaron en `ROLLBACK`. Se inspeccionaron previamente las funciones ejecutadas; no hubo llamadas mutantes, DDL/DML ni escrituras a `projects.progress_events`. No se migraron datos ni se leyeron payloads de ingesta/dominios sensibles.
- [VERIFIED] `SOURCES.md` distingue hechos observados, decisiones autorizadas, propuestas y desconocidos. [Evidencia reproducible](evidence/2026-11-11-tramo1.md) conserva consultas/huellas/resúmenes, no dumps ni secretos. `DECISIONS.md` añade únicamente C01–C06 después de las decisiones aprobadas, sin cambiar B4-D01–B4-D12.
- [VERIFIED] Histórico `Seyllc/SSPM-OS` consultado solo por metadata/referencias: `main=092f60f9273394e752a8a5802701195709be379a`. No hubo edición ni push a ese destino.
- [VERIFIED] Validación documental local: rama/alcance, cuatro documentos rectores sin cambios, contenido previo de DECISIONS íntegro, tres secciones de HANDOFF, etiquetas de SOURCES, enlaces internos y anchors, UTF-8/fences, 13 consultas protegidas y `git diff --check`. Revisión manual de resúmenes/diff y búsqueda heurística de secretos sin hallazgos. No son pruebas de Runtime, integración o seguridad efectiva de dominios.

**Antecedentes conservados del bootstrap anterior** (ZIP y conversaciones previas no releídos por Codex; el contenido publicado sí se verificó):

- `docs/beta4/CORE.md` v1.0: **primer documento rector formal de todo Ariel OS**, no exclusivamente Beta 4; aprobado por el propietario y publicado. Commit de publicación inicial `bedeac1bcc2d466b177f31052efb1ad94e4ce52f`; su encabezado fue aclarado sin cambiar la visión conceptual (commit `a4fbabb5ce8f72910d8bf1ffbc6924d16989bd36`).
- El paquete aportado `ariel-os-beta4-bootstrap.zip` contiene ocho archivos: `README.md`, `CODEX_START.md`, `AGENTS.md`, `docs/beta4/HANDOFF.md`, `docs/beta4/DECISIONS.md`, `docs/beta4/FUNCTIONAL_REQUIREMENTS.md`, `docs/beta4/SOURCES.md`, `docs/beta4/ROADMAP.md`. Se inspeccionó el inventario ZIP.
- Los **nueve archivos** (incluido CORE) están publicados; `README.md` y `CODEX_START.md` fueron corregidos para **leer/actualizar** `SOURCES`, `ROADMAP` y `HANDOFF` en vez de crearlos desde cero.
- El propietario autorizó correcciones tras auditoría documental. `FUNCTIONAL_REQUIREMENTS.md` incorpora `FR-ROUTE` (enrutamiento contextual multidominio) y `FR-RETRIEVAL` (recuperación contextual progresiva), con casos de prueba. Se diferenció incidente técnico operativo de los tres resultados semánticos de ingesta en `FR-ING-08`.
- `DECISIONS.md` incorpora `B4-D11` y `B4-D12` para estas capacidades y la colaboración con Git. `AGENTS.md`, `CODEX_START.md` y `ROADMAP.md` exigen ramas por tarea, revisiones antes de integrar, preservación de fuentes y trabajo por tramos. `ROADMAP.md` especifica **actualizar**, no recrear, `DECISIONS.md` en Tramo 2.
- `SOURCES.md` contiene procedencia del paquete y registro de auditoría. La publicación documental y sus cambios se verificaron por contenido/commit en GitHub.
- No se ejecutaron migraciones SQL, pruebas de Runtime, despliegues ni migración de datos reales. No se escribieron datos intencionalmente en Supabase Beta 3 ni se modificó `Seyllc/SSPM-OS`.

## 2. Qué quedó a medias

- [UNKNOWN] En este checkpoint aún falta verificar el commit/push de los cambios documentales y abrir PR. No declarar cierre hasta completar ambas operaciones.
- [UNKNOWN] C02: equivalencia exacta entre nombres/versiones históricos; C04: correspondencia de estados y diagnóstico de ingesta; C06: metadata `current` que conserva una decisión sustituida conceptualmente. Registrados con fuentes; no se corrigen en Beta 3. No bloquean la documentación del Tramo 1; sí impiden asumir contratos futuros sin revisión.
- [DECIDED] C01/C03/C05 se contienen por las reglas vigentes: no escribir en Beta 3, un propietario, sin migración. No hay nueva decisión del agente ni excepción de permisos.
- Los **contratos** `FR-ROUTE`/`FR-RETRIEVAL` están documentados pero no implementados ni probados; su diseño físico corresponde al Tramo 2 y su implementación a fases posteriores.
- Pendientes de diseño: algoritmo y umbrales de retrieval, contratos concretos por dominio, modelo de estado técnico de incidentes, timeouts, políticas B+, monitorización y autorizaciones. No inferir aprobación de parámetros por la existencia del CORE.
- El bootstrap documental fue subido a `main` con autorización explícita del propietario; la regla para el **trabajo posterior** es rama dedicada + revisión antes de fusionar.

## 3. Siguiente paso exacto

1. Terminar validación documental: diff, enlaces, etiquetas, tres secciones obligatorias, preservación del CORE/contratos y ausencia de secretos/datos sensibles.
2. Commit y push a `docs/tramo-1-codex-20261111`; verificar SHA local/remoto. Abrir PR hacia `main` y registrar el checkpoint en este HANDOFF.
3. Actualizar estado de cierre tras la evidencia, publicar el handoff final y verificar de nuevo su referencia. **Detenerse al terminar Tramo 1.**
4. El siguiente agente debe recuperar la referencia Git de esa PR, leer primero CORE y después las instrucciones/decisiones/HANDOFF; revalidar referencias y trabajar sin sobreescribir cambios ajenos. La existencia de este handoff no autoriza merge ni otro tramo.
5. Solo con nueva autorización para Tramo 2: comenzar por el objetivo y límites de esa sección del ROADMAP; revisar C02/C04/C06 antes de proponer contratos. El diagnóstico de ingesta empezará por agregados, sin payloads sensibles. **NO EJECUTADO en esta sesión.**

**Criterio de cierre de Tramo 1:** fuentes/políticas verificadas y registradas, remoto/push de Codex comprobado, inconsistencias documentadas, HANDOFF vigente, PR o revisión listos. Nunca informar PASS sin evidencia.
