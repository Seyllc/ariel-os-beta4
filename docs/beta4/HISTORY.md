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


## 2026-11-20 — Archivo íntegro de avisos previos al corte 001+

La decisión del propietario traslada los numerosos avisos del HANDOFF anterior y el ROADMAP histórico aquí. Sus estados anteriores no son órdenes actuales. La fuente de cada texto es `main` antes del corte canónico, commit `3297771d224c1db61c7729f4b8597a0f9423f3c9`. No son datos de prueba.

### HANDOFF previo (snapshot histórico íntegro)

``````markdown
# HANDOFF — Ariel OS Beta 4

> **CAMBIO DE SCOPE DEL PROPIETARIO — 2026-11-20: DOMINIOS COMPARTIDOS PARA UNA PERSONA.** El sistema final Ariel OS es **personal y de un solo propietario**. Se elimina como requisito actual el aislamiento físico/administrativo por dominio (proyectos Supabase, bases, credenciales, almacenes o permisos por dominio). **Work, Office, Finance, Personal, Health y Therapy pueden coexistir y compartir contexto en una instancia**, con autoridad lógica distinta y sin convertir datos sensibles en hechos Work ni en comunicaciones/invoices por proximidad. El diseño **no impedirá un aislamiento futuro opcional**, pero no lo construirá ni lo pondrá como gate ahora. La puerta sintética `intake.pilot_route_domain` sigue siendo exclusivamente Work por limitación del piloto, **no por política del producto**; no se cambió el SQL, no se habilitaron datos reales ni se modificó Beta 3. El resto de los requisitos de ingreso privado, archivos, Identity y recuperación siguen en revisión. [Decisión canónica](SINGLE_OWNER_DOMAIN_SCOPE.md) y [contrato corregido](DOMAIN_PRIVACY_RECOVERY_CONTRACT.md). Esta instrucción prevalece sobre frases históricas debajo que reclaman almacenes aislados obligatorios.

> **PRIVACIDAD POR DOMINIO + RECUPERACIÓN DURABLE DEL PILOTO — 2026-11-20 UTC:** [PR #30](https://github.com/Seyllc/ariel-os-beta4/pull/30), [CI F0–F5 + intake + privacidad/recuperación PG17 PASS](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44759908535). Migraciones instaladas **solo en Supabase Beta 4**: `20261120150031_beta4_synthetic_domain_privacy_work_only_gate`, `20261120150045_beta4_synthetic_recovery_tickets_bounded_retries` y **hotfix auditado** `20261120150707_beta4_recovery_external_resolution_ledger_hotfix`. `intake.pilot_route_domain` acepta exclusivamente segmentos explícitos sintéticos Work (`synthetic_work_only`); **Office, Finance, Personal, Health, Therapy o mensajes mixtos no se almacenan en Foundation/Work** por esa entrada: prueba alojada de tres negaciones = 0 eventos guardados, y un Work ficticio sí produjo un source. No equivale a separación de datos productiva: las otras RPC administrativas y los almacenes sensibles todavía requieren permisos y aislamiento real. Recuperación: `intake.pilot_recovery_ticket` y `intake.pilot_recovery_attempt` con bitácora inmutable, `intake.pilot_recovery_discover` / `intake.pilot_recovery_run(limit,event_id)` **manual y acotado (máx. 3 intentos)**; 22023/23505 → REVIEW_REQUIRED sin reintento; transitorios como 40001 → retry probado en CI con 1 pendiente y sin duplicado. Escenario alojado Identity faltante (`3f39f7b6-63eb-49af-bfab-d0fa1d64224c`) pasó WAITING_IDENTITY→DONE cuando se registró la unidad por el trigger F3 previo; el nuevo reconciliador **reconoció ejecución externa sin ejecutarla otra vez** y dejó 1 registro `EXTERNALLY_RESOLVED` intento 0. Se detectó y corrigió una ambigüedad SQL en la bitácora mediante hotfix y regresión adicional (no se reescribió historial). **14 migraciones, 23/23 eventos sintéticos, 10 tickets (1 RECOVERED, 5 REVIEW_REQUIRED, 4 WAITING_DEPENDENCY)**. [Contrato canónico](DOMAIN_PRIVACY_RECOVERY_CONTRACT.md), [evidencia](https://github.com/Seyllc/ariel-os-beta4/blob/main/docs/beta4/evidence/2026-11-20-domain-privacy-and-recovery-hosted.md). **NO GO datos reales; no hay scheduler de reintentos, autenticación de owner por dominio ni almacenamiento aislado productivo.** No requiere identificación individual de agente. Beta 3 intacto.

> **CAPTURA PRIVADA CON RECIBOS Y MANIFIESTOS DE ARCHIVOS — 2026-11-20 UTC:** [PR #29](https://github.com/Seyllc/ariel-os-beta4/pull/29), [suite completa F0–F5 + P0 + intake PG17 PASS](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44753354089). Migración **`20261120142651_beta4_private_synthetic_intake_storage_receipts`** instalada y verificada **solo en Supabase Beta 4**. Nuevo esquema privado `intake`, bucket Storage **`beta4-private-intake-stage`** (`public=false`, 10 MiB, MIME limitado), sin políticas de acceso de cliente y **sin archivos subidos**. `intake.pilot_capture_with_manifest` captura transcripción/texto explícitamente ficticio con referencia de manifiesto inmutable, verifica lectura de Foundation tras persistir y devuelve `RECEIVED/DUPLICATE` por separado de `FILES_NOT_UPLOADED`. `intake.pilot_receipt` / `intake.pilot_manifest_status` exponen estado actual y ubicación esperada del archivo; presencia de objeto = `OBJECT_PRESENT_UNVERIFIED`, **no verificación de bytes ni checksum**. Prueba alojada: evento `a4027dc5-e5cf-499e-9b40-947d268b03d9`, captura `RECEIVED`, 1 archivo esperado **sin subir**, cero Work claims; replay `DUPLICATE` mismo ID. Estado total en Beta 4: **21/21 eventos sintéticos, 11 migraciones, 0 objetos en bucket privado**. Funciones y esquema cerrados a roles públicos; asesor RLS solo INFO. [Evidencia](https://github.com/Seyllc/ariel-os-beta4/blob/main/docs/beta4/evidence/2026-11-20-private-intake-file-receipts-hosted.md). **Esto NO es un listener de todas las conversaciones de ChatGPT ni un upload real; no se habilitan datos reales** hasta adaptar un canal autorizado, verificación de archivos, privacidad y continuidad. Beta 3 intacto; Work y Office conservan sus fronteras; identificación individual de agentes no es un requisito.

> **PRIMER TRAMO DE INGESTA CONVERSACIONAL + IDENTITY CONTROLADA — 2026-11-20 UTC:** [PR #28](https://github.com/Seyllc/ariel-os-beta4/pull/28), [CI PG17 F0–F5 + P0 + intake PASS](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44728778829). Migración **`20261120113608_beta4_controlled_conversation_identity_synthetic`** instalada y verificada **solo en Supabase Beta 4**. Nuevo contrato **privado y sintético** `foundation.pilot_capture_conversation(source_ref,raw_text,input_mode,attachment_refs)`: captura texto o transcripción aportada con referencias ficticias de imagen `synthetic://`, devuelve RECEIVED/DUPLICATE, preserva fuente F0 antes de resolver Identity o Work; no recibe fotos/audio reales ni está conectado automáticamente a todos los mensajes de ChatGPT. Nuevo historial inmutable `identity.pilot_scope_review` y funciones `identity.pilot_scope_assess` / `identity.pilot_scope_latest`: evaluación contextual sin crear identidades, versiones para UNKNOWN_UNIT → AMBIGUOUS_UNIT → UNKNOWN_EQUIPMENT → RESOLVED, todos probados en Supabase con sitio/edificio/unidad/equipo ficticios. Interpretación estructurada separada y posterior creó **1 claim Work + 1 pendiente** (sin inventarlos desde Identity), y la captura/evaluación repetida devolvió DUPLICATE. **20/20 eventos en proyecto siguen siendo sintéticos; 10 migraciones.** Se usó un UUID de transporte de pruebas para el parámetro heredado `verified_agent_id`, sin representar autenticación de agentes. Seguridad: funciones privadas sin EXECUTE para anon/authenticated/service_role, RLS forzada; advisor solo `INFO rls_enabled_no_policy` por tablas deliberadamente privadas. [Evidencia y límites](https://github.com/Seyllc/ariel-os-beta4/blob/main/docs/beta4/evidence/2026-11-20-controlled-conversation-identity-hosted.md). **NO GO para datos reales**: todavía faltan canal de ingesta real desde conversación, almacenamiento seguro de fotos, Identity canónica y privacidad; Beta 3 y Office intactos.

> **DECISIÓN DE DOMINIO — OFFICE (2026-11-20):** Por instrucción expresa del propietario, **Admin/Administración pasa a llamarse Office**. **Facturación, invoices, cotizaciones, emisión y administración documental pertenecen a Office, no a Work.** Work registra la reparación y los insumos/tiempos operativos; Finance registra y concilia pagos reales; Office puede gestionar el seguimiento de facturas pendientes de pago sin inventar transacciones. El nombre Admin solo queda como alias histórico en documentos antiguos, **no es un dominio paralelo**. [Contrato canónico Office](OFFICE_DOMAIN.md). Supabase Beta 4 aún no tiene esquema Office/Admin, por lo que **no se hizo cambio de SQL, tablas ni datos**, y Beta 3 permanece intacto.

> **P0 F4/F5 ENDURECIDO Y VERIFICADO — 2026-11-20 UTC:** [PR #26](https://github.com/Seyllc/ariel-os-beta4/pull/26), [CI PG17 F0–F5 + negativas PASS](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44722502012). Migración **`20261120105059_beta4_p0_f4_f5_scope_and_semantic_receipts`** desplegada **solo en Supabase Beta 4**. **F4:** `work.pilot_resolve_pending` ya exige coincidencia normalizada de sitio, unidad y equipo entre la interpretación original y el evento de cierre; falta de sitio/unidad bloquea el cierre, no crea identidad; tres intentos ficticios desde otra propiedad/unidad/equipo terminaron `REJECTED / SQLSTATE 22023` sin cerrar la tarea. Cierre correcto desde mismo alcance → `APPLIED`; reintento → `DUPLICATE`. **F5:** nueva consulta privada `work.pilot_operational_receipts(event_id,limit)`, una fila por versión, distingue `technical_state` de `domain_status`: evento de corrección sintético rechazado aparece `DONE` técnico **y** `REJECTED` semántico con razón `23505`; ningún dato original reescrito. Estado final alojado: **19/19 eventos sintéticos, 4 pendientes, 2 cerrados, 3 rechazos de cierre intencionales y 1 rechazo histórico F5**. **Estos dos P0 quedan mitigados en el piloto sintético**, NO resuelven el NO GO para datos reales (falta ruta real de captura/procesamiento e Identity canónica/privacidad, entre otros). [Informe detallado](https://github.com/Seyllc/ariel-os-beta4/blob/main/docs/beta4/evidence/2026-11-20-p0-f4-f5-hardening-hosted.md). Beta 3 intacto; identificación individual de agentes no es requisito.

> **AUDITORÍA F0–F5 — NO GO PARA DATOS REALES (2026-11-20 UTC):** F0–F5 está integrado en `main`, migrado a **Supabase Beta 4** y probado en PG17, pero la auditoría de solo lectura detectó bloqueos antes de usar datos reales: **(1)** no existe ruta end-to-end normal de ingestión/procesamiento real: F2–F5 siguen siendo piloto sintético; **(2)** `event_processing.DONE` puede coexistir con una revisión de Work rechazada (`pilot_claim_review_failure`), por lo que no equivale a aplicación de dominio; **(3)** `work.pilot_resolve_pending` no comprueba que la evidencia de cierre tenga el mismo site/unit/equipment del pendiente y puede cerrar un UUID erróneo de otra ubicación; **(4)** el repositorio GitHub es **público** y nunca debe recibir datos reales en PR, CI o documentos. Brechas P1: doble consulta histórica vs vigente, pendientes repetidos entre eventos, corrección de Identity, recuperación de fallos, CI post-merge inexistente, paginación limitada a 200 y automatización conversacional sin prueba completa. Supabase Beta 4: **14/14 eventos sintéticos**, 8 migraciones, integridad referencial comprobada y 11 tablas privadas con FORCE RLS; ningún privilegio público sobre las funciones críticas probadas. Prohibido pasar a producción/real cambiando únicamente un flag `synthetic`. **La identidad individual de agentes NO es requisito**, por decisión del propietario; la autorización de acceso a datos privados sí. [Informe y evidencia detallados](https://github.com/Seyllc/ariel-os-beta4/blob/main/docs/beta4/evidence/2026-11-20-f0-f5-real-data-readiness-audit.md). Esta auditoría no modificó Supabase ni Beta 3.

> **F5 CORRECCIONES Y CONTRADICCIONES VERIFICADAS — 2026-11-20 UTC:** [PR #24](https://github.com/Seyllc/ariel-os-beta4/pull/24) implementa un contrato universal para correcciones explícitas y contradicciones sobre afirmaciones de Work **sintéticas y ya asociadas a identidades registradas**, con nuevas evidencias inmutables. Migración `20261120091713_beta4_f5_claim_corrections_disputes_pilot` instalada y verificada en Supabase Beta 4; [suite completa F0–F5 PG17 PASS](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44709261235). Funciones canónicas del piloto: `work.pilot_current_claims(site,unit,equipment)`, `work.pilot_claim_review_history(claim_id)`, `work.pilot_apply_claim_review(interpretation_id)`, `work.pilot_reconcile_claim_reviews(limit)`. El nuevo evento de corrección adjunta `interpretation.claim_review` con `target_claim_id`, `kind=CORRECTION`, `reason` y `expected_current_review_id` si existe corrección previa. La **corrección altera solo la proyección de consulta**, nunca las afirmaciones/eventos originales; una **contradicción** añade estado `DISPUTED` pero no sustituye por recencia el valor vigente. Prueba alojada con el evento original de Claude (100% ficticio) de Faro Azul: `replace_filter` → corrección explícita `clean_filter` (estado CORRECTED) → segundo reporte contradictorio (estado **DISPUTED**, valor vigente `clean_filter` sin selección arbitraria). Intento obsoleto genera diagnóstico esperado `23505`, sin sobreescritura ni pérdida del evento. [Evidencia alojada](https://github.com/Seyllc/ariel-os-beta4/blob/feat/f5-claim-corrections-20261120/docs/beta4/evidence/2026-11-20-f5-hosted-claim-reviews.md). **NO** se asume un trabajo real ni se corrigen identidades canónicas mal asignadas; no hay identificación obligatoria de agentes ni nuevos datos de Beta 3. Una auditoría integral F0–F5 todavía es pertinente antes de usar datos reales.

> **INTEGRACIÓN GITHUB F0–F4 COMPLETADA — 2026-11-20:** [PR #21](https://github.com/Seyllc/ariel-os-beta4/pull/21) quedó fusionada en **main**, merge commit `557136331f1e7291078f835a85e94933eda19bec`. Se incluyó la cadena sintética F0–F4 y la suite completa PG17 pasó en el HEAD final antes de la fusión: [run #44685908225](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44685908225). Migraciones pilot de Beta 4 alojado fueron verificadas separadamente; integrar código en `main` NO despliega SQL automáticamente y NO toca Beta 3. Los experimentos opcionales de identificación/autorización de agentes son archivos de laboratorio, **NO requisito funcional** por decisión del propietario. Historial de decisiones y pruebas anteriores permanece abajo; las descripciones históricas que dicen “sin merge” reflejan el estado anterior a la PR #21, no el actual. Prioridad siguiente: auditoría integral de estado integrado; NO considerar F5 desplegado.

> **F4 PENDIENTES OPERATIVOS VERIFICADO — 2026-11-20 UTC:** [PR #20](https://github.com/Seyllc/ariel-os-beta4/pull/20) implementó pendientes `work.pilot_pending` y cierre por evidencia separada `work.pilot_pending_closure`, ambos inmutables y con referencia al evento y versión de interpretación. Migración `beta4_f4_pending_followups_synthetic_pilot` **instalada en Supabase Beta 4**, [CI PG17 F0–F4 PASS](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44685492697). Interpretaciones F3 anteriores reconciliadas: 3 pendientes distintos, sin duplicar versiones del mismo evento; uno originado por la interpretación real (autodeclarada) de Claude `a087126c-0062-4de8-a193-a6b88df32cb2`, pendiente `2c12d755-6eb6-4e78-b626-af2d4c44a2d6` (`verify_airflow`, sitio ficticio Faro Azul) pasó de OPEN a RESOLVED automáticamente mediante un **segundo evento sintético** `009f98b8-bfac-4b09-a81a-f5b9a05805c0` con interpretación `1982ad84-8668-47c7-a01e-b37b1556e925` y cierre `81e982c4-7856-4031-93ac-a9a0b445fd7a`. Repetir cierre devuelve `DUPLICATE`, historial de ambos eventos intacto. Estado alojado al comprobar: **3 pendientes, 1 RESOLVED, 2 OPEN, 0 errores**. **La deduplicación es por (evento de origen, clave del pendiente), NO entre eventos distintos**: no asumir que reparaciones distintas son idénticas. El cierre es evidencia **reportada sintética**, no ejecución física real. [Evidencia completa](https://github.com/Seyllc/ariel-os-beta4/blob/feat/f4-pending-followups-20261120/docs/beta4/evidence/2026-11-20-f4-hosted-pending-followups.md). No identificadores de agentes requeridos; Beta 3 intacto, PR #20 draft/unmerged, solo datos sintéticos.

> **DECISIÓN OPERATIVA — IDENTIDAD INDIVIDUAL DE AGENTES NO ES REQUISITO (2026-11-19):** El propietario indicó expresamente: «No me importa que los agentes no se identifiquen». Para el piloto y el siguiente desarrollo funcional de Beta 4, **no exigir identificación individual ni verificación de proveedor de IA como condición de captura, interpretación, aplicación o consulta**. Priorizar el funcionamiento multiagente, captura sin pérdida, recuperación, pendientes y correcciones. Conservar, si ya existe, metadato técnico o etiqueta declarada sin convertirlo en una tarea prioritaria ni bloquear el flujo por ello. Esto **no** cambia el alcance de acceso a Supabase ni autoriza divulgar datos: acceso a la base sigue dependiendo de las conexiones concedidas por el propietario. No confundir la identidad de cada agente con las identidades reales de propiedades, unidades, equipos o personas. No reabrir esta decisión ni repetir advertencias sobre identidad individual de agentes salvo que sea indispensable para una operación concreta.

> **F3 VERSIONED → WORK HOSTED VERIFIED — 2026-11-19 Central / 2026-11-20 UTC:** [PR #19](https://github.com/Seyllc/ariel-os-beta4/pull/19) and migration `20261120041919_beta4_f3_apply_versioned_interpretations_work` installed on **Supabase Beta 4 only**. [CI full PG17 PASS](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44673514089). The real, previously persisted Claude-reported interpretation `a087126c-0062-4de8-a193-a6b88df32cb2` for synthetic source `6a291ad4-9d47-4ecf-aaa8-ae18fc01ac92` was reconciled, then linked to explicitly registered fictitious site/unit/equipment; trigger retried `WAITING_IDENTITY` to technical **DONE**, producing **one** immutable Work claim `45705a83-7f98-4a3e-9547-280d209e7c4e` with **exact** `source_interpretation_id` FK. `work.pilot_history` recovered the original text. Another fresh synthetic versioned interpretation applied Work automatically on INSERT (without a second Work call); exact retry returned DUPLICATE, subsequent revision v2 retained as evidence without rewriting applied v1. No identity was created implicitly. Category not provided by Claude stays `uncategorized`; `verify_airflow` remains in Foundation interpretation and Work summary, **not** a new native Work task. **Technical DONE ≠ production semantic APPLIED; provider agent identity remains UNVERIFIED.** [Hosted evidence](https://github.com/Seyllc/ariel-os-beta4/blob/feat/f3-apply-versioned-to-work-20261119/docs/beta4/evidence/2026-11-19-f3-versioned-work-hosted.md). Beta 3 unchanged, only synthetic records, PR #19 draft/unmerged.

> **F3 REAL CLAUDE WRITE VERIFIED — 2026-11-19 Central / 2026-11-20 UTC:** Claude's write to Beta 4 was independently retrieved by ChatGPT via the Supabase plugin. Source event `6a291ad4-9d47-4ecf-aaa8-ae18fc01ac92`, interpretation `a087126c-0062-4de8-a193-a6b88df32cb2`, `version=1`, `submission_ref=claude-f3-faroazul-interpretacion-v1`, `reported_agent=Claude (autodeclarado)`, `server_role_observed=postgres`, `agent_identity_verified=false`. Exactly one interpretation; Foundation source unchanged; `WAITING_INTERPRETATION` unchanged; Work claims=0. Thus **functional cross-agent write/read PASS**, **actor authentication NOT VERIFIED** and **semantic application to Work NOT RUN**. [Detailed evidence](https://github.com/Seyllc/ariel-os-beta4/blob/feat/f3-provider-neutral-interpretation-20261119/docs/beta4/evidence/2026-11-19-f3-real-claude-write-verified.md). Feature PR #18 remains draft; no merge or Beta 3 changes.

> **F3 CONTRATO DE INTERPRETACIÓN INSTALADO — 2026-11-19 Central / 2026-11-20 UTC:** Lectura cruzada real **Claude → Supabase Beta 4** corroborada por el código privado del evento `6a291ad4-9d47-4ecf-aaa8-ae18fc01ac92`. [PR #18](https://github.com/Seyllc/ariel-os-beta4/pull/18) añade `foundation.pilot_interpretation` inmutable y las RPC privadas `pilot_submit_interpretation` / `pilot_interpretation_history`. [CI PG17 PASS](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44670302806), migración alojada `20261120035026_beta4_f3_provider_neutral_interpretation_pilot` aplicada a Beta 4. Prueba alojada **con dos agentes simulados**: versión 1 `RECORDED`, replay `DUPLICATE`, versión 2 `RECORDED`; consulta independiente recupera ambas, sin modificar el evento original ni Work ni `WAITING_INTERPRETATION`. `reported_agent` es autodeclarado, `server_role_observed=postgres`, `agent_identity_verified=false`: no implica identidad autenticada. **ESCRITURA REAL DESDE CLAUDE AÚN PENDIENTE.** Instrucciones exactas de escritura en [F3_CROSS_AGENT_WRITE_HANDOFF.md](F3_CROSS_AGENT_WRITE_HANDOFF.md) en esta **rama de diseño** (no en `main`). Beta 3 intacto; sin datos reales ni merge.

> **F3 — REQUISITO MULTIAGENTE EXPLÍCITO DEL PROPIETARIO (2026-11-19):** **No diseñar F3 como una funcionalidad exclusiva de ChatGPT.** El núcleo de Foundation/Identity/Work y el contrato de ingreso/interpretación/consulta deben ser **independientes del proveedor de agente**: ChatGPT, Claude, Codex y cualquier agente integrado son clientes intercambiables. Cada cliente puede necesitar un adaptador de transporte distinto; lo único comprobado hoy es el **plugin de Supabase desde ChatGPT**, sin MCP personalizado. Un agente debe poder capturar un evento; otro debe poder recuperar el original, aportar interpretación nueva vinculada al `event_id` sin modificar el payload inmutable; otro puede consultar resultados autorizados. Mantener procedencia por agente y deduplicación de efectos. **F3 no está implementado ni probado entre agentes todavía**; la autenticación real por agente sigue pendiente. Ver [objetivo E2E](E2E_SUPABASE_TARGET.md). Esta instrucción es el requisito prioritario del siguiente bloque, sin cambios de SQL/despliegue en esta actualización.

> **F2 RETRY + INCIDENT VERIFIED — 2026-11-19 Central / 2026-11-20 UTC:** [PR #17](https://github.com/Seyllc/ariel-os-beta4/pull/17) implements **only** (1) automatic, scoped, bounded `WAITING_IDENTITY` retry (max 25) after `identity.pilot_entity` INSERT / `pilot_register`, with per-event failure isolation and **no** `WAITING_INTERPRETATION` retries; (2) persistent `foundation.event_processing.incident_reason` JSONB (`sqlstate` + diagnostic message max 500 characters, no raw event copy), cleared on `DONE`. Isolated PG17 CI [PASS](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44651361194); **hosted Beta 4 migration `20261120010943_beta4_f2_identity_retry_incident_reason` applied**. Existing pending `DEMO-999Z` event retried automatically to `DONE` on unit registration, direct INSERT into Identity likewise; `WAITING_INTERPRETATION` untouched. Hosted malformed event retained `INCIDENT` with `{"sqlstate":"22023","message":"Invalid interpretation"}`; rollback-only probe verified automatic reason cleanup on DONE. [Full evidence](https://github.com/Seyllc/ariel-os-beta4/blob/feat/f2-identity-retry-incident-20261119/docs/beta4/evidence/2026-11-19-f2-identity-retry-incident.md). **Beta 3 unchanged, no real data or PR merge.**

> **F2 VERIFIED — 2026-11-19 local / 2026-11-20 UTC, after F1:** Automatic synthetic dispatch was deployed on **Supabase Beta 4** as migration `20261120004713_beta4_f2_automatic_synthetic_queue`. [PR #16](https://github.com/Seyllc/ariel-os-beta4/pull/16) and [hosted evidence](https://github.com/Seyllc/ariel-os-beta4/blob/feat/f2-pilot-auto-queue-20261119/docs/beta4/evidence/2026-11-19-f2-hosted-auto-queue.md) document the PG17 CI PASS and real hosted result. Via the existing ChatGPT Supabase plugin, one structured synthetic event `RECEIVED` was processed by the PostgreSQL insert trigger to `DONE` and an equipment-linked Work claim **without a separate manual interpretation call**; duplicate replay did not create a second claim. Free text with no `pilot_work` is `WAITING_INTERPRETATION`; an unknown unit is `WAITING_IDENTITY`. A batch reconciled both previous F0/F1 events. **IMPORTANT:** this is automatic **structured** interpretation/dispatch, not autonomous AI comprehension of raw speech or photos, no full worker/semantic APPLIED. Final hosted: 5 raw events, 3 Work pilot claims, 3 DONE, 1 WAITING_INTERPRETATION, 1 WAITING_IDENTITY; only synthetic records. Beta 3 untouched; PR #16 draft/unmerged.

> **UPDATE F1 VERIFIED — 2026-11-19, AFTER F0:** Hosted Supabase Beta 4 migration `20261119234950_beta4_f1_identity_work_synthetic_pilot` succeeded. [PR #15](https://github.com/Seyllc/ariel-os-beta4/pull/15) holds the SQL and PG17 CI, [hosted evidence](https://github.com/Seyllc/ariel-os-beta4/blob/feat/f1-identity-work-synthetic-20261119/docs/beta4/evidence/2026-11-19-f1-hosted-identity-work.md) confirms **capture → manual interpretation → scoped identity/equipment link → history lookup** via the existing ChatGPT Supabase plugin. Same unit label under two synthetic sites is `AMBIGUOUS` without site, scoped `RESOLVED`; no cross-site attribution. Repeated Work interpretation = `DUPLICATE`; unresolved F0 event is preserved. **This is a synthetic pilot, not automated NLP/worker, semantic APPLIED, production Identity/Work or cross-agent authorization.** Foundation technical queue remains `QUEUED`. All other “not deployed” historical notes below describe earlier states. Beta 3 untouched, PR #15 draft/unmerged.

> **ACTUALIZACIÓN OPERATIVA VERIFICADA — 2026-11-19, posterior al diseño:** F0 Foundation **YA ESTÁ INSTALADO** en el Supabase dedicado Beta 4 mediante la migración `20261119225009_beta4_f0_foundation_capture_pilot` (fuente `experiments/f0/foundation.sql`). Conexión **ChatGPT → plugin Supabase existente**, sin MCP personalizado. Prueba sintética alojada **PASS**: captura `RECEIVED`, lectura posterior del UUID `0170cbb1-ff53-4261-8a5c-948dd43fb718`, cola `QUEUED` con auditoría, replay `DUPLICATE` sin duplicación. **NO** instalados autorización de agentes, Identity, Work, Storage, worker ni interacción P1. Fuente de evidencia: [piloto alojado](https://github.com/Seyllc/ariel-os-beta4/blob/feat/f0-agent-authorization-20261119/docs/beta4/evidence/2026-11-19-f0-hosted-supabase-pilot.md). Las menciones históricas a «sin despliegue» describen el estado **anterior** a este piloto. Solo datos sintéticos, Beta 3 intacto; PR pendientes sin fusionar.

**Actualizado 2026-11-19. Estado:** priorización E2E / P1 documentada en rama `design/e2e-mvp-supabase-20261119`, pendiente revisión; no aplicada en `main`. Fuente: PDF de 15 páginas *Ariel OS Beta 4 — Diseño base en Supabase (desde cero)* proporcionado por el propietario. Documento objetivo: [E2E_SUPABASE_TARGET](E2E_SUPABASE_TARGET.md). CORE y B4-D01–D13 siguen siendo autoridad; **P-E2E-01–04 tienen elecciones de diseño aprobadas** (proyecto dedicado; datos B; persistencia B; autenticación C; reescritura B). Los mecanismos técnicos y permisos operativos posteriores siguen pendientes.

## 1. Qué quedó hecho y verificado

- [VERIFIED — GitHub] PR #10 fusionada en `main` (SHA `c9d162a3e1eb63e0a8d4f8ee7910722850d9ed50`), integra Foundation + Identity 3A y cambio B4-D13. Las pruebas históricas **28 escenarios, 23 PASS / 5 PARTIAL** corresponden únicamente a `ef1afb8`, anterior a B4-D13.
- [VERIFIED — GitHub] PR #11 `impl/tramo-3ab-event-lifecycle-20261117` sigue abierta en **DRAFT** sin merge. Incluye SQL 004–006, borrador 3AB con Work fixture, recepción, estado, confirmación, reintentos e incidentes; **sin ejecutar**.
- [VERIFIED — inspección read-only 19-nov-2026] La cuenta Supabase accesible muestra un proyecto `SSPM OS`, sin ramas Supabase. Tiene runtime Beta 2/Beta 3 y documentación de arquitectura Beta 4; no se localizó despliegue autónomo de Beta 4. Ningún cambio hecho a Supabase ni Beta 3.
- [VERIFIED — diseño] Se preparó la [propuesta P1 / E2E Supabase](E2E_SUPABASE_TARGET.md) y se actualizaron GOALS, ARCHITECTURE, ROADMAP, DECISIONS, SOURCES y README. **Posteriormente** el propietario autorizó la creación del proyecto dedicado y dio `🟢` para iniciar F0. [PR #13](https://github.com/Seyllc/ariel-os-beta4/pull/13) contiene el **primer prototipo Foundation desde cero**, pruebas sintéticas y CI. [Run 44581842950](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44581842950) completó **success** sobre SHA de código `1c3a2f7321ea6a849bbecf5339dc007927e8bc7a`; es **PASS acotado F0**, no P1 ni código desplegado.
- [DECIDED / DESIGN SOURCE] Meta del propietario: Beta 4 E2E utilizable y más adelante archivo/retiro de Beta 3. **Aprobó explícitamente** destino Supabase propio, datos **B** (sintéticos hasta P1, luego piloto real limitado con nueva autorización), persistencia **B** (canon inmutable + estado técnico mutable y auditable), autenticación **C** (Supabase Auth propietario + gateway por agente + Foundation) y reutilización **B** (**reescritura íntegra desde cero de 3A/3AB**). El resto del diseño del PDF sigue sujeto a implementación y pruebas.

## 2. Qué quedó a medias

- [DECIDED — propietario, 2026-11-19] **ChatGPT → plugin Supabase existente** es el canal elegido de Beta 4. Se descarta MCP personalizado para este tramo. La evidencia actual se limita a consultas de metadatos mediante el plugin, no a una ingesta E2E ni prueba de aislamiento seguro de los agentes. Documentado también en E2E_SUPABASE_TARGET y en PR #14.
- [DECIDED / VERIFIED — P-E2E-01, 2026-11-19] El propietario eligió y **autorizó crear** proyecto Supabase propio para Beta 4. **CREADO / ACTIVE_HEALTHY:** `Ariel OS Beta 4` `lgobfwjdtdnbwcarnlil`, organización **Seyll**, región **Ohio `us-east-2`**, PG **17.12**, costo cotizado **$0/mes**. Beta 3 `SSPM OS` sigue en otro proyecto, sin modificaciones.
- [DECIDED — P-E2E-02 / datos B] Solo fixtures sintéticos hasta P1 aprobada; después piloto Work real **limitado y expresamente autorizado**. Alcance, datos y fecha del piloto permanecen sin permiso operativo; no hay importación de Beta 3.
- [DECIDED — P-E2E-03 / persistencia B, autenticación C] Canon append-only; cola/leases/proyecciones mutables **con transiciones durables inmutables**. Auth de propietario mediante Supabase Auth; agentes mediante gateway con credenciales individuales, capacidad vigente exigida por Foundation en cada operación. [OPEN] Contrato SQL/RLS/gateway/credenciales/worker y pruebas: service_role/secret puede omitir RLS; no confundir opción seleccionada con seguridad implementada.
- [DECIDED — P-E2E-04 / reutilización B] **Reescribir desde cero toda la implementación física 3A/3AB en nuevo proyecto Supabase**. No portar SQL 001–006, roles SCRAM, locks ni contrato del laboratorio por compatibilidad histórica. CORE, B4-D01–D13 y sus invariantes funcionales se conservan como requisitos; PR #10/11 y pruebas anteriores permanecen antecedentes; PR #11 sigue draft sin merge.
- [DOCUMENTARY] La PR #12 de diseño registra ahora las opciones aprobadas. Sigue pendiente autorización de merge y puede solaparse en documentos con la PR #11. Dado P-E2E-04=B, la PR #11 se conserva como antecedente **sin fusionar automáticamente**. No usar force push ni sustituir historial.
- [NOT RUN] Suite histórica B4-D13 reejecutada y pruebas 3AB antiguas, T2C-16/17, T3AB-01–12, E2E/P1, canal ChatGPT Android, Supabase Auth/Data API, RLS real y gateway MCP. **F0 Foundation sintético sí PASS en PG17** por run 44581842950; autenticación real, MCP, Work, Identity y P1 siguen NOT RUN. 3B T2C-18/19 NOT RUN.
- [UNKNOWN] Registros de costes/provisión y posibilidad exacta de integrar ChatGPT Android con la futura entrada MCP hasta probar canal y cuenta; no asumir que el PDF acredita capacidad técnica.

## 3. Siguiente paso exacto

1. Mantener **P-E2E-01–04 [DECIDED]** (B/B/C/B). Proyecto Supabase Beta 4 **ya creado con autorización específica** en Seyll/us-east-2, costo cotizado $0/mes. **No repetir preguntas de organización/creación**. Próximo gate: seguridad y autenticación híbrida antes de exponer captura real, obtener aprobación separada antes de aplicar migraciones alojadas.
2. **Canal corregido por el propietario (19-nov-2026):** ChatGPT utilizará el plugin de Supabase ya conectado, **no MCP personalizado**. El plugin ha permitido consultas reales de solo lectura a los metadatos de Beta 4; no se ha validado una ingesta F1 con autorización por agente. En entorno sintético, estudiar cómo invocar operaciones seguras desde el plugin y cómo acreditar identidad/capacidad sin suponer que los permisos administrativos del conector son mínimos. Validar la experiencia en Android antes de afirmar P1; no construir un servidor MCP adicional.
3. **Continuar la implementación desde cero:** revisar PR #13 y [evidencia F0](https://github.com/Seyllc/ariel-os-beta4/blob/feat/f0-foundation-event-baseline-20261119/docs/beta4/evidence/2026-11-19-f0-foundation-pg17.md). Después construir autenticación híbrida (Auth propietario/gateway agentes/Foundation grants), probar revocación/concurrencia, preparar migración oficial con CLI y verificar en laboratorio; **ningún despliegue alojado por este PASS**. Mantener CORE/B4-D01–D13 como requisitos; no portar 3A/3AB antiguos.
4. Entregar F0–F4 por puertas: entorno reproducible, captura segura, Identity, Work mínimo, MCP + P1 con fixtures y diez preguntas. No empezar dominios fuera de P1.
5. **Solo después de P1 y nueva autorización**, inventariar y respaldar Beta 3 (DB + objetos Storage + funciones Edge + configuración/credenciales, sin guardar secretos en Git), verificar restauración y decidir piloto/cutover. No borrar, resetear ni limpiar el proyecto activo sin una autorización de destrucción separada.

**Reglas permanentes:** cero escritura de esta iniciativa a Beta 3/SSPM OS; proyecto Beta 4 dedicado **ya provisionado con consentimiento** y costo cotizado $0/mes. **No** se autorizan migraciones alojadas, deploy de funciones, datos reales, limpieza Beta 3 o merges sin aprobación independiente. Fixtures sintéticos hasta P1; conservar pruebas por SHA; no activar 3B.

``````

### ROADMAP previo (snapshot histórico íntegro)

``````markdown
# ROADMAP — Ariel OS Beta 4

> **CAMBIO DE ALCANCE [DECIDED — 2026-11-20]:** Ariel OS se desarrolla para **una persona y un entorno compartido**. Queda **fuera de los requisitos actuales** construir proyectos/bases/roles/conectores separados para Work, Office, Finance, Personal, Health o Therapy. Se conserva la responsabilidad lógica de cada dominio y la protección de datos frente a terceros; no contaminar facturas o trabajos con información personal/sensible por defecto. El aislamiento podrá añadirse **más adelante si hace falta**, sin bloquear la ingesta multidominio ni los próximos hitos. [Contrato actual](SINGLE_OWNER_DOMAIN_SCOPE.md). Las referencias antiguas a aislamiento son historia o a entornos de **prueba desechables** (que siguen siendo pertinentes), no un requisito de silos productivos. Ninguna autorización nueva para datos reales ni para modificar Beta 3 se deduce de este cambio.


**Actualización prioritaria 2026-11-19 — [OBJETIVO EN CURSO; ARQUITECTURA B/B/C/B DECIDED]:** el objetivo de producto es la **prueba P1 end-to-end** descrita en [E2E_SUPABASE_TARGET](E2E_SUPABASE_TARGET.md), no completar todos los dominios. Camino candidato F0 entorno aislado → F1 captura real desde Android → F2 Identity → F3 Work mínimo corregible → F4 MCP/prueba P1 → F5 piloto/corte **con nueva autorización**. La migración, borrado o reutilización de Supabase Beta 3 **no están autorizados**.

**Estado Git verificado:** 3A **integrada en main** vía PR #10, merge c9d162a3e1eb63e0a8d4f8ee7910722850d9ed50; B4-D13 **NOT RUN** (la suite antigua 23 PASS/5 PARTIAL solo acredita ef1afb8). 3AB SQL 004–006 publicado como borrador **PR #11 abierta y sin merge, NOT RUN**. No existe aún un pipeline E2E probado ni despliegue Beta 4 en Supabase. Las secciones inferiores de este roadmap describen **el historial de las etapas**, no reemplazan este estado actualizado.

**Decisiones [DECIDED — P-E2E-01–04, 2026-11-19]:** proyecto Supabase propio **ya creado** (`lgobfwjdtdnbwcarnlil`, Seyll / Ohio `us-east-2`, PG17.12, cotización $0/mes tras autorización expresa); datos **B** (sintéticos hasta P1 y piloto Work limitado con nueva autorización); persistencia **B** (canon inmutable, técnico mutable/auditable); autenticación **C** (Auth propietario + gateway por agente + Foundation); implementación **B** (reescribir desde cero 3A/3AB, sin portar SQL 001–006). **F0 iniciado:** PR #13 con prototipo Foundation y pruebas sintéticas PG17; [run 44581842950](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44581842950) **PASS** sobre SHA `1c3a2f7321ea6a849bbecf5339dc007927e8bc7a`. P1, despliegue de SQL, gateway y datos reales siguen sin ejecutar/autorizar.


Estado general al 2026-11-17: **3A M1–M4 implementados y probados en entorno sintético local; revisión/merge pendientes en PR #10.** [Resultados](evidence/2026-11-17-tramo3a-results.md). 3AB/3B no iniciados ni autorizados; no consultar Beta 3.

## Tramo 1 — Bootstrap y continuidad (INTEGRADO EN MAIN)

**Objetivo:** crear/verificar repositorio privado, validar acceso de lectura a fuentes y persistir contexto mínimo.

**Verificado por Codex al 2026-11-11:** repo privado, base `main=583d80636c738e3963027793ca213391911cc9bc`, rama nueva `docs/tramo-1-codex-20261111` con push inicial confirmado. CORE v1.0 rige **todo Ariel OS**. Probe → bootstrap → cuatro políticas recuperados con transacciones de solo lectura; decisiones y arquitectura consultadas progresivamente; siete esquemas inspeccionados por metadatos. Fuentes en [SOURCES](SOURCES.md) y [consultas reproducibles](evidence/2026-11-11-tramo1.md); discrepancias C01–C06 en [DECISIONS](DECISIONS.md#contraste-de-fuentes-en-tramo-1-2026-11-11).

**Cierre e integración verificados:** fuentes/políticas y checkpoint `38bf89e6d34a7c3ea5506b97c8ff31230fbad418` preservados. La [PR #1](https://github.com/Seyllc/ariel-os-beta4/pull/1), incluido el ajuste de continuidad del README en `729c016e46a0dbb896b47885737518c26d6ff682`, está fusionada mediante `c7ec9c2cfa04da4e04f30ab343ac7191bd011147`. Git remoto y GitHub confirman el merge; su integración ya no está pendiente. En aquel momento la autorización abarcaba únicamente 2A; el propietario autorizó después 2B solo en lectura (2026-11-14).

**Cierre:** repo privado con commit remoto verificado; políticas resumidas y clasificadas en SOURCES; conflictos visibles; HANDOFF actualizado; cero escrituras en Beta 3. **No implementar SQL.**

## Tramo 2 — Contratos y límites + diagnóstico de ingesta

**Objetivo:** identificar autoridades de datos, dependencias de módulos y causas verificadas de eventos pendientes en Beta 3.

Tareas: arquitectura y contratos de Foundation/Identity/Runtime, **incluidos `FR-ROUTE` y `FR-RETRIEVAL` con pruebas de clasificación multidominio, contexto histórico, procedencia y aislamiento**; leer decisiones necesarias; inspección read-only de esquemas `identity`, `work`, `projects`, `relations`, `communication`, `system_b2`, `admin`; investigar agregados por estado, clasificaciones, fallas de identidad y workers en `system_b2.ingestion_inbox`; identificar causas probadas vs hipótesis; especificar máquinas de estados, confirmaciones e identidad; proponer plazos de liveness y pruebas.

**Cierre:** crear `GOALS.md` y `ARCHITECTURE.md`; **actualizar `DECISIONS.md` existente preservando decisiones aprobadas**; diagnóstico read-only de ingesta con fuentes y conflictos; contratos propuestos de router, retrieval, autoridades y estado técnico de incidentes; pruebas diseñadas (no implementadas) y commit/push a rama para revisión. Si sobrepasa contexto, dividir Tramo 2 en subtramos sin saltar el handoff.

### Tramo 2A — Autoridades, identidad y límites del Runtime

**Estado al 2026-11-14:** **entrega documental INTEGRADA EN MAIN; principios P-2A-01–03 APROBADOS; detalles técnicos pendientes**. Rama histórica `design/tramo-2a-authority-identity` desde `c7ec9c2cfa04da4e04f30ab343ac7191bd011147`. Checkpoint `6ec5626f14676dd30828d5fc067ea0b6792d21e0` y [PR #3](https://github.com/Seyllc/ariel-os-beta4/pull/3) fusionada en `d131ca6f36efc1c7518d51487a87cee32cc9cebf`. La PR #2 se cerró como redundante tras integrar su contenido en PR #3.

- [DECIDED] Autorización explícita del propietario limitada a 2A. Matriz de autoridades y fronteras de Foundation/Identity/Runtime; C02 por contrato y procedencia, C04 solo separación de autoridades, C06 conforme a CORE/B4-D10.
- [PROPOSED] Entregables: [GOALS](GOALS.md) con G-2A-01–06 y [ARCHITECTURE](ARCHITECTURE.md) con dos matrices complementarias, cinco contratos FND/ID/RUN/DOM/REL, invariantes, 19 escenarios sintéticos y pendientes P-2A-01–06.
- [UNKNOWN] Escenarios funcionales **NO EJECUTADOS**. La calidad documental puede verificarse; no acredita implementación, seguridad efectiva ni cierre de todo Tramo 2.
- [DECIDED] No investigar causas de ingesta (2B), diseñar mecanismos detallados de identidad (2C) o modelo de relaciones (2E) en esta unidad. No SQL, migraciones ni Runtime.

**Cierre de 2A:** alcance cubierto, decisiones previas preservadas, fuentes/continuidad actualizadas, revisión documental y PR #3 fusionada. El propietario aceptó los principios de P-2A-01–03 y de conservación de ingesta autorizada; las propuestas mecánicas y las pruebas funcionales siguen pendientes. La rama integra la política de checkpoints de PR #2.

[VERIFIED] G-2A-01–06 revisados documentalmente: matrices, cinco contratos y 19 escenarios con trazabilidad; validaciones de estructura, enlaces, preservación y diff ejecutadas. Se satisface la entrega documental de 2A, no la conformidad funcional ni el cierre completo de Tramo 2.

**Unidad posterior 2B cerrada documentalmente con aprobación del propietario (2026-11-14):** diagnóstico read-only completado en el alcance acordado, sin reprocesar legado ni alterar Beta 3. No se autoriza automáticamente otra subdivisión ni implementación.

### Tramo 2B — Diagnóstico de ingesta (CERRADO DOCUMENTALMENTE E INTEGRADO EN MAIN)

**Estado al 2026-11-14:** diagnóstico cerrado por decisión del propietario dentro del alcance reducido e integrado mediante [PR #4](https://github.com/Seyllc/ariel-os-beta4/pull/4), merge `b39f21874dc8d580ac5138baf5f1dba70d0c781e`. Sin mutaciones a Beta 3. **No equivale a certificar el Runtime histórico ni a superar pruebas funcionales**. Fuentes y SQL en [evidencia 2B](evidence/2026-11-14-tramo2b-initial-ingestion-diagnostic.md).

- [VERIFIED] Fotografía de 354 eventos en el inbox: 173 `needs_interpretation`, 96 `received`, 77 `processed`, 8 `dead_letter`. Los 269 en recepción/interpretación tienen `auto_materialize=false`, cero intentos. [REPORTED] El propietario aclara que el legado de más de 200 eventos es anterior a un parche tras el cual el procesamiento nuevo funciona correctamente; no se ha realizado rollback. **No clasificar la cola histórica como falla actual.**
- [VERIFIED] Ocho `dead_letter` suman cinco o más intentos y hay doce registros de fallo histórico con estado actual `processed`. No inferir éxito semántico de materialización técnica.
- [VERIFIED] Scheduler `ariel-os-ingestion-worker` activo cada 10 segundos, 8,619 ejecuciones exitosas en 24 h; no implica materialización de las entradas retenidas.
- [VERIFIED] Señal reciente: desde 6-nov hay 23 eventos nuevos observados (21 Work `needs_interpretation` sin materialización automática, 1 Projects `processed`, 1 Personal `observer-sensitive-ingest-v2` `processed`); los dos últimos registran materialización técnica. La muestra no identifica el parche y `processed` no equivale a `APPLIED`.
- [UNKNOWN] Fecha/versión exacta del parche, correspondencia técnica-semántica C04 y validez de las retenciones Work; el legado no se convierte automáticamente en prioridad de reparación.
- [DECIDED] **Criterio de cierre:** evidencia agregada del flujo y de materializaciones recientes, distinción entre legado y operación posterior al parche, hipótesis y vacíos explícitos; nueve pruebas futuras diseñadas y documentadas. No se exige recuperar el lote antiguo ni identificar sin evidencia el parche exacto.
- [UNKNOWN] La fecha/versión exacta del parche y correspondencia de los estados técnicos con resultados semánticos permanecen preguntas para pruebas/contratos posteriores, **no bloqueos de 2B**.
- [VERIFIED] No se realizaron rollback, replay, workers, escrituras a Beta 3, migraciones ni lectura de payloads. El cierre de 2B no inicia automáticamente 2C, 2E ni Tramo 3.

### Tramo 2C — Contrato técnico mínimo Identity × Foundation (REVISADO E INTEGRADO EN MAIN)

**Estado al 2026-11-14:** el propietario aprobó la secuencia `2C → 3A → 3B`, la revisión de 2C y su integración documental. [IDENTITY_2C](IDENTITY_2C.md) fue corregida tras revisión manual e integrada mediante [PR #6](https://github.com/Seyllc/ariel-os-beta4/pull/6), merge `deeee8e6468884d5f3499e8b881428093388918e`. **No se han ejecutado SQL, migraciones ni pruebas.**

- [PROPOSED] Identidad canónica mínima, alias contextualizados sin unicidad global, resultados `RESOLVED/AMBIGUOUS/UNKNOWN_PROPERTY/UNKNOWN_UNIT_OF_KNOWN_BUILDING/NO_REFERENCE`, propuestas reutilizables y revalidación antes de efectos.
- [PROPOSED] Autonomía B+ con verificación silenciosa de Foundation dentro de concesiones previas; confirmación compartida solamente cuando no hay política o existe ambigüedad material. Identity no duplica jerarquías/estado Work.
- [PROPOSED] Idempotencia, concurrencia y revocación especificadas como invariantes; elegir los mecanismos concretos de transacción/autenticación y demostrarlos pertenece a 3A.
- [PROPOSED] T2C-01–19 son pruebas **DISEÑADAS, NO EJECUTADAS**, con fixtures sintéticos.
- [DECIDED] Beta 3 y `Seyllc/SSPM-OS` permanecen de solo lectura; ningún paso de 3A/3B está autorizado todavía.

**Revisión 2C (2026-11-14):** revisión documental manual contra CORE/FR y ARCHITECTURE registrada en [IDENTITY_2C §10](IDENTITY_2C.md#10-revision-critica-documental--2026-11-14); siete observaciones corregidas, incluidas propuestas compartidas, autoridad Work y recibos no equivalentes. El propietario autorizó su **integración documental**. Quedan 19 pruebas sintéticas diseñadas sin ejecución; **no** inicia 3A/3B ni autoriza SQL, migraciones o Beta 3.

### Preparación de 3A y 3AB para Codex (INTEGRADA EN MAIN; SOLO DOCUMENTACIÓN)

**Estado 2026-11-14:** el propietario aprobó dividir el antiguo 3A en **3A — Foundation + Identity** y **3AB — ciclo mínimo de vida de evento**, conservando 3B para integración real entre agentes. Dos briefs independientes: [CODEX_3A_START](CODEX_3A_START.md) y [CODEX_3AB_START](CODEX_3AB_START.md), integrados en `main` mediante [PR #8](https://github.com/Seyllc/ariel-os-beta4/pull/8), merge `abdffad37e445f2bc86b36fcbb0b07bc3daaac63`. **La separación documental NO autoriza ejecutar 3A, 3AB, crear entorno ni migrar datos**.

- **3A:** Foundation autentica y evalúa capacidades B+ contextuales; Identity conserva referentes, alias, propuestas compartidas, confirmación/corrección de identidad y recibos locales. Adaptador Work de contexto read-only sintético. **T2C-01–15** a nivel Identity/permiso, con cobertura parcial explícita en criterios que hablan de eventos.
- **3AB:** captura durable de **evento sintético**, estado técnico y resultados semánticos `APPLIED/REJECTED/AWAITING_CONFIRMATION`, revalidación, reintentos, watchdog e incidente técnico, consumiendo **3A integrado**. **T2C-16–17** y pruebas nuevas T3AB-01–12.
- **3B:** continuidad real entre agentes y múltiples dominios; **T2C-18–19**, fuera de 3A/3AB.
- **Gate por unidad:** autorización de ejecución y entorno aislado antes de 3A; revisión, pruebas e integración de 3A **antes** de autorizar/empezar 3AB. Preferir PostgreSQL 17 local en contenedor si su disponibilidad y aislamiento son comprobados; no crear cloud por defecto.
- **Paso 0 Beta 3:** si procede, solo en 3AB y con autorización de lectura explícita, acotado/no bloqueante; 6-nov es corte exploratorio, no parche verificado.
- [VERIFIED] Preparación meramente documental: **sin SQL, fixtures ejecutados, migraciones, infraestructura ni pruebas reales**. Ningún resultado T2C/T3AB puede marcarse PASS todavía.

## Tramo 3 — Fundamentos ejecutables (3A ENTREGADO PARA REVISIÓN)

**Estado 2026-11-17:** autorización de 3A vigente, bloqueo de Docker resuelto mediante verificación propia. Misma rama `impl/tramo-3a-foundation-identity` y [PR #10](https://github.com/Seyllc/ariel-os-beta4/pull/10), sin merge. PostgreSQL 17.12 en contenedores nuevos, locales, sin red/puertos publicados ni persistencia; datos exclusivamente sintéticos y limpieza verificada.

| Hito | Resultado |
| --- | --- |
| Preflight | Servidor/SQL, versión, aislamiento y eliminación verificados |
| M1 Foundation | Actores autenticados, B+ contextual, revocación, auditoría y permisos probados |
| M2 Identity | Referentes/alias, propuestas compartidas, resolución y opacidad probados |
| M3 Efectos locales | Confirmación auténtica, revalidación Work, carreras, idempotencia y rollback probados |
| M4 Suite / integración | 28 escenarios: 23 PASS, 5 PARTIAL, 0 FAIL/BLOCKED; contrato SQL v1 y evidencia publicados |

Código final probado: `ef1afb8c1e3f335e5b4e27f69ae0a7de5b10477f`, árbol limpio al iniciar aquella ejecución, antes del cierre documental con SHA distinto. [Matriz, investigación del NameError y comandos](evidence/2026-11-17-tramo3a-results.md), [reporte de ejecución](evidence/3a-final.json), [contrato consumible por 3AB](INTEGRATION_3A_V1.md). T2C-04/05/10/11/12 conservan cobertura **PARTIAL del contrato original** por eventos de 3AB; todas sus aserciones locales 3A pasaron. Seguridad crítica sin bloqueos conocidos dentro del laboratorio probado; no equivale a aprobación contractual.

**Pendiente:** revisión del propietario y autorización de integración. Supabase Auth/JWT/Data API, agentes reales, fuentes reales, exposición pública y carga de producción NOT RUN. El oráculo de evidencia Work es sintético y read-only; ninguna identidad creada acredita por sí sola un alta operativa Work.

**Reserva vigente:** `explicit_attestation` y la separación entre creación autónoma B+ y confirmación expresa del propietario siguen sujetas a revisión externa/contractual. El fixture compara referencias de prueba, no prueba existencia física. Este cierre no cambia decisiones ni comportamiento. Antecedentes reemplazados conservados en [HISTORY](HISTORY.md); no repetir preflight/implementación/pruebas por instrucciones históricas.

**Referencia documental corregida por adición:** [revisión 2C §10](IDENTITY_2C.md#10-revisión-crítica-documental--2026-11-14). El enlace sin acentos del apartado histórico anterior se conserva; sus acuerdos y límites no cambian.

**3AB — Event Lifecycle sintético:** NO INICIADO/NO AUTORIZADO. Requiere 3A revisado/integrado y autorización independiente. Captura durable, estados/resultados de evento, reintentos, watchdog, incidentes, T2C-16/17 y T3AB son responsabilidad posterior.

**3B — Integración real entre agentes:** NO INICIADO/NO AUTORIZADO, T2C-18/19 NOT RUN.

**Límites conservados:** cero Beta 3/SSPM-OS, datos reales, migraciones históricas, cloud, producción, push a main o merge. La evidencia previa de bloqueo permanece como antecedente, no estado vigente.

## Paquetes posteriores (orden según dependencias)

- **P4-ING — Ingestion/Event Lifecycle:** tres resultados **semánticos** estables (`APPLIED`, `REJECTED`, `AWAITING_CONFIRMATION`); incidentes técnicos operacionales pendientes con watchdog, reintentos y recuperación, sin rechazo ficticio ni eventos abandonados.
- **P4-IDENTITY — Identity Proposals:** desconocidos/ambiguos; nuevas unidades bajo edificios conocidos; propuestas, confirmación e idempotencia.
- **P4-POLICY — B+ Evidence/Policy/Execution:** reglas de autonomía autorizadas por el propietario, ámbitos estrechos, auditoría, revocación global.
- **P4-CONFIRM — Bandeja híbrida:** preguntas bloqueantes en línea, pendientes compartidos, deduplicación y reanudación.
- **P4-RUNTIME — Universal Agent Continuity:** ChatGPT, Claude, Codex y otros clientes; `FR-ROUTE` multidominio y `FR-RETRIEVAL` progresivo R0–R4; procedencia, control de agentes, privacidad y concurrencia.
- **P4-REL — Relations/Operational Retrieval:** patrón de reparaciones entre propiedades, sin grafo paralelo.
- **P4-WORK/PROJECTS/OFFICE/etc. — Dominios:** cada módulo con autoridad canónica y contratos explícitos.
- **P4-OFFICE — Office (antes Admin):** facturación e invoices, cotizaciones, emisión documental y seguimiento administrativo; vínculo a trabajos Work y a pagos verificados por Finance. [Contrato de dominio](OFFICE_DOMAIN.md). Todavía no implementado en el piloto F0–F5.
- **P4-GPS — GPS, Time & Travel:** ubicación, tiempo, traslados y facturabilidad con consentimiento y privacidad; no antes de cerrar diseño de seguridad.
- **P4-CUTOVER — Validación y migración de datos:** **fuera de alcance actual**, no autorizado; no ejecutar sin nueva decisión explícita.

## Regla de cierre

Cada tramo: objetivo, límites, fuentes, pruebas, evidencia, commit remoto a rama de tarea y HANDOFF con secciones fijas; revisión/autorización antes de integrar a `main`. No declarar PASS sin ejecutar la prueba.

``````


## 2026-11-20 — Evidencia canónica de reconstrucción desde cero (PR #32)

- **Contrato de aceptación fijado antes del corte:** [ACCEPTANCE_THREE_LOCATIONS](ACCEPTANCE_THREE_LOCATIONS.md), todos los datos ficticios; dos unidades bajo un sitio, una tercera bajo otro, dos equipos ambiguos con un mismo alias. Los números de unidades y direcciones reales solo constan como referencias documentales anteriores, no fixtures ni datos en CI.
- **Cadena:** `sql/001–011` sin huecos y sin `pilot_`; 3A y su modelo de actores/grants B+/revocación se excluyeron expresamente en DECISIONS y se archivaron. Los experimentos originales y los workflows de laboratorio ya no son rutas ejecutables.
- **[CI #44816360153, PASS](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44816360153):** dos bases PG17 limpias, corrida completa desde cero y regresión F0–F5 por etapas, ambas con el escenario final aprobado.
- **[CI #44816794967, PASS](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44816794967)** sobre el código `20416b5148bcec0c27209e6307ccf4d776c3517f` tras corregir encabezados y registrar el workflow canónico. Dos jobs completos PASS. Aserciones probadas: jerarquía 2+1, candidatos ambiguos, captura sin pérdida/idempotente, interpretación entre agentes sin identidad obligatoria, Work ligado a la unidad elegida, historial por propiedad, corrección temporal as_of, contradicción, protección de cierre cruzado y seguimiento exactamente una vez.
- **Fallas encontradas y corregidas antes del PASS:** colisión de nombre al archivar el antiguo 001 de 3A; orden alfabético de triggers cambiado al quitar prefijo; rol local service_role sin BYPASSRLS; y sombra de un nombre de columna por variable en el fixture. Ninguna provocó escrituras sobre la Beta 4 alojada.
- **Límites:** las comprobaciones son sintéticas y locales en GitHub Actions, no una migración alojada ni autorización de datos reales. Beta 3 permanece intacto. La evidencia inmutable de PR/CI está enlazada; no se fusionan nuevas funciones fuera del gate.

## 2026-11-20 — Reset alojado de Beta 4 y paridad canónica (bloque 1)

- Se identificó **solo** el proyecto `lgobfwjdtdnbwcarnlil` (Ariel OS Beta 4, PostgreSQL 17.12); se verificaron **23/23 eventos sintéticos**, 0 usuarios Auth, 0 objetos Storage, 1 bucket privado temporal vacío, sin Edge Functions ni ramas.
- Antes del borrado, [PR #33](https://github.com/Seyllc/ariel-os-beta4/pull/33) archivó `catalog-reference.json` (16 tablas, 127 columnas, 113 constraints, 44 índices, 41 triggers, 14 migraciones históricas) y definiciones de 45 funciones. **Solo estructura: no es pg_dump completo ni respaldo de filas**.
- Primer reset guardado rechazado por `storage.protect_delete()`; el motor revirtió toda la transacción y se comprobaron las 14 migraciones y 23 eventos aún intactos. Se corrigió el script de reset histórico para una excepción administrada **temporal y restringida a un único bucket vacío**, validando 0 objetos antes de borrarlo, mediante `storage.allow_delete_query=true` solo durante ese bloque; después volvió a `false`. Esta operación excepcional está documentada en `archive/hosted-beta4-pre-canonical-reset-2026-11-20/reset-guard-and-drop.sql`, nunca debe ser parte de SQL canónico ni reutilizarse para archivos reales.
- Segundo reset alojado **PASS**: eliminó los cuatro esquemas experimentales `foundation`, `identity`, `work`, `intake`, el bucket y las 14 entradas de migración. Se retiró la marca de la migración administrativa transitoria, dejando historial vacío antes de reproducir `sql/001–011`.
- Se aplicaron exactamente 11 SQL de `main` por orden usando `canonical_001_foundation` a `canonical_011_claim_state_as_of`. El historial y los textos guardados de las once migraciones **coinciden byte por byte con los once archivos de GitHub**, sin `pilot_*`, sin `intake` y sin bucket experimental.
- [La CI canónica #44817069840](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44817069840) ya pasó los dos jobs PG17 desde cero. En el alojamiento se ejecutó **el mismo** `tests/acceptance/three_fictional_locations.sql`, blob `16b613c79b8580ccfffb6a1a01536d31b58f6462`; ejecutado sin errores, con lectura independiente que comprueba jerarquía 2+1, equipos alias ambiguos, 8 claims desde 8 eventos sintéticos, dos pendientes, cierre válido y un rechazo cruzado `22023`, corrección, contradicción y as_of originales intactos.
- Security Advisor informó solo **12 INFO `rls_enabled_no_policy`** para tablas internas privadas sin políticas (intencional), Health Advisor sin hallazgos. Beta 3 no se tocó; no se usaron direcciones ni contenido reales.
- **Bloque 1 CERRADO**. Próximo bloque (sin iniciar): canal ChatGPT Android → conector → Foundation → otro agente con contenido ficticio y su propia aceptación. Datos reales siguen esperando aprobación independiente. [Evidencia detallada](evidence/2026-11-20-hosted-canonical-rebuild.md).

## 2026-11-26 — W6-exit parte 1 (036)

Work validado con tres ciclos reales (cheques del 2026-11-25). Diagnóstico de 3 INCIDENT (`23P01`, visitas DONE con colchón bajo la exclusión) y de 33 eventos en espera (25 usados por otros dominios, 8 de contexto). 036 aplicada en alojado con paridad exacta; 815C y Rolling Oaks reabiertos → DONE; 8 cerrados como contexto; Teasley pendiente de horas reales. [Evidencia](evidence/2026-11-26-hosted-036-w6-exit.md), DECISIONS W7-01, PR #60.

## 2026-11-28 — HANDOFF previo íntegro (2026-11-20 a 2026-11-27)

Archivado en la auditoría de sincronización del 2026-11-28 (autorización del propietario, 17:17 CST: «1 🟢»). El HANDOFF había acumulado avisos encima del título y dos secciones 1; se conserva aquí literal y se reescribe con las tres secciones. Sus estados y órdenes no están vigentes.

````markdown
**Actualizado 2026-11-27 20:50 (America/Chicago) por Claude Opus 5.5.** Rama `therapy/t1-episodes` (sobre `fix/041-rls-parity`, PR #64 aún sin fusionar): gate **T1** (042) y ampliación de W6 a Therapy (043). **042 y 043 aplicadas en alojado** con autorización del propietario (19:38 CST); T1 PASS en alojado dentro de una transacción revertida, cero residuos; W6 cubre work, identity, office, finance, therapy. Local PG16: cadena limpia 001–043 y regresión por etapas PASS. Orden en el historial alojado: `canonical_039_enable_rls…` (= repo 041), `039_office_zero_amount_lines`, `040_office_no_charge_label`, `canonical_042_therapy_episodes`, `canonical_043_pilot_widen_therapy`. **Siguiente paso exacto:** fusionar #64 y este PR (autorización del propietario); texto de las reglas del modo terapeuta para aprobación; T2 (intervenciones y aplicaciones, con definiciones copiadas de Beta 3 de base a base).

**Actualizado 2026-11-27 20:00 (America/Chicago) por Claude Opus 5.5.** Rama `docs/therapy-v1-design` (solo documentos): diseño de Therapy v1 ([THERAPY_V1](THERAPY_V1.md), DECISIONS T0-01) y requisitos de aislamiento entre agentes marcados como sustituidos. PR #64 (RLS 041) con 🟢 del propietario y CI PASS, **fusión pendiente**: al agente se le negó el merge en esta sesión. **Siguiente paso exacto:** con el diseño aprobado, T1 (dominio `therapy`, episodio, afirmaciones, reglas del dominio) en una rama nueva.
**Actualizado 2026-11-27 19:40 (America/Chicago) por Claude Opus 5.5.** `main` = `ddb25c1` (PR #63 fusionado con autorización del propietario, CI PG17 PASS). Rama `fix/041-rls-parity`: `sql/041` refleja la RLS ya aplicada en alojado como `canonical_039_enable_rls_all_domain_tables` (DECISIONS P5-01). Local PG16: cadena limpia 001–041 + todas las pruebas PASS; 74/74 tablas con RLS. **Siguiente:** diseño de Therapy (sin migraciones) y alineación de documentos al alcance de un solo propietario.

**Actualizado 2026-11-27 19:00 (America/Chicago) por Claude Opus 5.5.** Rama `office/zero-amount-lines`: gate **O10** (039–040), líneas FLAT en 0, «NO CHARGE» en el correo y factura sin líneas facturadas. **039 y 040 aplicadas en alojado antes de Git** con autorización del propietario (18:40 y 19:18 CST); el texto aplicado es el del archivo sin el encabezado de comentarios (paridad de funciones, no de bytes del archivo: NO VERIFICADO byte a byte). Local PG16: cadena limpia 001–040 + todas las pruebas PASS; O10 falla sin 039. CI PG17: NO VERIFICADO hasta el PR. Dato real: INV-00105-313 Magnolia Dr en $0, línea FLAT 0, destinatarios por regla y liberada (🟢 18:46 CST); borrador en Gmail con el PDF (sha256 9ceb8639…). **Siguiente paso exacto:** cuando el propietario lo envíe, `office.record_invoice_sent` y archivo en Drive (regla `drive_archive`). Ver DECISIONS O10-01.

**Actualizado 2026-11-26 21:30 (America/Chicago) por Claude Opus 5.5.** `main` = `fddaac1` (PR #60 y #61 fusionados), migraciones 001–038 iguales en alojado. Rama `office/o2-drive-archive`: gate **O2** sin migración; **Office v1 cerrado** (DECISIONS O2-01). Piloto W6 abierto: work, identity, office, finance.

# HANDOFF — Ariel OS Beta 4

**Actualizado 2026-11-26 20:55 (America/Chicago) por Claude Opus 5.5.** Rama `claude/037-owner-identity`, encima de `fix/036-done-visits-event-attention` (PR #60), PR #61: gate **W8**, nodo del propietario en el índice. **037 aplicada en alojado antes de Git** con autorización del propietario (20:38 CST); 038 (corrección de orden) aplicada con 🟢 (20:53 CST); paridad exacta 38/38; W8 PASS en alojado con cero residuos. Fusionar #60 antes que este PR.

**Actualizado 2026-11-26 (America/Chicago) por Claude Opus 5.5.** Rama `fix/036-done-visits-event-attention` (PR #60, CI PG17 PASS): gate **W6-exit parte 1** (036), **aplicada en alojado** `lgobfwjdtdnbwcarnlil` con autorización del propietario (00:39 CST), paridad exacta 36/36. **Work validado con datos reales:** tres ciclos completos ticket → visita → horas → factura → cheque → PAID (INV-00101, 00103, 00104; cheques del 2026-11-25). Piloto W6 abierto: work, identity, office, finance. **No cerrar W6:** cerrarlo es el kill switch y apaga toda captura real.

**Actualizado 2026-11-24 (America/Chicago) por Claude Opus 5.5.** `main` = `f217cc4` (PR #58 fusionado): migraciones 001–034, **iguales en alojado** `lgobfwjdtdnbwcarnlil`. Piloto W6 abierto: work, identity, office, finance. Rama `office/035-price-list-and-invoice-email`: gate **O9** (035, **aplicada en alojado** con 🟢 del propietario 21:36 CST, paridad exacta, O9 PASS en alojado con cero residuos), precios que solo fija el propietario, con historia, y correo de factura generado en la base (problemas 3 y 5 del reporte; el 4 lo descartó el propietario). Arranque de agentes: `select public.ariel_os_probe();` → `select foundation.index();`. **Beta 3 intacto.**

## 1. Qué quedó hecho y verificado

- [VERIFIED — ALOJADO + DRIVE] **O2 (sin migración):** los cuatro PDFs enviados están en Drive (`Ariel OS/Office/Invoices/2026`), con sha256 idéntico al de su versión, y registrados con `office.add_location` (GDRIVE). Regla de Office `drive_archive` v1. **Office v1 cerrado.** Ver DECISIONS O2-01. [Evidencia](evidence/2026-11-26-hosted-o2-drive-archive.md).

- [VERIFIED — CI PG17 + LOCAL PG16 + ALOJADO] **W8 (037–038):** `foundation.owner_identity`, `foundation.set_owner_identity`, `owner` en `foundation.index()`/`bootstrap()`; `tests/w8/owner_identity_smoke.sql`. Cadena limpia 001–038 y regresión por etapas PASS en local; la prueba encontró un defecto de 037 que corrige 038. CI PG17 PASS ([run](https://github.com/Seyllc/ariel-os-beta4/actions/runs/45930600927)). Ver DECISIONS W8-01. [Evidencia](evidence/2026-11-26-hosted-037-owner-identity.md).

- [VERIFIED — CI PG17 + LOCAL PG17 + ALOJADO] **W6-exit parte 1 (036):** las visitas DONE dejan de reservar colchón y ya no caen bajo la exclusión (`visit_booking.firm`); `work.overdue_visits`; `foundation.event_uses`, `event_attention`, `close_as_context`, `event_note`, `reopen_incident`. Datos reales: 815C y Rolling Oaks mañana reabiertos → DONE; 8 eventos de contexto cerrados con nota; `event_attention(0)` = 1 (Teasley). Ver DECISIONS W7-01. [Evidencia](evidence/2026-11-26-hosted-036-w6-exit.md).

- [VERIFIED — LOCAL PG16; CI en el PR] **O9 (035, PROPUESTO):** `sql/035_office_prices_and_invoice_email.sql` + `tests/o9/prices_email_smoke.sql`. Suite completa PASS en la cadena limpia 001–035; 8 de 8 mutaciones detectadas. El fixture de O8 usa `office.set_charge` cuando existe. Ver DECISIONS O9-01. [VERIFIED — ALOJADO] [Evidencia](evidence/2026-11-24-hosted-o9.md).

## 1. Qué quedó hecho y verificado

- [VERIFIED — LOCAL PG16; CI en el PR] **O8 (034, PROPUESTO):** `sql/034_office_editable_draft_invoices.sql` + `tests/o8/editable_drafts_smoke.sql`. Las 21 pruebas pasan en la cadena limpia 001–034; 8 de 8 mutaciones detectadas. Ver DECISIONS O8-01. **Aplicado en alojado** 2026-11-24 (paridad exacta, O8 PASS con cero residuos). [Evidencia](evidence/2026-11-24-hosted-o8.md).

- [VERIFIED — CI PG17 + LOCAL PG16] **FN1 / O6 / O7 / 033** en la rama `office/030-032-finance-personal-corrections` (PR #57). Ambos jobs de CI PASS ([run de 4e955c8](https://github.com/Seyllc/ariel-os-beta4/actions?query=branch%3Aoffice%2F030-032-finance-personal-corrections)); 20 pruebas PASS en la cadena limpia 001–033; 12 de 12 mutaciones detectadas (más una equivalente, documentada en la evidencia).
  - `sql/030_finance_payments.sql` + `tests/fn1/payments_smoke.sql`: pagos, asignaciones, anulaciones, saldo calculado (`finance.invoice_balance`), antigüedad por *Billed To* (`finance.receivables_aging`), `payments` y `balance_due` en el payload.
  - `sql/031_office_personal_cases.sql` + `tests/o6/personal_cases_smoke.sql`: ubicación del original, extractos que confirma el propietario, desenlace de plazos, renovaciones propuestas, `office.agenda`, `office.case_brief`. Solo casos hipotéticos.
  - `sql/032_office_invoice_corrections.sql` + `tests/o7/invoice_corrections_smoke.sql`: anular/reemitir (mismo número si nunca se envió), una factura vigente por trabajo, líneas FLAT, tipos de relación nuevos (`identity.propose_predicate`), destinatarios. Nueva área `office.invoices`; `office.cases` conserva el proceso de papeles. PDF: cantidades con dos decimales.
  - `sql/033_pilot_widen_finance.sql`: W6 cubre Finance (propietario, 2026-11-24 04:17 CST: «si»).
  - Cambios a pruebas anteriores, justificados: PR usa el dominio ficticio `savings` (finance ya es real); W6b compara con los dominios actuales del piloto.
- [VERIFIED — ALOJADO] **030–033 aplicadas** el 2026-11-24 con paridad exacta (sha256 = archivos). FN1, O6 y O7 PASS en alojado con reversión por centinela y cero residuos. Operaciones reales: INV-00101 reemitida a Clear River (e824ef27, mismo número; la original 270f4568 queda VOIDED), destinatarios según la regla v2, tipo `vendor_for` y Mark Jones → Clear River. [Evidencia](evidence/2026-11-24-hosted-fn1-o6-o7.md).

- [VERIFIED] Repositorio cambiado a **privado** el 2026-11-20 a petición del propietario (confirmado por la API de GitHub: `private=true`).

- [VERIFIED] **Bloque 1 cerrado** (sin cambios en esta rama): `sql/001`–`011` canónicas, alojado idéntico byte a byte, aceptación de tres ubicaciones ficticias PASS en [CI PG17 #44817069840](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44817069840) y en alojado. [Evidencia](evidence/2026-11-20-hosted-canonical-rebuild.md). Reset auditado en [archivo/PR #33](../../archive/hosted-beta4-pre-canonical-reset-2026-11-20/README.md); incidentes anteriores en [HISTORY](HISTORY.md).
- [VERIFIED — ALOJADO] **Bloque 2, primer cruce real:** una conversación de ChatGPT capturó un evento ficticio; Claude lo interpretó desde otra sesión. Criterios 1–3 **PASS**: evento intacto, claim en Juniper Court / LAB-A / Heater West, pendiente `verify_flow` con alcance completo, replay `DUPLICATE`. [Evidencia](evidence/2026-11-20-b2-chatgpt-to-claude-hosted.md). Escrituras alojadas: solo dos interpretaciones `claude:b2:heater-filter:r1/r2` y sus efectos automáticos.
- [VERIFIED — LOCAL PG16] `sql/012_confirmation_inbox.sql` + `tests/b2/confirmation_inbox_smoke.sql`: 10/10 PASS (envelope, wait, idempotencia, supersede, respuesta, identidad, detección por servidor de alias de equipo y de unidad, sin preguntas falsas para alias único o etiqueta desconocida, inbox); regresión completa F0–F5 + 012 + tres ubicaciones PASS. Pruebas de mutación: sin el trigger de clasificación, sin el validador o sin la detección por servidor, las pruebas fallan como deben.
- [VERIFIED — CI PG17] [Run #44849925221](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44849925221): ambos jobs PASS (cadena limpia 001–012 y regresión F0–F5 + 012).
- [VERIFIED — ALOJADO] **012 aplicada** como `canonical_012_confirmation_inbox`; **paridad 12/12 byte a byte** con `sql/`. Prueba de la bandeja ejecutada en alojado con reversión por centinela: todas las aserciones PASS y cero residuos. [Evidencia](evidence/2026-11-20-hosted-012-confirmation-inbox.md).

- [VERIFIED — LOCAL PG16] **W1:** `sql/013_multi_fact_items.sql` (varios hechos tipados por captura, aplicación atómica, pendientes por ítem, pregunta `SERVER` por ítem, recibos con `work_claim_count`) y `sql/014_agent_bootstrap.sql` (`public.ariel_os_probe()` → `foundation.bootstrap()`, solo lectura). `tests/w1/multifact_bootstrap_smoke.sql`: 7 bloques PASS, en cadena limpia 001–014 y en la regresión histórica completa. Mutaciones (sin validador, sin reintento por ítem, sin pregunta por ítem, aplicando solo un ítem): cada una falla como debe. La regresión encontró que el bootstrap ocultaba eventos recientes tras 20 antiguos; corregido (lo más reciente primero, con totales).
- [VERIFIED — CI PG17] [Run #44856193617](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44856193617): ambos jobs PASS con 001–014.
- [VERIFIED — ALOJADO] **013 y 014 aplicadas**; **paridad 14/14**; claims existentes con `item_key='main'`; prueba W1 en alojado PASS con reversión por centinela y cero residuos. [Evidencia](evidence/2026-11-21-hosted-w1.md).

- [VERIFIED — LOCAL PG16] **W2:** `sql/015_identity_people_relations.sql` (persona y organización; teléfono/correo normalizados como llaves fuertes; relaciones afirmadas append-only con evidencia, base y vigencia; propuestas decididas por el propietario con evento `owner_confirmation`; unidad desconocida en Work → propuesta automática; grafo `graph_edge` + `neighbors` acotado a profundidad 3; bootstrap con contrato de identidad y propuestas abiertas). `tests/w2/identity_graph_smoke.sql`: 9 bloques PASS en cadena limpia 001–015 y en la regresión histórica completa. 5 mutaciones detectadas. La prueba reveló un error propio: llamadas con efectos dentro de un mismo `OR` (el orden de evaluación no está garantizado); corregido en la prueba.
- [VERIFIED — CI PG17] [Run #44919750231](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44919750231): ambos jobs PASS con 001–015.
- [VERIFIED — ALOJADO] **015 aplicada**; paridad 15/15; prueba W2 en alojado PASS con reversión por centinela y cero residuos. [Evidencia](evidence/2026-11-21-hosted-w2.md).

- [VERIFIED — LOCAL PG16] **W3a:** `sql/016_jobs.sql` (`work.job` único por `(system, ref)`; `work.job_state` y `work.job_external_status` append-only; sobre `job` validado al enviar; el trabajo entra al paso atómico de los ítems; alcance del trabajo con preguntas y propuestas como un ítem; `job_current`, `find_job`, `job_list`, `job_timeline`; recibos `JOB_RECORDED`; bootstrap con trabajos abiertos). `tests/w3/jobs_smoke.sql`: 9 bloques PASS en cadena limpia 001–016 y en la regresión histórica. 4 mutaciones detectadas.
- [VERIFIED — CI PG17] [Run #44940481543](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44940481543): ambos jobs PASS con 001–016.
- [VERIFIED — ALOJADO] **016 aplicada**; paridad 16/16; prueba W3a en alojado PASS con reversión por centinela y cero residuos. [Evidencia](evidence/2026-11-21-hosted-w3a.md).

- [VERIFIED — LOCAL PG16] **W3b:** `sql/017_typed_facts_hypotheses.sql`. Contenido:
  - `kind` por ítem.
  - Hipótesis con evaluaciones append-only y evidencia del mismo sitio; nunca aparecen en `current_claims`/`history`.
  - Pendientes `VERIFY`/`DECISION`/`RESOURCE`, con la decisión elegida al cerrar.
  - Cierre de pendientes con alcance v2 o del trabajo (corrige un hueco de 013).
  - `hypothesis_list`, `pending_board`; `job_timeline` con hipótesis y decisiones; recibos `HYPOTHESIS_ASSESSED`; bootstrap con contrato `reasoning` y totales.

  `tests/w3/reasoning_smoke.sql` (trabajo ficticio de varios días): 7 bloques PASS en cadena limpia 001–017 y en la regresión histórica. 5 mutaciones detectadas. Las pruebas anteriores (W3, W2, W1, B2, tres ubicaciones, F0–F5) siguen PASS.
- [VERIFIED — CI PG17] [Run #44943720851](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44943720851): ambos jobs PASS con 001–017.
- [VERIFIED — ALOJADO] **017 aplicada**; paridad 17/17; prueba W3b en alojado PASS con reversión por centinela y cero residuos. [Evidencia](evidence/2026-11-21-hosted-w3b.md).

- [VERIFIED — LOCAL PG16] **W4:** `sql/018_visits_calendar.sql`. Contenido:
  - Visitas con estados append-only.
  - Admisión cerrada `DIRECT`/`DEFER`/`NEEDS_DATA`/`CONFLICT`/`USER_DECISION`; las tres últimas abren pregunta y retienen la revisión.
  - Colchón de 45 min.
  - Proyección de reservas con restricción de exclusión.
  - Cola del calendario con recibos idempotentes.
  - `visit_list`, `calendar_queue`, `record_calendar_receipt`.
  - Visitas en `job_timeline`, recibos `VISIT_RECORDED`, bootstrap con contrato `visits`, visitas activas y cola.

  `tests/w4/visits_smoke.sql`: 9 bloques PASS en cadena limpia 001–018 y en la regresión histórica. 6 mutaciones detectadas. La primera versión de la prueba no detectaba que faltara el colchón en la visita nueva; se agregó el caso inverso. Las pruebas anteriores siguen PASS.
- [VERIFIED — CI PG17] [Run #44949642163](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44949642163): ambos jobs PASS con 001–018.
- [VERIFIED — ALOJADO] **018 aplicada**; paridad 18/18; prueba W4 en alojado PASS con reversión por centinela y cero residuos. [Evidencia](evidence/2026-11-21-hosted-w4.md).

- [VERIFIED — LOCAL PG16] **W5:** `sql/019_time_marks_hours.sql`. Contenido:
  - Marcas de llegada y salida con origen; las estimaciones se confirman con `owner_confirmation`.
  - `visit_hours`, `job_hours`, `company_hours`: tiempo en sitio, sin redondeo.
  - Marcas en `job_timeline`, recibos `TIME_MARK_RECORDED`, bootstrap con contrato `hours` y marcas pendientes.

  `tests/w5/hours_smoke.sql`: 8 bloques PASS en cadena limpia 001–019 y en la regresión histórica. 6 mutaciones detectadas. La prueba de W4 se hizo independiente de los datos de otras pruebas (su sondeo de exclusión usa su propia visita); la mutación sin exclusión sigue detectándose.
- [VERIFIED — CI PG17] [Run #44954014139](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44954014139): ambos jobs PASS con 001–019.
- [VERIFIED — ALOJADO] **019 aplicada**; paridad 19/19; prueba W5 en alojado PASS con reversión por centinela y cero residuos. [Evidencia](evidence/2026-11-21-hosted-w5.md).

- [VERIFIED — LOCAL PG16] **Gate PR:** `sql/020_progressive_retrieval.sql`, Progressive Retrieval R0–R4. Contenido:
  - registro `foundation.capability`;
  - `foundation.index()` (R1 acotado), `foundation.about(entidad)`, `foundation.contract(área)` (R2);
  - `event_list` (R3, sin texto crudo) y `event_source` (R4);
  - `bootstrap()` como alias del índice; el probe apunta al índice.

  `tests/pr/retrieval_smoke.sql`: 7 bloques PASS. Mide tamaños, punteros, que nada se pierde, la separación R3/R4, el volumen, 11 dominios con uno sensible y `about`. 5 mutaciones detectadas. Las pruebas W1–W5 se reescribieron para leer por niveles y, en la regresión histórica, corren después de la 020. Todo PASS en las dos cadenas.
- [VERIFIED — CI PG17] [Run #44961958550](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44961958550): ambos jobs PASS con 001–020.
- [VERIFIED — ALOJADO] **020 aplicada**; paridad 20/20; índice R1 en alojado de 2,017 caracteres (antes 13,700); prueba PR en alojado PASS con reversión por centinela y cero residuos. [Evidencia](evidence/2026-11-21-hosted-pr.md).
- [VERIFIED — LOCAL PG16] **Gate PR2:** `sql/021_adaptive_browse.sql`. Contenido:
  - `foundation.browse(área, filtros, cursor, límite)`: filas si son pocas, grupos si son muchas, máximo dos niveles de filtro y luego páginas con cursor;
  - registro `foundation.browse_source`;
  - vistas sin texto crudo `event_brief` y `fact_brief`;
  - nueva área `work.history`.

  `tests/pr2/browse_smoke.sql`: 8 bloques PASS y 6 mutaciones detectadas. La prueba PR ahora espera 12 áreas, y el índice queda en 2,988 de 3,000 caracteres. La prueba de W4 se hizo independiente de los datos de otras pruebas (cuenta solo sus tareas de calendario). Las dos cadenas pasan.
- [VERIFIED — CI PG17] [Run #44974572228](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44974572228): ambos jobs PASS con 001–021.
- [VERIFIED — ALOJADO] **021 aplicada**; paridad 21/21; prueba PR2 en alojado PASS con reversión por centinela y cero residuos. [Evidencia](evidence/2026-11-21-hosted-pr2.md).

- [VERIFIED — LOCAL PG16] **Gate PR3:** `sql/022_scope_provenance_domains.sql` (DECISIONS PR3-01). Contenido:
  - R1 por dominio: `index()` mide 908 caracteres; con 8 dominios, 1,430.
  - Mapa de efectos entre áreas.
  - Procedencia uniforme en las filas R3.
  - `same` y tope de 2,400 caracteres por página.
  - Consultado / no consultado en `browse`, `about` e `index(dominio)`.

  `tests/pr3/scope_smoke.sql`: 5 bloques PASS. Todas las pruebas anteriores, adaptadas a `index(dominio)`, PASS en ambos órdenes de CI. 8 de 9 mutaciones detectadas. La que no se detecta («plegar también la llave o el orden») es equivalente: llave y orden nunca se repiten en una página.
  - Se corrigió una prueba frágil de PR: buscaba «555» en todo el JSON, incluido un UUID aleatorio.
- [VERIFIED — CI PG17] [Run #44976980093](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44976980093): ambos jobs PASS con 001–022.
- [VERIFIED — ALOJADO] **022 aplicada**; paridad 22/22; pruebas PR3 y PR2 en alojado PASS con reversión por centinela y cero residuos. [Evidencia](evidence/2026-11-21-hosted-pr3.md).

- [VERIFIED — LOCAL PG16] **W6a:** `sql/023_w6a_pilot_gate.sql` (DECISIONS W6a-01). Contenido:
  - piloto W6 con marca `{"pilot":"W6"}`;
  - rechazos en la captura;
  - límite de dominios;
  - interruptor de apagado;
  - 16 funciones pasan a `event_admitted`;
  - origen de cada claim.

  `tests/w6/pilot_gate_smoke.sql`: 7 bloques PASS. Todas las pruebas anteriores PASS en ambos órdenes de CI. 7 de 7 mutaciones detectadas.
- [VERIFIED — CI PG17] [Run #44982568563](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44982568563): ambos jobs PASS con 001–023.
- [VERIFIED — LOCAL PG16] **O1:** `sql/024_office_cases_documents.sql` (DECISIONS O1-01): núcleo de Office. `tests/o1/office_smoke.sql`: 7 bloques PASS; todas las pruebas anteriores PASS en ambos órdenes de CI; 10 de 10 mutaciones detectadas. [VERIFIED — CI PG17 + ALOJADO] **024 aplicada**; paridad 24/24; prueba O1 en alojado PASS con reversión por centinela y cero residuos. [Evidencia](evidence/2026-11-21-hosted-o1.md).
- [VERIFIED — ALOJADO] **023 aplicada**; paridad 23/23; prueba W6 en alojado PASS con reversión por centinela y cero residuos; piloto W6 abierto. [Evidencia](evidence/2026-11-21-hosted-w6a.md).

## 2. Qué quedó a medias

- La antigüedad agrupa por *Billed To*. Si todas las facturas van a Clear River, no distingue por dueño de propiedad; para eso habría que ligar cada sitio a su dueño.
- `office.agenda` deja fuera los casos sensibles salvo `include_sensitive=>true`; `case_brief` sí los abre cuando se pide el caso por su clave.
- Una factura anulada sin reemitir bloquea un borrador nuevo para ese trabajo: se corrige con `office.reissue_invoice`. Reemitir no cambia líneas; para eso hace falta otra decisión.

- La detección por servidor cubre alias compartidos solo en interpretaciones versionadas. Las capturas con `raw_payload.work` y sin interpretación no abren pregunta: siguen el camino histórico `WAITING_IDENTITY`. Un alias único **no** se resuelve automáticamente; eso requeriría una regla aprobada.
- La pregunta original de la revisión 1 alojada no se migra a la bandeja (el evento ya está `DONE`).


- Un **alias único** (que nombra a una sola entidad) sigue sin pregunta ni propuesta: el evento espera en `WAITING_IDENTITY` hasta que un agente envíe la revisión con el nombre real. No se resuelve en automático (B2-03/W2-01).
- Las capturas con `raw_payload.work` y sin interpretación no generan propuestas: solo las interpretaciones versionadas.

- Quién decide una `DECISION` es texto libre; no se liga todavía a una persona u organización de Identity.
- Los claims anteriores a 017 no tienen `kind` y siguen apareciendo como hechos sin tipo.
- La copia real a Google Calendar no se ha ejecutado: la cola y los recibos se probaron con IDs ficticios. Una prueba con un calendario real requiere autorización (son datos sintéticos en un calendario real).
- El colchón de traslado es fijo (45 min); el cálculo por dirección espera a W6.
- `confirmed` en la procedencia todavía no se asigna (PR3-01); las visitas admitidas por respuesta del propietario figuran como `reported`.
- `about()` lista todas las áreas en su alcance; con muchos dominios convendrá resumirlo por dominio.
- **Riesgo aceptado** (P-E2E-03b-R1): el gateway por agente quedó pospuesto por decisión del propietario. Cualquiera con acceso al proyecto Supabase (el conector MCP) lee y escribe todo. Las tablas están revocadas para `anon`/`authenticated`, así que la API pública no las expone.
- ~~Un evento en `INCIDENT` no se reprocesa~~ → resuelto en 036: `foundation.reopen_incident(evento, razón, agente)` después de corregir la causa.
- `WAITING_INTERPRETATION` sigue contando los eventos usados por Office, Finance o Identity: el estado técnico no se reescribe. Lo que necesita atención es `foundation.event_attention(24)`.
- **218 Teasley resuelto (2026-11-26 01:12 CST):** válvula reabierta → DONE 19:30–23:10 (inicio confirmado por el propietario); diagnóstico DONE 17:03–17:24 con el Maps Timeline que compartió el propietario (evento `f4162d8c…`, texto + sha256 de la imagen). `event_attention(0)` = 0, `overdue_visits(0)` = 0.
- La cola de calendario conserva un UPSERT viejo del diagnóstico de Teasley (17:00–19:00): una visita que pasa de CONFIRMED a DONE no anula la tarea de calendario pendiente. Revisar en el próximo bloque.
- [VERIFIED — ALOJADO] 2026-11-26 01:15 CST: el propietario confirmó las 8 marcas de hora («Si están bien»), un evento `owner_confirmation` por marca. Bandejas en cero: `event_attention`, `overdue_visits`, `time_mark_inbox`, `confirmation_inbox`.

## 3. Siguiente paso exacto

1. El propietario revisa y fusiona el PR de `office/o2-drive-archive` (solo documentación; lo real ya está hecho).
2. **Siguiente dominio: Therapy** (decidido para después de Office). Empezar por el diseño, sin migraciones, a partir de la visión que compartió el propietario el 2026-11-23; sin muros de acceso entre dominios (decisión del propietario).
3. Work, en paralelo y solo con uso real: el propietario decide si adopta los criterios de estabilidad de W7-01. Agregar como criterio que la cola del calendario no quede con tareas viejas: hoy hay 3 tareas y 1 recibo (un DELETE del 2026-11-23 y el UPSERT viejo del diagnóstico de Teasley siguen pendientes). Teasley sigue abierto: cita el viernes, hora sin confirmar.
4. Cada factura nueva: PDF → Drive → `office.add_location`, según la regla `drive_archive`.
5. Después: GPS (direcciones y traslado) con aprobación; antigüedad por dueño de propiedad si se pide; gateway por agente sigue pospuesto (P-E2E-03b-R1).
````
