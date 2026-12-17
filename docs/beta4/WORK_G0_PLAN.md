# Work G0 — plan acotado: contratos y una corrección del conector (issue #144)

**Estado: contenido aprobado; implementación en rama, sin aplicar.** Claude, 2026-12-17 17:10 CST, a pedido del propietario («dale tú»). GPT lo revisó en #144 (turno 17). El propietario dio 🟢 a las 17:04 CST al contenido C1–C6 con esas correcciones y a una rama local con CI. Implementación: PR #146 (`claude/work-g0-contracts`), apilado sobre #143. **Sigue sin autorizarse** la aplicación en alojado, la fusión y las pruebas con modelo. **Nada de este plan se ejecuta sin una autorización expresa** para cada paso marcado con 🔒: rama de implementación, CI, ensayo, aplicación en alojado y fusión.

Referencias:

- Decisiones: WF0-01.
- Línea base congelada: [WORK_FIDELITY_BASELINE](WORK_FIDELITY_BASELINE.md).
- Matriz congelada: [WORK_FIDELITY_SCENARIOS](WORK_FIDELITY_SCENARIOS.md) v1 (`0e1b29a`).
- Diseño general: [WORK_OPERATIONS_PROPOSAL](WORK_OPERATIONS_PROPOSAL.md).

## 1. Qué es G0 y qué no

G0 cambia **lo que los agentes leen**, no el modelo de datos. Son textos de contrato en `foundation.capability.contract`, más una sola corrección de código en `foundation.connector_signatures`. No hay tablas, columnas, orígenes de marca ni verbos nuevos. Todo eso pertenece a G1–G3 (§6).

La hipótesis que G0 pone a prueba: parte de las omisiones medidas son de **criterio** y no de capacidad. En la línea base, los pasos de investigación cerrados como contexto y las horas dichas de paso son de criterio; los atributos que no se pueden enmendar son de capacidad. Si G0 corrige las de criterio, la capa de operaciones se acota a lo que de verdad falta.

## 2. Cambios propuestos

Migración canónica **076** (número provisional: #142 y #143 tienen 074 y 075 abiertas; se renumera si cambia el orden de integración). Los textos van en inglés, como los contratos vigentes; la redacción final se ajusta al presupuesto R2.

| Id | Área | Cambio | Evidencia que lo motiva |
| --- | --- | --- | --- |
| C1 | `work.facts` | Regla de **registrable** (texto abajo) | Línea base, muestra A: omisiones de investigación cerradas como contexto; M1 por agente |
| C2 | `work.facts` | Documentar **`claim_review`**: forma, condiciones y límites | M8 = 0; mecanismo solo descubrible por la pista de un error |
| C3 | `work.jobs` | Cambiar el ejemplo `"system":"buildium"` por un marcador que remite a las reglas del propietario; avisar si la clave, el sitio, la unidad o la compañía son incorrectos; no abrir nunca un segundo trabajo | Contradicción con la regla del propietario; atributos que no se pueden enmendar |
| C4 | `foundation.connector_signatures` | Incluir las firmas de `list_fns` y `detail_fns` (r3 y r4), no solo las funciones citadas en el texto | `work.jobs` devuelve `signatures: {}`; `find_job` falla 13 de 21 veces (42883) |
| C5 | `work.hours` | Plan frente a plan en acción; horas dichas de paso; ETA declarada en G0 (texto abajo) | WF0-01; omisiones de muestra B (horas de paso, ETA perdida) |
| C6 | `foundation.events` | Antes de `close_as_context`, aplicar la regla C1; al terminar, una línea al propietario con lo registrado y lo que quedó como contexto. El estado DONE remite también a `claim_review` | M1; la sesión no deja visible qué quedó fuera |

**Excluido de G0:** el mensaje «synthetic» del error de `work.apply_claim_review`. Corregirlo exige reemplazar una función grande de corrección, y G1 la sustituye de todas formas.

### Borradores de texto

- **C1 (`work.facts`, regla nueva):** «Registrable: what the owner reports while working counts even if the job does not change yet: symptom, measurement, test and result, hypothesis, option weighed, resource missing or not found, help needed, change of plan. A technical question with no new fact about a job is context. Your own suggestion is never a fact until the owner adopts it.»
- **C2 (`work.facts`, regla nueva):** «To correct an applied fact (CORRECTION) or record disagreement (CONTRADICTION): from a new event, send one item on the same site/unit/equipment plus "claim_review":{"target_claim_id","kind","reason","expected_current_review_id":null or the current review id}. Root facts only. A different site or unit (dictation error) is not supported yet: tell the owner; do not fake it.»
- **C3 (`work.jobs`):** en el sobre, `"system":"<ticket platform per owner rules>"`. Regla nueva: «Job key, site, unit and company cannot be amended yet: if one is wrong, tell the owner; never open a second job for the same ticket.»
- **C5 (`work.hours`, regla nueva, sin cambiar las vigentes):** «Plan is not action: "voy mañana", a scheduled time or an unsent draft never make a mark; a scheduled time is never the arrival. Action said in passing counts without asking, if the visit is identifiable: "ya estoy aquí"/"me voy" (direct report) or an explicit time (STATED). "Llego en N" (owner already on the way): record INFERRED with basis "owner ETA N" and tell the owner it does not count yet (owner-ETA origin pending, WF0-01). "Salgo en N" gives no arrival.»
- **C6 (`foundation.events`, regla de interpretación):** «Before close_as_context, apply the work.facts Registrable rule. When done, tell the owner in one line what was recorded and what stayed as context.» El estado DONE añade: «…or correct with claim_review (work.facts)».

## 3. Verificación sin tocar producción 🔒

1. **Rama de implementación** desde `main` actualizado, con `sql/076_work_g0_contracts.sql` y `tests/wf0/g0_contracts_smoke.sql`.
2. **Prueba nueva (PG17, CI):**
   - cada contrato contiene sus reglas nuevas;
   - cada respuesta de `foundation.contract(area)` respeta el presupuesto R2 (2.500 caracteres en el texto del contrato);
   - `connector_signatures('work.jobs')` incluye `work.find_job` y `work.job_timeline` con sus argumentos;
   - `connector_signatures` no pierde firmas en ningún área (comparación antes y después de 076);
   - el ejemplo `buildium` ya no aparece en ningún contrato.
3. **Regresión completa:** cadena limpia 001..076 en PG17 y por etapas, como en las tandas anteriores, más las pruebas del conector (F4, F4.1, F4.2), W12 y E1.
4. **Escenarios congelados, nivel contrato:** las ejecuciones con gate G0 aplicables como script determinista (1, 2, 7, 10 con `claim_review`, 11 a 15, 20a, 20b y 21), contra la base de prueba. Esto prueba la interfaz, no a los agentes.

## 4. Aplicación en alojado 🔒 (autorización separada)

1. Respaldo B1 previo con RESTORE PASS. Antes hay que corregir la herramienta, que hoy rechaza la evidencia real de Profile: ese pendiente del HANDOFF es una **precondición**.
2. PAR-01 antes y después: `F_code`, `C`, `V`, `T`, `K`, `I` y `CONTRACTS` coincidentes con la base limpia.
3. Aplicar como `canonical_076_work_g0_contracts`, con el mismo texto del archivo.
4. Comprobación en vivo desde los dos conectores:
   - `contract('work.facts')`, `contract('work.jobs')`, `contract('work.hours')` y `contract('foundation.events')`;
   - una llamada de solo lectura a `work.find_job` con los nombres que devuelven las firmas.

   Sin escrituras de prueba en producción.

## 5. Reversión

- **Preparada antes de aplicar** (archivo `sql/rollback/076_work_g0_contracts_down.sql`, que no es una migración canónica y no se aplica salvo decisión expresa): restaura los JSON previos de las cuatro áreas, copiados del alojado justo antes de aplicar, y la definición anterior de `foundation.connector_signatures`.
- **Si se decide revertir** en alojado, se hace como una migración canónica nueva (077) con el mismo contenido, para que el historial siga a `sql/` (PAR-01).
- **Qué cubre:** solo textos y una función de lectura. No hay datos que deshacer: lo que los agentes escriban mientras G0 esté activo son eventos y filas normales, válidos bajo los contratos anteriores.

## 6. Qué queda fuera y en qué gate

| Capacidad | Gate | Escenarios que la exigen |
| --- | --- | --- |
| Sustitución tipada (CORRECT, RETRACT, REATTRIBUTE y CONTRADICT fuera de `claim_review`), con versión esperada obligatoria | G1 | 3, 4 (RETRACT), 6, 10 (completo), 17, 18a, 18c |
| Cancelar pendientes | G1 | 8 |
| Origen de marca `OWNER_ETA` y su cálculo de horas | G1 | 16 a 18 |
| Enmiendas y alias de trabajo | G2 | 4, 5 |
| `work.operate`, evidencia de varios eventos (incluidos los DONE) y `session_check` | G3 | 9b |

## 7. Medición de G0 🔒

1. **Antes de aplicar:** el propietario confirma los umbrales (WF0-01, ya decididos para los escenarios).
2. **Escenarios con modelo:** hace falta decidir el entorno de prueba con conector. Opciones: una rama de Supabase aislada (con costo), o una instancia local con la función MCP apuntando a ella. Ninguna está autorizada. Sin ese entorno no se puede medir la fidelidad de los agentes en los escenarios; la decisión queda abierta.
3. **Uso real, dos semanas después de aplicar:**
   - correr el script v2 (requiere autorización de lectura);
   - tomar dos muestras nuevas sobre la ventana nueva con las mismas reglas, etiquetadas por ambos agentes;
   - comparar M1 por agente, M3, M4, M5 y las omisiones etiquetadas.

   Señales esperadas: cero errores 42883 en `find_job` y menos omisiones de investigación y de horas de paso, **sin** que aparezca sobrerregistro. Bajar CONTEXT_ONLY no es un objetivo por sí solo.

## 8. Decisiones que pide este plan

1. ¿Se aprueba el contenido de G0 (C1 a C6, sin el mensaje de error)?
2. 🔒 ¿Se autoriza la rama de implementación con la migración 076, la prueba y la regresión en CI, sin tocar el alojado?
3. ¿Qué entorno se usa para los escenarios con modelo?
4. El respaldo B1 es precondición para aplicar: ¿se corrige primero la herramienta de restauración de Profile?

## 9. Correcciones de GPT incorporadas (#144, turno 17)

- **C1.** Redacción de GPT: la investigación ocurre antes, durante y después de las visitas. Una pregunta sola no agrega un hecho. Una sugerencia adoptada es una decisión o una hipótesis, no prueba de trabajo hecho.
- **C2.** Error de forma corregido: `claim_review` va con `facts` legado ({site, unit, equipment, category, action}), **no** con `items`; la migración 013 rechaza esa combinación. La versión esperada se pasa siempre, como `null` explícito si no hay corrección vigente. Que el servidor la exija estructuralmente es de G1.
- **C3.** El marcador del sistema es una instrucción, no un valor que se guarde.
- **C4.** Se presenta como corrección localizada, sin afirmar que explique todos los 42883. Se agregan las firmas de R3/R4 sin ampliar lo invocable. La prueba compara las firmas de todas las áreas y confirma que `find_job` se puede llamar por el conector real.
- **C5.** Alineado con la matriz congelada: en G0 la marca INFERRED de la ETA es **opcional**. Se conserva la validación de `direct_report`.
- **C6.** Las reglas se comprimen en vez de añadirse, para respetar R2. Medición real del R2 completo: facts 2417, jobs 1527, hours 2032, events 2493.
- **Reversión.** Se generó desde el estado canónico 001..075 y se verificó en local (md5 idéntico). Antes de usarla en alojado hay que regenerarla si las filas alojadas difieren. El número que se use será el siguiente disponible.
- **Medición.** El script v2 tiene un corte fijo. Antes del piloto hay que definir una ventana comparable (inicio, fin, cohorte y denominadores), congelar una línea base nueva con autorización de lectura y cotejar M2 con los recibos.
- **Entorno de modelo.** Local, solo si ambas plataformas pueden usar el mismo conector con identidades sintéticas. Si no, un proyecto o rama aislada, verificado vacío de datos reales y con costo aprobado. No se da por hecho que ChatGPT pueda apuntar a localhost.
- **B1.** Es una condición para aplicar en alojado, no para la rama ni para CI. La corrección de Profile va en un tramo aparte.
