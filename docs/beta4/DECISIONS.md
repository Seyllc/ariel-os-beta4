# Decisiones aprobadas — Ariel OS Beta 4

> **[VERIFIED — 2026-11-20, PARIDAD ALOJADA BETA 4]:** Con los 23 eventos previos comprobados como sintéticos, 0 usuarios/archivos y el esquema archivado por [PR #33](https://github.com/Seyllc/ariel-os-beta4/pull/33), el propietario delegó el reset controlado de **solo** Supabase Beta 4 `lgobfwjdtdnbwcarnlil`. Se instalaron exactamente `sql/001–011`, retirando el histórico experimental y el bucket vacío; el mismo test ficticio de las tres ubicaciones pasó alojado y CI. **Este cambio no autoriza datos reales ni cambios en Beta 3**. [Evidencia](evidence/2026-11-20-hosted-canonical-rebuild.md). La nueva cadena y sus dominios lógicos siguen sujetos al alcance de propietario único. No reintroducir 3A, `pilot_*`, gate ni tickets ajenos al escenario.

> **[DECIDED — 2026-11-20, CORTE DE 3A Y UNA SOLA CADENA]:** Los scripts **3A (`sql/001–003` anteriores)**, sus `actors`, permisos/capabilities **B+**, concesiones y revocación **NO forman parte de la nueva cadena canónica** de Ariel OS Beta 4. Se archivan en `archive/3a/`, no se ejecutan ni se recuperan por inercia. El propietario no exige identificación individual de agentes ni un subsistema de autorización por agente como condición de captura/Work. Esto **no** elimina la protección de acceso al sistema del propietario. El único gate vigente es una base PostgreSQL 17 vacía → ejecución consecutiva de **`sql/001...`** → **toda la suite aplicable y escenario ficticio de las tres ubicaciones PASS**. Nada nuevo si falla. `sql/` contiene únicamente migraciones ejecutables; lo demás queda en `archive/`. [Contrato de aceptación](ACCEPTANCE_THREE_LOCATIONS.md). No se autorizan datos reales ni cambios de Beta 3.

> **[DECIDED — 2026-11-20, ALCANCE PERSONAL UNIPROPIETARIO]:** Ariel OS es para **una sola persona**. **No se requiere aislamiento físico o administrativo entre Work, Office, Finance, Personal, Health, Therapy u otros dominios en esta etapa.** Pueden compartir Supabase/base y flujo conversacional; la separación actual es de **responsabilidad y autoridad del dato**, no de proyectos/tenants/credenciales. No imponer almacenes ni autorización independientes por dominio como bloqueo para avanzar. Mantener protección de acceso del propietario, procedencia y cuidado de no publicar contenido personal/sensible en productos operativos ajenos a su finalidad. Aislamiento por dominio/multiusuario será **optativo en el futuro**, implementable mediante contratos lógicos sin comprometerse a desarrollarlo ahora. Esta decisión posterior prevalece sobre fórmulas antiguas que exigían silos físicos. [Alcance canónico](SINGLE_OWNER_DOMAIN_SCOPE.md). **No modifica SQL, RLS ni Beta 3.**

> **[DECIDED 2026-11-20] NOMBRE CANÓNICO DEL DOMINIO:** **Office** sustituye a **Admin/Administración**. Facturación e invoices, cotizaciones y documentos administrativos son responsabilidad de Office; Work conserva los trabajos, reparaciones, horas y materiales como hechos operativos. Finance conserva la autoridad sobre pagos reales, movimientos y conciliación. La gestión de seguimiento de cobros puede residir en Office sin que una factura se considere pagada. La decisión histórica P-2A-03 de abajo permanece como registro de su formulación original; léase «Admin» como el nombre anterior a Office. [Contrato Office](OFFICE_DOMAIN.md). No se cambia SQL ni Beta 3.

**Estado de este archivo:** decisiones aprobadas por el propietario y publicadas en el repositorio privado Beta 4. Son autoridad documental de diseño, **no evidencia de implementación**.

El identificador `B4-Dnn` es una referencia documental local, **no** un ID de una tabla existente. Fecha de registro del paquete: 2026-11-10.

## B4-D01 — Arranque limpio, sin migración [DECIDED]

Beta 4 se diseña desde cero. No copiar esquemas, código transitorio, parches, snapshots ni registros de producción de Beta 3 por defecto. No migrar ningún dato real en esta fase. Usar únicamente fixtures sintéticos. Beta 3 sigue funcionando y se consulta exclusivamente en modo de lectura; futuras migraciones requerirán decisión separada.

## B4-D02 — Una autoridad para el desarrollo [DECIDED]

Repositorio privado objetivo: `Seyllc/ariel-os-beta4`. Es la autoridad del diseño, especificaciones aprobadas, migraciones, código, pruebas y continuidad del desarrollo. Beta 3 (Git `Seyllc/SSPM-OS`, Supabase `tfxgsndeaebctdatueox`) aporta evidencia histórica de solo lectura. Ninguna escritura en Beta 3, incluido Projects, durante todo el desarrollo salvo permiso explícito para una operación concreta. Sin sincronización implícita entre Git y Projects.

## B4-D03 — Sistema personal, no multi-tenant [DECIDED]

Un único propietario. Los agentes son operadores con capacidades distintas, no tenants ni nuevos propietarios. La base puede representar personas, clientes, organizaciones y propiedades como *datos del propietario*. Seguridad por agente, dominio, operación, propósito y sensibilidad. No diseñar infraestructura SaaS/multi-tenant por defecto.

## B4-D04 — Autonomía B+ progresiva y revocable [DECIDED]

Comenzar en autonomía controlada. Permitir ampliar poderes de los agentes por políticas explícitamente autorizadas y de alcance limitado, sustentadas por evidencia y reglas verificables. Separar motor de evidencia, decisiones de política y ejecución. **Suficiente evidencia NO equivale a autorización.** El sistema puede recomendar una política; no puede concedérsela a sí mismo. Los permisos deben ser revocables y la revocación aplicarse a todos los agentes en nuevas ejecuciones.

## B4-D05 — Confirmación híbrida y bandeja compartida [DECIDED]

Preguntar inmediatamente cuando una confirmación impide continuar una tarea activa. En otros casos, crear una solicitud duradera en una bandeja compartida entre ChatGPT, Claude, Codex y futuros agentes autorizados. Dedupe de solicitudes equivalentes; el silencio nunca autoriza. Si no hay respuesta inmediata, la solicitud continúa pendiente. Una respuesta autorizada debe poder resolver la solicitud una sola vez y reanudar los eventos dependientes tras revalidación.

## B4-D06 — Identidades desconocidas con políticas graduables [DECIDED]

Ante propiedad, edificio, unidad o persona no registrada: identificar el contexto, detectar ambigüedad, conservar el evento y proponer creación/vinculación. La regla inicial solicita aprobación. Una política **posteriormente aprobada** puede permitir crear autónomamente unidades bajo edificios y complejos inequívocos, con evidencia suficiente, sin conflictos y con trazabilidad. Las unidades no listadas pueden existir físicamente; los sufijos por sí solos no demuestran que existan. Nunca atribuir automáticamente trabajo a un hermano o edificio incorrecto.

## B4-D07 — Resultado y recuperación obligatorios de ingesta [DECIDED]

Los resultados **semánticos** estables son `APPLIED`, `REJECTED` y `AWAITING_CONFIRMATION`; el tercero significa espera legítima de persona y puede reanudarse. Los fallos técnicos no se clasifican como confirmación humana ni justifican un `REJECTED` ficticio. Si se agotan reintentos, crear un **incidente operacional observable** y conservar el evento semánticamente pendiente, con causa, responsabilidad y ruta de recuperación (FR-ING-08); esto no agrega un cuarto resultado semántico. Los estados transitorios requieren watchdog, diagnóstico, reintentos acotados y escalamiento. Investigar `system_b2.ingestion_inbox` de Beta 3 en Tramo 2, en lectura sin payloads sensibles indiscriminados.

## B4-D08 — Continuidad multiagente [DECIDED]

El Runtime operativo dará continuidad a ChatGPT, Claude, Codex y clientes futuros mediante contratos autorizados y datos persistentes. `AGENTS.md`/`HANDOFF.md` sirven a Codex en desarrollo, pero NO reemplazan memoria/contexto compartidos del Runtime. Dos agentes no deben causar duplicación ni saltarse permisos.

## B4-D09 — GPS, tiempo y traslados como módulo posterior [DECIDED]

Reservar un módulo para ubicación, horas trabajadas, tiempos de traslado, pausas, asociación con jobs y clasificación facturable/no facturable. Tratar ubicación como dato sensible, con consentimiento, controles de acceso y retención; sin rastreo continuo por defecto. No construirlo durante Tramos 1–3.

## B4-D10 — Relaciones según prioridad operativa [DECIDED]

Promover el criterio `beta4_relationship_operational_priority` (decisión de Beta 3, 2026-11-06): priorizar búsquedas de contexto y patrones entre reparaciones en propiedades relacionadas; no exigir reconstruir historia de titularidad legal. Distinguir reportes del propietario de evidencia legal. PostgreSQL es suficiente; identidad canónica como nodos; relaciones como proyecciones de eventos. Los predicados `owns`, `manages`, `tenant_of`, `coordinates_for`, `assigned_to` y `blocks` son un vocabulario inicial sujeto a validación de contratos; no deben imponer prioridades incompatibles.

## B4-D11 — Enrutamiento multidominio y Progressive Retrieval como capacidades fundamentales [DECIDED]

El CORE v1.0 (primer documento rector de todo Ariel OS) exige que el Runtime identifique múltiples unidades y dominios pertinentes dentro de una entrada, aplique contratos y permisos independientes, conserve procedencia y evite persistencia indiscriminada. La recuperación progresiva debe completar antecedentes existentes con mínimo contexto autorizado, profundización selectiva y reconocimiento explícito de ambigüedad. Su formalización en `FR-ROUTE` y `FR-RETRIEVAL` es una **aclaración contractual aprobada el 2026-11-11**; los umbrales, índices físicos y algoritmos concretos siguen pendientes de diseño.

## B4-D12 — Colaboración entre agentes con Git revisado [DECIDED]

Cada agente trabaja en una rama asignada por tramo/tarea, registra fuentes y pruebas, hace commit y push verificable a su rama y deja HANDOFF actualizado. Evitar ediciones concurrentes del mismo archivo por agentes distintos y resolver divergencias antes de integrar. Toda fusión hacia `main` requiere revisión y autorización acorde a las reglas del propietario; no asumir que un commit aprobado como propuesta equivale a permiso de despliegue. La publicación documental inicial hecha con autorización directa del propietario constituye el bootstrap del repositorio, no una excepción permanente para futuras modificaciones de código.

## Registro de conflictos y propuestas pendientes

- [UNKNOWN] La implementación física del motor de políticas B+ sigue sin diseñarse. Codex debe proponerla y someterla a revisión. Primera política concreta aprobada: L1-01 (reglas aprendidas).
- [UNKNOWN] No hay umbrales de evidencia, plazos de detección de eventos estancados ni esquema de confirmaciones aprobados; deben proponerse como contratos verificables, no inventarse como hechos.
- [UNKNOWN] La integración futura de Beta 4 con Projects de Beta 3 no está autorizada ni diseñada.

### Contraste de fuentes en Tramo 1 (2026-11-11)

Este registro añade evidencia y pendientes; **no modifica B4-D01–B4-D12** ni promueve decisiones nuevas. Fuentes y consultas: [SOURCES](SOURCES.md#verificación-de-tramo-1-por-codex-2026-11-11) y [Q00–Q12](evidence/2026-11-11-tramo1.md). La operación afectada por una discrepancia queda fuera de ejecución; no se corrige Beta 3.

- [VERIFIED] **C01 — Políticas de escritura/checkpoint históricas frente al alcance actual.** Q06 prescribe escrituras y archivo en Beta 3 y normalmente omite relectura tras éxito. B4-D02 y la instrucción actual prohíben esas escrituras y exigen verificar Git. Aplicación por ámbito ya decidida: solo lectura de Beta 3 y checkpoint Git comprobado. No bloquea Tramo 1 ni concede poderes nuevos.
- [VERIFIED] **C02 — Identidad y versiones no uniformes.** Q01/Q02 anuncian SSPM OS, Beta 3.2 e índice `0.8-work-ingest-v2`; Q06 anuncia Ariel OS, Beta 3, índice `0.8-beta3-work-ingest-v2` y objeto runtime Beta 2. Ambas rutas conservan `authority=supabase_beta2`. Q07 incluye `project_identity` (`01ecb22e-7504-4cac-8bb6-6a59d386fe43`, 2026-08-29, `current`), cuyo título renombra Ariel OS a SSPM OS. El CORE actual gobierna Ariel OS y el proyecto solicitado es inequívoco; las etiquetas históricas no se normalizan por inferencia.
- [UNKNOWN] **C02 pendiente:** compatibilidad exacta de versiones, alcance de nombres heredados y eventual corrección de metadata requieren decisión/revisión específica. No se cambian API ni fuentes históricas; no bloquea la continuidad documental.
- [VERIFIED] **C03 — Multiusuario histórico frente a propietario único.** Q06 contiene `target_access_mode=multi-user-work-only`; Q11 de modularidad menciona portabilidad a otros despliegues/tenants. B4-D03 define un propietario y evita SaaS/multi-tenancy por defecto. Se conserva la diferencia de alcance; no se importan permisos ni se diseña multi-tenancy.
- [VERIFIED] **C04 — Frontera de aceptación no equivale a resultado semántico.** Q06 expone `RECEIVED / REVIEW_REQUIRED / REJECTED` y Q04 contiene estados `REJECTED/RECEIVED/REVIEW_REQUIRED/PROCESSED/ARCHIVED`. B4-D07/FR-ING definen `APPLIED/REJECTED/AWAITING_CONFIRMATION` y separan incidentes técnicos. Se verificó texto del contrato histórico, no transiciones reales de eventos.
- [UNKNOWN] **C04 pendiente:** no existe equivalencia verificada entre esos vocabularios ni diagnóstico de eventos pendientes en esta sesión. Investigar solo al autorizar Tramo 2; no copiar enums ni inferir que `PROCESSED` significa `APPLIED`.
- [VERIFIED] **C05 — Migración/cutover futuro.** Q10 y la decisión `44c326b4-7d61-4d24-acf1-d4a488bd9a47` describen migración canónica posterior y condiciones candidatas; también niegan permiso presente de implementación/migración. B4-D01 y el alcance actual mantienen cero migración. Es una diferencia temporal de alcance, no autorización vigente ni cambio aprobado.
- [UNKNOWN] **C05 pendiente:** estabilización, cobertura de regresión y condiciones de cutover históricas no se comprobaron. Ningún gate de implementación/migración se declara superado por cerrar Tramo 1.
- [VERIFIED] **C06 — `current` no refleja toda la sustitución semántica.** Q07 conserva `graph_architecture` (`3d508178-ec11-4c83-ab44-984a0caf8866`, 2026-08-12) como `current`. Q11, `93bc81a2-8880-4e72-8431-a1e0cd66e282` del 2026-11-06, lo sustituye conceptualmente; horas después `5ab72ae8-1fb0-48ed-b2fd-3d91a24c9d25` corrige la prioridad hacia contexto y reparaciones. B4-D10 conserva esa prioridad. No se modifica ningún status histórico.
- [PROPOSED] **C06 pendiente de revisión futura:** utilizar la secuencia explícita de decisiones, no solo `status`, para diseñar el contrato. Los parámetros concretos de la proyección histórica no se promueven automáticamente. Cualquier cambio de una decisión aprobada requiere resolución del propietario antes de implementarlo.

### Delimitación aprobada para 2A (registro 2026-11-13)

Las entradas anteriores conservan su carácter histórico. Esta delimitación procede de la nueva instrucción expresa del propietario y no reescribe B4-D01–B4-D12.

- [DECIDED] Autorizar únicamente 2A para definir autoridades y fronteras; no autorizar implementación, SQL ni inicio de 2B/2C/otras unidades.
- [DECIDED] C02: identificar interfaces por contrato, función, versiones observadas y procedencia. No renombrar ni modificar Beta 3; la equivalencia completa no es requisito de cierre de 2A.
- [DECIDED] C04: distinguir quién controla estado técnico, resultado semántico y confirmaciones. No inventar equivalencias ni investigar causas de estancamiento; diagnóstico detallado reservado a 2B.
- [DECIDED] C06: aplicar CORE v1.0/B4-D10, PostgreSQL, entidades canónicas y relaciones derivadas de acontecimientos. Sin base de grafos paralela; detalles de relaciones reservados a 2E.
- [PROPOSED] Las matrices y cinco contratos de [ARCHITECTURE](ARCHITECTURE.md) concretan esas restricciones para revisión. P-2A-01–03 requieren aprobación de asignaciones de custodia y fronteras; no se asignan nuevos permisos ni se promueven automáticamente a decisiones aprobadas.
- [UNKNOWN] P-2A-04–06: mecanismos/compatibilidad y comportamiento operativo pendientes de diseño o evidencia. Los escenarios S01–S19 están diseñados, no ejecutados.

### Acuerdos de autoridad, autonomía y continuidad (2026-11-14)

Las siguientes decisiones fueron aceptadas por el propietario durante la revisión posterior a la entrega documental de 2A. Se aprueban **principios**, no la implementación física ni facultades nuevas para agentes.

- [DECIDED] **P-2A-01:** Foundation custodia/evalúa autorizaciones vigentes y Runtime coordina solicitudes/confirmaciones. Dentro de permisos ya concedidos, operaciones internas de bajo impacto se ejecutan sin pedir aprobación repetitiva. El propietario conserva la facultad de ampliar/revocar capacidades; controles proporcionales a riesgo y reversibilidad, con trazabilidad mínima.
- [DECIDED] **P-2A-02:** Identity resuelve referentes, alias y equivalencias con contexto autorizado, sin duplicar estructura operativa; Work/otros dominios conservan sus hechos y relaciones canónicas. Corrección de identidad requiere revalidar efectos sobre otros dominios, nunca reescritura implícita.
- [DECIDED] **P-2A-03:** Admin: documentos y emisión; Finance: movimientos/pagos; Communication: fuentes/hilos y constancia de entrega; Knowledge: síntesis y revisiones. Ninguno convierte un documento emitido en pago confirmado, ni una conversación en verdad semántica.
- [DECIDED] **Conservación antes de interpretación definitiva:** si una fuente/entrada está autorizada, la ingesta debe conservar el evento recibido y su procedencia de forma duradera e idempotente; identidad ambigua o procesamiento incompleto llevan a espera/diagnóstico, no pérdida silenciosa. Capturar no implica confirmar verdad ni ejecutar efectos externos. Falla de almacenamiento no puede presentarse como captura exitosa. Retención deliberada.
- [DECIDED] **Tramo 2B:** el propietario autorizó continuar con el siguiente paso del plan, iniciando únicamente diagnóstico de ingesta de Beta 3 en modalidad de **solo lectura** y agregados sin payloads sensibles. No se autorizaron modificaciones a Beta 3, workers, migraciones ni Tramo 2C.
- [UNKNOWN] Los detalles técnicos de revocación concurrente, atomicidad, retención, capacidades por operación y ciclo físico de ingesta siguen pendientes y no son aprobados implícitamente.

### Cierre documental del Tramo 2B (2026-11-14)

- [DECIDED] El propietario autorizó **cerrar 2B** con el diagnóstico read-only registrado en [evidencia de 2B](evidence/2026-11-14-tramo2b-initial-ingestion-diagnostic.md), sin insistir en resolver el lote histórico anterior al parche que reportó. Este cierre es **documental**, no certificación de una ingesta completamente funcional ni equivalencia `processed=APPLIED`.
- [DECIDED] Preservar la distinción entre hechos observados, explicación reportada del parche y preguntas no resueltas; trasladar nueve escenarios de aceptación como objetivos de pruebas sintéticas posteriores, no como resultados ya verificados.
- [DECIDED] Integrar la documentación de 2B mediante PR revisada. **No** autoriza Tramo 2C, 2E, Tramo 3, SQL, workers, rollback/replay, migraciones, ejecución de pruebas con datos reales ni escritura a Beta 3; cualquier siguiente alcance necesita instrucción específica.

### Autorización acotada de Tramo 2C (2026-11-14)

- [DECIDED] El propietario aprobó la **secuencia recomendada** `2C (contrato técnico mínimo Identity/Foundation) → 3A (implementación aislada y pruebas sintéticas) → 3B (integración vertical demostrativa)`. Por ahora la autorización de trabajo es **solo 2C de diseño**; pasar a 3A/3B exige una instrucción nueva.
- [DECIDED] Se puede publicar una rama y PR de diseño 2C y actualizar fuentes/continuidad; se preservan CORE, B4-D01–D12, P-2A-01–03 y criterios de 2B. La aprobación del orden **no** aprueba por defecto los detalles técnicos que proponga 2C ni concede capacidades nuevas a agentes.
- [PROPOSED] [IDENTITY_2C](IDENTITY_2C.md) define resolución mínima, propuestas idempotentes, referencias a dominio Work, revalidación Foundation y matriz T2C-01–19. No se aplicaron implementaciones ni se ejecutaron pruebas. Los mecanismos de concurrencia, autenticación y transacciones concretas pertenecen a revisión/3A.
- [DECIDED] No escribir en Beta 3 ni SSPM-OS, ejecutar SQL/migraciones, iniciar 3A o 3B, ni fusionar automáticamente 2C.

### Revisión y autorización de integración de Tramo 2C (2026-11-14)

- [DECIDED] El propietario dio luz verde a **revisar 2C e integrar la documentación corregida**. Esta aprobación no concede capacidades nuevas a agentes ni autoriza 3A, 3B, SQL, migraciones o escrituras a Beta 3.
- [VERIFIED — revisión documental] [IDENTITY_2C](IDENTITY_2C.md#10-revision-critica-documental--2026-11-14) fue contrastado manualmente con CORE, ARCHITECTURE y FR-AUT/FR-ID/FR-CON/FR-ING. Se corrigieron siete riesgos: deduplicación independiente del evento, doble autoridad Identity/Work, recibos locales vs semánticos, corrección de alias vs cambio de referente, casos ambiguos/incompletos, validez de `decision_ref` y autorización vs aplicación efectiva.
- [DECIDED] Se acepta la **frontera lógica de 2C**, incluyendo esas correcciones, como referencia para preparar 3A. [UNKNOWN] Los mecanismos de autenticación, revocación concurrente, control de carreras, SQL/RLS y conectores Work **aún no se han seleccionado ni probado**. Los 19 casos T2C-01–19 permanecen diseñados y **sin ejecutar**. La revisión actual fue manual en esta conversación; no atribuirla a Codex.

### División aprobada del Tramo 3 — 3A / 3AB / 3B (2026-11-14)

- [DECIDED] El propietario aprobó **separar** el alcance que antes se agrupaba en 3A, para conservar contexto y checkpoints de Codex: **3A Foundation + Identity**, **3AB ciclo de vida mínimo de evento Work sintético**, y **3B integración real entre agentes**.
- [DECIDED] **3A** implementará exclusivamente autenticación/autorización Foundation, referentes/alias/propuestas Identity y un adaptador Work **read-only** de contexto sintético. Debe entregar contrato versionado consumible por 3AB, sin worker, evento de dominio, watchdog ni incidentes.
- [DECIDED] **3AB** queda condicionado a revisión, pruebas e integración previas de 3A; tendrá SQL y pruebas independientes de captura durable, estados técnicos, resultados semánticos, reintentos, watchdog e incidentes bajo FR-ING. **3B** conserva T2C-18/19.
- [DECIDED] Repartir pruebas: T2C-01–15 al nivel de identidad en 3A (cobertura parcial identificada si requiere recibo de evento), T2C-16/17 y pruebas T3AB en 3AB, T2C-18/19 en 3B. Sin declarar PASS sin salida ejecutada.
- [DECIDED] La **aprobación de la separación solo autoriza preparar/actualizar briefs**, no ejecutar SQL, crear entornos, migrar, modificar Beta 3/SSPM-OS o integrar implementaciones. Codex requiere autorización específica para cada tramo y entorno; merge de PR documental no equivale a ese permiso.

### Autorización expresa de ejecución de 3A y preflight (2026-11-17)

- [DECIDED] El propietario autorizó **únicamente 3A Foundation + Identity**, conforme a CODEX_3A_START, en **PostgreSQL 17 local en contenedor aislado y desechable**, con datos exclusivamente sintéticos. Incluye rama independiente desde main verificado, SQL versionado, pruebas, contrato de salida para 3AB, checkpoints con commit/push y PR para revisión, sin merge automático.
- [DECIDED] No ejecutar 3AB/3B, ciclo de eventos, watchdog, ingesta, migraciones históricas, cloud o producción; no consultar ni modificar Supabase Beta 3 ni modificar SSPM-OS. Las instrucciones históricas de recuperación no autorizan consultas actuales. Si no se garantiza el entorno local aislado, detener la implementación y comunicar el bloqueo, sin usar proyectos existentes como alternativa.
- [VERIFIED] El preflight se detuvo antes de M1: Docker no disponible por CLI/rutas habituales, sin servicio/proceso detectado; PostgreSQL 17 en contenedor no verificable. [Evidencia y matriz bloqueada](evidence/2026-11-17-tramo3a-preflight.md). La autorización existe; la condición de entorno no está satisfecha. No se adoptaron decisiones físicas ni se ejecutaron pruebas SQL.

### Reanudación y revisión pendiente de implementación 3A (2026-11-17)

- [DECIDED] El propietario indicó que Docker estaba preparado, mantuvo la autorización original y pidió continuar M1–M4 después de verificación propia, conservando la rama y PR #10. Sin permiso de merge ni 3AB/3B.
- [PROPOSED] Implementación física para revisión: PostgreSQL 17, roles autenticados por SCRAM y session_user, roles separados de propiedad/ejecución, RLS forzada, políticas exactas por contexto/finalidad, lock transaccional global con READ COMMITTED, confirmaciones auténticas de duración máxima de 24 horas y oráculo de evidencia sintético read-only. La simplicidad reduce paralelismo; no se afirma aptitud para exposición pública. [Contrato y límites](INTEGRATION_3A_V1.md).
- [VERIFIED] Preflight y suite ejecutados: 28 escenarios, 23 PASS y cinco PARTIAL por criterios de evento reservados a 3AB; sin fallos finales. [Evidencia](evidence/2026-11-17-tramo3a-results.md). Se corrigió la autenticación trust inicial del laboratorio y se comprobó rechazo de credenciales incorrectas. Las pruebas no constituyen aprobación del propietario ni autorización de integración/etapa siguiente.

### Cierre documental controlado y reserva de revisión (2026-11-17)

- [DECIDED] Fuente: instrucción expresa del propietario «Cierre documental controlado de 3A», posterior a la inspección de discrepancias. Autoriza únicamente documentación/evidencia, conservación de cambios de estado en README/CODEX_3A_START/DECISIONS/IMPLEMENTATION_3A, preservación histórica, commit/push a la misma rama y actualización de PR #10 para revisión. No es aprobación técnica de esas propuestas ni autorización de merge, 3AB/3B, nuevas pruebas, Beta 3 o producción. DECISIONS es append-only respecto de lo aprobado.
- [DECIDED] `explicit_attestation` sigue **reservada a revisión externa**. El oráculo sintético comprueba referencias de prueba coincidentes, no existencia física. La separación de creación autónoma B+ y confirmación expresa del propietario permanece pendiente de revisión contractual; no se adopta una política definitiva ni se cambia comportamiento durante el cierre.
- [VERIFIED] La [investigación del NameError](evidence/2026-11-17-tramo3a-results.md#5-investigación-del-nameerror-y-validez-histórica) separa la revisión M4 completada sobre árbol modificado, el intento fallido de b744d8c y la suite completa de ef1afb8. La autorización de publicación no convierte un checkpoint defectuoso en evidencia de conformidad. Los desconocidos y límites de reportes anteriores quedan expresos.
- [VERIFIED — aclaración de enlace] El registro aprobado de revisión 2C contiene un ancla histórica sin acentos que no corresponde al encabezado actual. Se conserva esa entrada sin reescribirla; la referencia correcta es [IDENTITY_2C §10](IDENTITY_2C.md#10-revisión-crítica-documental--2026-11-14). No cambia la decisión ni el contrato.

### B4-D13 — Dos rutas de evidencia para creación de identidad (2026-11-17) [DECIDED]

- [DECIDED] **Fuente:** el propietario eligió expresamente la **opción 2** tras revisar la PR #10 y tres alternativas. Esta decisión posterior resuelve la reserva previa sobre la regla común de `explicit_attestation`; no reescribe las decisiones históricas.
- [DECIDED] **Creación autónoma B+:** requiere capacidad `identity/create_unit` vigente para actor, operación, edificio/ámbito y finalidad concretos, **más** `explicit_attestation` contrastada con evidencia independiente del agente por `source_ref`, `scope_id` y referente normalizado. Una etiqueta declarada por el cliente no constituye evidencia.
- [DECIDED] **Creación por confirmación humana:** una decisión auténtica, vigente y no revocada del propietario, que **afirme expresamente que existe la unidad identificada** y autorice registrar su identidad, constituye evidencia suficiente para Identity sin exigir el oráculo B+. Conservar procedencia `owner_reported` (reportado por el propietario), **sin afirmar verificación física**. Una aprobación genérica, ambigua o sin referente/ámbito inequívoco no basta.
- [DECIDED] **Controles compartidos:** revalidar permisos del ejecutor, scope, versión de Work, identidad, duplicados/ambigüedades, revocación, concurrencia, idempotencia y auditoría al aplicar. Una declaración del propietario no concede capacidades B+; una política B+ no equivale a confirmación humana. Identity no modifica Work ni certifica existencia operativa.
- [NOT RUN — implementación] Esta decisión funcional queda aprobada. Su traducción a SQL y pruebas sigue sujeta a verificación independiente y ejecución local PostgreSQL 17 antes del merge; los 23 PASS/5 PARTIAL históricos solo acreditan `ef1afb8`. No se autoriza 3AB/3B, acceso a Beta 3, producción ni merge de PR #10.


### Objetivo E2E Supabase propuesto tras revisión del PDF (2026-11-19) [PROPOSED / NOT DECIDED]

- [REPORTED] El propietario quiere una base Beta 4 utilizable con pipeline de extremo a extremo, seguida de archivo/respaldos de Beta 3 y eventual limpieza/reutilización de su Supabase. La existencia de esa meta **no autoriza** exportación de datos, limpieza, borrado ni despliegue.
- [SOURCE / PROPOSED] Documento aportado: *Ariel OS Beta 4 — Diseño base en Supabase (desde cero)*, PDF de 15 páginas, 19-nov-2026. Propone P1 (captura, recuperación entre agentes, ambigüedad, corrección, acceso restringido), proyecto Supabase dedicado, tres autoridades, siete funciones, append-only estricto y fases F0–F5. Revisado en [E2E_SUPABASE_TARGET](E2E_SUPABASE_TARGET.md). El contenido se **registra para revisión**; no se asigna un nuevo B4-D14 ni se afirma aprobado.
- [OPEN] P-E2E-01 destino Supabase (nuevo frente a reutilizar SSPM OS), región y costo; P-E2E-02 piloto/datos reales; P-E2E-03 contrato físico de gateway/RLS/append-only y cola; P-E2E-04 portar o reescribir 3A/3AB con criterios de pruebas existentes. P-E2E-05 es corrección documental por PR #10; no decisión arquitectónica.
- [VERIFIED — GitHub] PR #10 fusionada en main (SHA c9d162a3e1eb63e0a8d4f8ee7910722850d9ed50). PR #11 permanece draft, código 3AB no probado. Los 23 PASS/5 PARTIAL de ef1afb8 **no** acreditan B4-D13 ni 3AB. Ningún resultado P1 PASS.
- [SECURITY NOTE] El PDF propone RLS forzada con service_role como executor; sin embargo, roles privilegiados/secret keys de Supabase pueden omitir RLS. No inferir protección a partir de FORCE RLS; la autoridad debe verificarse en el servicio y en los contratos SQL antes de exposición. Fuente: https://supabase.com/docs/guides/database/secure-data.

### P-E2E-01 — Proyecto Supabase dedicado para Beta 4 (2026-11-19) [DECIDED]

- [DECIDED — OWNER] El propietario confirmó expresamente: **«Tendrá su propio proyecto en Supabase»**. Beta 4 tendrá un proyecto Supabase **nuevo, dedicado e independiente** del proyecto actual `SSPM OS` / Beta 3 (`tfxgsndeaebctdatueox`). Esta decisión **resuelve la alternativa de destino** P-E2E-01 previamente documentada como OPEN. No se reutilizará ni limpiará Beta 3 como destino inicial de Beta 4.
- [NOT AUTHORIZED] Aprobar el destino arquitectónico **no** autoriza aún crear/provisionar el proyecto ni aceptar costos, fijar organización/región, subir datos reales, ejecutar migraciones en cloud, modificar o borrar Beta 3. Tales acciones requieren verificaciones y consentimiento posteriores.
- [OPEN] Subsisten los parámetros de provisión (organización, región, plan y costo), P-E2E-02 (datos reales), P-E2E-03 (modelo físico y seguridad), P-E2E-04 (portabilidad 3A/3AB), y la decisión futura de archivo/retiro de Beta 3. Preservar evidencia, restauración y autorización independiente para cualquier cambio destructivo.


### P-E2E-02–04 — Datos, persistencia, autenticación y destino del código (2026-11-19) [DECIDED]

- [DECIDED — OWNER / P-E2E-02 / opción **B**] **Datos reales:** desarrollar y aprobar primero la prueba P1 exclusivamente con **fixtures sintéticos**. Después de P1, habilitar **solo un piloto real limitado, controlado y explícitamente autorizado** en Work; no cargar datos reales por el mero hecho de pasar P1. Ninguna migración amplia de Beta 3 ni datos de otros dominios quedan aprobados por esta decisión.
- [DECIDED — OWNER / P-E2E-03a / opción **B**] **Persistencia:** los hechos, eventos crudos, evidencias, afirmaciones, decisiones y correcciones canónicas conservan historia **inmutable (append-only)**. Se **permiten UPDATE técnicos acotados** en colas, leases, punteros de estado operativo y proyecciones reconstruibles, condicionados a que cada transición relevante tenga registro/auditoría durable e inmutable, recuperable por tiempo/autoridad. Esto **sustituye para el diseño físico** la interpretación de «ninguna tabla se actualiza» del PDF; no autoriza modificar o borrar historia canónica, ocultar transiciones ni usar un UPDATE técnico para alterar semántica. El contrato específico de transición, atomicidad, exclusiones y retención aún debe diseñarse y probarse.
- [DECIDED — OWNER / P-E2E-03b / opción **C**] **Autenticación híbrida:** **Supabase Auth** identifica al propietario; un **gateway** autentica individualmente a los agentes; **Foundation** consulta y exige capacidades vigentes por actor, dominio, operación, propósito y alcance, especialmente antes de cada efecto. Más evidencia nunca concede privilegios. Revocación efectiva debe demostrarse con carreras y tokens caducados. Las claves privilegiadas de backend (incluidas service_role/secret) pueden omitir RLS: no depender exclusivamente de RLS ni colocar secretos en cliente/Android/Git. El diseño exacto de credenciales, gateway, RPC, aislamiento y amenazas está pendiente de implementación/pruebas.
- [DECIDED — OWNER / P-E2E-04 / opción **B**] **Reutilización:** **reescribir completamente desde cero la implementación física de 3A/3AB** para el proyecto Supabase de Beta 4. No portar ni desplegar automáticamente SQL 001–006, roles SCRAM/session_user, fixtures, locks o APIs locales del laboratorio. **Conservar CORE, B4-D01–D13, fronteras funcionales e invariantes como requisitos aprobados**; preservar la implementación antigua y sus resultados como referencia histórica no normativa de código; las pruebas anteriores sirven como inspiración/criterios que deberán reimplementarse y ejecutarse sobre el nuevo código. PR #10 queda como antecedente integrado a Git, PR #11 draft **no se fusiona automáticamente** ni se elimina/reescribe destructivamente.
- [AUTHORIZATION LIMIT] Estas cuatro elecciones se aprobaron expresamente mediante mensaje del propietario «datos=B, persistencia=B, autenticación=C, reutilización 3A/3AB=B». Son **decisiones de arquitectura**, no autorización para provisionar Supabase, aceptar costos, crear infraestructura, habilitar datos reales, ejecutar migraciones en cloud, escribir/borrar Beta 3 ni fusionar PR #12. P-E2E-01 (proyecto dedicado) sigue aprobado; región/organización/precio, implementación detallada, prueba P1 y la fecha del piloto permanecen pendientes.


### F0 — Proyecto Beta 4 creado y primer laboratorio Foundation (2026-11-19) [DECIDED / VERIFIED]

- [DECIDED — OWNER] Tras confirmar organización **Seyll**, región **Ohio / us-east-2** y costo cotizado **$0 USD/mes**, el propietario respondió expresamente **«Sí»** a la solicitud de creación. Se autorizó únicamente **provisionar el proyecto nuevo** Beta 4, no ejecutar migraciones, incorporar datos reales ni modificar Beta 3. Esta autorización posterior **sustituye para esa acción concreta** la restricción histórica anterior de no provisión.
- [VERIFIED — SUPABASE] Proyecto creado: **Ariel OS Beta 4**, referencia `lgobfwjdtdnbwcarnlil`, organización `Seyll`, región `us-east-2`, PostgreSQL **17.12**, estado `ACTIVE_HEALTHY`. Cuenta actualmente expone dos proyectos independientes: éste y `SSPM OS` / Beta 3 (`tfxgsndeaebctdatueox`). La cotización fue $0/mes al crear; no se garantiza que futuros consumos o cambios de plan sean gratuitos.
- [OWNER — GO] Posteriormente el propietario dio luz verde **«🟢»** para iniciar **F0**. Se interpreta como preparación/validación controlada de F0 sobre código y laboratorio sintético, **no** como consentimiento para desplegar código aún no auditado en el proyecto alojado ni para fusionar ramas.
- [VERIFIED — GITHUB] PR [#13](https://github.com/Seyllc/ariel-os-beta4/pull/13) (draft) contiene **implementación nueva y separada** Foundation F0 en `experiments/f0/foundation.sql`, pruebas `tests/f0/foundation_smoke.sql` y CI PG17. Run [44581842950](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44581842950) completó **success**, job 135764265802; el log dice `F0 PASS: 1 durable raw event, idempotent replay, conflict, immutable canon, 3 audit transitions, denied external role, forced RLS`. SHA de código probado `1c3a2f7321ea6a849bbecf5339dc007927e8bc7a`. Evidencia en rama PR #13: `docs/beta4/evidence/2026-11-19-f0-foundation-pg17.md`.
- [SCOPE] Este PASS acredita solo **Foundation sintético**, no Supabase real, gateway, autenticación híbrida, Identity, Work ni P1. No se generó ni aplicó migración Supabase. La PR #12 sigue documental y sin fusionar; la PR #11 3AB antigua permanece draft/NOT RUN.

### B2-01 — Primer cruce ChatGPT → Claude y bandeja de confirmaciones (2026-11-20) [DECIDED / PROPOSED]

- [DECIDED — OWNER] Criterio del Bloque 2 aprobado con «Aprobado»: interpretación desde otro agente sin editar el evento; claim y pendiente en la ubicación correcta; replay `DUPLICATE`; lectura desde otra conversación. Ver [evidencia](evidence/2026-11-20-b2-chatgpt-to-claude-hosted.md).
- [DECIDED — OWNER] Para el evento ficticio ambiguo, el propietario eligió primero «Dejarlo ambiguo» y después respondió «West». Son decisiones sobre datos ficticios, no una regla de autocreación ni de resolución automática.
- [DECIDED — OWNER] Ruta para corregir el defecto: «Repo + PR + Supabase»: migración 012 y prueba en rama con PR; aplicar en Supabase alojado **solo tras aprobación expresa** del PR, conservando la paridad byte a byte.
- [PROPOSED] `sql/012_confirmation_inbox.sql`: estado técnico `AWAITING_CONFIRMATION` (espera estable reanudable), tabla `foundation.confirmation` (OPEN/ANSWERED/SUPERSEDED, sin borrado), `foundation.confirmation_inbox()`, validación al enviar (`22023`) de declaraciones ambiguas mal formadas o con alcance/pendientes, y recibo `AWAITING_CONFIRMATION`. Dos orígenes: `AGENT` (el intérprete declara `facts.scope_status='AMBIGUOUS'` + `scope_candidates`) y `SERVER` (el alcance afirmado no coincide con una etiqueta exacta, pero un alias coincide con 2+ entidades registradas en ese nivel: sitio, unidad o equipo).
- [DECIDED — OWNER] «Y de paso resuelves el que solo lo detecte»: la detección por servidor entra en el mismo PR #35. Un alias único (`RESOLVED`) o una etiqueta desconocida (`NONE`) **no** abren pregunta: siguen en `WAITING_IDENTITY`, sin resolución automática por alias.
- [CHANGED] La aceptación de tres ubicaciones ahora espera `AWAITING_CONFIRMATION` con pregunta `SERVER` (antes `WAITING_IDENTITY`) para la interpretación que solo nombra «Water heater», y `ANSWERED` tras la revisión explícita.

### B2-02 — Dirección de Work v1 (2026-11-20) [DECIDED / PROPOSED]

- [DECIDED — OWNER] Work debe funcionar **sobre la marcha** (al recibir tickets y acordar citas), no como bitácora de fin de día.
- [DECIDED — OWNER] **Ariel OS es la fuente de verdad de las citas**; Google Calendar es una copia sincronizada por un agente.
- [DECIDED — OWNER] Las horas deducidas de la conversación se guardan como **estimaciones con origen** y se confirman en la bandeja.
- [DECIDED — OWNER] El scheduler de Beta 4 se diseña **desde cero y nativo**, tomando de Beta 3 solo ideas (decisión `scheduler_infrastructure`, revisada en solo lectura el 2026-11-20).
- [DECIDED — OWNER] Hoy trabaja prácticamente con **una sola compañía**: la compañía se liga al trabajo, con valor por defecto desde el sitio.
- [DECIDED — OWNER] **Instrucciones de acceso** (lockbox, códigos, dónde quedó la llave): se **guardan normalmente**, fechadas y con procedencia; el código más reciente reemplaza al anterior en la vista actual. Revisa una respuesta anterior de la misma conversación («guardar durante la visita y borrar después»): los códigos de lockbox se cambian seguido.
- [PROPOSED] Diseño y gates W1–W6 en [WORK_V1](WORK_V1.md). No autoriza migraciones ni datos reales.

### W1-01 — Diseño Work v1 aprobado e inicio de W1 (2026-11-20) [DECIDED / PROPOSED]

- [DECIDED — OWNER] «🟢» tras el resumen de WORK_V1: se aprueba el diseño (PR #36 fusionado) y el inicio de W1.
- [PROPOSED] W1 = migraciones 013 (contrato v2 `items`, aplicación atómica, todo o nada) y 014 (`ariel_os_probe` + `foundation.bootstrap`). La atomicidad es una elección de implementación: un ítem con identidad desconocida retiene a los demás hasta registrarla; a cambio, una revisión nunca queda aplicada a medias.

### B2-03 — Criterio 4 cerrado; el probe no empuja al bootstrap (2026-11-21) [DECIDED]

- [DECIDED — OWNER] El criterio 4 del Bloque 2 pasa con un ChatGPT sin contexto ni instrucciones personalizadas ([evidencia](evidence/2026-11-21-b2-criterion4-context-free-agent.md)). **Bloque 2 cerrado.**
- [DECIDED — OWNER] Que el agente se detenga tras `ariel_os_probe()` y solo ejecute `foundation.bootstrap()` cuando la petición lo requiere es el comportamiento **correcto** (Progressive Retrieval, FR-RETRIEVAL), heredado de Beta 3. Se descarta la propuesta de que el probe indique ejecutar el bootstrap de inmediato.

### W2-01 — Modelo de identidad, relaciones y grafo (2026-11-21) [DECIDED / PROPOSED]

- [DECIDED — OWNER] Vocabulario inicial **mínimo**: `tenant_of`, `works_for`, `coordinates_for`, `manages`, `above` (y su inversa leída en el grafo). `assigned_to`, `waiting_on` y `blocks` son de Work y entran en W3.
- [DECIDED — OWNER] Las relaciones inferidas por un agente entran como **propuesta** en la bandeja y no cuentan en el grafo. **La palabra del propietario es evidencia suficiente**: si el agente pregunta («¿me confirmas que el inquilino de esta unidad se llama X?») y el propietario confirma, la relación queda confirmada y el flujo continúa, aunque no haya otra evidencia.
- [PROPOSED → implementado en 015] Solo un **sí claro** confirma y un **no claro** rechaza; una respuesta dudosa deja la propuesta abierta. La respuesta se captura como evento `owner_confirmation` (texto literal), que queda como evidencia de la relación o entidad creada. La confirmación del propietario es evidencia operativa, no legal (B4-D10).
- [PROPOSED → implementado en 015] Nodos canónicos: sitio, unidad, equipo, **persona**, **organización**. Los lugares son únicos por nombre dentro de su padre; **personas y organizaciones no** (homónimos): se identifican por teléfono/correo normalizados. Un nombre suelto nunca crea ni empareja una persona: eso es una propuesta.
- [PROPOSED → implementado en 015] La estructura sigue siendo llave foránea, no arista. El grafo (`identity.graph_edge`, `identity.neighbors`) es una proyección descartable de las llaves foráneas y las relaciones vigentes. No hay tabla genérica de tripletas.

### W3-01 — W3 dividido; trabajos (W3a) (2026-11-21) [DECIDED / PROPOSED]

- [DECIDED — OWNER] «Si» para arrancar W3. Claude lo dividió en **W3a** (trabajos, ticket, estado interno y externo, vínculo con hechos y pendientes) y **W3b** (tipos de hecho, hipótesis con evidencia, pendientes tipados de decisión o recurso), por tamaño y capacidad de revisión. El propietario fue informado al inicio.
- [PROPOSED → implementado en 016] Un trabajo se identifica por `(system, ref)`: el número de ticket de la plataforma del cliente, o `internal` más una referencia estable. Varias capturas del mismo ticket resuelven al mismo trabajo. El mismo número con otro sitio o unidad es un **INCIDENT 23505**, nunca una fusión silenciosa.
- [PROPOSED → implementado en 016] El estado interno (`OPEN → SCHEDULED → IN_PROGRESS → WAITING(motivo) → DONE/CANCELLED`) y el estado externo observado de la plataforma son historias separadas: un «Completed» externo no cierra el trabajo interno.
- [PROPOSED → implementado en 016] La pertenencia de hechos y pendientes a un trabajo se **deriva** de la interpretación que nombra el trabajo; no hay tabla de enlaces duplicada. La compañía se toma por defecto de la única organización que `manages` el sitio.

### W3b-01 — Tipos de hecho, hipótesis y decisiones de terceros (2026-11-21) [DECIDED / PROPOSED]

- [DECIDED — OWNER] «Si» para arrancar W3b (13:39 CST).
- [PROPOSED → implementado en 017] Cada ítem puede llevar `kind`: `OBSERVATION`, `HYPOTHESIS` o `ACTION`. Si no lo lleva queda sin tipo, como todos los claims anteriores: **no se reclasifica el histórico**.
- [PROPOSED → implementado en 017] **Una hipótesis nunca se presenta como hecho:** `current_claims` y `history` la excluyen. Se lee con `work.hypothesis_list` y en `job_timeline` con su propio tipo de entrada. Estados: `OPEN` → `FAVORED` / `DISCARDED` / `CONFIRMED`, append-only. Cualquier estado distinto de `OPEN` exige al menos una evidencia: un claim `OBSERVATION`/`ACTION` del **mismo sitio** (puede ser de otra unidad, como la de arriba). Una hipótesis `CONFIRMED` sigue siendo hipótesis confirmada; el hecho observado es su evidencia.
- [PROPOSED → implementado en 017] Pendientes tipados. Una cadena sigue siendo `VERIFY`. `DECISION` lleva de 2 a 10 opciones, quién decide (texto) y motivo. `RESOURCE` lleva el recurso. Cerrar una `DECISION` exige registrar la opción elegida. Una elección fuera de las opciones se **conserva** con `matched_option=false`, no se rechaza: en la vida real los administradores pueden elegir otra cosa.
- [PROPOSED → implementado en 017] **Corrección de un hueco de 013:** un pendiente abierto dentro de un ítem v2 solo se podía cerrar con una revisión v1 `facts`; con v2 el cierre caía en `pending_failure`. Ahora el alcance de cierre se toma de `facts`, de cualquier ítem o del trabajo (que no tiene equipo).
- [PROPOSED] Quién decide se guarda como texto. Ligarlo a una persona u organización de Identity (W2) queda para cuando haga falta.

### W4-01 — Visitas, admisión y copia al calendario (2026-11-21) [DECIDED / PROPOSED]

- [DECIDED — OWNER] 🟢 para arrancar W4 (14:55 CST).
- [DECIDED — OWNER] Colchón de traslado **fijo de 45 min** entre visitas confirmadas mientras no haya direcciones reales. El agente puede ajustarlo por visita (0–240 min).
- [DECIDED — OWNER] Si el inquilino confirma solo la hora de llegada, **siempre se le pregunta al propietario** cuánto dura la visita. No hay duración por defecto.
- [PROPOSED → implementado en 018] Admisión cerrada y decidida por la base de datos:
  - `NEEDS_DATA`: confirmada sin hora de fin.
  - `CONFLICT`: dos confirmadas a menos del colchón.
  - `USER_DECISION`: cruce con una visita tentativa.
  - `DEFER`: el inquilino la pospone.
  - `DIRECT`: todo lo demás.

  Las tres primeras abren una pregunta `SERVER` en `confirmation_inbox()` y retienen **toda** la revisión (ningún hecho se aplica) hasta que una revisión posterior la responda. `DEFER` se registra sin pregunta, porque no hay nada que decidir.
- [PROPOSED → implementado en 018] Las visitas confirmadas o hechas bloquean su ventana más el colchón en una proyección con **restricción de exclusión**, como respaldo de la verificación determinista. Una visita `DONE` o `CANCELLED` queda cerrada: otra visita usa otra clave.
- [PROPOSED → implementado en 018] Ariel OS es la autoridad; el calendario es una copia.
  - Cada revisión que cambia la copia genera una tarea `UPSERT` o `DELETE`.
  - `calendar_queue()` muestra solo la última tarea de cada visita sin `DONE`, con el evento previo a actualizar.
  - El agente con el conector registra `DONE` o `FAILED` con `record_calendar_receipt`. `DONE` vale una vez por tarea: repetirlo da `DUPLICATE` y otro ID de evento se rechaza.
- [PROPOSED] Las horas se muestran en `America/Chicago` en las preguntas y en la línea de tiempo. La copia real a Google Calendar no se ejecuta mientras los datos sean sintéticos.

### W5-01 — Marcas de tiempo y horas (2026-11-21) [DECIDED / PROPOSED]

- [DECIDED — OWNER] «Si» para arrancar W5 (15:48 CST).
- [DECIDED — OWNER] Las horas son **tiempo en sitio**, de la llegada a la salida. El traslado queda fuera hasta que haya direcciones (W6).
- [DECIDED — OWNER] **Sin redondeo:** minutos exactos. Si hace falta redondear, lo decide la factura (Office).
- [DECIDED — OWNER, 2026-11-20, ya en WORK_V1] Las horas deducidas son estimaciones. Solo cuentan las marcas `STATED` y las que el propietario confirme.
- [PROPOSED → implementado en 019] Marca `ARRIVAL`/`DEPARTURE` por visita, con origen `STATED`, `INFERRED` o `MESSAGE_TIME`. Las dos últimas exigen `basis`.
  - Las estimaciones esperan en `work.time_mark_inbox()` sin retener el resto de la revisión (a diferencia de W4, aquí no hay nada que se aplique mal mientras tanto).
  - Se deciden con un evento `owner_confirmation` y `decide_time_mark`: solo un YES o NO claro decide; UNSURE la mantiene pendiente.
  - Si el propietario da otra hora, se registra como una marca `STATED` nueva.
  - La marca contada más reciente de cada tipo reemplaza a la anterior sin borrarla.
- [PROPOSED → implementado en 019] Las horas se derivan, nunca se capturan:
  - `visit_hours` da el estado `COMPLETE`/`PENDING_CONFIRMATION`/`MISSING`/`INVALID`.
  - `job_hours` y `company_hours` cuentan solo las visitas `COMPLETE` e informan cuántas quedan incompletas, para que un total nunca sea parcial en silencio.
  - La compañía es la del trabajo (W3a).

### PR-01 — Progressive Retrieval R0–R4 para todos los dominios (2026-11-21) [DECIDED / PROPOSED]

- [DECIDED — OWNER] Antes de W6, el propietario pidió que ningún agente se sature de contexto: debe saber qué hay y dónde buscarlo, y extraer solo lo necesario. Aprobó la propuesta («Me gustó así», 17:22 CST).
- [VERIFIED] Hallazgo previo: `foundation.bootstrap()` entregaba las reglas de todos los dominios más listas de hasta 50 filas. Con la base casi vacía eran 13,700 caracteres y crecía con los datos y con cada gate.
- [PROPOSED → implementado en 020] Niveles, con la escala R0–R4 heredada de Beta 3:
  - **R0** probe.
  - **R1** `foundation.index()`: por área, para qué sirve, conteos abiertos, versión de las reglas y punteros por nombre; sin reglas ni filas. Tamaño acotado. Más `foundation.about(entidad)`, el mismo nivel acotado a una entidad.
  - **R2** `foundation.contract(área)`: reglas y firmas exactas de un área, solo para escribir.
  - **R3** listas con límite, solo con referencias.
  - **R4** texto original exacto (`event_source`) y líneas de tiempo completas.
- [PROPOSED → implementado en 020] Cada dominio se registra en `foundation.capability` (punteros `regprocedure`: no se puede registrar una función inexistente). Agregar un dominio es agregar filas, sin reescribir el índice.
- [PROPOSED → implementado en 020] `sensitivity='SENSITIVE'`: el área aparece en el índice y en `about` sin conteos ni punteros («on request»). Las reglas de acceso de esos dominios vendrán con ellos.
- [PROPOSED → implementado en 020] `foundation.bootstrap()` queda como alias del índice R1 (los agentes que lo aprendieron llegan al índice liviano). El probe pasa a `protocol_version` 3 y apunta a `foundation.index()`.
- [VERIFIED — LOCAL] Medido:
  - probe: 156 caracteres;
  - índice con 6 áreas: unos 2,000 caracteres, y crece 2 caracteres con 60 trabajos más;
  - índice con 11 áreas, una sensible: 2,912 caracteres;
  - cada R2: entre 950 y 2,000 caracteres;
  - `about(unidad)`: 346 caracteres.
- [PROPOSED] **Límite conocido:** unos 180 caracteres por área. Pasadas unas 12 áreas, el índice tendrá que agruparse por dominio (R1 por dominio y luego por área) para seguir bajo 3,000. Fuera de alcance por ahora: permisos por agente y búsqueda semántica.

### PR2-01 — R3 adaptativo dentro de cada área (2026-11-21) [DECIDED / PROPOSED]

- [DECIDED — OWNER] Luz verde (20:00 CST) para que la carga dentro del dominio siga siendo paulatina: un índice de lo que contiene, por dirección o por fecha, sin cargarlo todo.
- [VERIFIED] Hallazgo previo: `work.job_list()` no tenía límite y devolvía todas las columnas. Con 200 trabajos eran unos 50,000 caracteres en una llamada.
- [PROPOSED → implementado en 021] `foundation.browse(área, filtros, cursor, límite)`, una sola llamada que se adapta a cuánto hay:
  - **pocas filas** (≤ 15 por defecto): filas compactas;
  - **muchas**: grupos con conteo por la primera dimensión que realmente divide (propiedad → unidad, estado, mes, día…);
  - **después de dos niveles de filtro**: páginas con cursor.
- [PROPOSED → implementado en 021] Detalles:
  - Las dimensiones que no dividen (un solo valor) se saltan.
  - Los grupos tienen un tope de 30.
  - Un JSON null quita un filtro por defecto («solo abiertos»).
- [PROPOSED → implementado en 021] Formato compacto:
  - los nombres de columna van una sola vez en `cols`;
  - las columnas que fija un filtro no se repiten en cada fila;
  - nunca hay texto crudo (las vistas de referencia `event_brief` y `fact_brief` no lo tienen; eso es R4).
- [PROPOSED → implementado en 021] Cada área declara en `foundation.browse_source` qué se puede explorar (vista, columnas, dimensiones, filtros por defecto). Un dominio futuro agrega una fila, no una función.
  - Áreas registradas: `foundation.events`, `work.facts` (pendientes), `work.jobs`, `work.visits` y `work.history` (nueva área: hechos por lugar y fecha).
  - El índice R1 marca `"browse":true` y la respuesta de `browse` dice sus dimensiones.
  - Las listas que `browse` cubre salen de los punteros R1, pero siguen existiendo.
- [VERIFIED — LOCAL] **Corrección de una estimación del agente:** había dicho que unas 25 filas eran unos 2,500 caracteres; medido, con el formato de objeto eran unos 280 caracteres por fila. Con el formato de columnas:
  - una página llena de 15 filas: unos 2,300 caracteres;
  - 45 trabajos agrupados por propiedad: 392 caracteres.
- [VERIFIED — LOCAL] **El índice R1 llega al tope:** 7 áreas reales más 5 de prueba dan 12 áreas y 2,988 caracteres, de un tope de 3,000. El próximo dominio real (Office, Finance…) requerirá **agrupar el R1 por dominio** antes de registrarse.
- [PROPOSED] Los umbrales (15 filas, 30 grupos, 2 niveles de filtro) son un punto de partida razonable, no un óptimo medido; se afinan con datos reales (W6).

### X-01 — Capa transversal futura: Context Engine (2026-11-21) [DECIDED / PROPOSED]

- [DECIDED — OWNER] El propietario compartió una propuesta de ChatGPT (Context Engine: Retrieval Planning + Relevance Discovery, Context Pack con procedencia, «no encontré» frente a «no consulté»). Acordó:
  - la mayoría ya existe con otros nombres (catálogo de capacidades, R0–R4, `browse`);
  - **el motor transversal de descubrimiento espera hasta que exista al menos un segundo dominio real**, porque sin otro dominio no se puede probar;
  - **todo lo que se desarrolle en Work debe contemplar que habrá una o dos capas transversales** que atraviesen todos los dominios.
- [DECIDED — OWNER] Luz verde para el gate PR3, la parte barata y ya útil:
  - las respuestas dicen qué áreas se consultaron y cuáles no (para no confundir «no hay» con «no se miró»);
  - procedencia uniforme en las filas: origen, fecha, certeza y referencia;
  - mapa declarado de «esta área puede afectar a esta otra»;
  - agrupar el R1 por dominio, que ya está en su tope.
- [PROPOSED] Restricciones para Work desde ahora, derivadas de X-01:
  - toda fila nueva lleva origen y fecha;
  - toda área nueva se registra en `capability`/`browse_source`;
  - ningún dominio depende del motor transversal para funcionar;
  - el descubrimiento lo hace el modelo con un presupuesto medible; la base da el terreno (grafo, `about`, mapa de afectación).
- [PROPOSED] Nombres: los niveles R0–R4 significan **costo de carga**. Las categorías de ChatGPT (actual, relaciones, historia, fuentes) caben dentro de ellos. El contrato de escritura (`contract`) no es un nivel de recuperación: se documentará como «manual de escritura».

### PR3-01 — Alcance, procedencia, efectos y R1 por dominio (2026-11-21) [DECIDED / PROPOSED]

- [DECIDED — OWNER] Luz verde (X-01) para las cuatro piezas.
- [PROPOSED → implementado en 022] **R1 por dominio.**
  - `foundation.index()` lista solo los dominios (`foundation.domain`: nombre, para qué, sensibilidad) y los nombres de sus áreas.
  - `foundation.index(dominio)` da los conteos y punteros de ese dominio (la forma que tenía el R1 completo).
  - Un dominio nuevo es una fila; su área no puede registrarse sin él (llave foránea).
  - Un dominio sensible muestra sus áreas como «on request».
  - `protocol_version` pasa a 4.
- [PROPOSED → implementado en 022] **Mapa de efectos** `foundation.area_effect(desde, hacia, por qué ≤ 60)`, declarado, no inferido.
  - Aparece en R2 (`affects` / `affected_by`) y en `browse` como `scope.check_also`.
  - 8 efectos iniciales en Work, por ejemplo «capturas sin procesar pueden cambiar trabajos» o «las horas se marcan en visitas».
- [PROPOSED → implementado en 022] **Procedencia uniforme.**
  - Cada fuente de `browse` declara qué columnas son `origin`, `at`, `certainty` y `ref`. `ref` es siempre el evento fuente, y abre `foundation.event_source(ref)`.
  - Certeza: `captured`, `observed` o `reported`; `confirmed` queda reservado para confirmaciones del propietario.
  - En trabajos, `ref` es la fuente del último cambio, y la referencia propia del trabajo pasa a llamarse `job_ref`.
- [PROPOSED → implementado en 022] **Consultado / no consultado.**
  - `browse` dice `consulted: [área]`, `not_consulted: "every other area"` y `check_also`.
  - `about()` reparte cada área en consultada o no consultada.
  - `index(dominio)` lista las áreas sensibles como no consultadas.
- [PROPOSED → implementado en 022] **Medido, no estimado.** Con la procedencia, una página de 15 trabajos en el peor caso (cada fila de un canal distinto) medía 4,038 caracteres. Por eso:
  - una columna igual en todas las filas se dice una vez, en `same`;
  - una página se corta a 2,400 caracteres de filas, con cursor.

  Peor caso medido: 9 de 15 filas por página, ≤ 2,813 caracteres. Caso normal: 15 filas, 2,106 caracteres.
- [PROPOSED] Pendiente de W6: `confirmed` aún no se asigna a ninguna fila; las visitas admitidas por respuesta del propietario siguen como `reported`.

### W6a-01 — Puerta controlada de datos reales (2026-11-21) [DECIDED / PROPOSED]

- [DECIDED — OWNER] «Autorizado» (21:44 CST) para W6, como autorización expresa separada (P-E2E-02 opción B). Elecciones del propietario:
  - **todo el dominio Work** entra al piloto;
  - de una captura de pantalla se guarda **texto + huella (hash), sin imagen** (resuelve la pregunta 3 de WORK_V1);
  - los **datos de terceros se guardan tal cual** (nombres, teléfonos, direcciones), nunca en Git;
  - **W6 por partes**, W6a primero.
- [PROPOSED → implementado en 023] Piloto con nombre en `foundation.pilot`:
  - W6 abarca `work` e `identity`, porque Work necesita sitios, unidades y personas.
  - Una captura real lleva `raw_payload {"pilot":"W6"}`; las pruebas siguen con `{"synthetic":true}`.
  - Se rechazan en la captura: las dos marcas juntas, un piloto desconocido o cerrado, y una marca que no sea texto.
  - Un evento del piloto solo se interpreta dentro de sus dominios.
- [PROPOSED → implementado en 023] **Interruptor de apagado:** cerrar el piloto (`closed_at`, con motivo) detiene capturas e interpretaciones de ese piloto. Un piloto no se reabre ni se borra.
- [PROPOSED → implementado en 023] El predicado «solo sintético» de 16 funciones se sustituye por `foundation.event_admitted(raw_payload)`:
  - la sustitución es mecánica, con `pg_get_functiondef`;
  - la migración verifica que fueron exactamente 16 y que no queda ninguno.
- [PROPOSED → implementado en 023] Marcas de origen:
  - Cada claim registra su origen desde el evento fuente: `synthetic` o `agent_interpretation_of_pilot_source`.
  - `identity.entity.synthetic` deja de afirmarse en filas nuevas (NULL): una entidad la comparten evidencias reales y ficticias, y su origen está en sus eventos.
- [OPEN] Siguientes gates de W6: almacenamiento privado (fotos de diagnóstico), direcciones y traslado, extracción confiable de capturas.


### P-E2E-03b-R1 — Gateway por agente pospuesto (2026-11-21) [DECIDED]

- [DECIDED — OWNER] «No me importa tanto el control por agente porque como soy yo el único usuario y son mis diferentes plataformas de agentes las que lo usan… sería una fricción innecesaria» (22:46 CST). El propietario añadió que Beta 3 ya funciona así. El gateway por agente de P-E2E-03b queda **pospuesto**.
- [ACCEPTED RISK] Cualquier agente con el conector Supabase lee y escribe todo. Siguen dos riesgos:
  - instrucciones escondidas en contenido externo que un agente lee (mensajes, correos, páginas);
  - errores de un agente con permisos de administrador, que pueden saltarse los candados append-only.

  La API pública sigue cerrada: las tablas están revocadas para `anon`/`authenticated`.
- [PROPOSED] Mitigaciones sin fricción:
  - un respaldo de la base que no dependa de los agentes;
  - volver a decidirlo **una vez**, antes de meter expedientes legales reales (OFFICE_V1 §5).

### O-01 — Office: núcleo y archivos (2026-11-21) [PROPOSED]

- [PROPOSED] Diseño en [OFFICE_V1](OFFICE_V1.md):
  - Office es la oficina administrativa personal del propietario, no la de una compañía;
  - el núcleo es expediente + documento, no la factura;
  - Office es dueño del proceso documental, no de los hechos que describen los documentos.
- [VERIFIED — Beta 3, solo lectura] Patrón de archivo:
  - versiones en la base (`admin.document_versions`, con `content_hash`);
  - archivo en Google Drive, registrado por cola (`system_b2.evidence_ingestion_outbox`);
  - registro durable (`system_b2.durable_evidence_registry`, con `provider_file_id` y `source_fingerprint`).

  El propietario confirmó que así funciona: «hay una copia en el drive».
- [PROPOSED] Beta 4 reescribe ese patrón: Drive es el almacén y la base es el registro (versión, huella, ID, procedencia). Sustituye a «almacenamiento privado en Supabase» de W6.

### O-02 — Tarifario por tipo de trabajo (2026-11-21) [DECIDED / PROPOSED]

- [VERIFIED — invoicer.ai, solo lectura] Datos de partida:
  - 97 facturas: $29,140.50 facturados, $3,715 por cobrar;
  - 298 artículos en el catálogo;
  - 4 facturas leídas completas.
- [VERIFIED] El cobro pasó a **por horas** entre mediados y finales de septiembre de 2026: la INV-00077 (15-sep) es de precio fijo; la INV-00091 (30-sep) ya es por hora.
- [DECIDED — OWNER] «Yo digo que lo unifiques» (23:14 CST): un tipo de trabajo, una tarifa. Las diferencias observadas eran inconsistencias, no intención.
- [PROPOSED — valores de la unificación; el propietario puede cambiarlos]

  | Tipo de trabajo | Tarifa por hora | Origen |
  |---|---|---|
  | General, drywall, carpintería, pisos, acarreo, instalaciones simples | $35 | catálogo + INV-00098/00099 |
  | Instalación de electrodomésticos | $40 | INV-00098 |
  | Plomería, techos (incluye el piloto del calentador de agua, antes $40) | $45 | catálogo + INV-00099 |
  | HVAC: diagnóstico, reparación e inspección de calefacción (antes $45/$50) | $50 | Beta 3 + INV-00091 |
  | Cerrajería | $65 | catálogo |
  | Eléctrico | $75 | catálogo |
  | Materiales y partes | línea aparte, al costo del material | todas |

- [PROPOSED] Office guarda el tarifario con historia: tipo, tarifa, vigencia desde y origen. Una factura usa la tarifa vigente en la fecha del trabajo. Un tipo de trabajo dudoso abre una pregunta en la bandeja; nunca se inventa una tarifa.
- [OPEN] Índice completo del historial: leer las 97 facturas con un script. Sirve para verificar la tabla y medir rangos.

### O-03 — No se cobra un trabajo sin terminar (2026-11-21) [DECIDED / PROPOSED]

- [DECIDED — OWNER] «Prefiero no cobrar hasta terminar un trabajo que empezar a tener esa mala costumbre de cobrar algo sin acabar» (23:16 CST). Algunas facturas viejas esperan una conversación en persona con el cliente; una corresponde a un trabajo detenido por el inquilino.
- [PROPOSED] Regla en Office:
  - Una factura puede prepararse como borrador en cualquier momento.
  - **Para emitirla o enviarla, su trabajo de Work debe estar en `DONE`.**
  - Un trabajo en `WAITING` (por ejemplo, «bloqueo del inquilino») deja la factura retenida, con el motivo visible.
  - Excepción explícita: que el propietario lo apruebe para esa factura, con su motivo.
- [PROPOSED] Las facturas viejas pendientes no se tocan desde Ariel OS hasta que el propietario hable con el cliente. Esa decisión es suya.

### O1-01 — Núcleo de Office: expedientes y documentos (2026-11-21) [DECIDED / PROPOSED]

- [DECIDED — OWNER] 🟢 para O1 (23:17 CST).
- [PROPOSED → implementado en 024] Esquema `office`, append-only; cada escritura nombra su evento fuente:
  - expediente (`office.cases`) con estado `OPEN`/`WAITING` (con motivo)/`CLOSED`/`CANCELLED`;
  - documento, enlazado a varios expedientes sin duplicarse;
  - versión = su contenido (sha256): el mismo archivo otra vez es la misma versión;
  - hitos `PREPARED` → `SUBMITTED` → `RESOLVED` (con resultado);
  - requisitos y plazos.
- [PROPOSED → implementado en 024] Reglas:
  - Presentar exige una versión preparada; resolver exige una presentación y un resultado.
  - Un requisito abierto impide cerrar el expediente, y cerrarlo exige otra evidencia.
  - Un expediente cerrado no se reabre.
- [PROPOSED → implementado en 024] Los expedientes `LEGAL` y `GOVERNMENT` son sensibles por defecto: se cuentan, nunca se listan.
- [PROPOSED → implementado en 024] **Evidencia:** solo eventos sintéticos, o de un piloto que incluya `office`. El piloto W6 (work + identity) **no** escribe en Office: los datos reales de Office requieren una autorización aparte.
- [PROPOSED → implementado en 024] Registro:
  - dominio `office` en R1 y área `office.cases`;
  - `browse` con procedencia;
  - efectos `work.jobs → office.cases` y `work.hours → office.cases`, preparando O3 y la regla O-03.
- [OPEN] Siguientes gates: O2 (archivo en Drive), O3 (factura desde Work con el tarifario O-02 y la regla O-03).


### W6b-01 — El piloto real W6 cubre también Office (2026-11-21) [DECIDED / PROPOSED]

- [DECIDED — OWNER] «Yo digo que Office ya puede guardar también datos reales» (23:28 CST). Es autorización expresa para el dominio `office` (P-E2E-02, W6a-01) y para aplicar el cambio en alojado.
- [PROPOSED → implementado en 025] Un piloto puede crecer, pero nunca reducirse:
  - `foundation.widen_pilot(piloto, dominio, autorizado_por)` añade un dominio y deja constancia en `foundation.pilot_change` (append-only);
  - sin esa constancia, la fila del piloto no cambia;
  - cerrar el piloto sigue siendo el interruptor de apagado.
- [PROPOSED → implementado en 025] Hay una sola marca para todo dato real: `{"pilot":"W6"}`. W6 cubre ahora `work`, `identity` y `office`. Los expedientes legales y de gobierno siguen siendo sensibles por defecto.

### O3-01 — Factura desde Work (2026-11-21) [DECIDED / PROPOSED]

- [DECIDED — OWNER] 🟢 para O3 (23:36 CST).
- [PROPOSED → implementado en 026] **Tarifario** `office.rate` (append-only), con las seis tarifas de O-02:
  - un agente nunca escribe la tarifa de una línea de mano de obra;
  - vigencia: **desde el 2026-11-21**, la fecha de la decisión. Un trabajo anterior no tiene tarifa y genera una pregunta, nunca una suposición.
- [PROPOSED → implementado en 026] **Horas desde Work.** Las líneas de mano de obra reparten exactamente los minutos confirmados del trabajo (`work.job_hours`), sin redondeo (W5-01).
  - Una marca sin confirmar o una visita incompleta detiene el borrador y dice por qué.
  - Office lee Work; nunca lo cambia.
- [PROPOSED → implementado en 026] Facturas:
  - materiales en líneas aparte, con recibo opcional como documento de Office;
  - una factura por trabajo;
  - numeración `INV-<5 dígitos>-<lugar>`, que continúa en 101 (la última real era INV-00099, y INV-00100 es un borrador vacío en invoicer.ai).
- [PROPOSED → implementado en 026] **Regla O-03.** `office.release_invoice` exige el trabajo en `DONE`, o una anulación del propietario, que debe ser un evento `owner_confirmation` y llevar motivo. Sin liberación no hay hito `SUBMITTED`, ni siquiera por la vía genérica. `office.invoice_status` muestra cada factura como HELD / READY / RELEASED.
- [PROPOSED → implementado en 026] **PDF:** `office.invoice_payload()` da el JSON que dibuja `tools/office/invoice_pdf.py`, con el diseño del cliente. El bloque del emisor se guarda en tiempo de ejecución (`office.set_issuer`), nunca en Git.
- [OPEN] Pendientes:
  - envío como borrador de Gmail con el PDF adjunto (lo hace el agente; el propietario envía);
  - O2, para archivar el PDF y los recibos en Drive;
  - mientras se use invoicer.ai en paralelo, la numeración puede chocar: hay que decidir el corte.

### O-04 — Cargos fijos y cobro en tramos de 30 minutos (2026-11-22) [DECIDED / PROPOSED]

- [DECIDED — OWNER] 2026-11-22, sobre la propuesta con el historial de cargos de invoicer.ai:
  - **Montos:** «Si» a la tabla:
    - service call $35, de emergencia $50, fuera de la ciudad $50;
    - vuelta por herramienta o material $35;
    - visita de seguimiento $20;
    - desecho: estufa $35, inodoro $40, refrigerador $90.
  - **Service call:** «normalmente una vez por trabajo siempre que eso incluya commute». Se cobra **además de las horas** y es **uno solo, el que aplique** (normal, emergencia o fuera de la ciudad).
  - **Horas:** «cobro las horas por tramos de 30 min, o sea 40 min de trabajo facturo 1 hora». El redondeo se hace **sobre el total** del trabajo, no por línea.
  - **Cómo se decide:** «me agrada esa dinámica de propuestas con preguntas». El agente propone cada cargo y el propietario aprueba o rechaza.
- [PROPOSED → implementado en 027] Catálogo y propuestas:
  - catálogo `office.charge` append-only, vigente desde el 2026-11-22; un agente elige el cargo y nunca escribe el monto;
  - cada cargo propuesto espera la respuesta del propietario (`office.decide_charge`, con un evento `owner_confirmation`);
  - un cargo rechazado no aparece ni cuenta;
  - no se libera la factura mientras un cargo espere respuesta.
- [PROPOSED → implementado en 027] Redondeo:
  - el total de mano de obra se redondea hacia arriba a bloques de 30 minutos;
  - los bloques se reparten entre las líneas por mayor residuo, así que dividir por tipo de trabajo nunca añade tiempo;
  - una línea que se queda sin bloque se rechaza, para pedir que se una a otra.
- [VERIFIED] El redondeo es solo de la factura. **Work conserva los minutos exactos** (W5-01, «sin redondeo»); las dos decisiones son compatibles.

### O5-01 — A quién se factura: contactos en Identity (2026-11-22) [DECIDED / PROPOSED]

- [DECIDED — OWNER] El propietario factura los trabajos de su cliente principal **a la persona que coordina** (Stephen Jones), no a la empresa: «se los cargo a Stephen Jones directamente, no a la empresa como tal». 🟢 a la propuesta (10:44 CST).
- [PROPOSED → implementado en 028] Los contactos viven en Identity (015):
  - personas y organizaciones, con teléfono y correo como identificadores;
  - relaciones `coordinates_for` y `manages`;
  - nuevo: `identity.contact_address` (append-only; vale la más reciente), que es dato de contacto y **nunca** identificador.
- [PROPOSED → implementado en 028] En la factura:
  - `bill_to_entity_id` liga la factura a una persona u organización de Identity;
  - el bloque «Billed To» se arma desde Identity (nombre, dirección, teléfono, correo) y queda **fijo** en la factura: un cambio posterior no altera las facturas emitidas.
- [PROPOSED → implementado en 028] `office.suggest_bill_to(trabajo)` propone a quién facturar, con el motivo: primero quien coordina para la organización que administra la propiedad, luego la organización. El agente propone y el propietario confirma.

### P4-01 — Reglas del propietario para los agentes, por capas (2026-11-22) [DECIDED / PROPOSED]

- [DECIDED — OWNER] El propietario quiere que sus reglas de comportamiento («cómo trabajar conmigo») las sigan todos los agentes. Los modos que usaba con GPT se conservan, pero **más abajo**, en su dominio: el modo terapeuta en Therapy y lo de trabajo al entrar en Work, o cuando algo es de trabajo (una captura).
- [DECIDED — OWNER] Regla de capturas de Work:
  - si **no fue el último** en responder, quiere ayuda para contestar: profesional, casual, corto, sin sonar formal;
  - si **fue el último**, la captura es para informar (antecedente, plan, agenda): se registra en Work.
- [VERIFIED — Beta 3, solo lectura] `personal.preferences` tiene 17 preferencias, entre ellas los modos (terapeuta, mentor, regulación rápida, foco, etc.), la regla de diagnóstico de reparar o reemplazar, la confirmación por escrito de acuerdos de trabajo, las advertencias de seguridad una sola vez y el formato apto para dictado y lectura en voz alta. Las personales y terapéuticas se migran **cuando existan esos dominios**.
- [PROPOSED → implementado en 029] `foundation.owner_rule`, append-only y versionado:
  - alcance `global` (viaja con R1) o un dominio (viaja con `index(dominio)`);
  - solo un evento `owner_confirmation` puede escribir una regla;
  - las reglas globales tienen un tope de 1,300 caracteres en total, y cada regla, de 240.
- [PROPOSED → implementado en 029] `foundation.domain.open_when` dice cuándo abrir cada dominio. R0 indica que primero se lee el índice y se siguen sus reglas. `protocol_version` pasa a 5.
- [PROPOSED] Los textos de las reglas son datos del propietario: se escriben en tiempo de ejecución, tras su aprobación, nunca en Git. Lo que no puede romperse se implementa como candado en la base, no como regla.

### FN1-01 — Finance mínimo: pagos aplicados a facturas (2026-11-24) [DECIDED / PROPOSED]

- [DECIDED — OWNER] ClearRiver paga con cheque, normalmente uno por factura y nunca parcial hasta ahora; el tiempo de pago varía por trabajo y dueño. Office no da un pago por hecho: lo registra Finance con su evidencia.
- [DECIDED — OWNER] 2026-11-24 04:17 CST («si»): el piloto W6 cubre Finance para registrar los cheques reales (033).
- [PROPOSED → implementado en 030] `finance.payment` + `finance.payment_allocation` + `finance.payment_void`, append-only. Un cheque es el mismo cuando coinciden método, pagador (sin importar mayúsculas ni espacios) y número; capturarlo otra vez da `DUPLICATE`. Solo las facturas liberadas reciben pagos; sobrepagar exige `allow_overpayment` y una razón. El estado se calcula (`finance.invoice_balance`, `finance.receivables_aging`); no se guarda.
- [PROPOSED] Limitación: la antigüedad agrupa por *Billed To*; no separa por dueño de la propiedad mientras todo se facture a Clear River.

### O6-01 — Office como oficina personal (2026-11-24) [DECIDED / PROPOSED]

- [DECIDED — OWNER] No hay papeles personales pendientes hoy; se diseña con casos hipotéticos (2026-11-23).
- [PROPOSED → implementado en 031] Los originales viven en Drive o en papel; Supabase guarda referencia, hash y campos extraídos (`office.document_location`, `office.document_extract`). Un extracto de agente queda sin confirmar hasta que el propietario lo confirma en otra fila. Los plazos terminan con `office.deadline_outcome`; MOVED crea el nuevo plazo ligado. Una renovación cumplida **propone** la siguiente (`office.renewal_proposal`) y solo el propietario la acepta. `office.agenda` y `office.case_brief` son lo que lee un agente; la agenda omite casos sensibles salvo que se pidan.

### O7-01 — Correcciones de factura (2026-11-24) [DECIDED / PROPOSED]

- [DECIDED — OWNER] 2026-11-24 01:23 CST: la INV-00101-606B Bracewood pasa a Clear River (evento `chat:2026-11-24:inv-00101-rebill-clearriver`). Destinatarios: regla `work/clearriver_invoice_email` v2. Mark Jones es proveedor de Clear River (2026-11-23 21:07 CST).
- [PROPOSED → implementado en 032] Anular y reemitir son decisiones del propietario (`owner_confirmation`). La reemitida queda en el mismo expediente y conserva el número si la original nunca se marcó SUBMITTED. Pasa a haber **una factura vigente por trabajo**. Las líneas FLAT tienen precio fijo; un trabajo sin horas se factura con FLAT y LABOR sigue exigiendo minutos confirmados. Los tipos de relación nuevos se crean directo con palabras del propietario, o quedan OPEN si son inferidos; un tipo admite varios tipos de sujeto (`person|organization`). Los destinatarios se registran con la versión de la regla; el envío real sigue por Invoicer.
- [PROPOSED → implementado en 032] Las facturas pasan a su propia área `office.invoices`, porque el contrato R2 de `office.cases` estaba cerca del tope de 2,500 caracteres.

### O8-01 — Facturas editables hasta enviarse; facturas solo de cargos (2026-11-24) [DECIDED / PROPOSED]

- [DECIDED — OWNER] 2026-11-24 (reporte `prompts/OFFICE_INVOICE_FEEDBACK_2026-11-24.md`): mientras una factura no se ha enviado es borrador y se puede editar; una vez enviada no se modifica, solo se reemite. Se piden facturas solo de cargos cuando el propietario así lo decide.
- [PROPOSED → implementado en 034, NO aplicado en alojado] Lo que cierra la edición es **enviada** = un SUBMITTED en el expediente, registrado después de crear la factura (`office.invoice_sent`). RELEASED no cierra.
- [PROPOSED] `office.edit_invoice(factura, ops[], evento)`: update (título, descripción; monto solo en FLAT/MATERIALS; código en CHARGE), remove, add (CHARGE por código; FLAT o MATERIALS con monto), set_labor (mismas reglas que draft_invoice). Los cambios de texto aceptan cualquier evento admitido; los de dinero o de líneas exigen `owner_confirmation`.
- [PROPOSED] Un cargo con código nuevo, o uno eliminado, pierde su decisión y se decide otra vez; un cambio de texto la conserva. Con la factura liberada solo se decide un cargo sin respuesta. SUBMITTED se rechaza si hay un cargo esperando.
- [PROPOSED] Trazabilidad: `office.invoice_line_change` (append-only, antes y después). La tabla de líneas guarda el estado actual del borrador; su update y delete solo se permiten dentro de `edit_invoice` (bandera local de la transacción). Esto relaja el "append-only" solo para borradores no enviados; la historia completa vive en el log.
- [PROPOSED] `draft_invoice` acepta facturas con solo cargos (service call + diagnóstico): hace falta al menos labor, FLAT o un cargo.
- [CLOSED → O9-01] Problemas 3 y 5. Problema 4 (alinear con Invoicer): descartado por el propietario.

### O9-01 — Lista de precios controlada por el propietario; correo de factura desde la base (2026-11-24) [DECIDED / PROPOSED]

- [DECIDED — OWNER] 2026-11-24 21:16 CST: el problema 3 (precios) es lo más urgente; luego el flujo de correo (que se genere el borrador en Gmail). No se copian nombres ni precios de Invoicer: allí apenas se estaban estandarizando; Beta 4 es el registro limpio de lo que cobra a partir de ahora.
- [PROPOSED → 035, aplicada en alojado 2026-11-24 con 🟢 del propietario] Solo el propietario fija un precio: `office.set_charge` / `office.set_rate` exigen evento `owner_confirmation`, que queda como llave (`source_event_id`). Un cambio es una fila nueva desde una fecha; la misma fecha no se sobrescribe (23505) y repetir lo mismo devuelve `ALREADY_CURRENT`. Los inserts directos a `office.charge` y `office.rate` se rechazan (bandera local de la transacción).
- [PROPOSED] Tipo de cargo `DIAGNOSTIC`. Las filas que ya existen como `OTHER` no cambian; pasarlas a DIAGNOSTIC es un precio nuevo desde una fecha (decisión del propietario).
- [PROPOSED] `office.price_note`: nota append-only sobre una fila de precio que no se puede editar (por ejemplo, el texto viejo de `diagnostic_standard`).
- [PROPOSED] `office.price_list([fecha, código])`: lo vigente en una fecha con el precio anterior, o la historia completa de un código. Área nueva `office.prices`.
- [PROPOSED] `office.invoice_email(factura)`: asunto, to/cc (o los sugeridos de la última factura al mismo *Billed To*), HTML y texto con el formato de `tools/office/invoice_email.py`, y la lista de lo que bloquea el envío (no liberada, cargos sin decidir, sin destinatarios, ya enviada, anulada). Un agente con Supabase y Gmail crea el borrador sin el repositorio. El PDF sigue saliendo de `tools/office/invoice_pdf.py`; sin él, el borrador va sin adjunto y lo dice.
- [PROPOSED] Enviar sigue siendo del propietario. `office.record_invoice_sent(factura, enviado, evento[, sha256 del PDF, id del mensaje])` registra en un paso documento, versión, PREPARED y SUBMITTED; repetirlo devuelve `DUPLICATE`; después la factura queda cerrada (O8).

### W7-01 — W6-exit parte 1: visitas DONE como historia, atención de eventos, reabrir incidentes (2026-11-26) [DECIDED / PROPOSED]

- [DECIDED — OWNER] 2026-11-25/26: tres ciclos reales completos (INV-00101, 00103 y 00104, pagadas con los cheques del 25) validan el piloto de Work. W6 **no** se cierra: cerrarlo es el kill switch. El propietario encargó a Claude diagnosticar y corregir los incidentes y los 33 eventos en espera (00:39 CST).
- [DECIDED — OWNER] 218 Teasley: el diagnóstico fue «a las 4 y cacho» de la tarde y después vino el trabajo de la válvula (00:44 CST).
- [PROPOSED → 036, aplicada] Una visita DONE es historia, no una reserva: queda en `work.visit_booking` con su ventana exacta y `firm=false`, fuera de la exclusión. Solo CONFIRMED reserva ventana + colchón (`firm=true`). Una CONFIRMED nueva sigue viendo las DONE como conflicto. Reemplaza la regla de W4 «la visita DONE queda reservada» en su parte del colchón.
- [PROPOSED → 036] Los estados técnicos no se reescriben. `WAITING_INTERPRETATION` puede ser un evento que otro dominio ya usó como fuente (`foundation.event_uses`). Lo que necesita a alguien está en `foundation.event_attention(horas)`; el contexto se cierra con `foundation.close_as_context` y una nota (append-only).
- [PROPOSED → 036] Un INCIDENT se reintenta con `foundation.reopen_incident` cuando la causa ya está corregida; la razón y el incidente anterior quedan en `foundation.event_note`. Antes había que capturar de nuevo.
- [PROPOSED → 036] `work.overdue_visits(horas)`: visitas CONFIRMED cuya ventana ya pasó sin DONE ni CANCELLED.
- [PROPOSED, no adoptado] Criterios para declarar Work **estable**: `event_attention(24)` vacío, `overdue_visits(12)` vacío, `time_mark_inbox()` vacío antes de facturar, y una semana real sin arreglos manuales en SQL.

### W8-01 — Nodo del propietario en el índice (2026-11-26) [DECIDED / PROPOSED]

- [DECIDED — OWNER] 2026-11-26 20:35 CST: el propietario existe como nodo `person` en identidad, con sus datos de contacto, «útil para cualquier dominio y para cualquier agente» (por ejemplo, el punto de partida del futuro GPS). Las relaciones personales (amistad, familia) van en identidad, no en un dominio aparte.
- [DECIDED — OWNER] 2026-11-26 20:38 CST: el índice debe decir cuál nodo es el propietario («tu solución me parece satisfactoria»). El propietario es `vendor_for` Clear River, igual que Mark Jones.
- [PROPOSED → 037, aplicada] `foundation.owner_identity`, append-only (gana la fila más reciente). Solo `foundation.set_owner_identity(entidad, evento)` escribe: la entidad debe ser `person` y el evento `owner_confirmation`. `foundation.index()` y `foundation.bootstrap()` muestran `owner` {entity_id, label, note}. Sin propietario fijado, la clave no aparece.
- [PROPOSED → 038, aplicada 2026-11-26 20:53 CST] Corrección encontrada por W8: `recorded_at` usaba `now()` (hora de la transacción); dos filas en la misma transacción empataban y «gana la más reciente» no era determinista. 038 usa `clock_timestamp()`. Aplicada con autorización del propietario; W8 PASS en alojado.
- [DECIDED — OWNER, datos] Tipos de relación nuevos creados con eventos `owner_confirmation`: `friend_of`, `close_friend_of` (persona→persona), `general_contractor_for` (persona|organización→sitio), `hires` (persona|organización→persona), `uncle_of`, `father_figure_to` (persona→persona). Son datos (`identity.propose_predicate`), no esquema.
- [NOTA] 037 se aplicó en alojado **antes** de existir en Git (sesión de Claude desde el chat, con autorización del propietario). Este PR la registra con paridad exacta y agrega la prueba. Repetir ese orden no es el proceso normal: Git primero.

### O2-01 — Archivo de facturas en Drive sin cola; cierre de Office v1 (2026-11-26) [DECIDED]

- [DECIDED — OWNER] 2026-11-26 21:13 CST: terminar los pendientes de Office antes de Therapy.
- [DECIDED — OWNER] 21:20 CST: carpeta `Ariel OS / Office / Invoices / <año>` («Me sirve esa carpeta»). Se reutiliza la carpeta «Ariel OS» que ya existía en Drive (agosto, con Archive, Architecture y Timeline).
- [DECIDED — OWNER] 21:22 CST: plan O2 aprobado («Si»).
- Sin cola ni recibos (el diseño original de O2 en OFFICE_V1). La cola del calendario mostró el riesgo: si ningún agente la vacía, se acumula (3 tareas, 1 recibo). El agente que genera el PDF lo sube en el mismo paso del envío y registra `office.add_location(documento, versión, 'GDRIVE', url, evento)`, que existe desde 031. **Sin migración.**
- Regla de Office (`foundation.owner_rule`, scope `office`, clave `drive_archive`, v1): subir el PDF y sus recibos sin convertir, comprobar que el sha256 sea el de la versión y registrar el enlace. Solo se carga con `foundation.index('office')`.
- Pospuesto: un aviso en `office.invoice_email` cuando a una factura le falta su copia en Drive. Se agrega solo si un agente se salta la regla.
- **Office v1 cerrado** con estos criterios: facturación real desde Beta 4 (4 facturas con PDF y correo desde Gmail; 3 pagadas, INV-00102 vigente sin vencer); precios del propietario con historia y tipo DIAGNOSTIC (filas del 2026-11-25 y notas sobre el texto viejo: los pendientes de O9 en HANDOFF ya estaban hechos); archivo en Drive; papeles personales validados solo con casos hipotéticos (el propietario no tiene papeles pendientes) y aceptados así hasta el primer caso real.

### O10-01 — Trabajo perdonado: líneas FLAT en 0 (2026-11-27) [DECIDED / PROPOSED]

- [DECIDED — OWNER] 2026-11-27 14:26 CST: el relight del piloto del water heater en 313 Magnolia (el piloto se apagó al cerrar el gas para cambiar la válvula del furnace el 24) se factura como **invoice en $0**, no sin factura («Invoice en $0. Y de hecho, genéralo»).
- [DECIDED — OWNER] 18:39–18:40 CST: sin Codex; el agente del chat hace el arreglo en Supabase y también en el repo («También a la repo»).
- `sql/039_office_zero_amount_lines.sql`: una línea FLAT acepta monto 0 (trabajo hecho sin cargo); negativos rechazados; MATERIALS sigue exigiendo más de 0. Aplica a `office.draft_invoice` y `office.edit_invoice`. Se descartó un sistema de descuentos: lo más simple que cumple.
- Defecto encontrado con datos reales: si todos los cargos de una factura se rechazan, `office.invoice_payload` devolvía `items` y `total` en JSON null y `office.invoice_email_body` fallaba («cannot extract elements from a scalar»). 039 devuelve `[]` y 0.
- 039 parchea las funciones desde su definición viva y exige exactamente una coincidencia por reemplazo; si no, aborta.
- O7 cambia una aserción, justificado: «FLAT de 0 rechazada» pasa a «FLAT negativa rechazada».
- [DECIDED — OWNER] 19:18 CST: una factura con total 0 muestra «NO CHARGE» en el correo, no «PAID» («No charge me parece mejor»). `sql/040_office_no_charge_label.sql`, mismo método de parche verificado.
- [DECIDED — OWNER] 18:46 CST (🟢): destinatarios de INV-00105 por la regla `work/clearriver_invoice_email` y liberación.

### H2-01 — Gate H2: sueño y medicamento (2026-12-01) [DECIDED / PROPOSED]

- [DECIDED — OWNER] 2026-12-01 21:02 CST («Si»): construir H2 ahora; el puente de sueño (Huawei Health → Health Sync → Health Connect) se deja correr unos días. Al 2026-12-01 21:00 la consulta desde Claude a Health Connect devolvió 0 noches (probable permiso de lectura de sueño para Claude; NO VERIFICADO).
- [PROPOSED → `sql/053_health_sleep_medication.sql`] Noches con inicio, fin, etapas, despertares, puntuación y fuente (`HEALTH_CONNECT`, `EXPORT`, `OWNER`); misma noche y fuente se guarda una vez (id externo o inicio), lista para reimportar historial; la noche pertenece al día en que termina. Medicamento: cosa `MEDICATION` del catálogo, régimen versionado (dosis, unidad, horario, quién lo indicó desde Identity, desde cuándo, motivo), suspensión como versión, tomas opcionales. Nunca sugerir una dosis. Áreas `health.sleep` y `health.medication`.
- [PROPOSED] Preguntas abiertas que no bloquean: cargar el historial de sueño del año (cuando el puente funcione o por exportación); registrar tomas diarias o solo cambios (la estructura admite ambas).

### X2-01 — Índice de arranque v2 (2026-12-01) [DECIDED / PROPOSED]

- [DECIDED — OWNER] 2026-12-01 20:06 CST (🟢): reestructurar R1 para que pueda crecer, en vez de recortar palabras; escribir el diseño como gate X2, antes de la ronda T2, H2, P2.
- [DECIDED — OWNER] Las reglas deben evolucionar: unas reemplazan a otras y otras dejan de importar.
- [PROPOSED] Diseño en [X2_ENTRY_INDEX_V2](X2_ENTRY_INDEX_V2.md): R1 como enrutador (solo `open_when` por dominio), reglas globales en dos niveles (núcleo en R1; normales en `foundation.rules()`), retiro de reglas con motivo, presupuestos por sección probados.
- [DECIDED — OWNER] 2026-12-01 20:10 CST: «mentor crítico» no va en el núcleo; aplica a trabajo, proyectos, knowledge y lo técnico, no a Therapy ni Personal.
- [DECIDED — OWNER] 2026-12-01 20:12 CST («Si»): núcleo `b_evidence`, `c_context`, `d_execute`, `j_language`, `k_voice`; normales (contexto técnico, operativo o de construcción) las otras 7.
- [PROPOSED → `sql/052_entry_index_v2.sql`] Reglas con nivel, `why` y retiro con motivo; `foundation.set_rule_tier`, `foundation.retire_owner_rule`, `foundation.rules()`; R1 sin áreas (salvo «on request» en dominios SENSITIVE), con reglas núcleo y `more_rules`; `open_when` ≤ 80; encabezado más corto. Pruebas P4, O1 y PR3 toleran ambos formatos (antes y después de 052); prueba nueva X2 de presupuestos a 14 dominios.

### P1-01 — Gate P1: metas, gustos y acontecimientos de vida (2026-12-01) [DECIDED / PROPOSED]

- [DECIDED — OWNER] 2026-12-01 18:22 CST: datos reales en Personal autorizados («1 🟢») y reglas del dominio Personal aprobadas («de acuerdo con las reglas propuestas»): solo lo que el propietario dice; personas en Identity, ligadas; el significado va a Therapy; un gusto no es una regla de comportamiento de agentes.
- [PROPOSED] `sql/049_personal_core.sql`: esquema `personal` con metas e historial de estado (`ACTIVE`, `PAUSED`, `DONE`, `DROPPED`), preferencias que se reemplazan conservando historial y se retiran, acontecimientos de vida con fecha aproximada (`DAY`, `MONTH`, `YEAR`, `UNKNOWN`), clases cerradas (`LOSS`, `RELATIONSHIP`, `FAMILY`, `HOME`, `WORK`, `HEALTH`, `MILESTONE`, `OTHER`) y personas de Identity; `personal.life_overview()`. Acorta las líneas de índice de Health y Personal para mantener R1 bajo 3,000 en la prueba de recuperación (2,975).
- [PROPOSED] `sql/050_pilot_widen_personal.sql`: W6 cubre `personal`.
- [PROPOSED] Pruebas: los dominios ficticios `personal` de `tests/pr/retrieval_smoke.sql` y `tests/w6/pilot_gate_smoke.sql` y el de `tests/w6b/office_pilot_smoke.sql` pasan a nombres ficticios para no chocar con el dominio real.
- Rutinas, proyectos propios y ayudas a proyectos de otros quedan para P2.

### X1-01 — Prueba de casos mixtos entre dominios (2026-12-01) [DECIDED / PROPOSED]

- [DECIDED — OWNER] 2026-12-01 08:42 CST (🟢): después de P1, un gate X1 con una prueba ficticia de un mensaje que toca Work, Health y otros dominios; mide enrutamiento, enlace entre dominios, límite de salida a terceros y carga solo de lo pertinente. Criterio en [ROADMAP](ROADMAP.md).
- [PROPOSED] En X1 se afilan las líneas `open_when` de cada dominio para devolver R1 por debajo de 3,000 caracteres (hoy 3,645 en alojado).
- [DECIDED — OWNER] 2026-12-01 19:49 CST (🟢): arrancar X1.
- [PROPOSED → `sql/051_lean_entry_index.sql`] R1 lista por dominio solo `open_when` y áreas; el propósito (`for`) queda en `foundation.index(dominio)`. Líneas `open_when`, nota del propietario y línea `how` más cortas. Mismo significado. Estimado en alojado: por debajo de 3,000 (hoy 3,717).
- [PROPOSED → `tests/x1/mixed_cases_smoke.sql`] Un mensaje ficticio que toca Work y Health: la visita y sus horas en Work; dolor y consumo en Health; los tres enlazados por el mismo evento; la factura y su correo sin nada de Health; escritura solo en los dominios tocados; R1 bajo 3,000. Enlazar por evento cubre X1; un enlace explícito Health ↔ Therapy sigue siendo H3.

### H1-01 — Gate H1: consumo, antojos y dolor (2026-12-01) [DECIDED / PROPOSED]

- [DECIDED — OWNER] 2026-12-01 08:27 CST: orden H1 → P1 → ronda T2, H2, P2 (confirma la lectura «H1» de H0-01).
- [PROPOSED] `sql/047_health_core.sql`: esquema `health` con catálogo extensible de cosas (`SUBSTANCE`, `MEDICATION`, `CAFFEINE`, `OTHER`), consumos con cantidad sumable en la unidad del propietario, antojos resistidos y dolor; escalas 0–10 opcionales; append-only con corrección y anulación por fila nueva; días en America/Chicago; `health.use_summary` con días sin consumo y periodo anterior. Registro de dominio y área `health.records`.
- [PROPOSED] `sql/048_pilot_widen_health.sql`: W6 cubre `health` con la autorización del propietario del 2026-12-01 08:22 CST; el límite de dominios por piloto pasa de 5 a 10 porque W6 ya tenía 5.
- [PROPOSED] `tests/pr/retrieval_smoke.sql`: su dominio ficticio `health` pasa a `medicalfx` para no chocar con el dominio real.
- [PROPOSED] Las reglas del dominio Health (texto propuesto al propietario el 2026-12-01) se guardan en alojado solo con su aprobación; no van en Git.
- Pruebas: `tests/h1/health_smoke.sql` (H1) y `tests/h1/pilot_health_smoke.sql` (H1P). Local PG16: cadena limpia y regresión por etapas PASS.

### H0-01 — Health y Personal v1: fronteras y orden (2026-12-01) [DECIDED / PROPOSED]

- [DECIDED — OWNER] 2026-11-30: diseñar Health y Personal juntos con Therapy por compartir acontecimientos; construir cada uno con sus propios gates.
- [DECIDED — OWNER] Fronteras: Health = hechos (consumo, antojo, dolor, sueño, medicamento, citas); Therapy = significado; Personal = vida (metas, gustos, acontecimientos, proyectos propios); personas en Identity. Un acontecimiento entra una vez y cada dominio escribe su parte enlazada.
- [DECIDED — OWNER] Resumen para sus profesionales: solo a petición del propietario, con periodo y enfoque, entregado al propietario; Ariel OS no envía nada a terceros.
- [DECIDED — OWNER] 2026-12-01: datos reales de Health autorizados; unidad «fumada»; catálogo de sustancias extensible (solo metanfetamina al inicio); antojo 0–10 antes y después, opcional; apartados de medicamento y dolor.
- [DECIDED — OWNER] Orden: H1 → P1 → ronda T2, H2, P2 (T2 en pausa). Lectura «H1» del dictado «T1» pendiente de confirmación explícita.
- [DECIDED — OWNER] 2026-12-01 08:24 CST (🟢): diseño aprobado para fusionar.
- [PROPOSED] Puente de sueño Huawei → Health Connect → Beta 4: lectura durante conversaciones desde el teléfono; automatización sin conversación NO RESUELTA.
- Diseño: [HEALTH_PERSONAL_V1](HEALTH_PERSONAL_V1.md).

### T0-01 — Therapy v1: diseño mínimo (2026-11-27) [DECIDED / PROPOSED]

- [DECIDED — OWNER] 2026-11-23: sin barreras de acceso entre dominios ni agentes, Therapy incluido; la idea «un agente Work no puede leer Therapy» queda sustituida por la regla de pertinencia (carga) y el límite de salida (terceros). FR-ROUTE-06, la fila «Agente Work sin permisos a Therapy», ARCHITECTURE RUN-I2 y S12 quedan marcados [SUSTITUIDO]/[REVISADO]; no se borran.
- [DECIDED — OWNER] 2026-11-27 (mañana): diseño mínimo sobre Foundation/Identity: episodio como unidad de evidencia, afirmaciones de clase cerrada, hipótesis que exigen episodio y admiten contradicción con respaldo calculado, patrones y disparadores como vistas, intervención + aplicación con momento de conciencia. Sin migración de Beta 3 hasta que el dominio esté estable.
- [DECIDED — OWNER] 2026-11-27 19:27 CST (🟢): (1) copiar de Beta 3 solo las **definiciones** de intervenciones como punto de partida, de base a base, fuera de Git; (2) **8** hipótesis activas como máximo, con estado dormida; (3) el **modo terapeuta** y la regla de crisis como reglas del dominio Therapy (`owner_rule`, scope `therapy`), cargadas solo con el dominio.
- [PROPOSED] Diseño completo y gates T1–T5 en [THERAPY_V1](THERAPY_V1.md). El texto de cada regla del dominio lo aprueba el propietario antes de guardarse.
### P5-01 — Paridad: RLS en todas las tablas de dominio (2026-11-27) [DECIDED]

- [DECIDED — OWNER] 2026-11-27: activar RLS en todas las tablas de dominio de Beta 4 que no lo tenían. Se aplicó en alojado como `canonical_039_enable_rls_all_domain_tables` (15:16 UTC), antes de Git; el bloque para Codex que la registraba no se ejecutó (Codex ya no participa).
- **Conflicto de numeración, resuelto así:** el número 039 del repo ya lo ocupa `039_office_zero_amount_lines` (PR #63). La RLS entra al repo como `sql/041_enable_rls_all_domain_tables.sql`, mismo cuerpo. En el historial alojado el orden es RLS → 039 → 040; el efecto es el mismo en cualquier orden. No se renombra el historial alojado.
- Sin políticas: `anon`/`authenticated` sin acceso; `postgres` y `service_role` no pasan por RLS. 74/74 tablas con RLS en local y en alojado.
- Regla para migraciones nuevas (Therapy incluido): toda tabla de dominio se crea con `enable row level security`.

### T1-01 — Therapy: episodios y afirmaciones (2026-11-27) [PROPOSED]

- [DECIDED — OWNER] 2026-11-27 19:33 CST (🟢): diseño THERAPY_V1 aprobado; empezar T1.
- `sql/042_therapy_episodes.sql` + `tests/t1/episodes_smoke.sql`. Esquema `therapy` con RLS desde el inicio (P5-01). Episodio = unidad de evidencia: un evento cuenta a lo más un episodio; un relato repetido se enlaza (`link_account`), no abre otro. Afirmaciones con 6 clases cerradas y 8 casillas del marco; etiquetas aparte; corrección = afirmación nueva con `supersedes` (append-only). Personas solo desde Identity. `foundation.event_uses` incluye `therapy`. Dominio y área registrados con su contrato (escritura, clases, reglas de crisis y de cuándo no escribir, límite de salida).
- [DECIDED — OWNER] 2026-11-27 19:38 CST: aplicar 042 en alojado y ampliar el piloto W6 a `therapy` («Te autorizo a aplicar 042 en supabase, y ahoritizo la expansión del piloto w6»). `sql/043_pilot_widen_therapy.sql` registra la ampliación (mismo mecanismo que 025 y 033) y actualiza la política de datos del contrato. La prueba T1 acepta los dos estados del piloto. Las reglas del modo terapeuta (`owner_rule`, scope `therapy`) no se guardan hasta que el propietario apruebe su texto.
- Fuera de T1: hipótesis (T3), intervenciones y aplicaciones (T2), vistas (T4).
- [DECIDED — OWNER] 2026-11-27 19:53 CST (🟢): reglas del dominio Therapy (modo terapeuta) guardadas en alojado con `foundation.set_owner_rule` (scope `therapy`, v1), redactadas a partir del relato del propietario sobre el modo terapeuta con GPT: `escucha_primero`, `recupera_antes`, `relato_primero`, `sin_lectura_mentes`, `confronta_evidencia`, `patrones_sin_inventar`, `intervenciones_concretas`, `progreso_historia`, `reconoce_no_saber`, `crisis_primero`, `no_cambiarme`. Se cargan solo con `foundation.index('therapy')`. Son datos, no esquema: el texto vive en la base, no en Git. De la propuesta de GPT se descartó, por ahora: seis niveles desde el inicio (van por gates), «grado de confianza» narrado (se calcula) y metas (después de T1–T3).

### AUD-01 — Auditoría de sincronización (2026-11-28) [DECIDED / VERIFIED]

- [DECIDED — OWNER] 2026-11-28 17:17 CST: (1) 🟢 actualizar README, HANDOFF y ROADMAP; (2) 🟢 limpieza del repositorio; (3) agregar una prueba que verifique la RLS, arreglar 043 y probar el código de las facturas; el CI en `main` no se agrega por ahora; (4) borrar las ramas ya fusionadas con más de una semana de antigüedad y cerrar el PR #11.
- [VERIFIED] Paridad: esquema vivo en alojado idéntico a la cadena limpia de `sql/` (huella por tipo de objeto). Los textos de 039–043 en el historial alojado difieren de los archivos solo por comentarios, salto de línea final o redacción de 039; no se reescribe el historial alojado (igual que P5-01). [Evidencia](evidence/2026-11-28-sync-audit.md).
- [VERIFIED] Prueba **P5** (RLS en toda tabla de los esquemas de `foundation.domain`, más `foundation` y `public`) y **T1P** (piloto W6 con Therapy, 043). La regresión por etapas ahora aplica 043.
- [VERIFIED] `tools/office/invoice_email.py` se alinea con `office.invoice_email_body`: un total de 0 es «NO CHARGE», no «PAID» (O10-01). La base es la autoridad del correo; el script es su referencia y una prueba de paridad lo vigila.
- HANDOFF se reescribe con sus tres secciones; el anterior queda literal en HISTORY.

### W9-01 — El calendario es una salida: sigue a las visitas DONE (2026-11-28) [DECIDED / PROPOSED]

- [DECIDED — OWNER] 2026-11-28 17:31 CST: «me gustaría que el calendario ajustara el evento a lo real, pero no como fuente de verdad. Eso ya quedaría como registro personal mío […] respecto a la base de datos o del lado del backend, realmente no debería importarle lo que hace Calendar. O sea, Calendar nomás sería un output de la base de datos.»
- [PROPOSED] `sql/044_calendar_follows_done_visits.sql` + `tests/w9/calendar_done_smoke.sql`. Una visita DONE cuya última tarea de calendario es un UPSERT recibe un UPSERT nuevo con la ventana real si cambió (crear si nunca se sincronizó, actualizar si ya tiene evento). Una visita registrada directamente como DONE no se manda al calendario. `work.realign_done_calendar()` corrige las tareas atascadas (corre una vez en la migración; caso real: diagnóstico de Teasley). La base nunca lee Calendar.
- [VERIFIED — ALOJADO] 2026-11-28: la cita del 23 nov de Red Sky (visita CANCELLED) se borró de Google Calendar con autorización del propietario («Sí, bórrala») y su tarea DELETE quedó con recibo DONE.

### FN2-01 — Cheques sin número: el monto los distingue (2026-11-28) [DECIDED / PROPOSED]

- [DECIDED — OWNER] 2026-11-28 17:31 CST: «El monto cuenta» (propuesta de la adenda 2 del reporte del 2026-11-24/25).
- [PROPOSED] `sql/045_finance_unnumbered_checks_amount.sql` + `tests/fn2/unnumbered_checks_smoke.sql`. Sin número de cheque, un pago es el mismo solo si coinciden pagador, método, captura **y monto**. Con número, nada cambia. Límite conocido: dos cheques sin número del mismo monto en una misma captura siguen contando como uno; se registran desde capturas separadas.
- Registros reales del 2026-11-25 (un solo pago repartido entre tres facturas): corregirlos a un cheque por factura es una operación de dinero; se propone al propietario aparte.
- [VERIFIED — ALOJADO] 2026-11-28: 044 y 045 aplicadas con autorización del propietario («Sí, todo»); Teasley con evento a la hora real; cheques del 2026-11-25 rehechos uno por factura («Sí, uno por factura»). [Evidencia](evidence/2026-11-28-hosted-044-045.md).

### W10-01 — Visitas tentativas: evento de todo el día (2026-11-28) [DECIDED / VERIFIED]

- [DECIDED — OWNER] 2026-11-28 22:01–22:02 CST: «cuando sean tentativos o que no tengan una hora exacta, dejarlos como un task en ese día en vez de como un evento con una hora determinada» — «Genera el cambio y te doy luz verde para hacer el registro también».
- El conector de Google Calendar no crea Google Tasks; lo más cercano es un evento de todo el día. Visita PROPOSED o AWAITING_TENANT con fecha → evento de todo el día en ese día, título «Tentativo · …» con la hora aproximada si la hay; no aparta tiempo ni se revisa contra traslapes. Al confirmarla con ventana, el mismo evento pasa a tener hora; cancelada o sin fecha, se borra. Una tentativa que termina DONE queda con la ventana real (W9-01).
- `sql/046_tentative_visits_all_day.sql` reemplaza `work.apply_visit` completo (036 + regla DONE de 044) y agrega al contrato de `work.visits` la regla y la instrucción `calendar` para quien ejecute la cola. `tests/w10/tentative_all_day_smoke.sql`; falla sin el cambio a `apply_visit`.

### DATA-01 — Restos sintéticos borrados del alojado (2026-11-28) [VERIFIED — ALOJADO]

- [DECIDED — OWNER] 2026-11-28 21:54 y 21:58 CST: «de los restos que quedó, que eran ficticios, ciérralos o elimínalos […] ya no son necesarios» — «si» (eliminar, permanente).
- Borrados 105 registros en 11 tablas: los 9 eventos sintéticos del 2026-11-21, los 5 lugares ficticios con sus 4 equipos y todo lo que colgaba de ellos (interpretaciones, afirmaciones, revisiones, pendientes, alias). Cierre calculado por claves foráneas; ningún evento real en el cierre. Una transacción; los guardianes de solo-agregar se apagaron solo para el borrado y se volvieron a encender (0 triggers deshabilitados). Conteos antes y después cuadran tabla por tabla. Evento `owner_confirmation` `chat:2026-11-28:purge-synthetic-residue`.
- Regla que queda: en alojado solo datos reales; las pruebas en alojado corren con reversión por centinela.

### L1-01 — Reglas aprendidas: avisar las primeras veces, luego aplicar en silencio (2026-12-04) [DECIDED / PROPOSED]

- [DECIDED — OWNER] 2026-12-04 12:07–12:09 CST (🟢, y 🟢 12:13 para subirla): «Ya que empieza a detectar patrones y a proponer reglas, no me importa que la implemente la primera vez. […] Cuando note un patrón y lo implemente, me lo comente. […] La primera 1 o 2 veces, 3 si tú quieres. Y ya después que ya no lo pida, porque ya aprendió cuál es la estructura de Bracewood […] Cuando yo note que algo no es de ahí, entonces obviamente lo voy a corregir y se lo voy a decir.»
- **Alcance:** el propietario concede una **política general explícita** para reglas aprendidas de patrones. La autoridad nace de esta decisión, no de confianza acumulada por el sistema; B4-D04 se mantiene (el sistema no se concede políticas a sí mismo) y esta política es revocable.
- **Ciclo de cada regla:** (1) `OBSERVED`: el sistema detecta el patrón (p. ej., Bracewood numera unidades en bloques de 4, A–D). (2) `NOTIFY`: la aplica y avisa en la bandeja (B4-D05): «Hice X porque se parece a Y; corrígeme si está mal». (3) `SILENT`: tras **3 aplicaciones avisadas sin corrección**, la aplica sin avisar; queda en el registro y en un resumen semanal. (4) **Corrección**: vuelve a `NOTIFY` con contador en 0; **2 correcciones** la retiran y pasa a pedir aprobación previa.
- **«Sin corrección»** cuenta solo un aviso que el propietario vio (reconocido, o incluido en un resumen revisado). El silencio solo no cuenta (B4-D05).
- **Graduable:** solo acciones reversibles y de bajo riesgo: estructura de identidades bajo sitios inequívocos (B4-D06), clasificación, ruteo de eventos a trabajo/propiedad, etiquetas.
- **Nunca graduable:** montos, cargos, facturas, pagos, envíos a terceros (correo o mensaje), borrados y cambios a reglas del propietario. Siempre piden confirmación.
- [PROPOSED] Pendiente de diseño: dónde viven las reglas aprendidas y su estado; cómo se cuenta; formato del aviso y del resumen semanal; prueba que garantice que lo no graduable nunca llega a `SILENT`.
- Primera política concreta para el [UNKNOWN] del motor de políticas B+ del registro de conflictos.

### AJ-01 — Candados solo ante ambigüedad real (2026-12-04) [DECIDED — OWNER / VERIFIED — ALOJADO]

- [DECIDED — OWNER] 2026-12-04 21:21–21:25 CST: el diseño es demasiado de reglas («¿dónde está la parte inteligente?»). Los candados van solo donde hay ambigüedad o ambivalencia; con datos claros (número, calle, unidad, ticket) el agente crea propiedad, inquilino y trabajo sin preguntar y avisa en una línea. «Esa precisamente es la dinámica más correcta: un trabajo conjunto, no candados aquí y asegurándose allá.» Las inferencias obvias (p. ej. horas de visita) tampoco requieren confirmación. Regla global `ambiguity_locks` v1.
- Cambia la decisión previa «el agente confirma toda identidad nueva». Es la «regla previamente autorizada» de creación autónoma que prevé AGENTS.md: alcance = sitio, unidad, equipo y partes cuando `identity.similar_entities` no encuentra nada parecido; cada alta queda en `identity.agent_registration`.
- Un evento de contexto se cierra por criterio del agente: una interpretación de Work sin nada que aplicar, o `foundation.close_as_context` (036), ahora lo deja en DONE en lugar de dejarlo en espera con nota. `close_many_as_context` cierra varios de una vez.
- [VERIFIED — ALOJADO] `sql/054_agent_judgment.sql` (aplicado como tres migraciones el 2026-12-05). AJ1 PASS: «610 Bracewood» y «218 Teasly» marcan ambigüedad; «700 Bracewood Circle» no (otro número es otra propiedad). Los 26 eventos del 2026-12-04 y los 12 ya anotados CONTEXT_ONLY quedaron DONE.
- NO VERIFICADO: prueba en PG17 aislado (CI) con datos sintéticos de `register_clear`.
- [VERIFIED — LOCAL PG16] 2026-12-05: la paridad de 054 con alojado se revisó función por función (md5): idénticas salvo tres comentarios en `register_clear`. El archivo no construía en PostgreSQL limpio (faltaba el esquema `extensions`); se agregó `create schema if not exists extensions;`. E1 pasa a 055.
### E1-01 — Ninguna captura se pierde en silencio (2026-12-04) [DECIDED / PROPOSED]

- [DECIDED — OWNER] 2026-12-04 08:49 CST: aprobó (🟢) arreglar las tres fallas en una rama, con migración y pruebas, y PR antes de aplicar a la base. Antecedente 2026-12-02 12:08: «Todo lo que el propietario diga de un trabajo se captura como evento en el mismo turno […] Nada dicho queda solo en el chat.»
- Casos reales del 2026-12-04 (piloto W6): (1) la visita del miércoles en 413 Candlelight se mandó como segunda revisión de un evento ya DONE y quedó `NO_DOMAIN_EFFECT` sin error; (2) el trabajo del alternador quedó retenido en `WAITING_IDENTITY` por un equipo desconocido y el recibo decía `RECORDED / PENDING_CREATED`; (3) tras el «no» del propietario a ese equipo, el evento se quedó en `WAITING_IDENTITY` sin nada que lo liberara ni aviso.
- [PROPOSED] `sql/055_no_silent_event_loss.sql` + `tests/e1/no_silent_loss_smoke.sql`:
  - Una revisión sobre un evento DONE que trae `job`, `visit`, `items`, `facts`, `time_marks` o `hypothesis_updates` se rechaza (22023) con la salida: capturar un evento nuevo, o `claim_review` para corregir. `claim_review`, `pending`, `resolved_pending_ids` y `decision_outcomes` siguen funcionando en eventos DONE. INCIDENT no cambia: ahí la revisión se retiene a propósito hasta `reopen_incident` (W7).
  - `work.operational_receipts`: el estado del evento va antes que los efectos secundarios. Una revisión retenida dice `WAITING / WAITING_IDENTITY` (o `AWAITING_CONFIRMATION`, `TECHNICAL_INCIDENT`) aunque haya abierto pendientes; nunca `RECORDED`.
  - Identidad rechazada sin otra pregunta abierta: el recibo dice `IDENTITY_REJECTED` y `foundation.event_attention` la lista de inmediato con la etiqueta rechazada y qué hacer. No se reescriben estados técnicos.
  - Contrato `foundation.events`: reglas de `interpret` más cortas (presupuesto R2 de 2,500 caracteres) y explícitas: un sobre por evento; solo `APPLIED` significa escrito.
- Auditoría de solo lectura en alojado: 5 revisiones reales anteriores con `NO_DOMAIN_EFFECT` (Red Sky ×2, piso de Stephen, Magnolia, 610A). En los cinco casos el trabajo existe y las visitas tienen su estado actual; no se comparó campo por campo [NO VERIFICADO].
- [VERIFIED — ALOJADO] 2026-12-05 12:35 CST: 055 aplicado con 🟢 del propietario en chat; `tests/e1` PASS en alojado con reversión, cero residuos ([evidencia](evidence/2026-12-05-e1-hosted.md)).

### F4-01 — Un solo conector, propio de Beta 4 (2026-12-05) [DECIDED — OWNER / PROPOSED]

- [DECIDED — OWNER] 2026-12-04 12:22–12:25 CST: un solo conector; «SPM» pasa a Beta 4 y Beta 3 queda *superseded*, solo consulta hasta la migración. 2026-12-05 12:54 CST: 🟢 para empezar F4 en esta sesión.
- [PROPOSED] `sql/056_f4_connector.sql` + `supabase/functions/ariel-os-beta4-mcp/index.ts` + `tests/connector/connector_smoke.sql`:
  - **Puerta delgada:** la función Edge habla MCP (streamable HTTP, JSON) y reenvía cada herramienta a una sola entrada en la base, `public.ariel_os_connector(key, action, args)` (SECURITY DEFINER, solo `service_role`). La lógica vive en SQL y se prueba en CI.
  - **Llave:** 64 hex en la URL privada (`?access_key=`); en la base solo su sha256 (`foundation.connector_key`). Una llave por plataforma de agentes (claude, chatgpt…), revocable con motivo. No hay permisos por agente (decisión 2026-12-04): la llave sirve para revocar y para trazar quién capturó.
  - **Herramientas:** `bootstrap` (probe + índice de entrada + agent_id), `index(domain)`, `rules`, `contract(area)`, `browse`, `about`, `read` (vistas y tablas que nombra un contrato, solo lectura) y `call` (una función que nombra un contrato, con argumentos por nombre, con o sin `p_`).
  - **Lo que el contrato nombra es lo que se puede llamar:** la lista sale de los contratos (`foundation.capability`: texto, `list_fns`, `detail_fns`, `about_fn`) y de `foundation.rules()`; al agregar una función a un contrato queda disponible sin tocar el conector. Nunca SQL libre. Por eso 056 agrega `identity.register_clear` (AJ-01) al contrato de identity, dentro del presupuesto R2.
  - **Identidad del agente la pone el servidor:** `capture_event_internal` recibe siempre el `agent_id` de la llave, aunque el agente mande otro.
  - **Errores como datos:** `{status:error, sqlstate, message, hint}`; la llamada fallida se revierte sola. Cada llamada se registra (`foundation.connector_call`: acción, función, ok, sqlstate), nunca sus argumentos.
- [VERIFIED — LOCAL PG16] Cadena limpia 233 PASS, regresión por etapas 259 PASS, 0 errores. MCP de punta a punta contra la base local (PostgREST simulado): `initialize`, `tools/list`, captura con agente del servidor, `read`, rechazo de llave inválida y de función sin contrato. `deno check` limpio.
- [VERIFIED — ALOJADO] 2026-12-05, con 🟢 del propietario (15:13 CST): CI PG17 verde (#94), 056 aplicado, F4C PASS con reversión, función desplegada y respondiendo, llave `claude` emitida ([evidencia](evidence/2026-12-05-f4-hosted.md)).
- NO VERIFICADO: conexión real desde claude.ai.

### F4-02 — El conector acepta los nombres que usan los contratos (2026-12-05) [DECIDED — OWNER / PROPOSED]

- [DECIDED — OWNER] 2026-12-05 19:50 CST: 🟢 a pulir el conector con los datos del primer día de uso real.
- Evidencia (alojado, `foundation.connector_call`, primer día): 124 llamadas de Claude y ChatGPT, 20 fallidas. Causas: (1) los contratos escriben argumentos abreviados (`invoice, line, event`) y las funciones esperan `p_invoice_id`, `p_line_no`, `p_source_event_id` → 42883; (2) funciones de uso diario que ningún contrato nombra (`set_invoice_recipients`, `close_many_as_context`, `pending_board`…) → 42501; (3) `read` usado sobre una función.
- [PROPOSED] `sql/057_f4_1_connector_names.sql` + `tests/connector/names_smoke.sql`:
  - `foundation.connector_arg` resuelve el nombre abreviado: exacto; `p_<k>`; `p_<k>_id`; `p_<k>_label`; `p_<k>_no`; palabras de evento (`event`, `owner_event`…) y de agente (`agent`…); por último, el único parámetro que termina en `_<k>`. Si dos claves caen en el mismo parámetro, se rechaza; no se adivina.
  - No se reescriben los contratos (presupuesto R2 de 2,500 caracteres y se volverían a desfasar). La acción `contract` devuelve además las firmas exactas, generadas en vivo.
  - `foundation.connector_extra`: lista corta y explícita, cada una con su motivo, de funciones que ningún contrato nombra y los agentes necesitan. Todo lo demás sigue cerrado.
  - `read` sobre una función responde con la pista «usa call».
  - Guarda permanente en CI: todo nombre de argumento que escribe un contrato debe resolverse a un parámetro real de esa función (F41 DRIFT).
- [VERIFIED — LOCAL PG16] Cadena limpia 239 PASS, regresión por etapas 265 PASS, 0 errores.
- [VERIFIED — ALOJADO] 2026-12-05 22:45 CST: CI PG17 verde (#96), 057 aplicado, F41 PASS con reversión ([evidencia](evidence/2026-12-05-f4-1-hosted.md)).

### F4-03 — Una captura dice qué falta en el mismo turno (2026-12-05) [DECIDED — OWNER / PROPOSED]

- [DECIDED — OWNER] 2026-12-05 19:50 y 22:43 CST: 🟢 al punto 2, que lo que se captura de Therapy, Personal o Health no se quede en «capturado».
- Evidencia (alojado): ChatGPT capturó 7 eventos por el conector; los 2 de trabajo se interpretaron y quedaron APPLIED, los 5 personales quedaron en `WAITING_INTERPRETATION`. El agente recibió «ok» y se detuvo.
- [PROPOSED] `sql/058_f4_2_capture_next.sql` + `tests/connector/capture_next_smoke.sql`: cuando el conector confirma una captura que todavía no usa nadie, la respuesta trae `next`: termínala en este turno con ese event_id (work → `submit_interpretation`; therapy, health o personal → `index`, `contract` y escribir ahí; nada que registrar → `close_as_context`). No cambia ninguna regla de texto: las CORE están en su tope (6 reglas, 650 caracteres) y el fallo ocurre justo después de capturar.
- [VERIFIED — LOCAL PG16] Cadena limpia 242 PASS, regresión por etapas 268 PASS, 0 errores.
- [VERIFIED — ALOJADO] 2026-12-05 22:55 CST: CI PG17 verde (#98), 058 aplicado, F42 PASS con reversión ([evidencia](evidence/2026-12-05-f4-2-hosted.md)).
- NO VERIFICADO: efecto en uso real; los 5 eventos de ChatGPT del 2026-12-05 siguen esperando interpretación (en Modo Terapeuta con el propietario).

### PAR-01 — El historial alojado sigue a `sql/` (2026-12-06) [DECIDED — OWNER]

- [DECIDED — OWNER] 2026-12-05 23:16 y 23:25 CST: conciliar el historial alojado con el repo y dejar la regla en el repo, no solo en el HANDOFF.
- Regla en `AGENTS.md` («Migraciones en Supabase alojado»): nombre `canonical_NNN_` del archivo, mismo texto, partes con el mismo número y la huella `tools/parity/schema_fingerprint.sql` antes y después de aplicar.
- [VERIFIED — ALOJADO + LOCAL PG16] Conciliación hecha ([evidencia](evidence/2026-12-06-hosted-history-reconcile.md)).
- NO VERIFICADO en automático: el CI no puede leer el alojado; la huella del lado alojado la corre el agente que aplica.

### W11-01 — Limpieza de Work y escritura que se perdía (2026-12-02) [DECIDED / PROPOSED]

- [VERIFIED] Diagnóstico corregido por el propio agente: los pendientes **sí** están ligados al trabajo por derivación (W3-01); no se agrega `job_id`. Lo que fallaba: (a) un equipo sin registrar retiene todo el evento y la propuesta no se veía; (b) mismo ticket con otro `system` abre otro trabajo; (c) pendientes viejos sin trabajo.
- [DECIDED — OWNER] Tickets de ClearRiver con `system='clearriver'`; Buildium es su software, no una entidad (regla `work/clearriver_ticket_system`). Los trabajos 1784679 y 1753598 quedaron como `buildium` antes de la regla y no se reescriben (inmutables).
- [DECIDED — OWNER] Facturar solo cuando se hizo la reparación; si la hace otra persona, se cierra y se factura lo trabajado (`work/invoice_after_repair`).
- [DECIDED — OWNER] Todo lo dicho de un trabajo se captura como evento en el mismo turno, aunque no genere horas ni cargos (`work/capture_every_work_statement`). El propietario ajusta cuánto se escribe apretando o aflojando contratos y reglas según dónde se atore el pipeline.
- [PROPOSED] W11: no abrir pendientes mientras el evento espera identidad (o deduplicar por trabajo + clave) y mostrar propuestas abiertas al cargar Work. Mismo número de ticket + misma unidad con otro `system` → incidente, no trabajo nuevo.
- Rescatado 2026-12-05 del PR #86 (quedó sin fusionar por conflictos con HANDOFF).


### W12-01 — Menos fricción y confirmaciones consumadas (2026-12-08 CST) [DECIDED — OWNER / PROPOSED]

- [DECIDED — OWNER] Luz verde en chat a preparar, probar y presentar en rama el arreglo de las primeras dos etapas. AJ-01 ya autoriza inferencias obvias; no autoriza convertir ETA en llegada ni emitir cobros. W5 conserva procedencia y cálculo de tiempo en sitio, no transporte.
- [VERIFIED — LECTURA] El contrato vivo de `work.hours` todavía exige confirmar toda marca MESSAGE_TIME/INFERRED y muestra ejemplo sintético, pese a W6. `work.time_mark_inbox` contenía estimaciones pendientes, incluida una cuya base reportaba confirmación verbal sin decisión aplicada. El conector 058 devuelve un `next` genérico al capturar, no aplica la confirmación estructurada. Causa exacta de cada caso histórico NO VERIFICADA.
- [PROPOSED] 059: `direct_report:true` solo para reporte inequívoco de llegada o salida actual y una marca MESSAGE_TIME igual a `event.occurred_at`; requiere base, no reetiqueta STATED, no reemplaza una marca contada diferente. ETA y estimaciones permanecen pendientes. `auto_accepted` conserva autorización independiente de origen. No backfill.
- [PROPOSED] El conector, para una captura explícita `owner_confirmation` con identificador de marca, aplica YES/NO y devuelve la decisión, permite replay idempotente; UNSURE mantiene pendiente; un fallo devuelve error y conserva la captura. El ejemplo para reales usa `pilot: W6`, no sintético. Aislamiento entre evidencia piloto y sintética.
- [PROPOSED] Prueba W12 con dos llaves ficticias del conector, reporte directo, ETA, timestamp inválido, confirmación, replay, fallo de marca desconocida, conflicto, UNSURE/NO. CI limpio y regresión por etapas. NO VERIFICADO hasta CI; no aplicarlo a alojado sin autorización y paridad PAR-01.
- EDL1 y recuperación histórica quedan fuera del cambio automático. La aprobación de una regla aprendida nunca autoriza montos ni facturas.

- [VERIFIED — CI PG17] Primer PR #103, run #131: cadena limpia 001–059, regresión histórica y pruebas de herramientas de factura verdes. [VERIFIED — CI PG17] [Run #132](https://github.com/Seyllc/ariel-os-beta4/actions/runs/48211235753): baseline reproduce el defecto en 058, pruebas W12 verdes tras 059, incluye llegada y salida directa en una misma visita. Ambos trabajos verdes.

- [VERIFIED — ALOJADO + CI PG17 + PARIDAD PG16] Segunda 🟢 del propietario (2026-12-08 CST); PR #103 fusionado, 059 aplicado con nombre canónico, PAR-01 antes/después coincide. W12 PASS alojado con reversión y cero residuos. Contrato vivo verificado desde ChatGPT. [Evidencia](evidence/2026-12-08-w12-hosted.md). No se hizo backfill, ni verificación conversacional real con Claude todavía.


### EDL1-01 — Descubrimiento conversacional y persistencia del aprendizaje (2026-12-08 CST) [PROPOSED]

- [DECIDED — OWNER] En la conversación posterior a W12, el propietario acordó formalizar el procedimiento de aprendizaje emergente y diseñar su persistencia. El descubrimiento y la propuesta dentro de la conversación son el eje de EDL1.
- [PROPOSED] Revisión de L1-01: descubrir → proponer en el contexto de la conversación → autorización explícita de una versión acotada → regla temporal con aplicación silenciosa auditada → evaluación verificable → permanente. No crear una segunda bandeja obligatoria; conservar propuestas no contestadas sin otorgar permiso ni repetirlas automáticamente. FR-CON sigue rigiendo las confirmaciones operativas.
- [PROPOSED] [EDL1_DESIGN](EDL1_DESIGN.md): modelo relacional en Foundation separado de owner_rule, seis relaciones con referencias a eventos originales y recibos, estado derivado, dedup por regla/caso, autorización ligada a versión/hash, consultas selectivas y adaptadores tipados. La especificación física de seis relaciones se refinó en PR #111: revisión semántica separada del recibo técnico, evidencias múltiples vinculadas a revisión, dedup de origen/caso, reintentos, suspensión y vencimiento; todavía sin DDL.
- [DECIDED — OWNER, 2026-12-09 CST; PR #110 fusionado] Criterios iniciales: 3 aplicaciones independientes posteriores a autorización, aplicadas y validadas; cero contradicciones materiales no resueltas, autorización vigente, hasta 30 días prorrogables con autorización; suspensión al vencer sin suficiencia. Validación contextual preferente (confirmación incidental, corroboración de acontecimientos, triangulación multidominio) y explícita del propietario como fallback. Independencia, especificidad, procedencia y vínculo a caso/versión; VERIFIED/INCONCLUSIVE/CONTRADICTED, sin puntuaciones. Recibo técnico acredita ejecución, no acierto semántico. Revisables por decisión explícita, no autorización de reglas concretas ni SQL.
- [VERIFIED — USO W12] La reconciliación conversacional pasó de 10 marcas pendientes a 0; las dos primeras recuperaron una cita histórica con alcance atribuido por un agente, las ocho restantes se aplicaron mediante una sola respuesta del propietario a un conjunto presentado. CONFIRMED por marca y bandeja vacía. No se verificó independientemente cada hora ni la exactitud del alcance de la cita histórica. No usar notas interpretativas como autorización autónoma.
- [PROPOSED] Primer adaptador: agrupar preguntas elegibles de horas sin confirmar datos sin respuesta inequívoca. No cambios a W12, estimaciones de llegada, facturación, permisos o Beta 3. EDL1 no está implementado; ninguna propuesta fue activada como regla de producción.


### EU1-01 — Usar un evento lo termina (2026-12-09 CST) [DECIDED — OWNER]

- [VERIFIED — ALOJADO, solo lectura] `foundation.index('foundation')` decía `needs_agent` 134 y `event_attention` listaba 18. De los 133 en `WAITING_INTERPRETATION`, 115 ya tenían filas en Therapy, Office, Health, Personal, Identity, Finance o Foundation que los citan (`foundation.event_uses`). Solo `process_event` (Work) y `close_as_context` ponen DONE: los demás dominios terminaban un paso antes. 38 de los 115 eran capturas de Therapy de ChatGPT del mismo día.
- [DECIDED — OWNER] «Terminar los pipelines» en vez de solo esconder el número, con una regla en Foundation que cubra también dominios futuros. Luz verde en chat 2026-12-09 14:33 CST para la migración, su prueba, PR, aplicarla y reconciliar los 115. Los 18 sin usar (14 de trabajo, 4 de Therapy) son pendientes reales y se quedan en la bandeja.
- Regla (060): una escritura en cualquier dominio salvo Work e Identity que cite un evento lo cierra (DONE) con una nota `USED` que dice qué tablas lo usaron. Work conserva su ciclo; Identity es un paso previo, no el final. Una captura de varios dominios los declara en `raw_payload.domains` y sigue abierta hasta que cada uno la usó; sin declaración, el primer uso la cierra. `needs_agent` ya no cuenta eventos usados. Tablas nuevas: `foundation.attach_event_use_triggers()`; EU1 falla si alguna tabla de un dominio no exento no tiene el trigger.
- Reconciliación: los eventos usados (incluidos los usados solo por Identity, por decisión del propietario de quitar ese ruido) pasan a DONE con nota `USED` de `canonical_060 reconcile`. Nada se edita ni se borra; cada cambio queda en `foundation.event_transition`.
- Riesgo aceptado: un agente que capture algo de dos dominios sin declararlos y escriba primero en el que no es Work pierde la revisión de Work en ese evento (22023: capturar uno nuevo). El contrato de `foundation.events` lo dice en la regla de captura.


### B1-01 — Respaldo propio con restauración probada (2026-12-09 CST) [DECIDED — OWNER]

- [VERIFIED — ALOJADO] El proyecto está en el plan gratuito de Supabase: no hay respaldos descargables. Respaldo y restauración nunca se habían probado (auditoría de paridad 2026-12-08).
- [DECIDED — OWNER] «Dale con el respaldo» (chat 2026-12-09 15:05 CST), elegido como prioridad antes que EDL1.1 por ser lo único sin vuelta atrás.
- Diseño (061): llave de un solo uso con vencimiento, emitida por SQL y guardada solo como hash; `public.ariel_os_backup(key)` detrás de la función Edge `ariel-os-backup` (misma puerta que F4); todas las tablas de los esquemas de dominio en una instantánea, con conteo y md5 por tabla; `foundation.backup_table_hashes()` para comparar una copia restaurada. Solo datos: el esquema sale de `sql/`.
- El respaldo tiene datos reales sensibles: fuera de Git, en Drive del propietario (`Ariel OS / Backups`), comprimido. Sin cifrado propio: depende de la privacidad de su Drive. Ver [BACKUP](BACKUP.md).
- Pendiente: frecuencia y automatización (tarea programada), NO decidido.


### PRF-P3-01 — Fronteras de autoridad y autenticación directa (2026-12-10 CST) [DECIDED — OWNER]

- [DECIDED — OWNER] El propietario aprueba la separación en tres niveles: operación cotidiana dentro de contratos F4/SPM; preparación de cambios técnicos de desarrollo con autorización conversacional explícita; ampliación de privilegios, cambios de políticas de autoridad y controles reservados mediante confirmación independiente del propietario con Supabase Auth. No introducir autenticación adicional en el día a día ni reactivar el modelo multiusuario.
- [DECIDED — OWNER] La autoridad no se infiere del contexto, de la disponibilidad de herramientas, de la confianza ni de una afirmación del agente de que recibió permiso. Un agente no puede concederse autoridad nueva. Cargar repo y Supabase completo no es autorización automática para modificar estructura, fusionar ni desplegar.
- [PROPOSED — MECÁNICA] Ver [PROFILE_P3](PROFILE_P3.md): canal separado de las llaves de agentes, principal vinculado al propietario, controles versionados e independientes. La activación exacta, alta, límites del acceso administrativo directo y pruebas de identidad/revocación permanecen pendientes. Una frase de activación evita accidentes, no autentica. No se ha modificado la base alojada ni autorizado un despliegue, una fusión o permisos concretos.


### PRF-03/04-01 — Descubrimiento contextual y consumo gobernado (2026-12-10 CST) [DECIDED — OWNER: principios; PROPOSED — mecánica]

- [DECIDED — OWNER] Recuperación progresiva por iniciativa del agente y disparadores objetivos (resolución de identidad, entrada a dominio), con señal mínima y filtro de finalidad/dominio; Work mantiene ámbito operativo, Personal/Therapy pueden requerir espectro más amplio sin permisos implícitos. No carga universal.
- [DECIDED — OWNER] Priorizar correcciones pertinentes, conservar procedencia/peso según evidencia y uso en backend; guía de trato limitada, sin sobreprotección; pertinencia contextual/temporal relativa sin caducidad global; parada por impacto material y caché revalidable; consumo silencioso de forma reversible, fundamento visible de cambios sustantivos.
- [DECIDED — OWNER] Responsabilidad canónica de Identity, Foundation y dominios productores preservada. Pendientes transversales de recuperación/precisión pasan a ROADMAP con prioridad alta después de cerrar Profile, sin implementación simultánea; causa todavía NO VERIFICADA. [PROFILE_RETRIEVAL_CONSUMPTION](PROFILE_RETRIEVAL_CONSUMPTION.md) documenta principios, candidatos de implementación y pruebas. Sin SQL, despliegue ni aprobación de mecánica física.

- [DECIDED — OWNER, 2026-12-10 CST] Tres capas: reconocimiento binario genérico mediante política RECOGNIZE amplia y explícita para uso interno (respetar restricciones expresas; ningún contenido ni conteo), orientación pertinente, comprensión detallada según finalidad. Identity dispara capa 0; pasar a otras capas solo cuando necesario y autorizado. La economía de contexto es prioridad por ser propietario único, no aislamiento interno general. Mantener RECOGNIZE/ACCESS/LEARN/USE independientes, filtros por finalidad y revisión de borradores hacia terceros. No equivale a activar políticas reales ni autorización de fusión/despliegue.

### RV1-01 — Contrato semántico de disponibilidad y reglas con vigencia (2026-12-13) [DECIDED — OWNER]

- [DECIDED — OWNER, 2026-12-13 00:41–00:58 CST, chat con Claude revisado con ChatGPT, «🟢»] Vocabulario común de autodescripción, sin tabla genérica ni motor nuevo: toda proyección que describa un componente usa `scope`, `authority`, `valid_from`, `valid_until`, `status`, `ref`.
- `status` es disponibilidad, con cuatro valores oficiales: `ACTIVE`, `EXPIRED` (vigencia terminada por el tiempo), `SUSPENDED` (interrumpida deliberadamente), `RETIRED` (retirada por decisión explícita). No todo componente implementa los cuatro; las reglas del propietario no implementan `SUSPENDED`.
- `SCHEDULED` queda documentado como extensión futura; en esta fase `valid_from` no puede ser posterior al registro.
- El vencimiento termina la vigencia automáticamente sin modificar el registro original.
- La disponibilidad no concede permisos de ejecución. Autoridad (`OWNER`, `SYSTEM`, `NONE`) y procedencia son conceptos separados; una propuesta de agente tiene autoridad `NONE` y conserva al agente en su procedencia.
- La máquina de estados interna de EDL1 (`learned_rule_*`) no se modifica; si se proyecta al tablero, su vencimiento se mostrará como `EXPIRED`.
- Primera implementación: reglas del propietario, migración 072 (`valid_until`, máximo 30 días por versión; bloque propio de reglas temporales globales en R1 con presupuesto 3 reglas / 600 caracteres; vencidas contadas para decisión del propietario). Fase 2 (estado en dominios/capacidades), avisos y evaluaciones: no aprobados.

### RV1-02 — Presupuesto de presentación de reglas temporales en R1 (2026-12-13) [DECIDED — OWNER]

- [DECIDED — OWNER, 2026-12-13 01:41 CST, chat con Claude] R1 muestra como máximo 3 reglas temporales globales activas y 600 caracteres de texto, la más próxima a vencer primero. El almacenamiento no tiene tope de temporales (corrección 073 tras la revisión de #137); si alguna no cabe, R1 indica total, mostradas y la ruta `foundation.owner_rule_list` para leerlas antes de actuar.
- Se acepta que el peor caso de R1 (14 dominios, 6 CORE al tope, bloque temporal al tope con desborde y vencidas) llegue a ~4100 caracteres (medido 4076), frente a 3000 sin temporales. Alternativas consideradas: 2 reglas / 400 (~3850) y 1 regla (~3600); diferencia estimada ~150 tokens y latencia despreciable.

### WF0-01 — Work #144: umbrales de evaluación, ETA declarada como hora de entrada y etiquetado independiente (2026-12-17) [DECIDED — OWNER, diseño / NO IMPLEMENTADO]

- [DECIDED — OWNER, 2026-12-17 ~16:00 CST, chat con GPT, transmitido en [#144 turno 6](https://github.com/Seyllc/ariel-os-beta4/issues/144#issuecomment-7822577110) y [adenda](https://github.com/Seyllc/ariel-os-beta4/issues/144#issuecomment-7822661511); el propietario lo puede rectificar] Tres 🟢. Son decisiones de diseño: no autorizan migraciones, cambios en contratos vivos ni despliegue.
- **Umbrales de los escenarios sintéticos** (10 con efecto, 5 sin efecto y los de ETA de abajo), medidos por plataforma, con captura y materialización por separado y con expectativas por turno congeladas antes de evaluar:
  - 100 % de las fuentes pertinentes capturadas;
  - al menos 90 % de cobertura de las mutaciones esperadas;
  - al menos 90 % de precisión;
  - cero mutaciones en los escenarios sin efecto;
  - cero hechos o identidades inventados.

  Bajar CONTEXT_ONLY no es un objetivo por sí solo.
- **Horas dichas de paso.** Una llegada o salida inequívoca dicha de paso se registra sin pedir confirmación redundante, si la visita es identificable.
- **ETA declarada como hora de entrada.** «Llego en N» significa que el propietario ya va en camino. El propietario autoriza usar la hora del mensaje más N minutos como hora de entrada de la visita identificada, sin confirmación posterior. Condiciones:
  - Se conserva la procedencia propia: una ETA declarada por el dueño y usada como entrada por su regla, no una llegada observada.
  - Se conservan el mensaje y el cálculo.
  - Se corrige sin fricción si la llegada cambia: un nuevo ETA o una hora dicha la sustituyen, sin contar dos llegadas.
  - No se afirma la llegada antes de la hora calculada.
  - Sin visita identificable no se inventa ni la visita ni la hora: la declaración se conserva sin adjudicar.
  - La hora de entrada no autoriza facturar el traslado.
- **Conflicto registrado con W12-01:** W12-01 dice que AJ-01 «no autoriza convertir ETA en llegada», y el contrato vivo `work.hours` dice «No ETA» para `direct_report`. Para la ETA declarada por el propietario, esta decisión **reemplaza** esa parte de W12-01. Las estimaciones del agente y las aproximaciones no declaradas siguen como INFERRED pendientes. Aplicarlo exige un cambio de contrato y probablemente un origen nuevo de marca, ambos sujetos a autorización de gate.
- **Etiquetado independiente:** se aprobó una lectura excepcional de los mismos 40 eventos de la muestra, solo en Beta 4, para que GPT los etiquete. No es una autorización permanente de SQL.
- [DECIDED — OWNER, 2026-12-17 16:15 CST, chat con Claude] **Plan frente a plan en acción.** «Los planes no cuentan como pruebas, pero cuando ya está el plan en acción, ahora sí».
  - Un plan («voy mañana», «agendo para el lunes») no deja marcas ni evidencia de trabajo.
  - Un plan en acción («ya voy de camino», «llego en 5», «ya estoy aquí») sí.
  - Un borrador de mensaje no enviado no crea nada (escenario 14 confirmado).
  - [DECIDED — OWNER, 16:18 CST] La agenda queda como está:
    - «voy el lunes», sin hora, es una visita tentativa de todo el día (W10);
    - una cita acordada con día y hora pone la visita en la agenda con esa hora (W4);
    - la hora agendada sigue siendo un plan tentativo, porque el propietario no suele llegar a la hora exacta, y nunca se usa como llegada.
- [DECIDED — OWNER, 2026-12-17 16:53 CST, chat con Claude, «🟢»] Se congela como **v1** la matriz de expectativas de los 21 escenarios (25 ejecuciones): [WORK_FIDELITY_SCENARIOS](WORK_FIDELITY_SCENARIOS.md), revisión 3, aprobada técnicamente por GPT en #144 (turno 13). Los cambios posteriores van a una v2 con su motivo y siempre antes de una corrida. No autoriza ejecución, CI, migraciones ni cambios de contratos.

