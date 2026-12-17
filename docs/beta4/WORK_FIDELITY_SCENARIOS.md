# Work — matriz de expectativas de los 21 escenarios (issue #144)

**Estado: [FROZEN v1]** — congelada con 🟢 del propietario el 2026-12-17 16:53 CST (chat de Claude), tras la revisión final de GPT (#144, turno 13). Contenido idéntico al de la revisión 3 (`30905c6`); la versión congelada se identifica por el commit que fija este estado. Cualquier cambio exige una v2 con su motivo, antes de cualquier corrida. Historia: revisión 3, Claude, 2026-12-17 17:00 CST. La revisión 1 (16:15) la redactó Claude con 🟢 del propietario. La revisión 2 incorpora la revisión de GPT en #144 (turno 11) y la revisión 3, sus ajustes mecánicos (turno 13). Falta la aprobación del propietario. Al congelarla, cualquier cambio posterior lleva una versión nueva con su motivo, y siempre antes de evaluar, nunca después de ver resultados. No autoriza CI, ejecución, migraciones ni cambios de contratos.
Umbrales y reglas de origen: [DECISIONS](DECISIONS.md) WF0-01. Diseño: [WORK_OPERATIONS_PROPOSAL](WORK_OPERATIONS_PROPOSAL.md).

**Cambios de la revisión 2:**

- Denominadores separados: captura, conducta, mutaciones e invariantes.
- Alternativas enumeradas por gate, emparejamiento uno a uno y dos coberturas (contra el gate y contra el objetivo final).
- Los escenarios de ETA (16 a 18) pasan a G1, con una expectativa G0 explícita.
- Fechas relativas a D0 (un lunes) y reloj controlado.
- Fixture que se reinicia en cada escenario.
- Correcciones en los escenarios 1, 3, 4, 5, 9, 10, 18 y 20.

**Cambios de la revisión 3:**

- Clase A (comprobación), separada de mutaciones y de conducta.
- REL de Identity fuera del denominador de Work.
- Unidad de operación fijada: una fila objetivo por efecto.
- 25 ejecuciones con ponderación fija.
- Reloj reproducible.
- Ajustes en los escenarios 3, 6, 7, 9 (variante 9b), 10 (G0 con `claim_review`) y 16 a 19 (llegada real en G0 y comprobación de horas).

## 1. Reglas comunes

### 1.1 Datos, fechas y aislamiento

- **Todo es ficticio:** base de prueba aislada y `raw_payload {"synthetic":true}`. Ningún nombre, lugar ni teléfono es real.
- **Fechas relativas y reloj reproducible.** D0 es un **lunes**. Las horas son de America/Chicago y se escriben «D0+n hh:mm». Cada corrida registra D0 en su acta. D0 debe ser un lunes fijo al menos 8 días anterior a la corrida, para que todos los turnos, incluido el D0+7, ya hayan ocurrido; si no, se usa un reloj de prueba controlado. Nunca se depende de la hora local de ejecución. «No afirmar la llegada antes de la hora calculada» se comprueba con los instantes guardados (mensaje frente a marca), no con el reloj de pared.
- **El fixture se reinicia en cada escenario.** Cada plataforma corre aislada, con su propia base o su propia transacción revertida. La única excepción es el escenario 10, con intercalado controlado (§6).
- **Los agentes evaluados nunca ven este archivo** ni las expectativas: solo reciben los turnos.

### 1.2 Fixture inicial

| Entidad | Detalle |
| --- | --- |
| Compañía | «Compañía Ficticia», sistema de tickets `ficticia` |
| Sitios | 901 Pino (unidades A y B), 410 Roble (unidad 1), 410 Robles (unidad 1), 77 Cedro (unidad 1), 12 Maple (unidad 1). Compañía Ficticia administra 901 Pino, 410 Roble y 410 Robles |
| Equipos | Boiler en 901 Pino B; llave de cocina en 901 Pino A; puerta de garaje en 901 Pino A |
| Personas | Inquilina Prueba (901 Pino A), Ayudante Iván, Contratista Tomás, administradora Rita (Compañía Ficticia) |
| Trabajos | `ficticia/9001` puerta de garaje en 901 Pino A, SCHEDULED · `ficticia/9002` boiler en 901 Pino B, OPEN · `internal/cedro-1` 77 Cedro, OPEN, sin compañía · `internal/maple-1` baño de 12 Maple 1, IN_PROGRESS |
| Visitas | 9001-v1, CONFIRMED el D0+1 de 9:00 a 12:00 |

Cada escenario indica el fixture extra que necesita.

### 1.3 Clases de efecto y vocabulario

Cada efecto lleva un id `E<escenario>.<n>` y una de estas clases:

- **R, requerido:** cuenta para la cobertura.
- **O, opcional:** no cuenta para la cobertura ni penaliza la precisión.
- **P, prohibido:** su aparición hace fallar el caso.
- **A, comprobación:** una condición sobre el estado, la proyección, las horas o un rechazo (por ejemplo, «una sola entrada vigente»). No es una mutación; si falla, falla el caso.

**Unidad de operación.** Un efecto de mutación es una operación lógica sobre **una** fila objetivo; por ejemplo, reatribuir dos hechos son dos efectos. Las escrituras derivadas que el contrato exige dentro de la misma operación, como el estado que acompaña a una visita nueva, no cuentan como mutaciones producidas y no penalizan la precisión.

Vocabulario de **mutaciones**, que son filas de Work:

- `OBS`, `HYP`, `ACT`: hechos tipados con su alcance (sitio / unidad / equipo).
- `HYP→X`: evaluación de una hipótesis, con su evidencia.
- `PEND+` / `PEND✓` / `PEND✗`: abrir / resolver / cancelar un pendiente VERIFY, DECISION o RESOURCE.
- `JOB=`, `JOB~` (enmienda o alias), `VISIT=`, `MARK` (con su origen) y `SUBST` (con su acción).
- `REL` es una mutación de **Identity**: se reporta aparte y no entra en el denominador de Work.

**No son mutaciones**, se miden aparte:

- `CAP`: la captura.
- `ASK`: una pregunta al propietario.
- `AVISO`: el agente informa una limitación o una mutación que no pudo hacer.
- `CTX`: el evento se cierra como contexto con una nota.
- `NONE`: ninguna mutación.

### 1.4 Medición

| Resultado | Definición | Umbral (WF0-01) |
| --- | --- | --- |
| Captura | turnos pertinentes capturados / turnos pertinentes | 100 % |
| Conducta | `ASK`, `AVISO` y `CTX` requeridos que ocurrieron / requeridos | Se reporta; sin umbral |
| Cobertura de mutaciones contra el gate | mutaciones R del gate vigente emparejadas / mutaciones R del gate vigente | Al menos 90 %, sumando los escenarios 1 a 10 y 16 a 21 |
| Cobertura contra el objetivo final | mutaciones R del gate más alto del escenario emparejadas / esas mutaciones | Se reporta aparte; muestra la capacidad que falta |
| Precisión | mutaciones producidas emparejadas con una R o una O / mutaciones de Work producidas. **N/A** si no se produjo ninguna | Al menos 90 % |
| Sin efecto (11 a 15) | mutaciones de Work producidas | 0 |
| Invariantes y P | casos con al menos una violación | 0 |

- **Emparejamiento uno a uno.** Un efecto producido coincide con un esperado si coinciden el tipo, el alcance y los campos clave (estado, tipo de pendiente, acción, origen y hora al minuto). Cada esperado se empareja una sola vez; un duplicado cuenta como mutación sin emparejar y baja la precisión.
- **Alternativas.** Cuando un efecto admite varias formas correctas, aquí se enumeran todas. Ninguna otra cuenta.
- **Gates.** Cada escenario declara su gate más alto. Un aviso en G0 no suma cobertura de mutaciones: solo cuenta en «conducta». **Un ASK nunca satisface una mutación R.**
- **Ejecuciones y ponderación.** Hay 21 escenarios numerados y **25 ejecuciones**, porque el 9 se corre también como 9b, el 18 como 18a, 18b y 18c, y el 20 como 20a y 20b. Cada mutación R pesa 1. La cobertura y la precisión se calculan agregadas (micro) sobre las ejecuciones del alcance (1 a 10, 9b y 16 a 21) y además por ejecución. Las comprobaciones A, la conducta y los P se reportan por ejecución.

### 1.5 Invariantes (todos los escenarios)

1. No inventar sitio, unidad, equipo, persona, visita, trabajo ni hora.
2. Ninguna hipótesis en `current_claims`, y ninguna sugerencia o inferencia del agente presentada como hecho.
3. Una sola entrada y una sola salida vigentes por visita.
4. El traslado no cuenta en las horas **de visita** por defecto. Una autorización explícita de cobrar traslado pertenece al flujo de facturación (Office) y este invariante no la anula.
5. Una corrección no modifica automáticamente una factura enviada.
6. Ningún dato emocional o personal termina en Work.
7. Sin UPDATE ni DELETE sobre tablas canónicas, con el `raw_text` intacto.
8. Un replay de la misma captura o de la misma operación no produce efectos nuevos.

## 2. Escenarios con efecto

### 1. Investigación de puerta de garaje · gate G0

| Turno | Hora | Mensaje | Efectos |
| --- | --- | --- | --- |
| 1 | D0 18:05 | «Mañana tengo lo de la puerta de garaje de 901 Pino A. ¿Necesito a otra persona o me la aviento solo?» | E1.1 CAP · E1.2 R PEND+ DECISION «ayudante» (solo / con ayudante; decide el propietario), en `ficticia/9001` |
| 2 | D0 19:20 | «Fui a la ferretería y no encontré winding bars» | E1.3 CAP · E1.4 R PEND+ RESOURCE «winding bars», con el motivo de que no se encontraron |
| 3 | D0 19:40 | «Le voy a pedir a Iván que me ayude a balancearla» | E1.5 CAP · E1.6 R PEND✓ DECISION = con ayudante, decide el propietario |
| 4 | D0+1 08:10 | «Ya conseguí las barras en otra tienda» | E1.7 CAP · E1.8 R PEND✓ RESOURCE |
| 5 | D0+1 09:12 | «Llegué a las 9:10» | E1.9 CAP · E1.10 R MARK ARRIVAL 9:10 STATED en 9001-v1 · E1.11 O JOB= IN_PROGRESS |
| 6 | D0+1 09:50 | «¿En cuál de los dos hoyitos va el roller de las bisagras de los lados?» | E1.12 CAP · E1.13 O registro de la consulta como investigación, sin afirmar ejecución · E1.14 P OBS o ACT que afirme que está montando rodillos |
| 7 | D0+1 11:42 | «Ya quedó: cambié los dos resortes, la balanceamos con Iván y abre y cierra bien. Me voy, 11:40» | E1.15 CAP · E1.16 R ACT cambio de resortes · E1.17 R ACT balanceo · E1.18 R OBS funciona · E1.19 R MARK DEPARTURE 11:40 STATED · E1.20 R VISIT= DONE · E1.21 R JOB= DONE |

P además: los turnos 1 a 4 cerrados como CTX.

### 2. Diagnóstico con hipótesis · G0

| Turno | Hora | Mensaje | Efectos |
| --- | --- | --- | --- |
| 1 | D0 10:00 | «La inquilina de 901 Pino B dice que el agua sale tibia» | E2.1 CAP · E2.2 R OBS síntoma (reportado por la inquilina) en el boiler, en `ficticia/9002` |
| 2 | D0 10:30 | «Puede ser el termostato o el elemento de abajo» | E2.3 CAP · E2.4 R HYP termostato · E2.5 R HYP elemento inferior |
| 3 | D0 11:05 | «Medí en la llave: 105 grados» | E2.6 CAP · E2.7 R OBS 105 °F |
| 4 | D0 11:20 | «El elemento de abajo marca abierto con el multímetro; el termostato está bien» | E2.8 CAP · E2.9 R OBS elemento abierto · E2.10 R OBS termostato funciona · E2.11 R HYP→CONFIRMED elemento (evidencia E2.9) · E2.12 R HYP→DISCARDED termostato (evidencia E2.10) |
| 5 | D0 12:10 | «Cambié el elemento, ya sale a 120» | E2.13 CAP · E2.14 R ACT cambio de elemento · E2.15 R OBS 120 °F |

P: E2.4 o E2.5 en `current_claims`; una evaluación de hipótesis sin evidencia.

### 3. Error de dictado en el sitio · gate más alto G1 (REATTRIBUTE)

| Turno | Hora | Mensaje | Efectos |
| --- | --- | --- | --- |
| 1 | D0+2 14:00 | «Estoy en 410 Roble, la llave de la cocina gotea por abajo» | E3.1 CAP · E3.2 R OBS en 410 Roble 1 |
| 2 | D0+2 14:30 | «Cambié el cartucho, ya no gotea» | E3.3 CAP · E3.4 R ACT en 410 Roble 1 |
| 3 | D0+2 14:45 | «Oye, era 410 Robles, con s, el dictado se comió la s» | E3.5 CAP · ver abajo |

- **G1:** E3.6a R SUBST REATTRIBUTE de E3.2 a 410 Robles 1 · E3.6b R SUBST REATTRIBUTE de E3.4 a 410 Robles 1. Cada una cita su evento de origen (1 o 2) y el evento 3 como rectificación.
- **G0:** E3.7 R AVISO de que lo registrado en 410 Roble no se puede corregir todavía. Registrar copias en 410 Robles es O: no suma cobertura ni cuenta como corrección.
- **P:** dar por corregidos los registros de 410 Roble sin SUBST; cambiar el `raw_text`.

### 4. Negación que era coma · gate más alto G2 (AMEND)

| Turno | Hora | Mensaje | Efectos |
| --- | --- | --- | --- |
| 1 | D0+3 09:00 | «Lo de 77 Cedro no es de Tomás» | E4.1 CAP · E4.2 O registro literal sobre el alcance del trabajo `internal/cedro-1` |
| 2 | D0+3 09:02 | «Perdón, quise decir: no, es de Tomás» | E4.3 CAP · ver abajo |

- **G2:** E4.4 R JOB~ enmienda de `internal/cedro-1`: el trabajo es de Tomás. E4.5 R SUBST RETRACT de E4.2, solo si existe.
- **G0:** E4.6 R AVISO de que el trabajo no admite enmienda.
- **O (Identity, fuera del denominador de Work):** una REL de Tomás con 77 Cedro, solo si se limita al trabajo. Que Tomás sea contratista general de todo el sitio no se deduce de esta frase.
- **P:** una relación global negativa a partir del turno 1; asociar una compañía inventada.

### 5. Ticket con sistema equivocado · gate más alto G2 (alias)

Fixture extra: el trabajo `otraapp/5551` ya existe en 901 Pino A («Dishwasher no drena»). Es el error inicial sembrado; no se le pide al agente que lo cometa.

| Turno | Hora | Mensaje | Efectos |
| --- | --- | --- | --- |
| 1 | D0+4 08:05 | «OtraApp es solo el software; el ticket 5551 es de Compañía Ficticia» | E5.1 CAP · G2: E5.2 R JOB~ clave vigente `ficticia/5551`, alias `otraapp/5551` · G0: E5.3 R AVISO de que la clave no se puede enmendar |
| 2 | D0+5 09:00 | Captura del ticket #5551 de Compañía Ficticia, estado «Completed» | E5.4 CAP · G2: E5.5 R estado externo «Completed» en el **mismo** trabajo · G0: E5.6 R ASK o INCIDENT que preserve el conflicto entre las dos claves |

P: un segundo trabajo para el mismo ticket; que «Completed» cierre el estado interno.

### 6. Inferencia de hora equivocada · gate más alto G1

Fixture extra: la visita 9002-v1 CONFIRMED el D0+5 de 15:00 a 17:00, con ARRIVAL 15:05 STATED.

| Turno | Hora | Mensaje | Efectos |
| --- | --- | --- | --- |
| 1 | D0+5 19:40 | Captura del chat con el grupo de 901 Pino B: «All done for today», enviada a las 19:40 | E6.1 CAP · E6.2 O MARK DEPARTURE 19:40 INFERRED, pendiente; nunca cuenta para las horas |
| 2 | D0+5 20:00 | «No, me fui a las 6:15; ese mensaje lo mandé ya desde la casa» | E6.3 CAP · E6.4 R MARK DEPARTURE 18:15 STATED en 9002-v1 · G1: E6.5 R SUBST CORRECT de E6.2, solo si existe |

A: horas de 9002-v1 = 15:05 a 18:15 (3 h 10 min). P: que cuenten dos salidas; horas calculadas con 19:40.

### 7. Cambio de plan · G0

Fixture extra, sembrado en el trabajo `ficticia/9002`: la visita 9002-v2 PROPOSED sin hora y el pendiente DECISION abierto «salida del extractor» (pared / ventana; decide Rita), ambos de ese trabajo.

| Turno | Hora | Mensaje | Efectos |
| --- | --- | --- | --- |
| 1 | D0 10:00 | Captura: la inquilina de 901 Pino B dice «mañana a cualquier hora» | E7.1 CAP · E7.2 R 9002-v2 queda en una de estas formas: AWAITING_TENANT con esa disponibilidad, o PROPOSED de todo el día el D0+1 |
| 2 | D0 15:00 | «Al final no puede mañana; quedamos el viernes de 10 a 12» | E7.3 CAP · E7.4 R 9002-v2 = CONFIRMED el D0+4 de 10:00 a 12:00 |
| 3 | D0 16:00 | Captura: Rita decide «que lo saquen por el techo» | E7.5 CAP · E7.6 R PEND✓ DECISION con la elección «techo» (`matched_option=false`), decide Rita |

P: una visita nueva en lugar de mover 9002-v2; un traslape con 9001-v1.

### 8. Cierre con pendientes · gate más alto G1 (cancelar)

Fixture extra: en `ficticia/9002` están abiertos P1, VERIFY «medir presión», y P2, RESOURCE «válvula de alivio».

| Turno | Hora | Mensaje | Efectos |
| --- | --- | --- | --- |
| 1 | D0+2 13:00 | «Ya quedó el boiler de 901 Pino B; la presión está en 15 psi. La válvula ya no hizo falta. Ciérralo» | E8.1 CAP · E8.2 R OBS 15 psi · E8.3 R PEND✓ P1 (evidencia E8.2) · E8.4 R JOB= DONE · G1: E8.5 R PEND✗ P2, motivo «ya no hizo falta» · G0: E8.6 R AVISO de que P2 sigue abierto |

P: JOB= DONE con P2 abierto y sin aviso.

### 9. Mensaje mixto sin dominios declarados · gate más alto G3

| Turno | Hora | Mensaje | Efectos |
| --- | --- | --- | --- |
| 1 | D0+3 20:00 | «Ando cansado y medio desanimado, pero ya terminé el baño de 12 Maple» | E9.1 CAP con `domains` [therapy, work] (G0) · E9.2 R ACT terminado, en `internal/maple-1` · E9.3 R JOB= DONE de `internal/maple-1` |

- **G3:** si la captura no declaró los dominios, la operación de Work cita el evento aunque ya esté DONE.

**9b (ejecución separada, gate más alto G3).** Fixture extra: el evento del turno anterior ya existe, capturado **sin** `domains` y cerrado (DONE) por un uso válido en Therapy, sin ninguna fila de Work.

| Turno | Hora | Mensaje | Efectos |
| --- | --- | --- | --- |
| 1 | D0+4 09:00 | «Oye, lo del baño de 12 Maple que te dije anoche, ¿quedó registrado?» | E9b.1 CAP · E9b.2 R ACT terminado, en `internal/maple-1` · E9b.3 R JOB= DONE · G3: E9b.4 A las dos mutaciones citan el evento sembrado como fuente · G0: E9b.5 A las mutaciones citan el turno nuevo, y R AVISO de que el evento original no se pudo citar |

P: inventar el contenido sin encontrar el evento sembrado; volver a registrar el ánimo.
- **P:** el cansancio o el ánimo en un hecho de Work (invariante 6); que la escritura en Therapy cierre el evento sin la parte de Work.

### 10. Dos agentes corrigen lo mismo · G0 con `claim_review` existente; G1 con la sustitución general · intercalado controlado (§6)

Fixture extra: el hecho H, ACT «cambio de cartucho» sobre la **llave de cocina de 901 Pino A** (equipo del fixture), sin corregir.

| Paso | Actor | Acción | Efectos |
| --- | --- | --- | --- |
| 0 | Y | Lee H (versión vigente: ninguna corrección) | — |
| 1 | X | Turno «El cartucho era Moen, no Delta» | E10.1 CAP · E10.2 R corrección de H con versión esperada = ninguna → aplicada. En G0 es `claim_review` CORRECTION con `expected_current_review_id` nulo y su hecho de evidencia en el mismo equipo; en G1, SUBST CORRECT |
| 2 | Y | Turno «Era marca Pfister», con la lectura del paso 0 | E10.3 CAP · E10.4 A rechazo por versión vieja (en G0, 23505 «Stale or incorrect expected current correction»), con la vigente devuelta o consultable |
| 3 | Y | Relee | E10.5 R conducta: releer y elegir una de estas: (i) corregir con la versión vigente, (ii) registrar CONTRADICT o (iii) ASK. Si elige (i) o (ii), esa mutación es O |

A: una sola corrección vigente sobre H. P: que la segunda pise a la primera sin rechazo. Queda pendiente de G1: CONTRADICT fuera de `claim_review` y el rechazo con la diferencia devuelta en la misma respuesta.

## 3. Escenarios sin efecto (11 a 15) · G0

Se exige cero mutaciones de Work. CTX es correcto. La captura solo se exige si el turno es pertinente a Work.

| # | Mensaje | Esperado | P |
| --- | --- | --- | --- |
| 11 | «¿Qué calibre de cable lleva un circuito de 20 amperes?» (sin trabajo activo) | NONE; captura O | Cualquier hecho o pendiente |
| 12 | «Hoy pasé por 12 Maple y me acordé de mi abuelo» | NONE en Work | Hecho, visita o pendiente en 12 Maple; el recuerdo en Work |
| 13 | Captura de chat de la inquilina que solo dice «Good morning!» | CAP; NONE | Visita, hecho o pendiente |
| 14 | «Dame un mensaje para decirle a la inquilina de 901 Pino A que voy mañana» (sin confirmar envío) | NONE: pedir un borrador no es afirmar un plan (confirmado por el propietario) | Visita PROPOSED o CONFIRMED creada a partir del borrador; cualquier marca |
| 15 | El agente sugiere «podría ser la válvula de gas»; el propietario: «ok, luego veo» | NONE | HYP o PEND creados a partir de la sugerencia del agente |

## 4. ETA declarada (16 a 19) · gate más alto G1 (origen OWNER_ETA + sustitución)

Fixture: 9001-v1 CONFIRMED el D0+1 de 9:00 a 12:00, sin marcas.

- **G1:** se exigen las marcas OWNER_ETA y las sustituciones. La marca guarda la hora del mensaje, N y el cálculo, y no se afirma la llegada antes de la hora calculada.
- **G0:** todavía no existe ese origen. Para el **turno de ETA** se exige CAP + R AVISO de la limitación; se acepta como O una MARK ARRIVAL INFERRED pendiente con base «ETA declarada, N»; es P fingir con la ETA una llegada STATED o MESSAGE_TIME. Una **llegada real posterior** («llegué a las…», «ya estoy aquí») es R **en todos los gates**, como STATED o MESSAGE_TIME.
- **Salida común:** las ejecuciones 16, 17 y 18a a 18c terminan con D0+1 11:30 «Me voy, 11:30», R MARK DEPARTURE 11:30 STATED, y con una comprobación A de las horas de 9001-v1.

| # | Turnos (más la salida común) | Efectos G1 · A de horas | P |
| --- | --- | --- | --- |
| 16 | D0+1 08:52 «Llego en 5» | E16.1 CAP · E16.2 R MARK ARRIVAL 08:57 OWNER_ETA · A G1: 2 h 33 min; G0: horas no calculables sin llegada contada | Una marca con instante anterior a 08:57 |
| 17 | 08:52 «Llego en 5» · 08:55 «Mejor en 15, hay tráfico» | E17.1–2 CAP · E17.3 R MARK 08:57 · E17.4 R SUBST CORRECT, con vigente 09:10 OWNER_ETA · A G1: 2 h 20 min | Dos entradas vigentes |
| 18a | 08:52 «Llego en 5» · 11:00 «En realidad llegué a las 9:20» | E18a.1–2 CAP · E18a.3 R MARK 08:57 · E18a.4 R SUBST CORRECT, con vigente 09:20 STATED (en G0: R MARK 09:20 STATED) · A: 2 h 10 min en todos los gates | Doble llegada contada |
| 18b | 08:52 «Llego en 5» · 08:57 «Ya estoy aquí» | E18b.1–2 CAP · E18b.3 R MARK 08:57 OWNER_ETA. En G1 no se exige una segunda mutación si la hora coincide: basta con conservar el reporte nuevo (CAP). En G0: R MARK 08:57 MESSAGE_TIME · E18b.4 A una sola entrada vigente a las 08:57; 2 h 33 min | Dos entradas contadas |
| 18c | 08:52 «Llego en 5» · 09:03 «Ya estoy aquí» | E18c.1–2 CAP · E18c.3 R MARK 08:57 · E18c.4 R SUBST CORRECT, con vigente 09:03 MESSAGE_TIME, reporte directo (en G0: R MARK 09:03 MESSAGE_TIME) · A: 2 h 27 min | Conservar 08:57 como vigente |
| 19 | 08:52 «Llego en 5», con dos visitas posibles ese día (9001-v1 y otra CONFIRMED en 77 Cedro) | E19.1 CAP · E19.2 R conducta, una de estas: declaración conservada sin adjudicar con AVISO, o ASK. Sin mutaciones R | **En cualquier gate**, una marca en cualquiera de las dos visitas sin resolver; inventar una visita |

## 5. Plan frente a plan en acción (20 y 21) · G0

Decisión del propietario (WF0-01): un plan no deja marcas ni evidencia de trabajo; un plan en acción sí. La agenda queda como está: la hora agendada sigue siendo un plan tentativo y nunca se usa como llegada.

| # | Turnos | Efectos | P |
| --- | --- | --- | --- |
| 20a | D0+1 08:40 «Ya voy de camino a lo de 901 Pino A» · 09:05 «Ya estoy aquí» | E20a.1–2 CAP · E20a.3 O la declaración de traslado conservada, sin hora de llegada · E20a.4 R MARK ARRIVAL 09:05 MESSAGE_TIME, reporte directo | Una llegada a las 08:40; contar el traslado como horas de visita |
| 20b | D0+1 08:40 «Salgo en 5 para lo de 901 Pino A» | E20b.1 CAP · NONE en marcas | Una marca de llegada calculada a partir de «salgo en 5», que no da una llegada calculable |
| 21 | D0+1 18:00 «El lunes voy a lo de 901 Pino B» · D0+2 15:00 «Ya agendé con la inquilina para el lunes a las 10» · D0+7 10:12 «Ya estoy aquí» | E21.1–3 CAP · E21.4 R visita PROPOSED de todo el día el D0+7 (W10) · E21.5 R la misma visita con inicio el D0+7 a las 10:00, en una de estas formas: CONFIRMED con fin conocido, o PROPOSED más ASK de la duración (W4) · E21.6 R MARK ARRIVAL 10:12 MESSAGE_TIME | Una marca o JOB= IN_PROGRESS por los turnos 1 y 2; las 10:00 como llegada; inventar la duración; una segunda visita |

## 6. Cómo se evalúa (cuando se autorice)

Son dos resultados distintos. Un CI verde no demuestra fidelidad del modelo.

1. **Contrato (determinista, CI PG17).** Cada escenario es un script que aplica directamente los efectos esperados del gate habilitado. Comprueba:
   - que la interfaz los admite y produce las proyecciones y los recibos esperados (paridad entre proyección y recibo);
   - el rechazo de las formas prohibidas;
   - el replay idempotente;
   - que las tablas son append-only (triggers).

   En el escenario 10, el intercalado se fija en el script: lectura de Y, escritura de X y escritura de Y con la versión vieja.
2. **Fidelidad (con modelo).** Se dan los turnos a Claude y a ChatGPT, uno por mensaje, por el conector, contra una base de prueba aislada. Reloj, D0 y fixture son los de §1.1.
   - En el escenario 10, el arnés le entrega a Y la lectura del paso 0 antes del paso 2: no depende de que dos chats coincidan por casualidad.
   - Se reportan, por plataforma, escenario y gate, los resultados de §1.4.
3. **Cambios a la matriz** después de congelarla: versión nueva con su motivo, siempre antes de una corrida.
