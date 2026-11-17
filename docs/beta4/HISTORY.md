# HISTORY — continuidad documental de Ariel OS Beta 4

Archivo histórico creado durante el cierre controlado de 3A del 2026-11-17, por autorización expresa del propietario. No contiene instrucciones operativas vigentes. El estado actual y el siguiente paso están en [HANDOFF](HANDOFF.md).

## Procedencia y conservación

- [VERIFIED] Se conserva abajo el texto íntegro de HANDOFF publicado en `ef1afb8c1e3f335e5b4e27f69ae0a7de5b10477f`, sin reinterpretar sus etiquetas históricas. Incluye bootstrap, integraciones 1/2A/2B/2C, C02/C04/C06, P-2A, fuentes, desconocidos y conflicto entre el bloqueo inicial y las notas de reanudación.
- [VERIFIED] También se conserva íntegra la sección anterior de Tramo 3 de ROADMAP. Sus instrucciones para resolver Docker/iniciar M1 son obsoletas y no deben ejecutarse. El [preflight inicial](evidence/2026-11-17-tramo3a-preflight.md) permanece intacto.
- [VERIFIED] El script temporal `work/close_docs.py` había sustituido HANDOFF y esa sección de ROADMAP sin trasladar su historia. Este cierre conserva sus antecedentes antes de publicar. El script permanece ignorado, sin borrarlo ni volverlo a ejecutar; no tiene tareas pendientes que deban ejecutarse para este cierre.
- [DECIDED] Fuente: instrucción del propietario «Cierre documental controlado de 3A». Se permite condensar HANDOFF a tres secciones, conservar cambios de estado y publicar evidencia; no se aprueban técnicamente las propuestas por permitir publicarlas. DECISIONS conserva íntegro su contenido previo y solo añade entradas. `explicit_attestation` y la separación B+/confirmación expresa continúan reservadas a revisión externa.
- [VERIFIED] Las referencias históricas a Beta 3 no son autorización de acceso actual. No se repitieron esas consultas ni pruebas durante este cierre. Los resultados funcionales actuales proceden de [la ejecución final existente](evidence/2026-11-17-tramo3a-results.md).

## HANDOFF anterior íntegro

Fuente: [HANDOFF en el código probado](https://github.com/Seyllc/ariel-os-beta4/blob/ef1afb8c1e3f335e5b4e27f69ae0a7de5b10477f/docs/beta4/HANDOFF.md). Se conserva como texto literal; sus estados y órdenes no están vigentes.

````markdown
# HANDOFF — Ariel OS Beta 4

**Actualizado:** 2026-11-17, America/Chicago. **Estado:** Tramos 1/2A/2B/2C y briefs 3A/3AB integrados. Main verificado `c71f344fead360780b6a387a80d211aa5a15d257` (incluye PR #9). **3A EN CURSO: M1–M3 ejecutados y probados; pendiente M4 y revisión final.** Rama de continuidad: `impl/tramo-3a-foundation-identity`. [Evidencia reproducible](evidence/2026-11-17-tramo3a-preflight.md). 3AB/3B no autorizados; sin consultas ni modificaciones a Beta 3/SSPM-OS en esta sesión.

## 1. Qué quedó hecho y verificado

- [VERIFIED] Reanudación 2026-11-17: Docker local y servidor PostgreSQL 17.12 nuevo/aislado/desechable comprobados; contenedor eliminado. M1 Foundation y tres pruebas reales ejecutados. Estado incremental y comandos: [IMPLEMENTATION_3A](IMPLEMENTATION_3A.md). Las observaciones de bloqueo que siguen son históricas.


- [DECIDED] El propietario autorizó solo 3A Foundation + Identity y PostgreSQL 17 local en contenedor aislado/desechable con datos sintéticos; incluye checkpoints, push a rama y PR sin merge. Si no se garantiza el entorno, detener implementación. La autorización ya existe: las referencias históricas a permisos pendientes no la revocan.
- [VERIFIED] GitHub, fetch y ls-remote confirmaron main `c71f344fead360780b6a387a80d211aa5a15d257`. Copia localizada limpia y sin commits de ramas locales no publicados; ramas históricas conservadas. Nueva rama `impl/tramo-3a-foundation-identity` desde ese SHA. No había PR abiertas antes del checkpoint.
- [VERIFIED] Documentos rectores/brief 3A leídos. Docker/psql no encontrados en PATH ni en ejecutables habituales; sin servicio/proceso Docker/PostgreSQL detectado. Hay carpetas residuales Docker. WSL 2.7.3.0 registrado, sin distribuciones listadas. No se pudo comprobar PostgreSQL 17 en contenedor ni aislamiento: implementación detenida antes de M1.
- [VERIFIED] Este checkpoint conserva autorización, resultados de preflight, matriz T2C bloqueada y reanudación en evidencia, DECISIONS, ROADMAP, SOURCES, brief 3A, README y HANDOFF. No crea SQL, fixtures, infraestructura, ingesta ni contrato ejecutable; la PR será parcial/documental, no cierre de 3A. El SHA remoto y enlace de PR se comunican tras verificar la publicación.

**Antecedentes hasta 2026-11-14:** los permisos y verificaciones siguientes corresponden a sus fechas originales; la autorización actual es la de 3A arriba registrada.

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

- [VERIFIED] **Bloqueo vigente:** Docker no utilizable por las vías inspeccionadas; PostgreSQL 17 en contenedor, conectividad y aislamiento no verificables. Falta resolver ese prerrequisito local, no la autorización de 3A. No instalar/sustituir infraestructura ni usar proyectos existentes para sortear la condición de parada.

- [UNKNOWN] M1–M4 pendientes: Foundation, Identity, confirmación auténtica, revocación/idempotencia concurrentes, adaptador Work sintético read-only y contrato versionado para 3AB. T2C-01–15 y seguridad crítica `BLOCKED`, sin suite ejecutable ni PASS. T2C-04/05/10/11/12 requerirán cobertura local delimitada; eventos durables/semánticos quedan para 3AB. Supabase Auth/JWT/Data API `NOT RUN`.

**Pendientes históricos:** conservar su contexto y fechas; no reabrir 2B ni consultar Beta 3 al resolver el bloqueo de 3A.

- [VERIFIED] Cohortes recientes (2B Q07/Q08): desde 6-nov UTC, 1 evento Projects (10-nov) y 1 Personal `observer-sensitive-ingest-v2` (13-nov) se materializaron técnicamente; 21 Work quedaron `needs_interpretation` con auto-materialización desactivada. Últimos 7 días: 2 procesados, 5 a interpretación, 0 `dead_letter` nuevos. **No se verificó** que la fecha del parche coincida con alguna migración identificada ni que `processed` equivalga a `APPLIED` semántico.
- [REPORTED] El propietario aclara que la acumulación de más de 200 eventos precede a un parche que permitió procesar correctamente eventos nuevos; no se hizo rollback. [DECIDED] Se excluye reparar/reprocesar el legado del alcance de cierre de 2B. [UNKNOWN] Fecha/versión exacta del parche y conformidad semántica del flujo posterior: pasar a requisitos y pruebas de etapas futuras, sin afirmaciones de éxito no verificadas.
- [VERIFIED] En este inicio de 2B no se ejecutaron workers ni SQL mutante, no se hicieron escrituras a Beta 3 y no se leyó ningún payload o texto libre de error. Los resultados `processed` no demuestran `APPLIED`.

- [VERIFIED] Cierre documental de 2A fusionado en `main` mediante PR #3; P-2A-01–03 aprobados solo como principios. Pruebas funcionales y mecanismos aún pendientes; no declarar ejecución por publicación documental.
- [DECIDED] P-2A-01–03 aprobados como **principios de autoridad y autonomía**, no como detalle técnico ni permisos nuevos de agentes. Matrices completas y mecanismos concretos siguen sujetos a contratos posteriores.
- [UNKNOWN] P-2A-04–06: mecanismos de identidad/autorización/concurrencia, retención, entrada sensible y comportamiento operativo. Escenarios S01–S19 **NO EJECUTADOS**; pruebas funcionales no equivalen a revisión documental.
- [DECIDED] C02/C04/C06 no bloquean 2A dentro de los límites aprobados. No se diagnosticó ingesta en 2A ni se diseñó el modelo físico de relaciones. 2B ahora autorizado para diagnóstico aislado en solo lectura; 2C/2E siguen sin autorización.
- [VERIFIED] Tramos 1 y 2A integrados en `main`; ninguna PR pendiente para estos tramos. PR #2 cerrada como redundante, no fusionada.

## 3. Siguiente paso exacto

**Actualización de reanudación:** completar M4 en esta misma rama/PR #10: revisión, evidencia final y contrato 3AB. M3 ya pasó la suite tras corregir la autenticación SCRAM del laboratorio. El preflight anterior ya pasó y M1 está implementado; revisar IMPLEMENTATION_3A y el último checkpoint antes de repetir trabajo. Los pasos históricos siguientes conservan límites y procedimiento de recuperación.


1. Inspeccionar estado/diff/commits locales y recuperar referencias remotas; retomar `impl/tramo-3a-foundation-identity` y su PR parcial. Verificar main actual y divergencias sin sobrescribir trabajo. Base de este checkpoint: `c71f344fead360780b6a387a80d211aa5a15d257`. No repetir 1/2A/2B/2C ni recrear la rama.
2. Leer CORE → AGENTS → DECISIONS → FUNCTIONAL_REQUIREMENTS → ARCHITECTURE → IDENTITY_2C → CODEX_3A_START → ROADMAP/SOURCES/HANDOFF y [evidencia de preflight](evidence/2026-11-17-tramo3a-preflight.md). Las instrucciones históricas de recuperación no autorizan acceder a Beta 3.
3. **Resolver primero Docker local utilizable** y repetir las comprobaciones documentadas. Si está instalado fuera de las rutas inspeccionadas, verificarlo allí. Si requiere instalación/reparación del equipo, resolver ese prerrequisito antes de continuar. No usar servicios existentes ni nube. Mantener la autorización ya concedida para 3A; no pedirla otra vez por texto histórico.
4. Con Docker disponible, consultar documentación/ayuda actual, comprobar endpoint local, crear y verificar un contenedor nuevo PostgreSQL 17 aislado/desechable y exclusivamente sintético; registrar versión, imagen/digest, conectividad y limpieza. Solo entonces comenzar M1 Foundation → M2 Identity → M3 efectos locales/adaptador → M4 pruebas/contrato 3AB, con commit/push por hito.
5. Mantener T2C bloqueadas hasta ejecutarlas y registrar resultados reales por escenario. Completar contrato de integración versionado y cobertura parcial dependiente de 3AB. Revisión de PR y autorización antes de merge; 3AB exige 3A probado e integrado y nueva autorización. Detenerse tras la entrega de PR; no iniciar 3AB/3B.

**Estado verificado:** 3A autorizado y detenido en preflight por entorno; sin implementación ni pruebas funcionales. Checkpoint documental para PR parcial, no cierre de 3A. 3AB/3B siguen sin autorización ni ejecución.
````

## Sección anterior de Tramo 3 de ROADMAP

Fuente: [ROADMAP en el código probado](https://github.com/Seyllc/ariel-os-beta4/blob/ef1afb8c1e3f335e5b4e27f69ae0a7de5b10477f/docs/beta4/ROADMAP.md).

````markdown
## Tramo 3 — Fundamentos ejecutables (SOLO 3A AUTORIZADO; PREFLIGHT BLOQUEADO)

**Actualización 2026-11-17:** el propietario autorizó expresamente 3A y PostgreSQL 17 local en contenedor aislado/desechable con datos sintéticos. Main verificado `c71f344fead360780b6a387a80d211aa5a15d257`; rama `impl/tramo-3a-foundation-identity`. Docker no está disponible por las vías comprobadas; no puede acreditarse el entorno obligatorio. Se detuvo la implementación antes de M1. [Evidencia, comandos, matriz y siguiente paso](evidence/2026-11-17-tramo3a-preflight.md).

| Hito | Estado actual |
| --- | --- |
| Preflight | Git y autorización verificados; entorno `BLOCKED` |
| M1 Foundation | NOT RUN |
| M2 Identity | NOT RUN |
| M3 Efectos locales / adaptador Work sintético | NOT RUN |
| M4 Suite / seguridad / contrato 3AB | BLOCKED; continuidad documental preparada |

T2C-01–15 y seguridad crítica `BLOCKED`, sin PASS ni cobertura parcial lograda. T2C-04/05/10/11/12 tendrán cobertura local delimitada en 3A; sus requisitos de evento quedan para 3AB. La entrega actual es un checkpoint documental/PR parcial, no el cierre de 3A. Resolver Docker local y repetir preflight antes de M1; la autorización de 3A ya existe.

**3A — Foundation + Identity.** Contratos mínimos, SQL versionado, permisos/identidad y pruebas sintéticas en entorno aislado. Cierre requiere resultados funcionales verificados, contrato de salida consumible por 3AB, PR y revisión/merge del propietario.

**3AB — Event Lifecycle sintético.** Depende de 3A **integrado y validado**. Evento durable, resultado semántico independiente, fallos/reintentos, watchdog, incidente operacional y pruebas sintéticas. PR independiente y autorización posterior.

**3B — Integración entre agentes.** Continúa después, no incluida en los dos paquetes.

**Prohibido:** migraciones de producción, escritura en Beta 3, datos reales o inicio implícito del siguiente tramo.

````
