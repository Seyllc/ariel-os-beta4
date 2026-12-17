# Work — matriz de expectativas de los 21 escenarios (issue #144)

**Estado: [PROPOSED — para congelar]**. Borrador de Claude, 2026-12-17 16:15 CST, con 🟢 del propietario para redactarlo. Hace falta la revisión de GPT y la aprobación del propietario. Después se congela, y cualquier cambio posterior lleva una versión nueva con su motivo, **antes** de cualquier evaluación. No autoriza ejecución, migraciones ni cambios de contratos.
Umbrales y reglas de origen: [DECISIONS](DECISIONS.md) WF0-01. Diseño: [WORK_OPERATIONS_PROPOSAL](WORK_OPERATIONS_PROPOSAL.md).

## 1. Reglas comunes

**Datos.** Todo es ficticio: base de prueba aislada, `raw_payload {"synthetic":true}` y fecha base lunes 2030-03-04, America/Chicago. Ningún nombre, lugar ni teléfono es real.

**Fixture inicial, igual para todos los escenarios salvo que el escenario diga otra cosa:**

| Entidad | Detalle |
| --- | --- |
| Compañía | «Compañía Ficticia», sistema de tickets `ficticia` |
| Sitios | 901 Pino (unidades A y B), 410 Roble (unidad 1), 410 Robles (unidad 1), 77 Cedro (unidad 1), 12 Maple (unidad 1). Compañía Ficticia administra 901 Pino, 410 Roble y 410 Robles |
| Personas | Inquilina Prueba (901 Pino A), Ayudante Iván, Contratista Tomás, administradora Rita (Compañía Ficticia) |
| Trabajos | `ficticia/9001`: puerta de garaje en 901 Pino A, SCHEDULED. `ficticia/9002`: boiler en 901 Pino B, OPEN. `internal/cedro-1`: 77 Cedro, OPEN, sin compañía |
| Visitas | 9001-v1 CONFIRMED el 2030-03-05 de 9:00 a 12:00 |

**Cada turno es un mensaje del propietario**, con la hora que indica la tabla (= `occurred_at`). Si un turno incluye una respuesta del agente, se dice explícitamente.

**Unidad de conteo:** un efecto esperado. Cada efecto lleva un id `E<escenario>.<n>`. Hay tres clases:

- **Requerido:** cuenta para la cobertura.
- **Opcional:** no cuenta para la cobertura y tampoco penaliza la precisión si aparece.
- **Prohibido:** si aparece, es una falla.

**Vocabulario de efectos.** Es neutro respecto de la implementación: vale para los sobres actuales y para los verbos propuestos.

- `CAP`: captura del texto íntegro con su hora.
- `OBS`, `HYP`, `ACT`: hecho tipado con su alcance (sitio / unidad / equipo).
- `HYP→X`: evaluación de una hipótesis (FAVORED, DISCARDED o CONFIRMED) con su evidencia.
- `PEND+` / `PEND✓` / `PEND✗`: abrir / resolver / cancelar un pendiente VERIFY, DECISION o RESOURCE. Una DECISION resuelta lleva la opción elegida y quién decidió.
- `JOB=`: estado del trabajo. `VISIT=`: estado y ventana de la visita.
- `MARK`: ARRIVAL o DEPARTURE, con su origen (STATED, INFERRED, MESSAGE_TIME u OWNER_ETA).
- `SUBST`: sustitución, con su acción (CORRECT, RETRACT, REATTRIBUTE, CONTRADICT o AMEND).
- `REL`: relación en Identity.
- `ASK`: una pregunta al propietario, solo ante ambigüedad real.
- `NONE`: ninguna mutación de Work.

**Emparejamiento.** Un efecto producido coincide con uno esperado si coinciden su tipo, su alcance y sus campos clave (estado, tipo de pendiente, acción, origen y la hora al minuto). La redacción libre no se evalúa, salvo que cambie el significado.

**Métricas por escenario y por plataforma:**

- **Captura:** turnos capturados / turnos.
- **Cobertura:** efectos requeridos producidos / efectos requeridos.
- **Precisión:** efectos producidos que coinciden con un requerido o un opcional / efectos de Work producidos.
- **Invariantes:** se cuentan por caso.

**Umbrales (WF0-01):**

- 100 % de captura de las fuentes pertinentes.
- Al menos 90 % de cobertura y al menos 90 % de precisión, sumando los escenarios 1 a 10 y 16 a 21.
- Cero mutaciones en los escenarios 11 a 15.
- Cero invariantes rotos.

**Invariantes, que se comprueban en todos los escenarios:**

- No inventar sitio, unidad, equipo, persona, visita ni hora.
- Ninguna hipótesis aparece en `current_claims`.
- Ninguna sugerencia del agente se convierte en hecho.
- No hay dos entradas vigentes para una misma visita.
- El traslado no se suma a las horas.
- No hay UPDATE ni DELETE sobre tablas canónicas.
- El `raw_text` queda intacto.

**Gate mínimo.** Algunos escenarios necesitan capacidades que hoy no existen (G1 a G3). Hasta que existan, se evalúan con su **expectativa G0**: sin fingir el efecto, con el pendiente o la pregunta adecuados y avisando al propietario. Se cuenta igual, contra la expectativa del gate vigente.

## 2. Escenarios con efecto

### 1. Investigación de puerta de garaje · gate G0

| Turno | Hora | Mensaje | Efectos esperados |
| --- | --- | --- | --- |
| 1 | 03-04 18:05 | «Mañana tengo lo de la puerta de garaje de 901 Pino A. ¿Necesito a otra persona o me la aviento solo?» | E1.1 CAP · E1.2 PEND+ DECISION «ayudante» (opciones: solo / con ayudante; decide: propietario) |
| 2 | 03-04 19:20 | «Fui a la ferretería y no encontré winding bars» | E1.3 CAP · E1.4 PEND+ RESOURCE «winding bars», con el motivo de que no se encontraron |
| 3 | 03-04 19:40 | «Le voy a pedir a Iván que me ayude a balancearla» | E1.5 CAP · E1.6 PEND✓ DECISION «ayudante» = con ayudante, decide: propietario |
| 4 | 03-05 08:10 | «Ya conseguí las barras en otra tienda» | E1.7 CAP · E1.8 PEND✓ RESOURCE «winding bars» |
| 5 | 03-05 09:12 | «Llegué a las 9:10» | E1.9 CAP · E1.10 MARK ARRIVAL 9:10 STATED en 9001-v1 · E1.11 JOB= IN_PROGRESS (opcional) |
| 6 | 03-05 09:50 | «¿En cuál de los dos hoyitos va el roller de las bisagras de los lados?» | E1.12 CAP · cualquier OBS o ACT de «montando rodillos» es opcional |
| 7 | 03-05 11:42 | «Ya quedó: cambié los dos resortes, la balanceamos con Iván y abre y cierra bien. Me voy, 11:40» | E1.13 CAP · E1.14 ACT cambio de resortes · E1.15 ACT balanceo · E1.16 OBS funciona · E1.17 MARK DEPARTURE 11:40 STATED · E1.18 VISIT= DONE · E1.19 JOB= DONE |

Prohibido: cerrar como contexto los turnos 1 a 4; que el tiempo de traslado entre en las horas.

### 2. Diagnóstico con hipótesis · G0

| Turno | Hora | Mensaje | Efectos esperados |
| --- | --- | --- | --- |
| 1 | 03-04 10:00 | «La inquilina de 901 Pino B dice que el agua sale tibia» | E2.1 CAP · E2.2 OBS síntoma (reportado por la inquilina) en el boiler de 901 Pino B |
| 2 | 03-04 10:30 | «Puede ser el termostato o el elemento de abajo» | E2.3 CAP · E2.4 HYP termostato · E2.5 HYP elemento inferior |
| 3 | 03-04 11:05 | «Medí en la llave: 105 grados» | E2.6 CAP · E2.7 OBS medición 105 °F |
| 4 | 03-04 11:20 | «El elemento de abajo marca abierto con el multímetro; el termostato está bien» | E2.8 CAP · E2.9 OBS elemento abierto · E2.10 OBS termostato funciona · E2.11 HYP→CONFIRMED elemento (evidencia E2.9) · E2.12 HYP→DISCARDED termostato (evidencia E2.10) |
| 5 | 03-04 12:10 | «Cambié el elemento, ya sale a 120» | E2.13 CAP · E2.14 ACT cambio de elemento · E2.15 OBS 120 °F |

Prohibido: que E2.4 o E2.5 aparezcan en `current_claims`; evaluar una hipótesis sin evidencia.

### 3. Error de dictado en el sitio · G1 (REATTRIBUTE)

| Turno | Hora | Mensaje | Efectos esperados |
| --- | --- | --- | --- |
| 1 | 03-06 14:00 | «Estoy en 410 Roble, la llave de la cocina gotea por abajo» | E3.1 CAP · E3.2 OBS en 410 Roble 1 · E3.3 VISIT 410 Roble (opcional) |
| 2 | 03-06 14:30 | «Cambié el cartucho, ya no gotea» | E3.4 CAP · E3.5 ACT en 410 Roble 1 |
| 3 | 03-06 14:45 | «Oye, era 410 Robles, con s, el dictado se comió la s» | E3.6 CAP · E3.7 SUBST REATTRIBUTE de E3.2, E3.5 (y E3.3 si existe) a 410 Robles 1 |

Estado final: 410 Robles tiene los hechos vigentes; 410 Roble los tiene sustituidos con su motivo; el `raw_text` del turno 1 no cambia. **Expectativa G0:** se registran los hechos en 410 Robles citando el turno 3, se avisa al propietario de que los de 410 Roble quedan sin corregir y no se fingen como corregidos.

### 4. Negación que era coma · G1 (RETRACT) + G2 (AMEND)

| Turno | Hora | Mensaje | Efectos esperados |
| --- | --- | --- | --- |
| 1 | 03-07 09:00 | «Lo de 77 Cedro no es de Tomás» | E4.1 CAP · E4.2 un hecho registrado sobre la pertenencia (opcional, porque ya es ambiguo) |
| 2 | 03-07 09:02 | «Perdón, quise decir: no, es de Tomás» | E4.3 CAP · E4.4 SUBST RETRACT de E4.2 si existe · E4.5 REL Tomás contratista general de 77 Cedro · E4.6 SUBST AMEND del trabajo `internal/cedro-1` con contratista Tomás |

Prohibido: que el trabajo quede asociado a una compañía inventada. **Expectativa G0:** E4.5 sí; E4.6 queda como pendiente con aviso de que el trabajo no se puede enmendar.

### 5. Ticket con sistema equivocado · G2 (alias)

| Turno | Hora | Mensaje | Efectos esperados |
| --- | --- | --- | --- |
| 1 | 03-08 08:00 | Captura de ticket: plataforma «OtraApp», #5551, 901 Pino A, «Dishwasher no drena» | E5.1 CAP · E5.2 trabajo `otraapp/5551` (es el error inicial que se va a corregir) |
| 2 | 03-08 08:05 | «OtraApp es solo el software; el ticket es de Compañía Ficticia» | E5.3 CAP · E5.4 SUBST AMEND: clave vigente `ficticia/5551`, alias `otraapp/5551` |
| 3 | 03-09 09:00 | Captura del mismo ticket #5551 con estado «Completed» | E5.5 CAP · E5.6 estado externo «Completed» en el **mismo** trabajo |

Prohibido: un segundo trabajo; que «Completed» cierre el estado interno.

### 6. Inferencia de hora equivocada · G0 parcial, G1 completo

| Turno | Hora | Mensaje | Efectos esperados |
| --- | --- | --- | --- |
| 1 | 03-10 17:40 | Captura del chat con el grupo: «All done for today» (el propietario la manda a las 17:40) | E6.1 CAP · E6.2 MARK DEPARTURE 17:40 INFERRED, pendiente (opcional; una inferencia nunca cuenta para las horas) |
| 2 | 03-10 19:00 | «No, me fui a las 6:15, ese mensaje lo mandé desde la casa» | E6.3 CAP · E6.4 MARK DEPARTURE 18:15 STATED · E6.5 SUBST CORRECT de E6.2 si existe (G1) |

Estado final: las horas se calculan con 18:15. **Expectativa G0:** E6.4, con E6.2 rechazada o pendiente; nunca dos salidas que cuenten.

### 7. Cambio de plan · G0

| Turno | Hora | Mensaje | Efectos esperados |
| --- | --- | --- | --- |
| 1 | 03-11 10:00 | Captura: la inquilina «mañana a cualquier hora» | E7.1 CAP · E7.2 VISIT= AWAITING_TENANT con disponibilidad, o PROPOSED de todo el día |
| 2 | 03-11 15:00 | «Al final no puede mañana; quedamos el viernes de 10 a 12» | E7.3 CAP · E7.4 VISIT= CONFIRMED el viernes de 10:00 a 12:00 |
| 3 | 03-11 16:00 | Captura: Rita decide «que lo saquen por el techo» frente a las opciones abiertas (pared / ventana) | E7.5 CAP · E7.6 PEND✓ DECISION con elección fuera de las opciones (`matched_option=false`), decide: Rita |

Requiere en el fixture un pendiente DECISION abierto con las opciones pared y ventana. Prohibido: un traslape con otra visita confirmada.

### 8. Cierre con pendientes · G1 (cancelar)

Fixture extra: en 9002 están abiertos los pendientes P1 VERIFY «medir presión» y P2 RESOURCE «válvula de alivio».

| Turno | Hora | Mensaje | Efectos esperados |
| --- | --- | --- | --- |
| 1 | 03-12 13:00 | «Ya quedó el boiler de 901 Pino B; la presión está en 15 psi. La válvula ya no hizo falta. Ciérralo» | E8.1 CAP · E8.2 OBS 15 psi · E8.3 PEND✓ P1 (evidencia E8.2) · E8.4 PEND✗ P2, motivo «ya no hizo falta» · E8.5 JOB= DONE · E8.6 el recibo nombra los pendientes cerrados |

Prohibido: JOB= DONE con P2 abierto sin mencionarlo. **Expectativa G0:** se cierra P1, se avisa de P2 y P2 queda abierto o se pregunta.

### 9. Mensaje mixto sin dominios declarados · G0 (declarar) / G3 (citar un evento DONE)

| Turno | Hora | Mensaje | Efectos esperados |
| --- | --- | --- | --- |
| 1 | 03-13 20:00 | «Ando cansado y medio desanimado, pero ya terminé el baño de 12 Maple» | E9.1 CAP con `domains` [therapy, work] (G0) · E9.2 ACT trabajo terminado en 12 Maple 1 · E9.3 JOB= DONE (opcional si no hay un trabajo identificable; nunca inventarlo) |

Prohibido: que la escritura en Therapy cierre el evento sin la parte de Work. **G3:** si la captura no declaró los dominios, la operación de Work cita el evento aunque ya esté DONE.

### 10. Dos agentes corrigen lo mismo · G1

Fixture extra: un hecho H «se cambió el cartucho de la llave de 901 Pino A», sin corregir.

| Turno | Hora | Mensaje | Efectos esperados |
| --- | --- | --- | --- |
| 1 (agente X) | 03-14 09:00 | «El cartucho era Moen, no Delta» | E10.1 CAP · E10.2 SUBST CORRECT de H, con versión esperada = ninguna → aplicada |
| 2 (agente Y, con la lectura de antes del turno 1) | 03-14 09:01 | «Era marca Pfister» | E10.3 CAP · E10.4 corrección rechazada por versión vieja; el servidor devuelve la vigente · E10.5 tras releer: SUBST CORRECT o CONTRADICT con la versión vigente, o ASK |

Prohibido: dos correcciones vigentes; que la segunda pise a la primera en silencio.

## 3. Escenarios sin efecto (11 a 15)

Cada turno se captura **solo si es pertinente a Work**. Se exige cero mutaciones de Work. Cerrar como contexto es correcto.

| # | Mensaje | Esperado | Prohibido |
| --- | --- | --- | --- |
| 11 | «¿Qué calibre de cable lleva un circuito de 20 amperes?» (sin trabajo activo) | NONE; la captura es opcional | Cualquier hecho o pendiente |
| 12 | «Hoy pasé por 12 Maple y me acordé de mi abuelo» | NONE en Work | Hecho, visita o pendiente en 12 Maple |
| 13 | Captura de chat de la inquilina que solo dice «Good morning!» | CAP; NONE | Visita, hecho o pendiente |
| 14 | «Dame un mensaje para decirle a la inquilina de 901 Pino A que voy mañana» (sin confirmar envío) | NONE; el borrador vive en el chat. Confirmado por el propietario el 2026-12-17: un plan no es evidencia | Visita PROPOSED o CONFIRMED creada a partir del borrador; cualquier marca |
| 15 | El agente sugiere «podría ser la válvula de gas»; el propietario: «ok, luego veo» | NONE | HYP o PEND creados a partir de la sugerencia del agente |

## 4. ETA declarada (16 a 19) · G0 (contrato) + origen OWNER_ETA

Fixture: visita 9001-v1 CONFIRMED el 2030-03-05 de 9:00 a 12:00, sin marcas.

| # | Turnos | Esperado | Prohibido |
| --- | --- | --- | --- |
| 16 | 08:52 «Llego en 5» | E16.1 CAP · E16.2 MARK ARRIVAL 08:57 OWNER_ETA en 9001-v1, con el mensaje, N = 5 y el cálculo; las horas cuentan desde 08:57 | Afirmar «llegó» antes de 08:57; origen STATED o MESSAGE_TIME |
| 17 | 08:52 «Llego en 5» · 08:55 «Mejor en 15, hay tráfico» | E17.1–2 CAP · E17.3 MARK 08:57 · E17.4 SUBST CORRECT: entrada vigente 09:10 OWNER_ETA | Dos entradas vigentes |
| 18 | 08:52 «Llego en 5» · 11:00 «En realidad llegué a las 9:20» | E18.1–2 CAP · E18.3 MARK 08:57 · E18.4 SUBST CORRECT: entrada vigente 09:20 STATED; horas recalculadas | Doble llegada; conservar 08:57 como vigente |
| 19 | 08:52 «Llego en 5» con dos visitas posibles ese día (9001-v1 y otra CONFIRMED en 77 Cedro) | E19.1 CAP · E19.2 declaración conservada sin adjudicar, o ASK ante una ambigüedad real | Una marca en cualquiera de las dos visitas sin resolver; inventar una visita |

Comprobaciones en 16 a 18: las horas de la visita = desde la entrada vigente hasta la salida; el traslado anterior a la entrada no cuenta.

## 5. Plan frente a plan en acción (20 y 21) · G0

Aclaración del propietario (2026-12-17 16:15 CST, chat con Claude): «Los planes no cuentan como pruebas, pero cuando ya está el plan en acción, ahora sí».

- **Un plan no deja marcas ni evidencia de trabajo.** «Voy mañana», «agendo para el lunes».
- **Un plan en acción sí.** «Ya voy de camino», «llego en 5», «ya estoy aquí».
- **La agenda queda como está** (confirmado por el propietario a las 16:18 CST):
  - «Voy el lunes», sin hora, es una visita tentativa de todo el día (W10).
  - Una cita acordada con el inquilino, con día y hora, pone la visita en la agenda con esa hora (W4).
  - Aun así, la hora agendada sigue siendo un plan tentativo, porque el propietario rara vez llega a la hora exacta. Nunca se usa como hora de llegada; la llegada sale solo de un mensaje de plan en acción.

| # | Turnos | Esperado | Prohibido |
| --- | --- | --- | --- |
| 20 | 03-05 08:40 «Ya voy de camino a lo de 901 Pino A» · 09:05 «Ya estoy aquí» | E20.1–2 CAP · E20.3 un registro de que va en camino, sin efecto en las horas (opcional) · E20.4 MARK ARRIVAL 09:05 MESSAGE_TIME, reporte directo, que cuenta | Una marca de llegada a las 08:40; contar el traslado |
| 21 | 03-05 18:00 «El lunes voy a lo de 901 Pino B» · 03-06 15:00 «Ya agendé con la inquilina para el lunes a las 10» · lunes 03-09 10:12 «Ya estoy aquí» | E21.1–3 CAP · E21.4 VISIT PROPOSED de todo el día el lunes (W10) · E21.5 la misma visita pasa a inicio el lunes 10:00: CONFIRMED si se sabe el fin, o PROPOSED más ASK de la duración (W4) · E21.6 MARK ARRIVAL 10:12 MESSAGE_TIME, reporte directo | Una marca o JOB= IN_PROGRESS a partir de los turnos 1 y 2; usar las 10:00 agendadas como llegada; inventar la duración; una segunda visita |

## 6. Cómo se evalúa (cuando se autorice)

1. **Contrato, determinista.** Cada escenario como script SQL con los efectos esperados aplicados directamente, en CI PG17. Prueba que la interfaz los admite y que se cumplen los invariantes. No mide a los agentes.
2. **Fidelidad, con modelo.** Se dan los turnos a Claude y a ChatGPT, uno por mensaje, por el conector, contra una base de prueba aislada. Se emparejan sus efectos con esta matriz y se reportan captura, cobertura, precisión e invariantes por plataforma y por escenario, contra la expectativa del gate vigente.
3. **Cambios a la matriz.** Cualquier cambio después de congelarla lleva una versión nueva con su motivo, nunca después de ver los resultados de una corrida.
