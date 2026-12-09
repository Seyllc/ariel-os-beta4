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

No mezclar reglas aprendidas con `foundation.owner_rule` (instrucciones expresas versionadas, presupuesto R1, modificables solo por el propietario). EDL guarda aprendizaje contextual; el dominio sigue siendo autoridad de hechos, horas, identidades e importes. La siguiente es una propuesta de modelo relacional, no DDL ejecutado. Nombres sujetos a revisión de implementación.

| Relación | Campos esenciales propuestos | Invariantes |
|---|---|---|
| `foundation.learned_rule` | id UUID PK, domain FK→foundation.domain, rule_key, family, created_at | Identidad estable; UNIQUE(domain, rule_key). Clave normalizada por adaptador a partir de familia + operación + ámbito canónico + clase de patrón; no incluir texto generado ni agente. Distintos agentes convergen en misma regla. |
| `foundation.learned_rule_version` | rule_id, version, description, trigger_spec JSONB, scope_spec JSONB, action_code, action_spec JSONB, exception_spec JSONB, verifier_code, graduation_spec JSONB, definition_hash, created_by_agent, created_at | PK(rule_id,version); definición inmutable. Specs validadas por adaptador y esquema versionado, no SQL libre, no expresiones ejecutables de agente. Hash canónico servidor cubre definición y condiciones. Cambiar ámbito, acción, condiciones, verificador o criterio exige versión nueva y autorización nueva; no heredar contador ni permiso. |
| `foundation.learned_evidence` | id, rule_id, version, source_event_id FK→foundation.event, interpretation_ref cuando exista, evidence_role SUPPORT/CONTRADICT/CORRECTION, independent_case_key, rationale, agent_id, recorded_at | Evidencia inmutable, referencias no copias del raw_text; mismo evento/rol/versión no duplica; una visita o hecho canónico independiente cuenta una vez aun con dos llaves y dos capturas. Clave de caso proviene de adaptador canónico, no de un UUID arbitrario. No mezclar piloto/sintético ni dominios no autorizados. |
| `foundation.learned_rule_transition` | id, rule_id, version, seq, from_state, to_state, reason_code, event_id nullable FK→foundation.event, agent_id, proposal_hash, presentation_ref, request_ref, recorded_at | Historial append-only; PK/UNIQUE por secuencia y refs; estado actual derivado de última transición y una sola versión activa por regla. Aprobación ligada al evento exacto de propietario y hash; transición no autoriza por sí misma si dominio lo prohíbe. |
| `foundation.learned_application` | id, rule_id, version, source_event_id FK, independent_case_key, target_key, action_code, input_digest, authorization_transition_id FK, adapter_receipt_ref, agent_id, outcome, created_at | UNIQUE(rule_id,version,independent_case_key,target_key,action_code) para efecto; no duplicar acción canónica por replay o 2 agentes. Outcome APPLIED, NO_EFFECT, BLOCKED, INCIDENT según recibo. Registrar mutación y recibo en transacción del adaptador o enlazar recibo idempotente ya aplicado; nunca registrar APPLIED por texto del agente. |
| `foundation.learned_application_review` | id, application_id FK, outcome VERIFIED/CONTRADICTED/INCONCLUSIVE, verification_source_event_id nullable FK, receipt_ref, verifier_code, reason, recorded_at | Inmutable; no verificación automática de un efecto solo porque se escribió. Contradicción material o corrección posterior invalida evidencia contable; vista calcula último resultado válido. Conservar procedencia y distinguir corrección explícita de contraevidencia contextual. Cada prueba de verificación debe vincular fuente independiente o constatación del propietario. |

Usar PK/FK compuestas para que ninguna evidencia, aprobación o aplicación apunte a una versión equivocada. Índices por dominio/clave, versión/estado, fuente y caso. Proyecciones `learned_rule_current` y `learned_rule_progress` reconstruibles: no contadores como autoridad, contar casos distintos en aplicaciones APPLIED + verificadas; un incidente no cuenta ni se considera rechazo.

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
| apply/record_verified | adaptador interno, evento, versión, identidad y precondiciones | recibo de dominio + application_id/review, estado; no permitir que el agente declare VERIFIED por sí solo |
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
- **A06 límites:** intento de ETA→hora contada, creación sin sitio inequívoco, factura, envío, borrado, expansión del ámbito o cambio owner_rule → bloqueado aun con regla permanente; W12 sigue funcionando sin EDL.
- **A07 corrección/revocación:** corrección posterior suspende y excluye caso, transición histórica preservada; revocación bloquea inmediatamente aplicación desde otra llave con caché; no borrar ni mutar hechos previos arbitrariamente.
- **A08 conversación real simulada:** distintas llaves presentan y consumen una propuesta; lotes con una respuesta inequívoca, parcial, negada o no respondida; solo los items aceptados cambian, error por item visible, bandeja verificada; sin datos reales en CI.
- **A09 privacidad:** index global no carga textos sensibles; recuperar solo dominio pertinente; cero acceso directo a nuevas tablas desde roles públicos; no secrets/dumps/PII en fixtures.
- **A10 operación:** no nuevas bandejas obligatorias ni procesos nocturnos; propuestas no respondidas distinguibles de incidentes; no re-presentación automática infinita; caso expirado/suspendido visible al buscar.

Medir piloto: confirmaciones repetidas evitadas por caso, propuestas presentadas/aceptadas, aplicaciones verificadas vs inconclusas/corregidas, duplicados evitados y errores de aplicación. No optimizar por cantidad de propuestas ni por tasa bruta de aceptación.

## 7. Secuencia de entrega

1. **EDL1.1 (este documento):** revisar modelo, transición, autoridad, regla inicial y mecanismo de verificación; criterios iniciales, vías de validación y contrato común de evidencia aprobados el 2026-12-09; falta especificar criterios concretos por tipo de regla/adaptador. Conformidad con CORE/FR; documentar revisión de L1-01. Sin SQL ni datos de producción.
2. **EDL1.2:** migración canónica para persistencia + registro/dedup/presentación/decisión con contrato F4 e inyección server-side de agente; pruebas antes/después y regresión W12. Aún sin ejecutar operaciones aprendidas.
3. **EDL1.3:** primer adaptador de procedimiento (agrupar preguntas, no confirmar sin respuesta) y recibos/idempotencia; sin ejecutar acciones genéricas.
4. **EDL1.4:** verificación, graduación y suspensión/revocación; pruebas negativas, métricas y resumen bajo demanda.
5. **EDL1.5:** piloto de conversación real con ChatGPT y Claude y reconciliar evidencia. Nuevos adaptadores/risks se diseñan y prueban en tramos separados.

Para cada fase de SQL: rama por tramo, pruebas sintéticas cadena limpia y staged, CI + revisión, autorización para merge/aplicación, PAR-01 antes/después y prueba alojada con reversión sin residuos. No aprobar la fase siguiente por haber documentado esta.  
**NO VERIFICADO:** DDL, firmas, rendimiento, integración conector, adaptación de agente, condiciones de graduación y comportamiento multiagente EDL1 aún no implementados.
