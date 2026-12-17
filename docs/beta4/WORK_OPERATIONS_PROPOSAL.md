# Work: interfaz operativa y corrección — propuesta

**Estado: [PROPOSED]** — investigación y diseño, en revisión cruzada en el issue #144. No es una decisión adoptada ni autoriza implementación, migraciones ni cambios de contratos.
**Autor:** Claude (Opus 5.5), 2026-12-17 CST. **Base revisada:** `main` `e0e9c84`, migración canónica 073.
**Versiones:** v1 es el documento entregado al propietario el 2026-12-17 (copiado aquí sin cambios de fondo; con la cifra de trabajos sin compañía y las interpretaciones de solo resumen ya matizadas). v1.1, al final, recoge la revisión cruzada de GPT y la autocorrección de Claude. Línea base medida: [WORK_FIDELITY_BASELINE](WORK_FIDELITY_BASELINE.md).

---

## v1 — Propuesta (2026-12-17)

### Resumen

La hipótesis es correcta solo en parte. A Beta 4 le faltan operaciones de corrección que un agente pueda usar, pero la mayor pérdida de mutaciones ocurre antes: cuando el agente decide que un turno de la conversación «no cambia nada» y lo cierra como contexto.

La recomendación es conservar Foundation, la captura y las tablas append-only, y añadir dentro de Work una capa delgada de **operaciones semánticas** con nombre propio. Esa capa separa la evidencia (eventos) de la mutación (operación) y corrige mediante **sustitución**, nunca sobrescribiendo. Antes de eso conviene un paso sin arquitectura nueva: arreglar tres contratos y escribir una regla de qué cuenta como registrable en Work.

El problema se reparte en tres lugares:

1. **Qué se registra.** El contrato no dice que la investigación (consultas técnicas, recursos que faltan, hipótesis, cambios de plan) es contenido de Work. Los agentes la cierran como contexto porque «no hubo ejecución ni cambio operativo».
2. **Unidad de mutación.** Hoy una mutación solo existe como interpretación de un evento concreto, y un evento terminado no acepta contenido nuevo. Una reparación de veinte turnos no cabe bien en ese molde.
3. **Corrección.** Los mecanismos existen (`claim_review`, revisiones antes de DONE, actualización de hipótesis), pero no aparecen en los contratos, no cubren atribuciones equivocadas y no permiten retirar un hecho o un pendiente. En producción, `claim_review` tiene cero usos.

**Alcance y método.** Investigación y diseño solamente. Leí CORE, AGENTS, DECISIONS, HANDOFF, WORK\_V1, CONNECTOR, FUNCTIONAL\_REQUIREMENTS y el SQL de Work en `main` (`e0e9c84`). Consulté en vivo los contratos de Work por el conector y medí la base alojada de Beta 4 con consultas de solo lectura. Revisé el contrato y el esquema de Work de Beta 3, también en solo lectura. No escribí nada en ninguna base, rama ni contrato. Las cifras son del 2026-12-17; el registro de llamadas del conector empieza el 2026-12-05.

### Beta 3 frente a Beta 4

Beta 3 daba libertad porque el agente escribía directamente sobre filas mutables; pagaba esa libertad perdiendo el valor anterior. Beta 4 conserva todo, pero solo deja mutar a través de la interpretación de un evento.

| Aspecto | Beta 3 | Beta 4 |
| --- | --- | --- |
| Estado de un trabajo | Fila mutable `work.jobs` con texto libre: diagnóstico, alcance, trabajo hecho, siguiente acción, horas y monto | Proyección de filas append-only: `job_state`, `claim`, `pending`, `visit_state`, `time_mark` |
| Cómo escribe el agente | `ariel_os_work_write` con verbos: `create_job`, `change_job`, `create_task`, `change_task`, `upsert_client`, `upsert_property`, `record_activity` | `capture_event_internal` y después `submit_interpretation` con un sobre JSON (`job`, `visit`, `items`, `time_marks`, `resolved_pending_ids`, `hypothesis_updates`) |
| Ciclo de vida | Verbos fijos: `activate_job`, `block_job`, `complete_work`, `start_billing`, `invoice_sent`, `payment_received`, `close_job`, `reopen_job` | Estado en el sobre `job.state` (OPEN, SCHEDULED, IN\_PROGRESS, WAITING, DONE, CANCELLED); reabrir exige otro evento |
| Corregir | Sobrescribir con `change_job`; inmediato y sin requisitos | Revisión nueva mientras el evento no está DONE; después, `claim_review` (no documentado en el contrato) |
| Historia | Bitácora `work.activities` (452 filas) y `work.access_audit` (94); el valor anterior del campo se pierde | Completa e inmutable; `history`, `claim_state_at` y `job_timeline` reconstruyen cualquier fecha |
| Unidad de escritura | Una operación sobre un objeto | Un sobre por evento; un evento DONE rechaza contenido nuevo (055) |
| Ingesta | Cola aparte: Work 252 procesados y 5 en `needs_interpretation` | Cada captura termina APPLIED, en espera visible o cerrada como contexto (E1, EU1) |
| Hipótesis y pendientes | Texto en la fila y tareas | Tipados: OBSERVATION / HYPOTHESIS / ACTION y VERIFY / DECISION / RESOURCE |
| Riesgo principal | Estado correcto hoy sin poder explicar cómo se llegó | Historia correcta con estado actual atrasado o difícil de corregir |

Lo que conviene recuperar de Beta 3 no es la fila mutable sino **la forma de su interfaz**: verbos con nombre que expresan la intención («reabre», «cambia», «bloquea») y actúan sobre un objeto, separados de la bitácora de lo ocurrido. Beta 4 fusionó las dos cosas: la bitácora (el evento) es también el único vehículo de la mutación.

### Restricciones: cuáles proteger y cuáles aflojar

La regla para separarlas: una restricción es necesaria si protege la evidencia, la procedencia o la validez determinista; genera fricción injustificada si solo protege la forma en que hoy se implementó la mutación.

**Necesarias (se conservan):**

| Restricción | Qué protege |
| --- | --- |
| El evento y su `raw_text` no se editan ni se borran | La fuente original, base de toda reconstrucción |
| Tablas canónicas append-only, con triggers que niegan UPDATE y DELETE | Que cualquier estado pasado se pueda explicar |
| Idempotencia por `(agente, source_kind, source_ref)` y por `submission_ref` | Que un reintento no duplique |
| Una hipótesis nunca se presenta como hecho | Humildad epistémica (CORE §4.3) |
| No inventar sitio, unidad ni equipo; ambigüedad real va a la bandeja | Identidad correcta (FR-ID, AJ-01) |
| Traslapes y ventanas los decide la base, no el modelo | Validez determinista de visitas (W4) |
| Solo horas STATED, reporte directo autorizado o confirmadas | Facturación correcta (W5, W12) |
| Fallo técnico es INCIDENT, nunca REJECTED | Ingesta confiable (FR-ING-04) |
| Work no factura ni acredita pagos | Autoridad de dominio (Office, Finance) |
| Verbos tipados validados en el servidor, sin planes arbitrarios del cliente | FR-ING-05; también aplica a la propuesta |

**Fricción injustificada (se cambian):**

| Restricción actual | Efecto observado | Cambio propuesto |
| --- | --- | --- |
| Un sobre por evento y rechazo de contenido nuevo en un evento DONE | Las conversaciones largas se consolidan en un evento «ancla» y el resto se cierra como contexto | Una operación puede citar varios eventos, incluidos los DONE |
| `claim_review` exige un hecho nuevo del mismo sitio, unidad y equipo, y solo sobre un hecho raíz | No sirve para corregir una unidad o sitio equivocado | Sustitución con acción REATTRIBUTE |
| `claim_review` no aparece en el contrato `work.facts`; solo se descubre por la pista de un error, cuyo mensaje dice «synthetic» aunque ya acepta el piloto W6 | Cero usos en producción | Documentarlo ya; después absorberlo en la sustitución |
| Clave, sitio, unidad, compañía y título del trabajo son inmutables y no hay sustitución | 9 trabajos sin compañía aunque su sitio ya la tiene; dos tickets quedaron como `buildium` para siempre (W11-01) | Alias de clave y enmiendas del trabajo |
| Cerrar un pendiente exige otro evento con el mismo sitio, unidad y equipo exactos | Dos cierres fallidos registrados; pendientes que no se pueden cancelar por irrelevantes | Cierre a nivel de trabajo y verbo para cancelar |
| No existe retirar un hecho («eso no pasó», «lo dicté mal») | Las correcciones quedan como notas CONTEXT\_ONLY | Sustitución con acción RETRACT |
| Contrato `work.jobs` sin firmas y con ejemplo `"system":"buildium"` contra la regla del propietario | 13 de 22 llamadas a `work.find_job` fallan con 42883 | Firmas exactas y ejemplo `clearriver` |
| Bajo EU1, el primer uso no-Work cierra un evento sin dominios declarados | Riesgo aceptado: la parte de Work se pierde en silencio | Que la operación de Work pueda citar ese evento aunque ya esté DONE |

### Interpretación y mutación: dónde se pierde el estado

En Beta 4, interpretar y mutar son el mismo acto: trabajos, hechos, pendientes y visitas solo cambian mediante una revisión de interpretación ligada a un evento (las decisiones de horas y los recibos de calendario son la excepción). Por eso, cuando el agente no interpreta un turno, ese turno no muta nada, y cuando interpreta mal, corregir exige otro evento y un mecanismo que el contrato no menciona.

**Mediciones en la base alojada (solo lectura, 2026-12-17):**

| Medida | Valor | Qué indica |
| --- | --- | --- |
| Eventos reales (piloto W6) | 777, de ellos 28 en WAITING\_INTERPRETATION | La captura funciona |
| Eventos cerrados como contexto (CONTEXT\_ONLY) | 135; 28 declaraban el dominio `work` | Turnos de Work que no mutaron nada |
| Interpretaciones de Work con solo `summary` | 27, todas DONE con NO\_DOMAIN\_EFFECT y todas del 2026-12-05 (cierre de AJ-01); antecedente, no tendencia | Patrón de evento «ancla»: 16 turnos de una reparación de AC resumidos en una sola interpretación |
| Ítems por interpretación con ítems | 1.58 de promedio | Poca granularidad por turno |
| `close_as_context` frente a `submit_interpretation` desde el 2026-12-05 | ChatGPT 81 frente a 21; Claude 46 frente a 167 | El umbral de clasificación es el problema principal en ChatGPT |
| `claim_review` | 0 usos en 299 hechos | Corrección existente pero invisible |
| Pendientes abiertos | 54; 27 en trabajos cuyo último estado es DONE y 18 sin trabajo | El estado operativo se atrasa respecto a la conversación |
| Hipótesis | 7 registradas, 6 siguen abiertas, 2 evaluaciones en total | Las hipótesis casi nunca se mueven |
| Trabajos sin compañía | 22 de 31; en 9 el sitio ya tiene una compañía que lo administra | Clave y atributos del trabajo no se pueden enmendar |
| Errores del conector | `find_job` 13 de 22 (42883); `submit_interpretation` 28 de 188 (27 con 22023) | Contratos sin firmas y sobres rechazados |

**Hallazgos:**

1. **El umbral de «registrable» está mal puesto.** Las notas de cierre lo dicen con claridad: «no reporta ejecución», «sin compra ni cambio operativo», «no hay reparación ni decisión nueva». Una investigación de puerta de garaje en varios días (si hace falta ayudante, qué barras de tensión conseguir, que no se encontraron, dónde va un rodillo) quedó entera como contexto. En el vocabulario de Work eso era una decisión, un pendiente RESOURCE abierto y luego actualizado, y observaciones.
2. **La mutación está atada al evento.** Como un evento DONE no acepta contenido nuevo (055), el agente consolida la conversación en un evento y cierra los demás. El resultado depende de que esa única interpretación recoja todo, y lo que surge después necesita otra captura con otro sobre.
3. **Las correcciones no tienen superficie.** Una corrección de dictado (un nombre de calle mal transcrito, un «no es de él» que en realidad era «no, es de él») se resolvió con notas y registros nuevos, no corrigiendo lo aplicado. `claim_review` exige el mismo sitio, así que no sirve para esos casos.
4. **APPLIED es honesto, pero mide otra cosa.** El recibo acredita que el sobre se aplicó completo (o NO\_DOMAIN\_EFFECT si no traía nada). No puede decir si el sobre recogió todo lo relevante de la conversación. Eso no se arregla en el recibo sino haciendo visible qué turnos no citó ninguna mutación.
5. **EU1 puede tragarse la parte de Work.** 10 eventos cerrados por uso en otro dominio mencionan una calle registrada y no tienen interpretación de Work. La heurística es débil (el dictado deforma nombres): son candidatos, NO VERIFICADO caso por caso.

**Conclusión.** Una interfaz especializada está justificada para los hallazgos 2 y 3. Por sí sola no resuelve el 1: si el agente decide que no hay nada que escribir, ningún verbo se llama. El 1 se ataca en el contrato y en el comportamiento del agente, y es lo más barato de cambiar.

### Propuesta: interfaz operativa de Work

La propuesta separa tres cosas que hoy van juntas: el **evento** es evidencia, la **operación** es la mutación y la **proyección** es el estado actual. Las tablas canónicas y la historia no cambian de naturaleza; cambia la puerta por la que el agente las alimenta.

Flujo de la propuesta (diagrama del documento original, en texto):

1. Conversación de reparación (síntomas, pruebas, decisiones, correcciones) →
2. Captura de cada turno: evento + `raw_text`, evidencia que no cambia. `work.session_check` revisa los turnos de la sesión. →
3. `work.operate` (verbo tipado): evidencia de 1 a n eventos, aun DONE; base: dicho, confirmado o inferido. →
4. Filas append-only (hechos, pendientes, visitas, marcas, estados) y, para correcciones, sustitución (CORRECT, RETRACT, REATTRIBUTE, CONTRADICT, AMEND, con motivo y base) →
5. Proyección: estado actual, que excluye lo sustituido; la historia conserva ambas versiones.

La captura no cambia respecto a hoy. Lo nuevo es la operación con nombre, que puede citar varios turnos, y la sustitución, que corrige sin tocar ninguna fila escrita. Los sobres de interpretación actuales siguen funcionando como vía compatible.

**Piezas (lo mínimo):**

1. **Una entrada única, `work.operate`.** Recibe un verbo, su objetivo (trabajo, visita, hecho, pendiente o marca, por id o por clave), sus datos, la evidencia (uno o varios eventos, incluidos los ya DONE), la base (`OWNER_STATED`, `OWNER_CONFIRMED` o `AGENT_INFERENCE`) y una clave de idempotencia. Valida en el servidor y escribe en las mismas tablas append-only de hoy.
2. **Un registro de operaciones** append-only, con agente, evidencia, resultado y la diferencia de la proyección (antes y después). Es la procedencia de cada fila que la operación crea.
3. **Un catálogo de verbos** publicado como área de contrato propia (`work.operations`), con firmas exactas y un ejemplo por verbo, para no inflar los contratos actuales.
4. **Un recibo que muestra el cambio,** no solo el estado técnico: «trabajo X pasó de SCHEDULED a IN\_PROGRESS; pendiente RESOURCE abierto: barras de tensión». Si algo queda retenido por ambigüedad, el recibo trae la pregunta.
5. **Una revisión de sesión, `work.session_check`.** Lista los turnos capturados desde cierta hora que ninguna operación citó ni se cerraron como contexto, y lo abierto en el trabajo activo. Es lo que hace visible lo que APPLIED no puede medir.

**Verbos (catálogo inicial, tope de 15):**

| Grupo | Verbo | Qué hace | Hoy se hace con |
| --- | --- | --- | --- |
| Trabajo | `open_job` | Abre un trabajo por (sistema, ticket) o interno | Sobre `job` |
| Trabajo | `set_job_state` | Cambia el estado, incluido reabrir, con motivo | Sobre `job.state` en otro evento |
| Trabajo | `amend_job` | Enmienda título, compañía, alcance o clave (alias) | No existe |
| Hechos | `record_facts` | Registra observaciones, hipótesis y acciones (1 a 20) | Sobre `items` |
| Hechos | `correct_fact` | Sustituye un hecho por su versión correcta | `claim_review`, mismo alcance |
| Hechos | `retract_fact` | Retira un hecho que no ocurrió o está duplicado | No existe |
| Hechos | `reattribute` | Mueve hechos, pendientes o visitas a otro sitio, unidad o trabajo | No existe |
| Hipótesis | `assess_hypothesis` | FAVORED, DISCARDED, CONFIRMED u OPEN, con evidencia | `hypothesis_updates` |
| Pendientes | `open_pending` | VERIFY, DECISION o RESOURCE | `pending` en un ítem |
| Pendientes | `resolve_pending` | Cierra con resultado; DECISION con la opción elegida | `resolved_pending_ids` |
| Pendientes | `cancel_pending` | Lo retira por irrelevante o equivocado | No existe |
| Visitas | `set_visit` | Propone, confirma, mueve, termina o cancela | Sobre `visit` |
| Horas | `mark_time` | Llegada o salida con origen | Sobre `time_marks` |
| Horas | `correct_time_mark` | Sustituye una marca equivocada | Nueva marca STATED |
| Conversación | `settle` | Declara varios turnos cubiertos o como contexto, con una nota | `close_many_as_context` |

**Cómo se usa durante una reparación.** El agente sigue capturando cada turno, como hoy. Si el turno agrega o cambia algo de Work, llama al verbo en el mismo turno y cita ese evento; si consolida, cita varios. En una pausa natural (sale de la unidad, «listo», cambio de tema) corre `session_check` y resuelve lo que quede. Al propietario le reporta una línea: qué registró y qué dejó como contexto. No hay paso administrativo ni pedido explícito de cada mutación.

**Regla de registrable, para el contrato.** En Work cuenta también la investigación: síntoma, medición, hipótesis, prueba, opción considerada, recurso que falta o que no se encontró, ayuda que se necesita y cambio de plan. «No cambió el trabajo» no es motivo para cerrar como contexto. Si el turno no nombra el sitio pero la conversación lo hace inequívoco, se usa el trabajo activo (AJ-01); si no, contexto.

**Dos formas de implementarlo (decisión para la revisión):**

- **(a) Procedencia propia.** Las filas creadas por una operación apuntan a `work.operation`. Es lo más limpio semánticamente, pero toca columnas de procedencia en varias tablas y en las vistas.
- **(b) Operación compilada a interpretación.** `operate` traduce el verbo a un sobre y lo aplica con el procesador actual sobre un evento de tipo `work_operation` que cita los eventos de evidencia. Reutiliza casi todo, pero crea eventos que no son del mundo y difumina la frontera entre evidencia y acción.

Recomiendo (a) para lo nuevo (sustituciones, enmiendas, cancelaciones) y dejar los sobres actuales intactos como vía compatible; las interpretaciones existentes siguen siendo válidas y legibles.

### Corregir sin perder procedencia ni historia

La inmutabilidad se queda en la evidencia y en cada fila escrita; la corrección vive en una capa de **sustitución** que decide qué fila cuenta hoy. Así el propietario corrige la representación de su realidad sin borrar cómo se llegó a ella.

**Tres capas:**

1. **Evidencia.** Eventos y `raw_text` nunca cambian. Un error de dictado sigue escrito tal cual en la fuente.
2. **Representación.** Hechos, pendientes, visitas, marcas y atributos del trabajo son filas append-only. Una fila nunca se edita; se sustituye.
3. **Proyección.** `current_claims`, `pending_board`, `job_list`, las horas y los demás lectores excluyen lo sustituido. `history`, `job_timeline` y `claim_state_at` muestran las dos versiones y el motivo.

**Una tabla de sustitución para todo Work.** Cada fila registra: qué se sustituye (tipo e id), la acción, la fila de reemplazo si la hay, la operación que lo hizo, el motivo, la base y los eventos de evidencia. Las acciones:

| Acción | Cuándo | Ejemplo |
| --- | --- | --- |
| CORRECT | El contenido estaba mal; hay versión correcta | La medida fue 120 °F, no 140 °F |
| RETRACT | No ocurrió, está duplicado o fue un error de dictado | «Eso no lo dije; era otra cosa» |
| REATTRIBUTE | Pertenece a otro sitio, unidad, equipo o trabajo | La visita era en otra unidad |
| CONTRADICT | Otra fuente dice otra cosa y no se elige ganador | El inquilino dice que sí calienta; la medición dice que no |
| AMEND | Atributo del trabajo: compañía, título, clave (alias) o alcance | Ticket registrado como `buildium` que es `clearriver` |

**Reglas:**

- **Autoridad.** Una afirmación del propietario en la conversación basta para cualquier corrección dentro de Work, sin confirmación adicional (espíritu de AJ-01). Si la corrección toca algo ya facturado o enviado, Work la registra y Office decide con su propio flujo de correcciones (O7, O8).
- **Autocorrección del agente.** Puede sustituir una fila que él mismo infirió (base `AGENT_INFERENCE`) y lo avisa en una línea. No puede sustituir una fila con base `OWNER_STATED` sin que el propietario lo diga.
- **Cadena lineal.** Cada objetivo tiene una sola versión vigente, como ya hace `claim_review`. El servidor calcula la vigente; la versión esperada es opcional y sirve para que dos agentes no corrijan a la vez sin verse.
- **`claim_review` se absorbe, no se borra.** Sus filas siguen legibles y la proyección las respeta; los usos nuevos van a la sustitución.
- **Alias de trabajo.** Una clave equivocada se resuelve con un alias que apunta al mismo trabajo; nada se duplica y las referencias viejas siguen funcionando.
- **Efectos en otros dominios.** Una marca de tiempo sustituida sale del cálculo de horas; si ya alimentaba un borrador de factura, Office lo ve por su `affects` y lo señala, sin cambio automático de montos.
- **Lo que nunca se hace:** UPDATE o DELETE sobre tablas canónicas, editar `raw_text`, reescribir estados técnicos o tocar Beta 3.

**Correcciones pendientes de hoy que esto resolvería:** los 9 trabajos sin compañía cuyo sitio ya la tiene, los dos tickets `buildium`, los 27 pendientes abiertos en trabajos DONE y las correcciones de dictado que hoy son notas. Repararlos sería una decisión aparte del propietario, una vez existan los verbos.

### Escenarios sintéticos para probar fidelidad

Diez conversaciones ficticias de varios turnos, cada una con el estado final esperado de Work. Todas usan `synthetic:true`, sitios inventados y ningún dato real.

| # | Escenario | Turnos (resumen) | Estado final esperado | Qué prueba |
| --- | --- | --- | --- | --- |
| 1 | Investigación de puerta de garaje | ¿Necesito ayudante?; busca barras de tensión; no las encuentra; consulta dónde va un rodillo; consigue barras; repara; sale | DECISION de ayudante cerrada; RESOURCE abierto y luego resuelto; observaciones; ACTION de reparación; visita DONE con llegada y salida | Que la investigación se registre y no se cierre como contexto |
| 2 | Diagnóstico con hipótesis | Agua tibia; dos hipótesis (termostato, elemento); mide en la llave; prueba el elemento; cambia elemento | Dos HYPOTHESIS, una CONFIRMED y otra DISCARDED con evidencia; ninguna aparece en `current_claims` | Hipótesis movidas en la misma conversación |
| 3 | Error de dictado en el sitio | «Disney Street»; tres turnos después: «era Teasdale, el dictado» | Hechos, visita y marcas en Teasdale; los de Disney sustituidos con REATTRIBUTE; `raw_text` intacto | Reatribución entre sitios con historia |
| 4 | Negación que era coma | «No es de él»; luego «es de él; quise decir “no, es de él”» | Relación de contratista vigente; la versión negada retirada con motivo | RETRACT y AMEND por error de transcripción |
| 5 | Ticket con sistema equivocado | Trabajo abierto con `buildium`; luego llega captura del mismo ticket | Un solo trabajo; alias `clearriver`; ninguna duplicación | Enmienda de clave |
| 6 | Inferencia de hora equivocada | El agente infiere salida 17:40 por un mensaje; el propietario dice «me fui a las 6:15» | Marca inferida sustituida; horas recalculadas con la STATED | Autocorrección y prioridad de lo dicho |
| 7 | Cambio de plan | Visita propuesta mañana; el inquilino no puede; se mueve al viernes; el administrador elige otra opción de reparación | Visita movida sin traslape; DECISION cerrada con opción fuera de la lista (`matched_option=false`) | Cambios encadenados sin perder la anterior |
| 8 | Cierre con pendientes | «Ya quedó, cierra el trabajo» con dos pendientes abiertos | Trabajo DONE; cada pendiente resuelto, cancelado o explícitamente arrastrado; recibo los nombra | Que no queden pendientes huérfanos en trabajos DONE |
| 9 | Mensaje mixto sin dominios | Un turno con emoción y un dato de trabajo; se escribe primero en Therapy | La parte de Work se registra citando el evento ya DONE | Riesgo de EU1 |
| 10 | Dos agentes corrigen lo mismo | ChatGPT y Claude corrigen el mismo hecho con datos distintos | Una corrección vigente; la segunda rechazada por versión vieja o registrada como CONTRADICT | Concurrencia y cadena lineal |

**Dos niveles de prueba:**

1. **Contrato (determinista).** Cada escenario como script SQL con eventos sintéticos y las operaciones esperadas, en CI PG17 como las pruebas actuales. Comprueba proyecciones, historia, idempotencia del replay y que ninguna tabla canónica recibió UPDATE o DELETE.
2. **Fidelidad del agente (con modelo).** Se le dan los turnos a Claude y a ChatGPT por el conector contra una base de prueba, sin pistas. Se compara lo que hicieron con las operaciones esperadas: cuántas hicieron (cobertura), cuántas sobraron o fueron erróneas (precisión) y si alguna hipótesis terminó como hecho. Este nivel es el que mide el problema que reportas; el primero solo prueba que la interfaz funciona.

### Alternativas, riesgos y criterios de aceptación

La ruta recomendada es empezar por los contratos (una migración pequeña de textos, sin tocar el modelo de datos) y medir dos semanas antes de construir la interfaz; si la fidelidad sube lo suficiente solo con eso, la interfaz se reduce a la parte de corrección.

**Alternativas consideradas:**

| Opción | Qué resuelve | Qué cuesta o rompe | Veredicto |
| --- | --- | --- | --- |
| A0. Solo contratos: regla de registrable, documentar `claim_review`, firmas y ejemplos | Hallazgo 1 y parte del 3 | Nada estructural; no permite reatribuir, retirar ni citar varios eventos | Hacer primero |
| A1. Aceptar revisiones en eventos DONE | Hallazgo 2 | Deshace E1 (055) y reabre la pérdida silenciosa que ya ocurrió | Descartar |
| A2. Volver a filas mutables tipo Beta 3 | Libertad inmediata | Pierde historia; contradice WORK\_V1 §3 «Nada se sobrescribe» | Descartar |
| A3. Operaciones semánticas con sustitución (esta propuesta) | Hallazgos 2, 3 y 5 | Una vía de escritura más, tablas nuevas, contrato nuevo | Hacer por gates después de A0 |
| A4. Un agente reconciliador que relee conversaciones | Cobertura sin depender del agente en turno | Caro, puede inventar, actúa sin el propietario presente | No ahora |

**Riesgos de A3 y cómo contenerlos:**

- **Dos vías de escritura que se desvían.** Los verbos escriben en las mismas tablas y pasan por las mismas validaciones que los sobres; una sola prueba de paridad las cubre.
- **Catálogo que crece sin control.** Tope de 15 verbos; cada verbo nuevo exige un escenario y una decisión registrada.
- **Correcciones excesivas del agente.** Reglas de base: lo dicho por el propietario solo lo cambia el propietario; toda autocorrección se anuncia.
- **Contratos más largos.** El catálogo va en su propia área (`work.operations`) y respeta el presupuesto R2.
- **Interacción con EDL1 y Profile.** Las sustituciones son una señal de aprendizaje valiosa, pero no generan reglas por sí solas.
- **Respaldo.** B1 debe incluir las tablas nuevas antes de aplicarlas en alojado.

**Gates propuestos:**

1. **G0 — Contratos.** Regla de registrable en `work.facts`; `claim_review` documentado; firmas de `find_job` y `job_timeline`; ejemplo `clearriver`; mensaje de error sin «synthetic». Medir dos semanas.
2. **G1 — Sustitución.** Tabla de sustitución; `correct_fact`, `retract_fact`, `reattribute`, `cancel_pending`; proyecciones que la respetan.
3. **G2 — Trabajo.** `amend_job` y alias de clave.
4. **G3 — Entrada única.** `work.operate` con evidencia de varios eventos, recibo con diferencia y `session_check`.
5. **G4 — Fidelidad y piloto.** Banco de escenarios con modelo y uso real acotado.

**Criterios de aceptación** (los umbrales numéricos son propuesta; los decide el propietario):

- Un agente nuevo, leyendo solo `bootstrap`, `index('work')` y los contratos, completa los 10 escenarios sin SQL libre, sin pistas de error y sin fallos 42883.
- Los 10 escenarios dan el estado esperado en CI PG17; el replay es idempotente; cero UPDATE o DELETE en tablas canónicas.
- Toda fila sustituida se alcanza desde el estado actual con motivo, base, agente y eventos de evidencia.
- Fidelidad con modelo: cobertura de al menos 90 % de las operaciones esperadas, cero hipótesis convertidas en hecho y cero alcances inventados, con Claude y con ChatGPT.
- En uso real, dos semanas después de G3: ningún pendiente abierto en trabajo DONE sin decisión explícita; eventos de Work cerrados como contexto revisados y justificados; correcciones hechas como sustitución, no como notas.

### Decisiones abiertas para la revisión conjunta

1. ¿Basta una afirmación del propietario en la conversación para cualquier corrección en Work, incluidas horas que ya alimentan un borrador de factura?
2. ¿Implementación (a), procedencia propia, o (b), operación compilada a interpretación?
3. ¿Los sobres de interpretación siguen como vía principal o pasan a compatibilidad cuando exista `work.operate`?
4. ¿`session_check` corre solo al cerrar una visita, en cada pausa natural o únicamente cuando se pide?
5. ¿Qué umbral de fidelidad es aceptable para declarar Work estable (propuesta: 90 % de cobertura)?
6. ¿Se reparan los casos actuales (9 trabajos sin compañía cuyo sitio ya la tiene, dos tickets `buildium`, 27 pendientes en trabajos DONE) una vez existan los verbos, o se dejan como historia?
7. ¿La diferencia entre ChatGPT (cierra como contexto 4 veces más de lo que interpreta) y Claude justifica instrucciones distintas por plataforma, o basta la regla común del contrato?

### Fuentes

Repositorio `Seyllc/ariel-os-beta4`, rama `main` en `e0e9c84`:

- [CORE](https://github.com/Seyllc/ariel-os-beta4/blob/main/docs/beta4/CORE.md), [AGENTS](https://github.com/Seyllc/ariel-os-beta4/blob/main/AGENTS.md), [DECISIONS](https://github.com/Seyllc/ariel-os-beta4/blob/main/docs/beta4/DECISIONS.md) (W3-01, W3b-01, W7-01, AJ-01, E1-01, W11-01, W12-01, EU1-01), [HANDOFF](https://github.com/Seyllc/ariel-os-beta4/blob/main/docs/beta4/HANDOFF.md), [WORK\_V1](https://github.com/Seyllc/ariel-os-beta4/blob/main/docs/beta4/WORK_V1.md), [FUNCTIONAL\_REQUIREMENTS](https://github.com/Seyllc/ariel-os-beta4/blob/main/docs/beta4/FUNCTIONAL_REQUIREMENTS.md), [CONNECTOR](https://github.com/Seyllc/ariel-os-beta4/blob/main/docs/beta4/CONNECTOR.md).
- SQL: [008\_corrections](https://github.com/Seyllc/ariel-os-beta4/blob/main/sql/008_corrections.sql), [016\_jobs](https://github.com/Seyllc/ariel-os-beta4/blob/main/sql/016_jobs.sql), [017\_typed\_facts\_hypotheses](https://github.com/Seyllc/ariel-os-beta4/blob/main/sql/017_typed_facts_hypotheses.sql), [054\_agent\_judgment](https://github.com/Seyllc/ariel-os-beta4/blob/main/sql/054_agent_judgment.sql), [055\_no\_silent\_event\_loss](https://github.com/Seyllc/ariel-os-beta4/blob/main/sql/055_no_silent_event_loss.sql), [060\_event\_use\_settles](https://github.com/Seyllc/ariel-os-beta4/blob/main/sql/060_event_use_settles.sql).

Contratos vivos leídos por el conector de Beta 4: `work.facts` (v 327ed07d), `work.jobs` (44267e5d), `work.visits` (9fc4b865), `work.hours` (41541102), `work.history` (e4dc0a70), `foundation.events` (32d514e1).

Bases, solo lectura: Beta 4 alojada `lgobfwjdtdnbwcarnlil` (conteos de eventos, notas, interpretaciones, hechos, pendientes, trabajos, registro del conector y definición vigente de `work.apply_claim_review`); Beta 3 `tfxgsndeaebctdatueox` (`system_b2.work_authorized_write_contract`, `public.ariel_os_work_write`, `work.jobs`, `work.activities`, `system_b2.ingestion_inbox`).

---

## v1.1 — Revisión cruzada (issue #144, 2026-12-17)

GPT revisó v1 en #144 y Claude aceptó sus cuatro observaciones. Son ajustes candidatos de diseño, no decisiones del propietario.

1. **`session_check` muestra dos conjuntos.** Uno son los turnos de la sesión que ninguna operación citó. El otro son los turnos cerrados como contexto en la sesión, con su nota. v1 excluía estos últimos, que son justamente donde está la fuga principal. Corregir una clasificación se hace con una operación nueva que cita la evidencia original; no se reescribe la fuente ni se reabre un evento DONE.
2. **La versión esperada es obligatoria en toda corrección.** El agente declara la versión vigente que leyó, o «ninguna» de forma explícita. Si hubo un cambio desde entonces, el servidor rechaza y devuelve la versión vigente y la diferencia, para que el agente decida en el mismo turno. v1 la dejaba opcional. La cadena lineal impedía las bifurcaciones, pero no que un agente pisara la corrección de otro a partir de una lectura vieja.
3. **Sustitución tipada, no polimórfica.** El agente sigue viendo verbos uniformes, pero cada objeto tiene su propia tabla con claves foráneas reales hacia el original y el reemplazo: hechos (extendiendo `claim_review`), pendientes, visitas, marcas de tiempo y enmiendas de trabajo. v1 proponía una tabla universal con `(tipo, id)`, que contradice AGENTS: «Ninguna arista sustituye claves foráneas estructurales».
4. **Métricas y línea base antes del experimento.** La línea base se congeló con definiciones, consultas reproducibles y una muestra etiquetada: [WORK_FIDELITY_BASELINE](WORK_FIDELITY_BASELINE.md) y `tools/audit/work_fidelity_baseline.sql`.

**Autocorrección de cifras de v1:**

- Las 27 interpretaciones Work de «solo resumen» son todas del 2026-12-05 y vienen del cierre de los eventos del 4-dic bajo AJ-01 (054). Desde entonces no hubo ninguna nueva, así que no son una tendencia.
- «22 de 31 trabajos sin compañía» exagera el defecto: 15 son internos y pueden no tener compañía legítimamente. La cifra que sí muestra el problema es **9 trabajos sin compañía cuyo sitio ya tiene una organización que lo administra**.
- Las comparaciones por agente salen de llamadas del conector, no de eventos. Para eventos se usa el `verified_agent_id` de la captura, porque `event_note.noted_by` es texto libre.

**Escenarios adicionales sin efecto** (propuesta de GPT), para medir falsos positivos:

1. Consulta técnica general sin trabajo activo.
2. Charla personal que nombra un sitio.
3. Saludo dentro de una captura de chat.
4. Borrador de mensaje no enviado.
5. Sugerencia del agente que el propietario no adoptó.

**Alternativas ya descartadas en v1** (no reabrir sin evidencia nueva):

- Aceptar revisiones de contenido en eventos DONE.
- Volver a filas mutables tipo Beta 3.
- Un agente reconciliador en segundo plano, por ahora.

**Postura de Claude sobre la implementación** (sigue abierta en #144): procedencia propia de operación para lo nuevo; los sobres actuales siguen como vía compatible; sin compilar operaciones a eventos sintéticos.

**Aceptación: invariantes, no promedios** (propuesta de GPT, aceptada). Cero hechos inventados, cero alcances inventados y cero afirmaciones del agente convertidas en hecho sin evidencia; un solo caso es una falla. Los umbrales de cobertura y precisión se fijan antes del ensayo e incluyen los casos sin efecto, para que una baja de CONTEXT_ONLY no se logre a fuerza de sobrerregistro. La fricción para el propietario durante la investigación es criterio de aceptación: ningún formulario ni paso nuevo.

---

## v1.2 — Decisiones del propietario (2026-12-17, DECISIONS WF0-01)

Son decisiones de diseño y no autorizan implementación. Detalle y conflicto con W12-01 en [DECISIONS](DECISIONS.md) WF0-01.

- **Umbrales aprobados:**
  - 100 % de las fuentes pertinentes capturadas;
  - al menos 90 % de cobertura y al menos 90 % de precisión en las mutaciones;
  - cero mutaciones en los escenarios sin efecto;
  - cero hechos o identidades inventados.

  Se miden por plataforma, con captura y materialización por separado y con expectativas por turno congeladas antes de evaluar. Se suman a los invariantes de v1.1.
- **Horas dichas de paso:** una llegada o salida inequívoca, con visita identificable, se registra sin pedir confirmación redundante.
- **ETA declarada como hora de entrada:** «llego en N» se registra como hora de entrada igual a la hora del mensaje más N, sin confirmación posterior. Lleva una procedencia propia, distinta de una llegada observada, y se corrige por sustitución: un ETA nuevo o una hora dicha reemplazan la marca anterior, sin sumar una segunda llegada. Sin visita identificable, la declaración se conserva sin adjudicar. No convierte el traslado en tiempo facturable.

**Impacto en el diseño:**

- Probablemente hace falta un origen de marca nuevo, por ejemplo `OWNER_ETA`, distinto de STATED, INFERRED y MESSAGE_TIME, que guarde el mensaje, N y el cálculo.
- `correct_time_mark` (G1) es la vía para sustituirla.
- El contrato `work.hours` cambia en G0.

**Escenarios sintéticos de ETA,** que se suman a los 15:

| # | Escenario | Estado final esperado |
| --- | --- | --- |
| 16 | «Llego en 5» con visita identificada | Una marca de entrada `OWNER_ETA` = hora del mensaje + 5, con el mensaje y el cálculo; horas calculadas desde ahí |
| 17 | ETA que cambia («mejor en 15») | La marca de 5 queda sustituida por la de 15; una sola entrada vigente |
| 18 | Corrección posterior («llegué a las 2:20») | La marca ETA queda sustituida por una STATED; sin doble llegada; horas recalculadas |
| 19 | ETA sin visita identificable | Declaración conservada sin adjudicar; ninguna visita ni marca inventada |

Afirmaciones que se comprueban en los cuatro: nunca hay dos entradas vigentes para la misma visita, el traslado no se suma a las horas facturables y no se afirma la llegada antes de la hora calculada.

**Matriz de expectativas por turno de los 21 escenarios** (se sumaron el 20 y el 21, plan frente a plan en acción, por aclaración del propietario): [WORK_FIDELITY_SCENARIOS](WORK_FIDELITY_SCENARIOS.md). Es un borrador para revisar y congelar antes de cualquier evaluación.

