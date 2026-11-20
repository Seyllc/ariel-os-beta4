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
