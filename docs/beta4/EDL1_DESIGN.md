# EDL1 — Descubrimiento conversacional y persistencia del aprendizaje

**Estado:** [PROPOSED] Diseño para revisión, 2026-12-08 (America/Chicago). No es una migración ni autorización de ninguna regla concreta.  
**Base:** CORE v1.0, B4-D04/D05/D06, FR-AUT/CON/ING/ROUTE/RETRIEVAL, L1-01, AJ-01 (054), F4/F4.2 (056–058), W12 (059).  
**Tramo:** EDL1.1, contrato y diseño físico; EDL1.2–5 quedan por implementar. No tocar Beta 3 ni alojado en este tramo.

## 1. Objetivo y decisión de experiencia

EDL1 convierte la experiencia contextual de cualquier agente en aprendizaje durable compartido: el propietario no tiene que descubrir todos los patrones, diseñar instrucciones ni repetir lo que un agente anterior aprendió. No es un catálogo de frases preprogramadas, entrenamiento de pesos, ni un observador que vigile toda la vida del propietario.

El propietario acordó formalizar la conducta que emergió durante una reconciliación de horas: recuperar evidencia histórica, reconocer la fricción repetida y proponer una mejora reutilizable. El diseño conversacional se propone como revisión de L1-01: descubrir → proponer en la conversación → autorización explícita → regla temporal con aplicación silenciosa auditada → evaluación → regla permanente. Los detalles físicos requieren revisión. Los criterios iniciales de graduación y las dos vías de validación de §4 fueron aprobados por el propietario el 2026-12-09 CST para iniciar las pruebas; podrán ajustarse explícitamente a partir de evidencia del piloto.

La propuesta se presenta cuando es relevante, no como una tarea que el propietario deba buscar en otra bandeja. Una propuesta no respondida se conserva sin bloquear la ingesta ni reiterarse por defecto. FR-CON sigue aplicando para decisiones operativas realmente bloqueantes y confirmaciones durables; una oportunidad de mejora opcional no es una confirmación operativa.

Separaciones fundamentales:
- **Evidencia:** fuente original, acontecimiento observable/reportado, limitada por contexto y precisión.
- **Patrón:** regularidad candidata con evidencia a favor, en contra y alternativas. No es hecho canónico.
- **Regla:** interpretación, preferencia o procedimiento acotado y versionado, que puede estar autorizado para uso temporal o permanente.
- **Autoridad:** permiso explícito del propietario y condiciones vigentes del dominio; ninguna cantidad de observaciones extiende ese permiso.
- **Aplicación:** decisión concreta con resultado verificable, no una afirmación del agente. Corregir una inferencia no edita su fuente original.

## 2. Procedimiento en el turno (EDL1.2)

1. Capturar y procesar el evento conforme al dominio en el mismo turno; EDL no es precondición de ingesta. Usar R1 → dominio → contrato vigente; recuperar solo contexto pertinente.
2. El agente identifica una oportunidad de aprendizaje **al razonar**: corrección explícita, recurrencia, preguntas equivalentes, resolución mediante historia, preferencia expresada o procedimiento que reduce fricción. Puede surgir de una sola instrucción inequívoca; no hay número mínimo universal para descubrir. No inventar un patrón por coincidencia de texto.
3. Buscar candidatos y reglas vigentes del ámbito, contraejemplos y fuentes originales. Distinguir casos independientes, comprobar si ya existe una regla, si se contradice una política superior o si la tarea ya está resuelta por el contrato (p. ej. reportes directos W12). Un agente no necesita proponer otra regla para ejecutar algo ya autorizado.
4. Si es novedoso, útil y suficientemente concreto, registrar candidato y versión con evidencia, alcance, excepción, acción permitida sugerida y verificador. El servidor deduplica por significado **tipado**, no por redacción libre del modelo. Devolver el identificador, versión, estado y si procede mostrar la propuesta.
5. Presentar una frase en el mismo intercambio, al momento natural, después de la tarea urgente: «He notado X en este contexto. Propongo hacer Y, excepto Z, y comprobar R. ¿Lo probamos?». Confirmar que fue presentada en el canal (no afirmar que fue leída). No presentar propuestas duplicadas de dos agentes. Si nadie responde, queda almacenada como PROPOSED, no activa ni bloqueante; mostrarla otra vez solo ante nueva evidencia material, pregunta directa o revisión solicitada. Sin otra bandeja obligatoria.
6. Si el propietario acepta, captura literal de su respuesta y referencia al conjunto exacto que se le presentó (id, versión y hash); servidor consume autorización y activa TEMPORARY de manera idempotente. Un sí sobre una operación actual NO autoriza una regla para el futuro. Si no, registra REJECTED (o versión reformulada); si es ambiguo, no activa. Si la captura fue exitosa pero la activación falla, devuelve el incidente y conserva la decisión para reintentar con la fuente original; no avisar éxito.
7. Agentes siguientes consultan reglas activas ajustadas al dominio/ámbito en el mismo canal de recuperación que F4. El agente interpreta; el adaptador de dominio valida la acción y condiciones contra el estado canónico. No confiar en una regla cacheada; en cada ejecución revalidar versión, estado, permiso, conflictos y vigencia. Una aplicación fuera de alcance no suma evidencia y no genera acción.
8. La regla temporal se usa silenciosamente, sin una confirmación por aplicación, dentro de la autorización inicial. Registrar cada aplicación y su verificación; indicar al propietario solo excepciones, ambigüedad real o incidente. Un resumen bajo demanda/periodicidad ya autorizada permite inspección sin crear otro flujo obligatorio. Sin criterio de validación contextual definido para el dominio, la regla no puede graduarse automáticamente por esa vía; conserva la validación explícita manual.
9. El servidor evalúa graduación según §4. Corrección material suspende la regla, registra contraevidencia y vuelve a proponer si se necesita cambiarla. Revocar tiene efecto inmediato para toda ejecución futura, sin destruir historial.

## 3. Persistencia propuesta en Foundation

No mezclar reglas aprendidas con `foundation.owner_rule` (instrucciones expresas versionadas, presupuesto R1, modificables solo por el propietario). EDL guarda aprendizaje contextual; el dominio sigue siendo autoridad de hechos, horas, identidades e importes. La siguiente revisión física es [PROPOSED], no DDL, y conserva seis relaciones. Las capacidades y los criterios de §4 ya aprobados no cambian.

### 3.1 Identidad, definición, decisiones, experiencia y evaluación

| Relación | Campos esenciales propuestos | Invariantes |
|---|---|---|
| `foundation.learned_rule` | id UUID PK, domain FK→foundation.domain, rule_key, family, created_at | Identidad estable; UNIQUE(domain, rule_key). Clave normalizada por adaptador a partir de familia + operación + ámbito canónico + clase de patrón; no incluir texto generado ni agente. Distintos agentes convergen en la misma regla; una definición diferente para la misma clave requiere revisión/versionado, no reemplazo silencioso. |
| `foundation.learned_rule_version` | rule_id, version, description, trigger_spec, scope_spec, action_code, action_spec, exception_spec, verifier_code, graduation_spec, definition_hash, created_by_agent, created_at | PK(rule_id,version); definición inmutable. Specs tipadas y validadas por adaptador y esquema versionado, no SQL libre ni expresiones ejecutables de agente. Hash canónico servidor cubre definición, verificación y condiciones de graduación. Cambiar semántica, ámbito, acción, condiciones, verificador o criterio exige versión nueva y autorización nueva; no heredar contador ni permiso. |
| `foundation.learned_rule_transition` | id, rule_id, version, seq, from_state, to_state, reason_code, event_id FK nullable, agent_id, proposal_hash, presentation_ref, request_ref, effective_expires_at nullable, recorded_at | Historial append-only; secuencia monotónica por regla, idempotencia por solicitud; aprobación vinculada al evento exacto y hash, vencimiento inicial o prórroga documentados (no editar fecha histórica). Una sola versión activa. No confundir presentación, aprobación, graduación ni revocación. |
| `foundation.learned_application` | id, rule_id, version, source_event_id FK, independent_case_key, target_key, action_code, input_digest, authorization_transition_id FK, attempt_ref, adapter_receipt_ref nullable, agent_id, outcome, created_at | Registro append-only de intentos; resultado técnico APPLIED/NO_EFFECT/BLOCKED/INCIDENT. La identidad lógica del efecto es regla + versión + caso + objetivo + acción. Unique por intento; a lo sumo un APPLIED por efecto. Fallo previo no impide reintento legítimo; replay devuelve recibo existente, no cuenta como caso nuevo. El adaptador protege idempotencia canónica también entre versiones. |
| `foundation.learned_application_review` | id, application_id, rule_id, version, seq, outcome VERIFIED/INCONCLUSIVE/CONTRADICTED, method CONTEXTUAL/OWNER_EXPLICIT, verifier_code, review_basis_digest, reviewer_agent_id, reason_code, reason, resolves_review_id nullable, recorded_at | Revisión semántica append-only, distinta de ejecución. FK compuesta al APPLIED de la versión/caso evaluado; REVIEW no cambia el hecho original. Verificador tipado, referencia a fuentes y agente evaluador; dedup de misma base probatoria. Resolver una contradicción exige registrar resolución fundada de la revisión anterior, con evidencia y autoridad pertinente, no sobrescribirla; revisión posterior positiva no borra por sí sola evidencia material en contra. |
| `foundation.learned_evidence` | id, rule_id, version, review_id nullable, source_event_id FK→foundation.event, source_origin_key, source_domain, interpretation_ref opcional, evidence_role SUPPORT/CONTRADICT/CORRECTION, evidence_kind, independent_case_key, rationale, agent_id, recorded_at | Evidencia inmutable; si review_id es nulo, respalda/contradice descubrimiento; si existe, FK compuesta confirma que pertenece exactamente a revisión, aplicación y versión. Cada fila referencia una fuente, varias filas permiten triangulación y confirmaciones agrupadas sin repetir datos originales. El adaptador valida origen y relación canónica; no contar copias de una misma fuente ni UUID de agente como independencia. |

Usar PK/FK compuestas para asegurar coincidencia de regla, versión y caso (en las relaciones dependientes, incluir la clave de caso o comprobarla mediante el enlace canónico al APPLIED). El registro de aprobación y los recibos de dominio son referencias recuperables, no sustitutos de fuente. No duplicar raw_text, documentos, datos sensibles ni estados de otros dominios en Foundation.

### 3.2 Cómo se conservan varias fuentes de una misma revisión

Un caso lógico representa una sola aplicación independiente del procedimiento; puede tener varios intentos técnicos y una aplicación válida, y su aplicación puede recibir varias revisiones longitudinales. Una revisión puede relacionarse con varias fuentes: por ejemplo, un evento posterior de conversación y dos registros autorizados de diferentes dominios. La referencia a una fuente puede reutilizarse en otra revisión cuando corresponda sin duplicar el acontecimiento original. La aprobación manual de un conjunto explícito puede originar revisiones individuales con una misma fuente de aprobación: cada caso debe estar inequívocamente incluido en el conjunto, sin convertir esa respuesta en tres pruebas diferentes para un solo caso.

Los tipos de evidencia contextual son INCIDENTAL_CONFIRMATION, EVENT_CORROBORATION y CROSS_DOMAIN_CORROBORATION; la vía explícita usa OWNER_CONFIRMATION. Una fuente distingue acontecimiento de origen, dominio, referencia verificable y contexto. El review_basis_digest se deriva de la versión, aplicación, criterio y conjunto canónico ordenado de fuentes (no de la redacción libre). El servidor valida los enlaces, la pertenencia al caso, la posterioridad pertinente, la autorización, la procedencia y el criterio específico antes de aceptar una revisión. Si no puede establecer independencia, especificidad o relación, no cuenta como VERIFIED. Un agente puede aportar interpretación fundada, pero su afirmación aislada no constituye verificación.

La triangulación exige permisos sobre cada origen, y no transforma una copia de un registro o una derivación de la misma fuente en corroboración independiente. Si no existe identificador de procedencia canónico suficiente, conservar la incertidumbre sin contar la fuente como independiente. El dominio receptor no obtiene acceso al contenido sensible del otro por utilizar EDL.

### 3.3 Graduación, integridad y reconstrucción

Proyecciones descartables `learned_rule_current` y `learned_rule_progress`: estado, vencimiento y autorización vigentes derivados de transiciones; progreso derivado de casos distintos posteriores a la autorización, con APPLIED y al menos una revisión válida VERIFIED, sin contradicciones materiales no resueltas en la versión (tanto contraevidencia de descubrimiento como revisiones de aplicación). No guardar un contador como autoridad. Incidentes, NO_EFFECT, BLOCKED, aplicaciones sin revisión, ambigüedad y repeticiones no cuentan. Evidencia observada antes de autorizar sustenta la propuesta, no el progreso de graduación. La evaluación puede ocurrir tiempo después de la aplicación.

Ejemplo sintético: agente A aplica la versión 1 al caso C1; agente B recupera dos fuentes independientes para C1 y registra VERIFIED. C1 aporta 1/3, no 2/3. Un tercer agente reintenta el mismo efecto y recupera el recibo existente: sigue 1/3. Si un acontecimiento posterior contradice C1 materialmente, el caso deja de contar y la regla pasa a SUSPENDED en la misma operación de registro. Con C2 y C3 verificados pero C1 contradicho, no se gradúa. El historial de aplicación, revisión positiva y contradicción se conserva.

La aprobación, aplicación, registro de revisión material y graduación se serializan por identidad de regla con revalidación de versión, autoridad y vigencia; no se permite una ejecución bajo una versión revocada mientras se evalúa en paralelo. Efectos canónicos y recibos se registran atómicamente o mediante un recibo idempotente de la operación previa, nunca por una afirmación del agente. Revisiones y sus evidencias se registran en una transacción; una contradicción material y su suspensión también. Expiración bloquea ejecuciones nuevas aun si todavía no se ha materializado la transición de suspensión; no requiere observador continuo. No graduar a partir de evidencia que llega fuera del periodo autorizado sin la extensión correspondiente.

Índices candidatos: identidad de regla, versión/secuencia, aplicación/caso/resultado, origen de evidencia, revisión/aplicación y vigencia. Las restricciones, permisos, claves y firmas definitivas se decidirán en EDL1.2. No almacenar inferencias de personalidad en este catálogo operativo: la colaboración sobre hipótesis de Profile tendrá contrato propio; en el futuro puede referenciar aprendizaje autorizado sin duplicar o elevar hipótesis a reglas.

Ámbitos permitidos se validan con adaptador de dominio; no usar UUID polimórfico sin comprobación. Un ámbito general requiere autorización explícita, no producto de coincidencia estadística. Cuando hay información sensible, referencias y consultas de detalle permanecen en dominio pertinente; el índice global no incluye textos ni evidencias personales. RLS habilitada en tablas, revocar acceso directo de roles públicos/anon/authenticated/service_role según patrón Foundation; conector solo funciones de contrato. La llave identifica agente, no al propietario: para EDL1 el conector inyecta agent_id en mutaciones nuevas, no acepta identidad declarada por cliente. Ver §5 sobre la limitación de confianza.

Implementación propuesta de estados (transición serializada bajo lock por regla, versión vigente y secuencia esperada; dos autorizaciones simultáneas no crean dos reglas):

| Estado | Alcance |
|---|---|
| OBSERVED | Candidato respaldado por referencias; sin permiso de aplicación EDL. |
| PROPOSED | Presentación registrada, contenido exacto congelado; no equivale a autorización. |
| TEMPORARY | Aprobación explícita de esa versión; uso bajo límites probatorios/operativos. |
| PERMANENT | Graduada por criterios aprobados; mismo alcance/autorización, no amplía permisos. |
| SUSPENDED | Corrección, contradicción material o expiración de prueba; no aplica hasta resolución. |
| REJECTED | Propietario no acepta; sin efecto; no volver a presentar salvo cambio material o petición. |
| RETIRED | Revocada o reemplazada; terminal para esa versión. |

OBSERVED→PROPOSED→TEMPORARY→PERMANENT; PROPOSED→REJECTED; TEMPORARY/PERMANENT→SUSPENDED por evidencia material; cualquier versión autorizada→RETIRED por revocación. Reanudación requiere evaluación y aprobación si cambia definición o se cuestiona su autorización. Un cambio de versión mantiene trazabilidad y deja a la anterior sin efecto; no permitir que dos versiones activas compitan. No hay retroactividad automática al consolidar o retirar.

## 4. Evaluación y límites (EDL1.3–4)

**[DECIDED — OWNER, 2026-12-09 CST] Criterios iniciales aprobados para pruebas, revisables a partir de resultados:** 3 casos independientes posteriores a autorización, cada uno aplicado y validado mediante una de las dos vías definidas abajo, cero contradicciones materiales no resueltas, autorización vigente. Periodo de prueba de hasta 30 días, extensible por autorización; si no hay casos suficientes, suspender al expirar, no graduar por antigüedad. Aplicaciones sin validación suficiente permanecen inconclusas. Una modificación posterior de los criterios requiere decisión explícita y versión trazable; la aprobación de estos valores iniciales no autoriza una regla concreta, implementación SQL ni despliegue. Las revisiones agrupadas explícitas del propietario pueden verificar varios casos; silencio, ausencia de quejas, duplicados o autoevaluación de un modelo no son validación.

**[DECIDED — OWNER, 2026-12-09 CST] Dos vías de validación del aprendizaje:**
- **Contextual, preferente:** un acontecimiento posterior aporta evidencia independiente que confirma la interpretación o la utilidad del procedimiento aplicado. No basta otra interpretación del mismo evento, el acuerdo entre agentes sin una fuente nueva ni la falta de correcciones. La evidencia debe vincularse al caso y a la versión exacta de la regla; si es ambigua, queda INCONCLUSIVE.
- **Explícita, manual/fallback:** el propietario confirma inequívocamente el resultado de una aplicación o un conjunto identificado de aplicaciones; puede verificar casos cuando la evidencia contextual no existe, no es concluyente o se desea revisión manual. No exigir confirmación rutinaria adicional si ya existe evidencia contextual suficiente.

**[DECIDED — OWNER, 2026-12-09 CST] Fuentes admitidas para validación contextual:**
- **Confirmación incidental:** información posterior aportada espontáneamente por el propietario que confirma específicamente la interpretación anterior, sin solicitud de validación.
- **Corroboración por acontecimientos:** un acontecimiento posterior e independiente aporta evidencia del resultado esperado de la aplicación; mera compatibilidad sin valor probatorio no basta.
- **Triangulación multidominio:** registros autorizados de dominios distintos con relación canónica inequívoca aportan evidencia complementaria. No contar copias de una misma fuente como independientes ni ampliar acceso/autoridad por triangulación.

Contrato común: evidencia independiente de la inferencia, confirmación específica de lo evaluado, procedencia recuperable, asociación al caso y versión exacta, sin contradicción material no resuelta. Un mismo caso puede reunir varias fuentes, pero cuenta una sola vez. Resultados semánticos: VERIFIED (evidencia suficiente), INCONCLUSIVE (insuficiente o ambigua), CONTRADICTED (evidencia en contra material; suspender y revisar). No usar puntuaciones ni porcentajes de confianza en el piloto. Una contradicción no es necesariamente una corrección explícita del propietario; conservar tipo y fuente de evidencia.


**No es una tercera vía:** el recibo del adaptador y la comprobación de estado canónico acreditan ejecución técnica (APPLIED), no necesariamente que la interpretación o la regla sean correctas (VERIFIED). La base conserva fuentes, aplica criterios y controla autorización; no determina por sí sola la verdad semántica. El diseño del criterio de evidencia por tipo de regla y su evaluación trazable queda por especificar; no ampliar autoridad a agentes ni permitir que una autoevaluación sin fuente válida gradúe casos.

Reglas aprendidas pueden representar preferencias, semántica de expresiones, estructuras, ruteo contextual y procedimiento; **no todo tipo de aprendizaje es acción ejecutable**. Lista cerrada de acciones graduables por adaptador: clasificación reversible, resolución contextual inequívoca, preferencia de presentación y optimización de preguntas. Creación de identidad física solo con evidencia/candados AJ-01 y alcance autorizado; una estructura de nombres no prueba existencia física. La primera implementación debe habilitar solo un procedimiento sin nueva mutación sensible (agrupar preguntas elegibles), no todos los adaptadores a la vez.

No graduables: montos, cargos, facturas, pagos, envíos a terceros, borrados, cambios a owner_rule, ampliaciones de autoridad, conversiones de una predicción a hecho confirmado sin evidencia, conclusiones sensibles de Health/Therapy. El dominio puede endurecer o denegar una operación; EDL nunca lo relaja automáticamente. Mantener restricciones literalmente en el servidor, incluyendo que ETA no es llegada efectiva bajo W12. ETA puede ser candidato operativo estimado, no una hora contada por EDL. Una eventual política para estimaciones contará como cambio explícito del contrato de Work, fuera de este tramo.

Un contraejemplo material suspende incluso una regla permanente; si los agentes discrepan en reglas aplicables de igual ámbito, no elegir por más frecuencia ni aplicar ambas. Registrar conflicto y pedir aclaración únicamente si bloquea o cuando se proponga resolverlo. Correcciones del dato canónico siguen las rutinas ya existentes del dominio, no un rollback genérico. La graduación no cambia la autoridad inicial ni ejecuta acciones retrospectivas.

## 5. API/contrato propuestos (F4)

Mantener un solo conector, `foundation.learning` como nueva capability registrada y lectura selectiva desde el dominio pertinente. Especificaciones lógicas (firmas definitivas en tramo SQL):

| Operación | Entrada | Salida |
|---|---|---|
| find_learning | dominio + señal/clave de contexto normalizada, límite | candidatos compatibles, versión/estado, resumen mínimo, conflictos; no evidencias sensibles en R1 |
| observe_learning | candidato tipado + source_event_refs, submission_ref | OBSERVED/EXISTING/CONFLICT, rule_id, versión, hash; mismo caso no se multiplica |
| present_learning | rule_id/version/hash, presentation_ref | PROPOSED/ALREADY_PRESENTED; momento, canal, entrega; no evidencia de lectura |
| decide_learning | owner_confirmation_event_id | TEMPORARY/REJECTED/PENDING/ERROR; exige coincidencia de id, versión y hash en raw_payload y texto no vacío, no autosolicitar autorización |
| evaluate_learning | rule_id/version + source_event_id + objetivo tipado | ELIGIBLE/BLOCKED/CONFLICT/EXPIRED; nunca una licencia reusable para mutar fuera de transacción |
| apply_learning | adaptador interno, evento, versión, caso/objetivo tipados y precondiciones | recibo de dominio + application_id, estado técnico; reintento idempotente |
| review_learning | application_id, método, referencias a fuentes, criterio específico y decisión explícita cuando aplique | review_id, resultado semántico y progreso; no aceptar VERIFIED por afirmación aislada |
| inspect_learning | rule_id o dominio | detalle de procedencia, aplicaciones, excepciones y progresión |
| correct/revoke_learning | regla y fuente de corrección/decisión | SUSPENDED/RETIRED, sin acción futura; recibo |

Payload de aprobación específico, ejemplo sintético: `{"synthetic":true,"learning_decision":{"rule_id":"<uuid>","version":1,"definition_hash":"<hash>","answer":"YES"}}`. Conservar texto literal del propietario en el evento. Para real usar piloto admitido según contrato. Consumir autorización con idempotencia y posibilidad de reintento de la misma fuente. Una regla aprobada por el propietario requiere la aprobación explícita que cubre exactamente el ámbito y acción; no reciclar un «sí» de otra pregunta (incluida confirmación de una marca).

**Límite real de confianza del sistema actual:** la llave de agente autentica el cliente, y los eventos owner_confirmation son declaraciones del agente acerca del texto que recibió, no firma criptográfica del propietario. `require_owner_event` existente no prueba contenido humano por sí solo. EDL debe validar versión/hash/alcance y captura literal, garantizar que no basta una nota interpretativa de otro agente, registrar capturador y evidencias; no prometer protección frente a un agente autorizado malicioso sin un canal separado de aprobación verificable. No ampliar permisos de la llave ni tocar owner_rule.

## 6. Caso de referencia y pruebas de aceptación (EDL1.5)

[VERIFIED — uso real de W12, 2026-12-08 CST; no EDL1] Una bandeja de 10 marcas pendientes se redujo a cero. Dos se procesaron usando un registro histórico que incluía una cita atribuida al propietario y una nota del agente que asociaba el sentido a la visita; ocho se confirmaron mediante una sola respuesta conversacional, aplicada en ocho decisiones individuales W12. Todas devolvieron CONFIRMED y una consulta posterior de work.time_mark_inbox devolvió [].

Distinción: la cita histórica por sí sola no especificaba los identificadores u horas; la atribución del alcance dependía del registro del agente anterior. No usar esto como prueba de que un procedimiento automático puede reconstruir autorizaciones a partir de notas de agente, ni como evidencia de graduación. El efecto de base fue verificado, no la exactitud independiente de cada hora ni una nueva captura desde Claude. No cambiar marcas existentes en este tramo. No incluir IDs, horarios ni textos de producción en Git.

Primer candidato de aprendizaje (no activado): **agrupar preguntas de confirmación de marcas pendientes** que el propietario pueda comprender juntas, mostrando todas las fechas, ubicaciones y horas; separar casos ambiguos; respuesta debe referirse inequívocamente al conjunto mostrado. Una respuesta no contesta casos no presentados ni autoriza futuras horas. El adaptador conserva un manifiesto de items/versiones del conjunto y lo enlaza a la respuesta explícita; utiliza W12 por marca y reporta resultado individual, reanudable sin duplicados. Sin una respuesta clara solo reduce fricción de presentación, no confirma datos. El piloto debe enseñar el procedimiento compartido, no cambiar W12 ni facturar. Para comprobar ejecución técnica, comparar manifiesto vs decisiones y bandeja. Para validar aprendizaje, usar constatación explícita del propietario por lote o evidencia contextual posterior pertinente según §4; no medir por número de marcas procesadas sino por lotes realmente independientes.

Pruebas sintéticas, a implementar antes de despliegue:

- **EDL-A01 descubrimiento:** un agente identifica patrón durante turno, recupera fuente y contraevidencia, registra OBSERVED, presenta propuesta. Sin respuesta, captura principal sigue y no hay efecto EDL.
- **A02 continuidad:** segunda llave encuentra la misma regla/caso; no duplica propuesta ni contador; no puede aprobarse a sí misma con mero evento de interpretación.
- **A03 alcance:** respuesta ligada a versión/hash activa TEMPORARY una sola vez; respuesta ambigua, identificador desconocido, hash obsoleto o respuesta de otro asunto no activa; dos llamadas simultáneas no duplican.
- **A04 aplicación:** regla temporal aprobada permite el procedimiento en contexto; el conector inyecta agente; registrar recibo real del adaptador y no declarar APPLIED si falla; replay no repite efecto; fuente sintética no puede operar sobre evidencia piloto.
- **A05 graduación:** tres aplicaciones distintas validadas por contexto independiente o constatación explícita del propietario → PERMANENT; recibo técnico por sí solo, tres interpretaciones de la misma aplicación, copias multidominio de la misma fuente, silencio, incidente o revisión inconclusa no cuentan; verificar confirmación incidental, corroboración y triangulación con procedencia; una contradicción suspende y bloquea aplicación; versión nueva no hereda permiso.
- **A05b persistencia:** una revisión con varias fuentes de dominios autorizados cuenta un caso; una aprobación agrupada verifica sólo aplicaciones explícitamente incluidas; duplicados de origen no incrementan progreso; intento INCIDENT permite reintentar sin duplicar APPLIED; contradicción y suspensión atómicas, revisión positiva posterior no borra oposición material; vencimiento bloquea sin proceso nocturno.
- **A06 límites:** intento de ETA→hora contada, creación sin sitio inequívoco, factura, envío, borrado, expansión del ámbito o cambio owner_rule → bloqueado aun con regla permanente; W12 sigue funcionando sin EDL.
- **A07 corrección/revocación:** corrección posterior suspende y excluye caso, transición histórica preservada; revocación bloquea inmediatamente aplicación desde otra llave con caché; no borrar ni mutar hechos previos arbitrariamente.
- **A08 conversación real simulada:** distintas llaves presentan y consumen una propuesta; lotes con una respuesta inequívoca, parcial, negada o no respondida; solo los items aceptados cambian, error por item visible, bandeja verificada; sin datos reales en CI.
- **A09 privacidad:** index global no carga textos sensibles; recuperar solo dominio pertinente; cero acceso directo a nuevas tablas desde roles públicos; no secrets/dumps/PII en fixtures.
- **A10 operación:** no nuevas bandejas obligatorias ni procesos nocturnos; propuestas no respondidas distinguibles de incidentes; no re-presentación automática infinita; caso expirado/suspendido visible al buscar.

Medir piloto: confirmaciones repetidas evitadas por caso, propuestas presentadas/aceptadas, aplicaciones verificadas vs inconclusas/corregidas, duplicados evitados y errores de aplicación. No optimizar por cantidad de propuestas ni por tasa bruta de aceptación.

## 7. Secuencia de entrega

1. **EDL1.1 (este documento):** revisar modelo, transición, autoridad, regla inicial y mecanismo de verificación; criterios iniciales, vías de validación y contrato común de evidencia aprobados el 2026-12-09; modelo de seis relaciones revisado en §3 como propuesta; falta revisión del propietario y concretar criterios del primer adaptador. Conformidad con CORE/FR; documentar revisión de L1-01. Sin SQL ni datos de producción.
2. **EDL1.2:** migración canónica para persistencia + registro/dedup/presentación/decisión con contrato F4 e inyección server-side de agente; pruebas antes/después y regresión W12. Aún sin ejecutar operaciones aprendidas.
3. **EDL1.3:** primer adaptador de procedimiento (agrupar preguntas, no confirmar sin respuesta) y recibos/idempotencia; sin ejecutar acciones genéricas.
4. **EDL1.4:** verificación, graduación y suspensión/revocación; pruebas negativas, métricas y resumen bajo demanda.
5. **EDL1.5:** piloto de conversación real con ChatGPT y Claude y reconciliar evidencia. Nuevos adaptadores/risks se diseñan y prueban en tramos separados.

Para cada fase de SQL: rama por tramo, pruebas sintéticas cadena limpia y staged, CI + revisión, autorización para merge/aplicación, PAR-01 antes/después y prueba alojada con reversión sin residuos. No aprobar la fase siguiente por haber documentado esta.  
**NO VERIFICADO:** DDL, firmas, rendimiento, integración conector, adaptación de agente, condiciones de graduación y comportamiento multiagente EDL1 aún no implementados.
