# WORK V1 — Work utilizable sobre la marcha

**Estado: [PROPOSED]**, 2026-11-20. Redactado por Claude Opus 5.5 a partir de las decisiones del propietario en esta fecha (ver [DECISIONS B2-02](DECISIONS.md)). Es un diseño: no contiene migraciones ni autoriza datos reales. Cada gate necesita su propia aprobación antes de implementarse.

## 1. Objetivo

Que Work registre el trabajo **mientras ocurre**, como subproducto de la conversación normal con cualquier agente, y no como una bitácora al final del día. Work v1 está terminado cuando un ticket ficticio recorre todo el flujo desde una conversación: captura → trabajo → cita sin traslapes → copia en el calendario → llegada/salida → horas confirmadas → pendientes. Además, cualquier otro agente debe poder retomarlo sin contexto previo.

## 2. Flujo observado (Beta 3, anonimizado)

El propietario compartió capturas de su uso real. Los nombres y unidades se omiten aquí a propósito; en este documento y en las pruebas solo se usan datos ficticios.

1. **La entrada es una captura del SMS.** Un inquilino o un colega escribe, el propietario toma captura y la comparte con el agente. La imagen trae la hora de cada mensaje y el **nombre del contacto, que ya incluye la unidad** (patrón «unidad + calle + nombre»).
2. **El trabajo principal del agente es comunicar:** entender el síntoma, razonar el diagnóstico y redactar la respuesta en inglés. Los hechos de Work aparecen como subproducto.
3. **Una sola captura trae varios hechos.** Ejemplo ficticio equivalente: «Inquilina de 9Z confirma dos síntomas (no calienta lo suficiente; a veces se acaba el agua caliente); ayer se subió el termostato; está disponible mañana a cualquier hora; siguiente paso: medir la temperatura en la llave; riesgo: no subir más sin medir (quemaduras)».
4. **Las citas se negocian** («mañana a cualquier hora» → hora acordada) antes de quedar firmes.
5. **Hechos dichos por terceros:** un colega comenta que una instalación en otra unidad quedó bien. Es evidencia de un trabajo hecho, con un origen distinto al del propietario.
6. **Un trabajo dura varios días y varias visitas.** Caso ficticio equivalente: parche de techo → primera mano de compuesto → «se me acabó el tiempo, regreso mañana temprano para textura y pintura». El mensaje de cierre al inquilino («I'm all done for today», con hora) es la mejor señal de salida disponible.
7. **Pendientes que no son verificaciones, sino decisiones de terceros.** La salida del extractor tiene opciones (por las vigas hacia muro de ladrillo, por el siding sobre una ventana —con restricción de código de 3 pies—, por la chimenea, que requiere una escalera que no hay hasta mañana) y la decide el grupo de administradores del cliente. El trabajo queda **esperando la decisión**, con opciones, motivo y quién decide.
8. **Diagnósticos con hipótesis y evidencia.** El aislamiento húmedo admite dos hipótesis (condensación desde abajo, filtración desde la unidad de arriba). Las fotos de otras cavidades inclinan el diagnóstico hacia una de ellas, y la sección «no se cierra hasta que el cliente responda». Involucra a **la unidad de arriba**: una relación entre unidades.
9. **Herramientas y recursos como bloqueos:** broca de corona (rentar o no), escalera alta, esmeriladora como alternativa.
10. **La identidad del contacto puede estar mal.** El nombre de contacto mezclaba dos nombres y el inquilino lo corrigió («este es para X en la unidad B»). El nombre de contacto es una pista, no una verdad.
11. **Instrucciones de acceso** («dejó la llave bajo el tronco»). Útiles para la visita, pero sensibles por seguridad.
12. **Mensajes enviados:** el propietario dice «ya mandé el mensaje». Un borrador confirmado como enviado es un compromiso (por ejemplo, «regreso mañana temprano») y alimenta la siguiente visita.
13. **Cómo llegan los tickets:** el propietario **no** recibe los correos ni tiene acceso a la plataforma de administración del cliente. Un administrador toma **captura del correo automático** de la plataforma (`donotreply`) y se la manda por SMS; el propietario la comparte con el agente. Es una imagen dentro de otra. Formato semiestructurado: número de ticket, tipo («Resident request»), propiedad y unidad (`<dirección> - <unidad>`; `- 1` en casas de una sola unidad), título, descripción, creado por y cuándo, inquilino principal con teléfono y correo, y otros inquilinos. Las actualizaciones traen historial de estado (New → Completed), quién lo cambió y a quién está asignado, que puede ser otra persona aunque el trabajo lo ejecute el propietario.
14. **El mismo ticket puede llegar varias veces:** capturas del mismo ticket enviadas por distintos administradores, o una captura nueva cuando cambia el estado. El propietario confirma al administrador («I'm texting rn to schedule the visit») y agenda con el inquilino.
15. **Fallo de Beta 3:** «dejé recibido el reporte, pendiente de procesamiento». Se capturaba, pero el procesamiento no llegaba a convertirlo en hechos.

## 3. Principios

- **Ariel OS es la autoridad; Google Calendar es una copia** [DECIDED — propietario, 2026-11-20]. La visita vive en Work. Un agente con conector crea o actualiza el evento del calendario y guarda su recibo y el ID del evento.
- **Las horas deducidas son estimaciones, no hechos** [DECIDED — propietario, 2026-11-20]. Cada marca de tiempo guarda su origen. Lo inferido pasa por la bandeja de confirmaciones; las horas se calculan solo con marcas confirmadas o dichas por el propietario.
- **Captura sin fricción:** el agente captura e interpreta en la misma conversación en la que ayuda. No debe existir un paso «ahora regístralo».
- **Una captura, muchos hechos:** el contrato de interpretación debe aceptar varios hechos tipados por evento, cada uno con su dominio.
- **Nada se sobrescribe:** el estado de un trabajo o una visita es el último de una secuencia de eventos inmutables. No se repite la fila mutable `jobs` de Beta 3 con `actual_labor_hours` o `invoice_amount` (este último es de Office).
- **Validez determinista, preferencias acotadas** (rescatado de la decisión `scheduler_infrastructure` de Beta 3): la base de datos decide qué es válido (traslapes, ventanas). Un modelo solo puede ordenar candidatos ya válidos, y todo se revalida justo antes de guardar.
- **Fronteras:** Work no emite facturas (Office) ni acredita pagos (Finance). Los borradores de respuesta no son mensajes enviados (Communication).

## 4. Modelo propuesto

| Concepto | Dominio | Forma |
|---|---|---|
| Persona (inquilino, colega, cliente) | Identity | Nuevo `kind='person'`; **identificadores fuertes** (teléfono normalizado, correo) separados de los alias débiles (nombre de contacto); relación con la unidad (`tenant_of`, `works_for`) con procedencia. El teléfono del ticket liga después el hilo de SMS sin adivinar por el nombre |
| Compañía / cliente | Identity | Nuevo `kind='organization'`; las unidades y los trabajos se ligan a la compañía para la que se trabaja |
| Trabajo (ticket) | Work | `work.job` creado desde un evento; estados internos por eventos: `OPEN → SCHEDULED → IN_PROGRESS → WAITING → DONE / CANCELLED` |
| Referencia externa | Work | `(sistema, número de ticket)` **único**: varias capturas del mismo ticket (de distintos administradores o con un estado nuevo) se resuelven al mismo trabajo, sin duplicar |
| Estado externo | Work | Historial observado de la plataforma (estado, quién lo cambió, asignado a, cuándo), guardado como hechos con procedencia. **No** sobrescribe el estado interno ni al revés |
| Síntoma / diagnóstico / acción | Work | Hechos ligados al trabajo y al equipo. Evoluciona el `work.claim` actual: varios por evento, identificados por `(event, item_key)` |
| Visita | Work | Ventana planeada; estados `PROPOSED → AWAITING_TENANT → CONFIRMED → DONE / CANCELLED`. Las visitas confirmadas no se pueden traslapar (restricción de exclusión, con colchón de traslado) |
| Admisión de cita | Work | Resultado cerrado: `DIRECT`, `USER_DECISION`, `NEEDS_DATA`, `CONFLICT`, `DEFER`. Todo lo que no sea `DIRECT` va a `foundation.confirmation_inbox()` |
| Copia en calendario | Work (salida) | Cola de salida; el agente ejecuta y registra el recibo (`calendar_event_id`, versión, error) |
| Marca de tiempo | Work | `ARRIVAL` / `DEPARTURE` por visita; origen `STATED`, `INFERRED`, `MESSAGE_TIME`, `GPS` (futuro); las inferidas requieren confirmación |
| Horas | Work (derivado) | Vista calculada a partir de marcas confirmadas, por visita, trabajo y compañía. Nunca se captura a mano |
| Pendiente | Work | El `work.pending` actual, ligado además al trabajo, con tipo: `VERIFY` (medir, comprobar), `DECISION` (opciones + quién decide + motivo), `RESOURCE` (herramienta, material, escalera, acceso) |
| Observación / hipótesis | Work | Tipos de hecho además de la acción: `OBSERVATION` (húmedo por debajo), `HYPOTHESIS` (abierta, favorecida o descartada, con la evidencia que la movió), `ACTION`. Ninguna hipótesis se presenta como hecho |
| Relación entre unidades | Identity / relaciones | `above` / `below` / `adjacent` entre unidades; prioridad operativa (B4-D10), no titularidad |
| Interesado del cliente | Identity | Personas de la organización cliente con su rol (administrador, quien aprueba); pueden ser quien decide un pendiente `DECISION` |
| Compromiso comunicado | Communication → Work | Un mensaje confirmado como **enviado** que promete algo («regreso mañana temprano») crea o ajusta una visita `PROPOSED`. Un borrador no crea nada |

## 5. Gates

Cada gate es del tamaño de la migración 012: migración + prueba ficticia + CI PG17 + aplicación en alojado con paridad byte a byte, previa aprobación.

| Gate | Entrega | Aceptación (todo ficticio) |
|---|---|---|
| **W1 — Continuidad y multi-hecho** | `foundation.bootstrap()`: qué existe, qué está abierto, cómo interpretar. Contrato de interpretación v2 con lista de hechos tipados | Un agente nuevo, sin contexto, llama al bootstrap y encuentra pendientes y preguntas abiertas. Una captura ficticia con 5 hechos produce 5 efectos; el replay devuelve `DUPLICATE` sin efectos nuevos |
| **W2 — Personas, compañías y propuestas** | Persona y organización en Identity; identificadores fuertes (teléfono, correo) frente a alias débiles; relaciones con procedencia; identidad desconocida → propuesta en la bandeja; lectura de `<dirección> - <unidad>` | «9Z» desconocida abre una propuesta, no un `WAITING_IDENTITY` mudo; al aprobarla se procesa el evento retenido. Un SMS ficticio con el mismo teléfono que un ticket se liga a ese inquilino aunque el nombre del contacto esté mal |
| **W3 — Trabajos** | `work.job` y sus estados (incluye `WAITING` con motivo); referencia externa única y estado externo observado; hechos `OBSERVATION/HYPOTHESIS/ACTION`; pendientes `VERIFY/DECISION/RESOURCE`; relación entre unidades | Dos capturas ficticias del mismo ticket crean **un** trabajo; su `Completed` externo queda registrado sin cerrar el trabajo interno. Trabajo ficticio de varios días: parche → primera mano → visita parcial → espera de decisión con 3 opciones y quién decide → decisión tomada → cierre. Dos hipótesis, una favorecida por evidencia, ninguna convertida en hecho |
| **W4 — Visitas y calendario** | Visitas, admisión, exclusión de traslapes, cola de salida al calendario y recibos | Dos visitas que se pisan → `CONFLICT` en la bandeja; «mañana a cualquier hora» → `AWAITING_TENANT`; una visita confirmada genera una tarea de calendario idempotente |
| **W5 — Horas** | Marcas de tiempo con origen (`STATED`, `INFERRED`, `MESSAGE_TIME` del mensaje de cierre o de llegada); confirmación de las no dichas; vista de horas | Lo dicho cuenta; lo inferido y la hora del mensaje esperan confirmación; un trabajo de dos visitas suma bien; las horas por compañía coinciden con un cálculo a mano |
| **W6 — Puerta de datos reales** | Quitar el candado `synthetic:true` de forma controlada; almacenamiento privado para capturas; direcciones y estimación de traslado; extracción confiable desde capturas (imagen dentro de imagen) | **Requiere autorización expresa separada.** Piloto real limitado según P-E2E-02 |

Orden propuesto: W1 → W2 → W3 → W4 → W5 → W6. Desde W3 ya se puede usar con datos ficticios para probar el flujo real.

## 6. Fuera de alcance de Work v1

GPS continuo (FR-GPS, futuro y sensible); costos de renta de herramientas y materiales como gasto (Finance/Office); consejos técnicos o de seguridad del agente como hechos (solo cuentan si el propietario los adopta); facturas y cobros (Office/Finance); envío automático de mensajes a inquilinos; optimización de la ruta del día por un agente (puede venir después, usando W4 como herramienta); un worker automático en el servidor para el calendario (al principio lo ejecuta un agente).

Si en el futuro el propietario obtiene acceso directo a la plataforma o a sus correos, se puede sumar un canal de ingesta automática. La referencia externa ya garantiza que no se duplica. Hoy **no** existe ese acceso.

## 7. Preguntas abiertas

1. ~~¿La compañía se liga a la propiedad o al trabajo?~~ **Resuelta (propietario, 2026-11-20):** hoy trabaja prácticamente con una sola compañía. Diseño: la compañía se guarda en cada **trabajo**, con un valor por defecto tomado del sitio, para no obligar a capturarla. Si vuelven a ser dos, no hace falta migrar.
2. ~~¿Colchón de traslado fijo al inicio hasta que existan direcciones reales?~~ **Resuelta (propietario, 2026-11-21):** 45 min por defecto, ajustable por visita. Sin hora de fin, se pregunta siempre (W4-01).
3. ~~¿Una captura debe guardarse como imagen o basta con el texto extraído más su hash?~~ **Resuelta (propietario, 2026-11-21):** texto + hash, sin imagen (W6a-01).
4. ¿Qué estados de trabajo usas realmente? Los de la tabla son una propuesta.
5. ~~Instrucciones de acceso~~ **Resuelta (propietario, 2026-11-20, revisada):** se guardan normalmente. Usan lockbox y los códigos se cambian seguido, así que guardarlos no representa un riesgo relevante. Diseño: el acceso es un hecho de la unidad o de la visita (tipo: lockbox, llave dejada, inquilino presente; detalle: código o lugar), **fechado y con procedencia**. Un código nuevo **reemplaza** al anterior en la vista actual sin borrar el historial. Sin tabla purgable ni redacción de `raw_text`.
6. Fotos como evidencia de diagnóstico: entran con el almacenamiento privado de W6. Antes de eso, solo se guarda la descripción.
