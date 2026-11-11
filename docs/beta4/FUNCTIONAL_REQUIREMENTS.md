# Requisitos funcionales y pruebas de aceptación — Ariel OS Beta 4

**Estado:** contrato de comportamiento para diseño. Las decisiones marcadas como **DECIDED** son requisitos aprobados; la materialización técnica sigue pendiente.

## Alcance y vocabulario

- **Propietario:** único titular del sistema; puede aprobar políticas y revocar capacidades.
- **Agente:** ChatGPT, Claude, Codex u otro cliente autorizado; identidad independiente del propietario.
- **Evidencia:** hechos observados/reportados, procedencia, contexto y evaluación de suficiente información.
- **Política:** permiso expreso y validado, con ámbito (agente, operación, dominio, contexto y condiciones).
- **Autonomía:** ejecutar sin preguntar cada instancia SOLO si existe una política vigente que cubra esa operación.

## FR-AUT — Autonomía progresiva B+ [DECIDED]

**FR-AUT-01.** Toda operación se evalúa en el servidor contra permisos vigentes del agente, dominio, operación y alcance contextual. La evidencia nunca eleva permisos.

**FR-AUT-02.** La primera vez que una nueva clase de acción no esté autorizada, un agente puede proponer una política con justificación; no puede activarla.

**FR-AUT-03.** El propietario puede conceder capacidades específicas, modificarlas o revocarlas. La revocación tiene efecto en decisiones de ejecución nuevas, independientemente del contexto recordado por un agente.

**FR-AUT-04.** Toda ejecución autónoma registra agente, política/autorización aplicable, acción, objetivo canónico, evidencia e idempotencia.

**FR-AUT-05.** Toda ampliación de autonomía tiene alcance explícito: no inferir permisos globales a partir de una regla aprobada para un solo complejo.

### Pruebas

- Sin política vigente, crear unidad desconocida devuelve propuesta y no crea registro.
- Con política vigente para **Bracewood + edificio 701**, un evento explícito y verificable sobre 701C puede activar creación segura SOLO si el sitio, edificio, identidad y requisitos de evidencia coinciden y no hay conflictos.
- Un identificador aislado `701C` sin sitio inequívoco no crea nada aunque exista un patrón de sufijos.
- Revocar la política impide que cualquier agente ejecute posteriormente esa operación.
- Un agente no puede aprobar su propia propuesta de capacidad.

## FR-CON — Confirmaciones híbridas [DECIDED]

**FR-CON-01.** Si una decisión bloquea la tarea activa, solicitarla inmediatamente en el canal actual cuando el agente tiene una interfaz apropiada.

**FR-CON-02.** Si no bloquea, crear solicitud en bandeja compartida durable; no interrumpir la tarea.

**FR-CON-03.** Si no llega respuesta inmediata, dejarla en bandeja; el silencio no equivale a autorización.

**FR-CON-04.** Solicitudes equivalentes comparten identidad y eventos dependientes; evitar preguntar repetidamente por la misma cuestión.

**FR-CON-05.** Una confirmación hecha por el propietario a través de cualquier agente autorizado se procesa una sola vez, con control de concurrencia y auditoría.

**FR-CON-06.** Tras confirmación, revalidar identidad, permisos y precondiciones antes de reanudar eventos; no aplicar decisiones caducadas a estados cambiados.

**FR-CON-07.** Los fallos técnicos van por ruta de incidentes/reintentos, no a la bandeja de confirmación del propietario salvo que exista una decisión humana real por tomar.

### Pruebas

- Un evento bloqueado por unidad desconocida produce pregunta inmediata y una solicitud durable con motivo.
- Si no hay respuesta, Claude puede ver después la misma solicitud; no se pierden los eventos vinculados.
- Dos agentes detectando el mismo pendiente no duplican la solicitud ni la decisión.
- Una autorización confirma una vez; las réplicas no causan segundas mutaciones.

## FR-ID — Resolución de identidades [DECIDED]

**FR-ID-01.** Resolver contra identidad canónica, alias y contexto de sitio/edificio/unidad. Diferenciar `RESOLVED`, `AMBIGUOUS`, `UNKNOWN_PROPERTY`, `UNKNOWN_UNIT_OF_KNOWN_BUILDING`, `NO_REFERENCE` y otros resultados explícitos justificados.

**FR-ID-02.** Una unidad desconocida no se redirige silenciosamente al edificio padre ni a un hermano existente.

**FR-ID-03.** Una propuesta conserva evidencia, candidatos, alcance y eventos dependientes; no crea nada sin confirmación o política vigente aplicable.

**FR-ID-04.** Si se confirma crear/vincular, la operación es canónica, atómica, idempotente, registrada y permite replantear los eventos dependientes.

**FR-ID-05.** La presencia de unidades 701A y 701B bajo edificio 701 define estructura jerárquica, no demuestra que cualquier sufijo siguiente exista físicamente.

### Pruebas

- Evento con `706F`, edificio 706 conocido y unidad no registrada: propuesta de unidad hija; evento retenido; ningún trabajo en otra unidad.
- Evento con `701C` sin complejo conocido: no creación automática.
- Confirmación válida permite resolver la nueva unidad y continuar; duplicados no crean otra unidad.

## FR-ING — Ingesta confiable [DECIDED]

**FR-ING-01.** Cada evento aceptado tiene identidad, procedencia, tipo, correlación, trazabilidad y estado visible.

**FR-ING-02.** Un evento llega a uno de tres **resultados estables**: `APPLIED`, `REJECTED` o `AWAITING_CONFIRMATION`. `AWAITING_CONFIRMATION` es espera reanudable; NO cierre irreversible.

**FR-ING-03.** Estados técnicos transitorios (`RECEIVED`, `PROCESSING`, `RETRYING`, etc.) tienen plazo de detección, responsable, motivo y política de recuperación/escalamiento. Codex debe proponer plazos, no asumirlos.

**FR-ING-04.** Un error técnico transitorio no se traduce automáticamente en rechazo semántico ni confirmación humana.

**FR-ING-05.** Las mutaciones canónicas son atómicas, protegidas por idempotencia y precondiciones; no aceptar planes arbitrarios del cliente.

**FR-ING-06.** Una confirmación replanifica el evento según el estado actual y autoriza solo mutaciones validadas; los eventos ambiguos nunca alteran un objetivo diferente.

**FR-ING-07.** Deben existir observabilidad, recuperación de interrupciones, reintentos acotados, manejo de cola de errores y una prueba que detecte eventos atrapados.

### Matriz mínima de conformidad

| Escenario | Resultado esperado |
| --- | --- |
| Evento válido con identidad inequívoca | `APPLIED` |
| Evento inválido irreversible | `REJECTED` con razón |
| Propiedad/unidad ambigua o desconocida | `AWAITING_CONFIRMATION` sin mutación incorrecta |
| Confirmación válida | Reanudación y `APPLIED`, si precondiciones siguen válidas |
| Evento duplicado | Un único efecto canónico |
| Worker interrumpido | Detección y recuperación sin pérdida |
| Fallo temporal | Reintento y eventual resultado/alerta según contrato |
| Evento transitorio abandonado | Prueba de vigilancia falla; alerta y recuperación requerida |

## FR-RUN — Continuidad universal [DECIDED]

**FR-RUN-01.** Contexto canónico autorizado compartido entre ChatGPT, Claude y Codex por contratos comunes, R0–R4 y lectura progresiva.

**FR-RUN-02.** El Runtime ofrece estado y próximas acciones de tareas en curso; no depende del historial privado de un agente.

**FR-RUN-03.** Autorización y aislamiento por dominio y agente, con registro de accesos; datos sensibles no se filtran a Work.

**FR-RUN-04.** Concurrencia interagente conserva idempotencia, versiones y autoridad del dato.

## FR-GPS — Futuro módulo de tiempo y ubicación [DECIDED]

Reservar explícitamente en `ROADMAP.md`: GPS, jornadas, horas efectivas, esperas, pausas, desplazamientos, facturable/no facturable, vínculos con jobs. Exigir consentimiento, fines limitados, permisos, retención configurable, precisión apropiada, correcciones auditables. La mera presencia GPS no acredita trabajo facturable. No activar rastreo continuo por defecto ni implementar en tramos 1–3.

## Investigaciones y propuestas de diseño (no aprobadas como implementación)

- [PROPOSED] Codex diseñará estructuras, API, enums, políticas de autonomía y contratos formales.
- [PROPOSED] Codex propondrá plazos de detección, estrategia de revisión e invariantes de ingesta.
- [UNKNOWN] No se ha validado ninguna implementación real de estos comportamientos en Beta 4.