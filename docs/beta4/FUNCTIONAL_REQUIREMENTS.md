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

**FR-ING-02.** Los tres **resultados semánticos estables** son `APPLIED`, `REJECTED` y `AWAITING_CONFIRMATION`; el último es espera reanudable, no cierre irreversible. Ante fallo técnico sin resolver, el evento conserva resultado semántico pendiente y un estado operacional explícito; nunca se fabrica `REJECTED` para cerrarlo.

**FR-ING-03.** Estados técnicos transitorios (`RECEIVED`, `PROCESSING`, `RETRYING`, etc.) tienen plazo de detección, responsable, motivo y política de recuperación/escalamiento. Codex debe proponer plazos, no asumirlos.

**FR-ING-04.** Un error técnico transitorio no se traduce automáticamente en rechazo semántico ni confirmación humana.

**FR-ING-05.** Las mutaciones canónicas son atómicas, protegidas por idempotencia y precondiciones; no aceptar planes arbitrarios del cliente.

**FR-ING-06.** Una confirmación replanifica el evento según el estado actual y autoriza solo mutaciones validadas; los eventos ambiguos nunca alteran un objetivo diferente.

**FR-ING-07.** Deben existir observabilidad, recuperación de interrupciones, reintentos acotados, manejo de cola de errores y una prueba que detecte eventos atrapados.

**FR-ING-08.** Al agotar reintentos o requerir intervención técnica, registrar un **incidente operacional visible** asociado al evento, con causa, intentos, fecha, responsable/ruta de escalamiento y procedimiento de recuperación. El nombre del estado se definirá al diseñar el esquema; NO representa un cuarto resultado semántico final. No borrar ni rechazar silenciosamente eventos afectados.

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
| Reintentos técnicos agotados | Incidente operacional visible, resultado semántico pendiente y ruta de intervención/reprocesamiento; nunca `REJECTED` ficticio |

## FR-RUN — Continuidad universal [DECIDED]

**FR-RUN-01.** Contexto canónico autorizado compartido entre ChatGPT, Claude y Codex por contratos comunes, R0–R4 y lectura progresiva.

**FR-RUN-02.** El Runtime ofrece estado y próximas acciones de tareas en curso; no depende del historial privado de un agente.

**FR-RUN-03 [REVISADO POR DECISIÓN DEL PROPIETARIO 2026-11-20].** Sistema personal de un propietario: **NO exigir aislamiento físico, proyectos, bases, credenciales ni permisos separados por dominio o agente**. Mantener autoridades semánticas por dominio, control del acceso externo a la cuenta, procedencia/auditoría y evitar incluir material sensible de Personal/Health/Therapy en trabajos, facturas o comunicaciones Work sin finalidad pertinente y decisión del propietario. Contexto multidominio compartido en una misma instancia. Aislamiento futuro opcional, no bloqueante. [Scope](SINGLE_OWNER_DOMAIN_SCOPE.md).

**FR-RUN-04.** Concurrencia interagente conserva idempotencia, versiones y autoridad del dato.

## FR-ROUTE — Enrutamiento contextual multidominio [DECIDED: CORE v1.0]

**FR-ROUTE-01.** Una entrada puede contener múltiples unidades semánticas: hechos, observaciones, solicitudes, experiencias o referencias pertinentes a varios dominios. El Runtime debe detectarlas sin exigir elegir un modo manual.

**FR-ROUTE-02.** Preservar procedencia y correlación entre fragmento, entrada original, fecha, emisor y eventos derivados, con límites de retención y privacidad.

**FR-ROUTE-03.** Una unidad puede ser relevante para cero, uno o varios dominios. La clasificación **no concede por sí misma permiso** de lectura, escritura, análisis sensible o acción.

**FR-ROUTE-04.** Separar decisiones de clasificación, recuperación autorizada, interpretación por contrato, elegibilidad de persistencia, validación de permisos y ejecución/confirmación. La autoridad del dato pertenece a su dominio, no al router.

**FR-ROUTE-05.** Cada dominio define si la unidad es registrable, mero contexto o información insuficiente. No duplicar hechos canónicos ni promover una inferencia o emoción incidental a patrón por coincidencia temática.

**FR-ROUTE-06.** Aplicar aislamiento por agente, dominio, operación, finalidad y sensibilidad en cada salto. Datos sensibles de Therapy/Personal/Health/Finance nunca deben aparecer en Work ni en resultados no autorizados. **[REVISADO 2026-11-27]** Sin aislamiento por agente ni dominio (FR-RUN-03). Vale la regla de pertinencia: Therapy se carga solo si la conversación lo hace pertinente, y ningún dato de Therapy/Personal/Health sale en facturas, mensajes o documentos para terceros ni se vuelve hecho de Work. Ver [THERAPY_V1](THERAPY_V1.md).

**FR-ROUTE-07.** Conservar ambigüedad de entidades y significado. No crear identidades ni atribuir eventos por suposición. Confirmación inmediata solo si bloquea, pendiente compartido si no bloquea y hay decisión humana real.

**FR-ROUTE-08.** Mantener trazabilidad de las decisiones de clasificación y persistencia para roles autorizados, sin revelar contenido restringido a consumidores sin permiso.

### Pruebas mínimas de enrutamiento

| Escenario | Resultado exigido |
| --- | --- |
| Un mensaje menciona reparación, pago pendiente y frustración | Fragmentos diferenciados y dominios pertinentes; sin exigir Modo Trabajo/Terapeuta |
| Emoción incidental sin regla de persistencia Therapy | Ningún patrón/hipótesis terapéutica inventado ni escritura automática |
| ~~Agente Work sin permisos a Therapy~~ **[SUSTITUIDO 2026-11-27]** Conversación de Work sin relación con Therapy | No carga contexto de Therapy (Progressive Retrieval); ninguna salida a terceros contiene datos de Therapy |
| Unidades 701C ambiguas entre sitios | Ninguna creación/atribución silenciosa |
| Una entrada contiene dos hechos registrables de dominios distintos | Cada autoridad valida su propia escritura y conserva correlación de origen |
| Recuperación multidominio con permiso denegado | El contenido restringido se omite, no se aprovecha encubiertamente |

## FR-RETRIEVAL — Recuperación contextual progresiva [DECIDED: CORE v1.0]

**FR-RETRIEVAL-01.** A partir de la intención y las referencias incompletas, recuperar primero el menor índice/resumen autorizado útil y profundizar solo si falta contexto; R0–R4 no significa cargar todo siempre.

**FR-RETRIEVAL-02.** Navegar selectivamente índices, identidades, relaciones, acontecimientos, decisiones, versiones temporales y fuentes. La búsqueda semántica o vectorial propone candidatos; no sustituye identidad, autoridad ni evidencia.

**FR-RETRIEVAL-03.** En cada ampliación respetar permisos de agente, dominio, finalidad y sensibilidad. Encontrar una referencia no autoriza abrir el registro restringido.

**FR-RETRIEVAL-04.** Devolver contexto con procedencia, vigencia, correcciones e incertidumbre; distinguir observación, hecho reportado, patrón respaldado e hipótesis.

**FR-RETRIEVAL-05.** Definir condiciones verificables para profundizar o detenerse por suficiencia, irrelevancia, incertidumbre, costo o límite de acceso. Los umbrales concretos siguen sin aprobarse.

**FR-RETRIEVAL-06.** Cuando el historial no resuelva una referencia inequívocamente, declarar la ambigüedad y preguntar lo mínimo necesario. **Completar huecos es recuperar información, nunca inventarla.**

**FR-RETRIEVAL-07.** Exponer evidencia recuperada y lagunas significativas al agente consumidor dentro de su nivel autorizado; no filtrar existencia ni contenido sensible fuera de su alcance.

**FR-RETRIEVAL-08.** Evaluar con pruebas de precisión, cobertura, autorización, costo y fricción contextual; la mera existencia de un índice no demuestra cumplimiento.

### Pruebas mínimas de recuperación

| Escenario | Resultado exigido |
| --- | --- |
| «Aquella reparación» corresponde a dos eventos | Reconoce candidatos y pide contexto cuando sea necesario; no inventa |
| Un agente distinto retoma un proyecto con historial autorizado | Recupera contexto y decisión anterior sin reexplicación extensa |
| Una síntesis contradice un registro original | Mantiene evidencia y presenta discrepancia, no reescribe la fuente |
| Resultado vectorial restringido | No expone datos ni identidades a un agente sin permiso |
| Primer nivel suficiente | No abre por defecto registros profundos o sensibles |
| No hay información disponible/autorizada | Señala la limitación, sin completar con ficción |

## FR-GPS — Futuro módulo de tiempo y ubicación [DECIDED]

Reservar explícitamente en `ROADMAP.md`: GPS, jornadas, horas efectivas, esperas, pausas, desplazamientos, facturable/no facturable, vínculos con jobs. Exigir consentimiento, fines limitados, permisos, retención configurable, precisión apropiada, correcciones auditables. La mera presencia GPS no acredita trabajo facturable. No activar rastreo continuo por defecto ni implementar en tramos 1–3.

## Investigaciones y propuestas de diseño (no aprobadas como implementación)

- [PROPOSED] Codex diseñará estructuras, API, enums, políticas de autonomía y contratos formales.
- [PROPOSED] Codex propondrá plazos de detección, estrategia de revisión e invariantes de ingesta.
- [UNKNOWN] No se ha validado ninguna implementación real de estos comportamientos en Beta 4.

## VAL-01

Criterio transversal de aceptación. Aplicar también a automatizaciones, aprendizaje y recuperación.

1. Definir el fruto esperado, el caso elegible, la señal observable y el punto de comparación. Si la capacidad es nueva, identificar la necesidad real y dejar pendiente la comprobación hasta su primer uso autorizado.
2. En lectura, seguir fuente, admisión, procesamiento, resultado del productor, recuperación y efecto comprobable según corresponda. Registrar el primer desvío y las etapas sin visibilidad. Distinguir hecho, causa propuesta y evidencia que podría refutarla.
3. Aislar el fallo con el menor caso sintético suficiente. Verificar antes y después, reintento, aislamiento y regresiones exigidas. No copiar datos reales a pruebas ni simular actividad en producción.
4. Tras el despliegue autorizado, revisar la siguiente oportunidad real comparable. Registrar oportunidades elegibles, frutos observados, fallos y casos sin evidencia. Sin oportunidades no calcular tasa. Un caso acredita ese uso. Para afirmar continuidad exigir observaciones independientes en el periodo definido para el cambio.
5. Informar por separado estado técnico y funcional, evidencia faltante y siguiente comprobación. En Git solo criterios y evidencia técnica sin datos personales. Conservar trazas sensibles en el dominio autorizado.

Ejemplo de aprendizaje. Distinguir aviso, propuesta, admisión, recuperación y uso con efecto verificable. Un recibo de registro por sí solo no acredita que el agente aprovechó lo aprendido.

## Continuidad de Therapy · aceptación propuesta para T0-02

Casos sintéticos del [plan](THERAPY_CONTINUIDAD.md). Registrar evidencia por caso y repetir con una sesión limpia.

- TC01. Fuente inadmisible sin W6. Se conserva la captura y queda pendiente sin producir en Therapy.
- TC02. Original y recaptura autorizada, con dos reintentos. Una ocurrencia, una declaración vigente por contenido corregido, referencias trazables y ningún aumento de respaldo.
- TC03. Dos sucesos similares con referencias distintas. Se conservan separados. Una referencia ambigua no produce enlace automático.
- TC04. Fallo después del enlace y antes de la declaración. El reintento completa la declaración una vez. Un destino pendiente de otro dominio sigue pendiente.
- TC05. Corrección posterior. La lectura vigente refleja la corrección y permite reconstruir el antecedente. Ni Work ni Office reciben contenido restringido.
- TC06. Al llegar a T5, ejecutar la prueba integral del plan. Exigir cero preguntas sobre hechos inequívocos ya recuperados, cero correcciones omitidas y cero conclusiones sin fuente en ese fixture.
