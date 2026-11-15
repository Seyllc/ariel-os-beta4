# HANDOFF — Ariel OS Beta 4

**Actualizado:** 2026-11-14, America/Chicago. **Estado:** Tramos 1, 2A y 2B integrados en `main` (PR #3 `d131ca6f36efc1c7518d51487a87cee32cc9cebf`, PR #4 `b39f21874dc8d580ac5138baf5f1dba70d0c781e`); continuidad postmerge de PR #5 también integrada (`4de1398063fbed7c8b6a415fbd33e9552da08375`). **Tramo 2C revisado e integrado en `main`** mediante [PR #6](https://github.com/Seyllc/ariel-os-beta4/pull/6), merge `deeee8e6468884d5f3499e8b881428093388918e`. **Separación 3A / 3AB / 3B aprobada. Briefs de Codex [PR #8](https://github.com/Seyllc/ariel-os-beta4/pull/8) integrados en `main` con merge `abdffad37e445f2bc86b36fcbb0b07bc3daaac63`. Ninguna implementación de 3A, 3AB o 3B autorizada; Beta 3 permanece intacta.**

## 1. Qué quedó hecho y verificado

- [VERIFIED] [PR #8](https://github.com/Seyllc/ariel-os-beta4/pull/8) de preparación separada 3A/3AB se fusionó a `main` en commit `abdffad37e445f2bc86b36fcbb0b07bc3daaac63`, confirmando únicamente documentación. No se autorizó ni ejecutó implementación, SQL, infraestructura o tests.

- [DECIDED] El propietario aprobó dividir trabajo de Codex: **3A = Foundation/Identity**; **3AB = ciclo de vida de evento sintético**, dependiente de 3A integrado; **3B = integración entre agentes**. [CODEX_3A_START](CODEX_3A_START.md) y [CODEX_3AB_START](CODEX_3AB_START.md) documentan tareas, pruebas y límites independientes. **Preparación únicamente**, ninguna implementación o prueba ejecutada. Distribución: T2C-01–15 (3A, parcialmente cuando requieren estado de evento), T2C-16/17 y T3AB (3AB), T2C-18/19 (3B).

- [VERIFIED] El propietario dio luz verde a revisar e integrar 2C; una revisión documental manual identificó y corrigió siete riesgos en [IDENTITY_2C §10](IDENTITY_2C.md#10-revision-critica-documental--2026-11-14). [PR #6](https://github.com/Seyllc/ariel-os-beta4/pull/6) se fusionó con commit `deeee8e6468884d5f3499e8b881428093388918e`. Se aceptaron las fronteras **lógicas** corregidas, no mecanismos físicos, SQL ni inicio de 3A. Los T2C-01–19 siguen sin ejecutar; esta revisión no fue una ejecución externa de Codex.

- [DECIDED] El propietario aprobó el **orden** 2C → 3A → 3B, con **autorización inmediata limitada a elaborar el diseño 2C** (Identity × Foundation) y preparar rama/PR de revisión. No concedió permisos de implementación en 3A/3B.
- [PROPOSED] [IDENTITY_2C](IDENTITY_2C.md) propone modelo lógico mínimo, contratos `resolve/propose/evaluate/confirm_or_execute/correct_alias`, límites de Work, eventos pendientes, idempotencia, revocación y **19 escenarios sintéticos diseñados, no ejecutados**. Sin SQL ni acceso a datos de Beta 3 para esta unidad.

- [VERIFIED] El propietario aprobó cerrar 2B bajo alcance acotado; [PR #4](https://github.com/Seyllc/ariel-os-beta4/pull/4) se integró a `main` con merge verificado `b39f21874dc8d580ac5138baf5f1dba70d0c781e`. Cierre documental: fuentes/consultas agregadas read-only, comparaciones de fechas/contratos sin atribuir un parche no identificado, materializaciones técnicas recientes y nueve escenarios sintéticos diseñados. **No** se certifica estado semántico global, no hay pruebas funcionales ejecutadas ni implementación Beta 4.

- [VERIFIED] GitHub confirmó PR #3 fusionada; políticas de PR #2 integradas por contenido igual en `main`, PR #2 cerrada sin merge. CORE v1.0 y requisitos funcionales se preservaron. Tramo 2A: cierre documental, no código ejecutable.
- [VERIFIED] Inicio 2B: agregados read-only sobre `system_b2.ingestion_inbox` (354 eventos, 173 interpretación, 96 recibidos, 77 procesados, 8 dead-letter), historial de materialización y metadata de funciones. 269 eventos recibidos/en interpretación tienen `auto_materialize=false`; 8 dead-letter han agotado reintentos. Doce eventos actualmente procesados tuvieron fallo histórico. Cron `ariel-os-ingestion-worker` está activo cada 10 s, con 8,619 éxitos en 24 h: no equivale a progreso de cada entrada. Evidencia: [2B 2026-11-14](evidence/2026-11-14-tramo2b-initial-ingestion-diagnostic.md).

- [DECIDED] El propietario validó los principios P-2A-01–03: autonomía B+ proporcional sin microconfirmaciones, Identity sin duplicar estructura de dominio y separación Admin/Finance/Communication/Knowledge. También aprobó captura duradera de entradas autorizadas antes de aplicación definitiva; ver ARCHITECTURE §8 y DECISIONS (2026-11-14).
- [VERIFIED] La política transversal Resource-Aware Continuity de PR #2 quedó incorporada a `AGENTS.md` de `main` con el mismo blob SHA; PR #2 ya se cerró sin fusionar como redundante. El trabajo local de Codex no se sobrescribió.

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

- [UNKNOWN] Entorno concreto disponible para ejecución de 3A/3AB (contenedor local propuesto, sin disponibilidad comprobada). [DECIDED] La aprobación de separación no autoriza ejecutar 3A/3AB/3B, crear nube ni escribir en Beta 3; autorización adicional por unidad. No atribuir pruebas o migraciones al checkpoint.

- [VERIFIED] **2C superó revisión documental manual y quedó integrado a `main`.** **Pendiente de pruebas ejecutables:** umbrales de evidencia de creación autónoma, precedencia de revocación concurrente, SQL/RLS, autenticación y aislamiento. Ningún caso T2C ha recibido `PASS`; 3A no está autorizado.

- [VERIFIED] Cohortes recientes (2B Q07/Q08): desde 6-nov UTC, 1 evento Projects (10-nov) y 1 Personal `observer-sensitive-ingest-v2` (13-nov) se materializaron técnicamente; 21 Work quedaron `needs_interpretation` con auto-materialización desactivada. Últimos 7 días: 2 procesados, 5 a interpretación, 0 `dead_letter` nuevos. **No se verificó** que la fecha del parche coincida con alguna migración identificada ni que `processed` equivalga a `APPLIED` semántico.
- [REPORTED] El propietario aclara que la acumulación de más de 200 eventos precede a un parche que permitió procesar correctamente eventos nuevos; no se hizo rollback. [DECIDED] Se excluye reparar/reprocesar el legado del alcance de cierre de 2B. [UNKNOWN] Fecha/versión exacta del parche y conformidad semántica del flujo posterior: pasar a requisitos y pruebas de etapas futuras, sin afirmaciones de éxito no verificadas.
- [VERIFIED] En este inicio de 2B no se ejecutaron workers ni SQL mutante, no se hicieron escrituras a Beta 3 y no se leyó ningún payload o texto libre de error. Los resultados `processed` no demuestran `APPLIED`.

- [VERIFIED] Cierre documental de 2A fusionado en `main` mediante PR #3; P-2A-01–03 aprobados solo como principios. Pruebas funcionales y mecanismos aún pendientes; no declarar ejecución por publicación documental.
- [DECIDED] P-2A-01–03 aprobados como **principios de autoridad y autonomía**, no como detalle técnico ni permisos nuevos de agentes. Matrices completas y mecanismos concretos siguen sujetos a contratos posteriores.
- [UNKNOWN] P-2A-04–06: mecanismos de identidad/autorización/concurrencia, retención, entrada sensible y comportamiento operativo. Escenarios S01–S19 **NO EJECUTADOS**; pruebas funcionales no equivalen a revisión documental.
- [DECIDED] C02/C04/C06 no bloquean 2A dentro de los límites aprobados. No se diagnosticó ingesta en 2A ni se diseñó el modelo físico de relaciones. 2B ahora autorizado para diagnóstico aislado en solo lectura; 2C/2E siguen sin autorización.
- [VERIFIED] Tramos 1 y 2A integrados en `main`; ninguna PR pendiente para estos tramos. PR #2 cerrada como redundante, no fusionada.

## 3. Siguiente paso exacto

1. Leer desde HEAD remoto actual de `main`: CORE → AGENTS → DECISIONS → FUNCTIONAL_REQUIREMENTS → ARCHITECTURE → IDENTITY_2C → [CODEX_3A_START](CODEX_3A_START.md) / [CODEX_3AB_START](CODEX_3AB_START.md) → ROADMAP/SOURCES/HANDOFF. PR #8 ya integrada; no repetirla.
2. **Siguiente unidad de implementación: 3A Foundation + Identity, aún sin permiso de ejecución.** Para delegar a Codex, el propietario debe autorizar expresamente 3A y el entorno aislado. Elegir/verificar PostgreSQL 17 local en contenedor u otra alternativa expresamente aprobada. Codex creará rama de implementación, pruebas y PR independiente, sin merge automático.
3. **3AB no está autorizado:** esperar contrato 3A probado, revisado e integrado y aprobación independiente. 3AB implementará eventos sintéticos y estados semánticos; 3B queda posterior.
4. Prohibidos datos reales, producción, escrituras a Beta 3/SSPM-OS y migración del backlog. La consulta opcional read-only de Beta 3 solo corresponde a 3AB con permiso separado. No registrar `PASS` sin prueba ejecutada.

**Estado verificado:** 1/2A/2B/2C integrados, y briefs de Codex 3A/3AB integrados en `main`. **3A/3AB/3B sin ejecución/autorización de ejecución.**
