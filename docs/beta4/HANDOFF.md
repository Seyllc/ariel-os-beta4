# HANDOFF — Ariel OS Beta 4

**Actualizado:** 2026-11-14, America/Chicago. **Estado:** Tramo 2A completado documentalmente y principios P-2A-01–03 validados por el propietario; [PR #3](https://github.com/Seyllc/ariel-os-beta4/pull/3) consolidada con reglas de continuidad de PR #2, pendiente de integración a `main`. Tramo 1 integrado. Tramo 2B autorizado exclusivamente como diagnóstico read-only; ejecución y resultados de 2B aún pendientes de verificación.

## 1. Qué quedó hecho y verificado

- [DECIDED] El propietario validó los principios P-2A-01–03: autonomía B+ proporcional sin microconfirmaciones, Identity sin duplicar estructura de dominio y separación Admin/Finance/Communication/Knowledge. También aprobó captura duradera de entradas autorizadas antes de aplicación definitiva; ver ARCHITECTURE §8 y DECISIONS (2026-11-14).
- [VERIFIED] La política transversal Resource-Aware Continuity propuesta en PR #2 fue incorporada a `AGENTS.md` de la rama 2A; PR #2 puede cerrarse como supersedida **solo tras verificar su integración efectiva en `main`**. El trabajo local de Codex no se sobrescribió ni consultó desde esta revisión remota.

- [VERIFIED] PR #1 fusionada: GitHub confirma `merged=true` y merge `c7ec9c2cfa04da4e04f30ab343ac7191bd011147`, coincidente con main remoto. Rama de 2A creada desde ese merge; no se reutilizó la rama de Tramo 1.
- [DECIDED] Alcance y delimitación C02/C04/C06 aprobados en la instrucción de 2A; registrados en DECISIONS sin modificar B4-D01–D12.
- [PROPOSED] [GOALS](GOALS.md) define seis objetivos; [ARCHITECTURE](ARCHITECTURE.md) contiene matrices de autoridad/exclusiones, cinco contratos, invariantes, 19 escenarios sintéticos y P-2A-01–06. Contratos candidatos; no implementados ni aprobados por el hecho de publicarlos.
- [VERIFIED] README y ROADMAP actualizados para reflejar integración de Tramo 1 y alcance exclusivo de 2A. SOURCES distingue observaciones históricas de backend y lectura actual del registro Git.
- [VERIFIED] En 2A no se consultó Supabase, no se modificó SSPM-OS ni se creó SQL, migraciones, Runtime o datos reales. Las restricciones de Beta 3 permanecen intactas.
- [VERIFIED] Revisión documental ejecutada: ámbito de archivos/rama, preservación de documentos rectores/decisiones previas, enlaces/anclas, etiquetas, tres secciones de HANDOFF, referencias de cinco contratos y 19 escenarios, UTF-8 y diff. Revisión manual y escaneo heurístico de secretos sin hallazgos. Pruebas funcionales **NO EJECUTADAS**.
- [VERIFIED] Checkpoint de 2A publicado: `6ec5626f14676dd30828d5fc067ea0b6792d21e0`. Push y `ls-remote` coincidentes; GitHub confirmó ese head al crear PR #3 contra main. El commit posterior que contiene este cierre se identifica por el HEAD de PR #3 y el SHA final comprobado en su descripción; el checkpoint anterior es una referencia inmutable de continuidad.

**Antecedentes de Tramo 1** (evidencia histórica preservada; las referencias a creación de PR, versiones y verificaciones corresponden a aquella sesión, no a nuevas verificaciones de backend):

- [VERIFIED] Codex comprobó repositorio privado `Seyllc/ariel-os-beta4` y permisos pull/push por GitHub, clonó la base `583d80636c738e3963027793ca213391911cc9bc`, creó `docs/tramo-1-codex-20261111` y verificó su primer push con `git ls-remote`. No se reemplazó trabajo existente ni se publicó en `main`.
- [VERIFIED] Supabase `tfxgsndeaebctdatueox` accesible y ACTIVE_HEALTHY; probe v2 y bootstrap v2 ejecutados en ese orden. Recuperadas las cuatro políticas, 27 encabezados/sólo seis secciones arquitectónicas, metadata de 42 decisiones/sólo seis cuerpos y metadata de siete esquemas.
- [VERIFIED] Las 13 consultas Q00–Q12 usaron `BEGIN READ ONLY`, devolvieron `transaction_read_only=on` y terminaron en `ROLLBACK`. Se inspeccionaron previamente las funciones ejecutadas; no hubo llamadas mutantes, DDL/DML ni escrituras a `projects.progress_events`. No se migraron datos ni se leyeron payloads de ingesta/dominios sensibles.
- [VERIFIED] `SOURCES.md` distingue hechos observados, decisiones autorizadas, propuestas y desconocidos. [Evidencia reproducible](evidence/2026-11-11-tramo1.md) conserva consultas/huellas/resúmenes, no dumps ni secretos. `DECISIONS.md` añade únicamente C01–C06 después de las decisiones aprobadas, sin cambiar B4-D01–B4-D12.
- [VERIFIED] Histórico `Seyllc/SSPM-OS` consultado solo por metadata/referencias: `main=092f60f9273394e752a8a5802701195709be379a`. No hubo edición ni push a ese destino.
- [VERIFIED] Validación documental local: rama/alcance, cuatro documentos rectores sin cambios, contenido previo de DECISIONS íntegro, tres secciones de HANDOFF, etiquetas de SOURCES, enlaces internos y anchors, UTF-8/fences, 13 consultas protegidas y `git diff --check`. Revisión manual de resúmenes/diff y búsqueda heurística de secretos sin hallazgos. No son pruebas de Runtime, integración o seguridad efectiva de dominios.
- [VERIFIED] **Checkpoint documental publicado:** `38bf89e6d34a7c3ea5506b97c8ff31230fbad418`, commit `docs(tramo1): verify read-only sources and preserve continuity checkpoint`. El push terminó correctamente; `git rev-parse HEAD` y `git ls-remote origin refs/heads/docs/tramo-1-codex-20261111` coincidieron. GitHub confirmó ese mismo head al crear PR #1, base `main` sin cambios.

**Antecedentes conservados del bootstrap anterior** (ZIP y conversaciones previas no releídos por Codex; el contenido publicado sí se verificó):

- `docs/beta4/CORE.md` v1.0: **primer documento rector formal de todo Ariel OS**, no exclusivamente Beta 4; aprobado por el propietario y publicado. Commit de publicación inicial `bedeac1bcc2d466b177f31052efb1ad94e4ce52f`; su encabezado fue aclarado sin cambiar la visión conceptual (commit `a4fbabb5ce8f72910d8bf1ffbc6924d16989bd36`).
- El paquete aportado `ariel-os-beta4-bootstrap.zip` contiene ocho archivos: `README.md`, `CODEX_START.md`, `AGENTS.md`, `docs/beta4/HANDOFF.md`, `docs/beta4/DECISIONS.md`, `docs/beta4/FUNCTIONAL_REQUIREMENTS.md`, `docs/beta4/SOURCES.md`, `docs/beta4/ROADMAP.md`. Se inspeccionó el inventario ZIP.
- Los **nueve archivos** (incluido CORE) están publicados; `README.md` y `CODEX_START.md` fueron corregidos para **leer/actualizar** `SOURCES`, `ROADMAP` y `HANDOFF` en vez de crearlos desde cero.
- El propietario autorizó correcciones tras auditoría documental. `FUNCTIONAL_REQUIREMENTS.md` incorpora `FR-ROUTE` (enrutamiento contextual multidominio) y `FR-RETRIEVAL` (recuperación contextual progresiva), con casos de prueba. Se diferenció incidente técnico operativo de los tres resultados semánticos de ingesta en `FR-ING-08`.
- `DECISIONS.md` incorpora `B4-D11` y `B4-D12` para estas capacidades y la colaboración con Git. `AGENTS.md`, `CODEX_START.md` y `ROADMAP.md` exigen ramas por tarea, revisiones antes de integrar, preservación de fuentes y trabajo por tramos. `ROADMAP.md` especifica **actualizar**, no recrear, `DECISIONS.md` en Tramo 2.
- `SOURCES.md` contiene procedencia del paquete y registro de auditoría. La publicación documental y sus cambios se verificaron por contenido/commit en GitHub.
- No se ejecutaron migraciones SQL, pruebas de Runtime, despliegues ni migración de datos reales. No se escribieron datos intencionalmente en Supabase Beta 3 ni se modificó `Seyllc/SSPM-OS`.

## 2. Qué quedó a medias

- [VERIFIED] Criterios de entrega documental de 2A satisfechos; PR preparada. Permanecen pendientes revisión/aprobación de contratos y autorización de merge. No se declara aprobado el diseño por haberlo publicado.
- [DECIDED] P-2A-01–03 aprobados como **principios de autoridad y autonomía**, no como detalle técnico ni permisos nuevos de agentes. Matrices completas y mecanismos concretos siguen sujetos a contratos posteriores.
- [UNKNOWN] P-2A-04–06: mecanismos de identidad/autorización/concurrencia, retención, entrada sensible y comportamiento operativo. Escenarios S01–S19 **NO EJECUTADOS**; pruebas funcionales no equivalen a revisión documental.
- [DECIDED] C02/C04/C06 no bloquean 2A dentro de los límites aprobados. No se diagnosticó ingesta en 2A ni se diseñó el modelo físico de relaciones. 2B ahora autorizado para diagnóstico aislado en solo lectura; 2C/2E siguen sin autorización.
- [VERIFIED] Tramo 1 ya está integrado; no queda pendiente revisar/fusionar PR #1. PR #3 de 2A permanece sin fusionar y requiere revisión/autorización separada.

## 3. Siguiente paso exacto

1. Verificar PR #3, su HEAD, las decisiones del 2026-11-14 y que `AGENTS.md` incorpora la política de cuota de PR #2. Fusionar a `main` únicamente bajo la autorización del propietario, verificando el HEAD esperado y sin sobrescribir trabajo ajeno. Una vez comprobado, cerrar PR #2 como supersedida por integración de sus reglas en PR #3.
2. Iniciar Tramo 2B **solo con diagnóstico de ingesta en Beta 3 de lectura**, en rama exclusiva, desde el `main` integrado; verificar estado Git y fuentes sin reutilizar `CODEX_START.md` para comenzar otra vez Tramo 1.
3. En 2B: comprobar contratos/columnas y primero pedir agregados por estado/antigüedad y errores no sensibles; distinguir procesamiento técnico, resultados semánticos y confirmaciones. No inferir equivalencias de C04 ni causas de stalling por conteos aislados.
4. Actualizar SOURCES/HANDOFF/ROADMAP en rama de 2B al obtener resultados verificados. Hacer checkpoint por hitos, no esperar al 70 % de contexto ni confiar en que Codex vea su cuota. Sin migraciones, workers ni escritura a Beta 3.

**Límite:** cierre documental de 2A y aprobación de principios no equivalen a pruebas funcionales ni implementación. P-2A-04–06 siguen sin resolver; 2C/2E no autorizados.
