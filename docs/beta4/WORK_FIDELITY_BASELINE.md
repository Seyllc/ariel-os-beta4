# Work — línea base de fidelidad (issue #144)

**Estado: [EVIDENCE — solo lectura]**. Corte `p_until` = **2026-12-17 15:35 CST** (21:35 UTC), igual al momento real de observación: no es una instantánea futura. Alojado `lgobfwjdtdnbwcarnlil`; `main` en `e0e9c84` (migración canónica 073). Versiones de los contratos vivos ese día: `work.facts` 327ed07d, `work.jobs` 44267e5d, `work.visits` 9fc4b865, `work.hours` 41541102, `work.history` e4dc0a70, `foundation.events` 32d514e1. Autor: Claude.
**Autorización:** el propietario autorizó el 2026-12-17 a las 15:34 CST una auditoría de solo lectura **excepcional y acotada a esta investigación**. No convierte el SQL libre en vía normal: las lecturas y escrituras operativas siguen por el conector F4.
**Acceso, con transparencia.** La autorización la dio el propietario en el chat de Claude. Se usó así:
- una ejecución del script agregado;
- dos consultas para sacar las muestras de §2, que sí leyeron el texto original de esos 40 eventos para poder etiquetarlos (el texto no se guardó ni se publica);
- una consulta de verificación sobre las 27 revisiones del cierre AJ-01.

Antes de esta autorización, la investigación del 17-dic ya había hecho consultas exploratorias de solo lectura por el conector de Supabase, que el propietario había habilitado antes para revisar la base. GPT señaló en #144 que una transacción READ ONLY no convierte por sí sola una consulta en autorizada. Por eso no se ejecutará ninguna consulta nueva sin otra autorización expresa del propietario.

**Reproducción independiente:** GPT ejecutó una vez el mismo script v1 con el mismo corte y obtuvo los mismos agregados (#144, turno 4). Eso verifica los agregados, no la fidelidad de las definiciones ni las etiquetas de §2.

**Cómo se obtuvo:** `tools/audit/work_fidelity_baseline_v1.sql` (definiciones v1, congelado), ejecutado dentro de `begin transaction read only`. Solo se cuentan datos reales del piloto (`raw_payload ? 'pilot'`). Aquí solo hay conteos agregados: ni texto, ni nombres, ni lugares, ni ids de casos.

Propuesta relacionada: [WORK_OPERATIONS_PROPOSAL](WORK_OPERATIONS_PROPOSAL.md).

## 1. Medidas

El agente se atribuye por `connector_key.label` del `verified_agent_id` de la captura. «Otro» son capturas que no entraron por una llave del conector; en la práctica, las anteriores a F4. La ventana F4 empieza el 2026-12-05 a las 21:15:37 UTC, que es el inicio del registro del conector.

| Id | Medida | ChatGPT | Claude | Otro | Nota |
| --- | --- | --- | --- | --- | --- |
| M1 | Eventos con dominio `work` en DONE cerrados como contexto | 17 / 31 (55 %) | 11 / 78 (14 %) | — | Cifras descriptivas; no se extrapolan |
| M1, semana 50 | idem | 7 / 10 | 9 / 50 | — | |
| M1, semana 51 (hasta el corte) | idem | 10 / 21 | 2 / 28 | — | |
| M1b | Todos los eventos reales cerrados como contexto | 82 / 192 | 42 / 314 | 12 / 272 | Sin denominador de Work; solo contexto |
| M2 | Revisiones Work sin ninguna fila derivada | 1 / 18 | 3 / 142 | 33 / 135 | Las 27 del cierre AJ-01 son de «otro» (05-dic, 03:17–03:27 UTC); sin ellas, «otro» queda en 6 / 108 |
| M5 | `submit_interpretation` fallidas | 3 / 21 (22023) | 25 / 167 (24 × 22023, 1 × 42883) | — | El registro no guarda el mensaje de error |
| M5 | `work.find_job` fallidas | 0 / 1 | 13 / 21 (42883) | — | El contrato `work.jobs` no publica firmas |
| M5 | `work.decide_time_mark` fallidas | 1 / 1 | 4 / 9 | — | |

| Id | Medida global | Valor |
| --- | --- | --- |
| — | Eventos reales hasta el corte | 778 |
| M3 | Pendientes abiertos en trabajos con último estado DONE o CANCELLED | 27 de 54; edad mediana 11 días |
| M4 | Pendientes abiertos cuya pertenencia a un trabajo no se deriva | 18 de 54 (señal, no falla por sí sola) |
| M6 | Hipótesis con más de 7 días y al menos una evaluación (misma cohorte) | 2 de 4 |
| M7 | Eventos reales en WAITING_INTERPRETATION con más de 24 h | 27 **de todos los dominios**, no solo de Work; estado actual, no reconstruido al corte |
| M8 | Correcciones formales (`work.claim_review`) | 0. Oportunidades de corrección observadas en la muestra de §2: 3 (dos correcciones de dictado o atribución y una de compañía del trabajo); las 3 terminaron como notas o registros nuevos |

**Alcance de M1.** Cuenta solo eventos con dominio `work` declarado. M1b es el total de todos los eventos por agente; en v1 no separa los no declarados de los declarados con otros dominios. **Corrección:** el turno 3 de Claude dijo que M7 también se limitaba a Work, y no es así: el script v1 no filtra M7 por dominio (lo detectó GPT).

**Lectura.** M3 y M4 son señales para investigar, no defectos automáticos: un pendiente puede sobrevivir legítimamente al cierre de un trabajo si hay un motivo explícito. M1 es la medida que separa a los agentes: ChatGPT cierra como contexto más de la mitad de los eventos que él mismo declaró de Work. M2 muestra que, desde F4, las revisiones Work sin efecto son raras en ambos agentes. M3 y M4 indican que el estado se atrasa respecto a la conversación. M5 muestra fricción de contrato concentrada en `find_job` y en sobres rechazados. Ningún conteo prueba por sí solo una omisión; para eso está la muestra de §2.

## 2. Muestra etiquetada (40 casos)

Hay dos conjuntos aleatorios con semilla fija, reproducibles al ordenar por `md5(id::text || semilla)`:

- **A.** 20 de los 28 eventos con dominio `work` cerrados como contexto. Semilla `issue144-ctx`; id = `foundation.event.id`.
- **B.** 20 revisiones Work con al menos una fila derivada, de la ventana F4. Semilla `issue144-app`; id = `foundation.interpretation.id`. Son 17 de Claude y 3 de ChatGPT.

**Criterio:**

- **Correcto:** no había nada registrable en Work, o ya estaba registrado en otro evento.
- **Omisión:** había algo registrable según el vocabulario actual de Work, o según la regla propuesta de que la investigación es registrable, y no se registró.
- **Sobrerregistro:** se registró algo que no correspondía.
- **Atribución errónea:** se registró en el sitio, la unidad o el trabajo equivocados.
- **Dudoso:** depende de turnos vecinos que no se revisaron, o la vista estaba truncada.

| Conjunto | Correcto | Omisión | Dudoso | Sobrerregistro | Atribución errónea |
| --- | --- | --- | --- | --- | --- |
| A. Cerrados como contexto | 15 | 3 | 2 | 0 | 0 |
| B. APPLIED con efecto | 15 | 2 | 3 | 0 | 0 |

**Etiquetado independiente de GPT** (autorizado por el propietario; #144, turno 6). GPT etiquetó los mismos 40 casos con las mismas semillas. No fue estrictamente ciego: conocía los agregados de Claude, aunque no sus etiquetas caso por caso.

| Muestra · evaluador | Correcto | Omisión | Dudoso | Sobrerregistro | Atribución errónea |
| --- | --- | --- | --- | --- | --- |
| A · Claude | 15 | 3 | 2 | 0 | 0 |
| A · GPT | 15 | 3 | 2 | 0 | 0 |
| B · Claude (original) | 15 | 2 | 3 | 0 | 0 |
| B · Claude (revisado) | 14 | 3 | 3 | 0 | 0 |
| B · GPT | 14 | 3 | 3 | 0 | 0 |

**Revisión de Claude en B.** Un caso pasó de «correcto» a «omisión». En ese caso una ETA declarada por el propietario se perdió por completo en la interpretación aplicada. Claude lo había tomado como menor porque el contrato de entonces dejaba las ETA como pendientes. GPT lo señaló como omisión de información operativa, y la decisión WF0-01 del propietario confirma que esa ETA era operativa.

**Matriz de acuerdo posterior a revisión.** El cruce se hizo por posición en el orden determinista (#144, turno 11), sin publicar en Git etiquetas por caso. Filas: GPT; columnas: Claude.

| Muestra | Versión de Claude | Acuerdo | κ de Cohen | Desacuerdos |
| --- | --- | --- | --- | --- |
| A | — | 20/20 (100 %) | 1,000 | 0 |
| B | revisada (ETA = omisión) | 14/20 (70 %) | 0,355 | 6: todos correcto frente a dudoso (3 en cada sentido) |
| B | original (ETA = correcto) | 13/20 (65 %) | 0,200 | Los mismos 6 + la ETA |
| Total | revisada | 34/40 (85 %) | 0,656 | 6 |
| Total | original | 33/40 (82,5 %) | 0,585 | 7 |

Los dos evaluadores coinciden en los seis casos de omisión, contando la ETA según la revisión. Los desacuerdos de B son todos entre «correcto» y «dudoso»: falta contexto, no hay contradicción de fondo.

**Esto no es una validación independiente definitiva.** GPT conocía los agregados y patrones de Claude antes de etiquetar. Claude revisó la ETA después del comentario de GPT, con una regla nueva. La muestra no es representativa. κ en B es bajo por la categoría «dudoso»: los casos dudosos necesitan una auditoría con la conversación completa antes de contarse.

Omisiones en la muestra: 5 con las etiquetas originales de Claude y 6 con la revisada; los dudosos suman otros 5. La muestra es exploratoria y no probabilística, así que no se calculan intervalos poblacionales ni se extrapolan tasas.

**Patrones (sin casos):**

- En A, 2 de las 3 omisiones son pasos de investigación de una reparación en curso que el agente cerró como contexto: un recurso que no se consiguió y una necesidad de ayudante. Ambas son de ChatGPT. La tercera es una confirmación del propietario sobre la compañía de varios trabajos que no se pudo aplicar porque el trabajo no admite enmienda (Claude). Además, 3 de los 20 eventos de A eran conversación de diseño de Ariel OS declarada como `work` por error, sin daño.
- En B, con las etiquetas originales de Claude hay 2 omisiones del mismo tipo: una llegada o salida dicha de paso dentro de un mensaje con otro propósito, que no se convirtió en marca de tiempo (una de cada agente). La versión revisada suma una tercera: la ETA declarada que se perdió. Los 3 dudosos se deben a pendientes implícitos no abiertos (2) y a una vista truncada (1).
- No hubo sobrerregistro ni atribución errónea en la muestra.

**Limitaciones:**

- Estas métricas solo ven lo que llegó a Foundation. No miden la fidelidad de captura, es decir, mensajes relevantes que nunca se capturaron. Eso solo lo miden los escenarios sintéticos ([WORK_FIDELITY_SCENARIOS](WORK_FIDELITY_SCENARIOS.md): 21 numerados, 25 ejecuciones) o una conversación real que el propietario aporte para comparar.
- Las muestras son diagnóstico exploratorio de materialización, no una tasa representativa de Work: no están ponderadas ni estratificadas por plataforma, ventana ni tipo de sesión. Además, varios casos comparten conversación (por ejemplo, cuatro casos de A son de la misma investigación de reparación), así que no son independientes.
- «Dudoso» equivale a «no evaluable sin la conversación original».

- Las etiquetas son de Claude y **no están verificadas por el propietario**. El propietario no pidió etiquetar ni elegir casos.
- 17 de las 20 revisiones de B las hizo Claude, así que hay sesgo de autoevaluación.
- La muestra es pequeña y los intervalos son anchos.

Para medir el acuerdo, GPT puede etiquetar los mismos 40 casos (mismas semillas) sin ver estas etiquetas y comparar, si el propietario extiende a GPT esta autorización de lectura.

## 3. Medición después de G0

Volver a correr el mismo script con el nuevo corte después de dos semanas de uso con los contratos de G0, y tomar dos muestras nuevas con las mismas semillas sobre la ventana nueva. Comparar M1 por agente, M3, M4 y M5, y la tasa de omisiones etiquetadas. Los umbrales de éxito los fija el propietario antes de aplicar G0.

## 4. Definiciones v2 (sin ejecutar)

`tools/audit/work_fidelity_baseline.sql` corrige las salvedades que GPT señaló en #144, turno 4. Ejecutarlo requiere una autorización nueva del propietario; hasta entonces sus resultados quedan **NO MEDIDOS**. Se comprobó que compila y corre sobre una base limpia construida con `sql/001..073` en PG16 local (sin datos), nada más.

Cambios respecto de v1:

- **Estados a la fecha del corte.** El estado técnico se toma de la última transición en `foundation.event_transition` antes del corte, no del estado actual. Afecta a M1 y M7.
- **Filas derivadas limitadas al corte.** Cada fila derivada cuenta solo si su propia marca de tiempo es anterior al corte. M2 incluye además `work.job_external_status`.
- **M1b en tres clases:** dominio `work` declarado, solo otros dominios declarados y sin declaración.
- **M7 en dos cifras:** todos los eventos reales y solo los que declaran `work`.
- **M3, M4, M6 y M8 solo con datos del piloto real.** M4 distingue entre la interpretación que no nombra trabajo y el trabajo nombrado que no se encuentra.
- **M5** se presenta como funciones de Work y de eventos, sin denominador «de Work».
- **M2 sigue midiendo ausencia de filas, no el estado semántico del recibo.** Antes de adoptarla hay que compararla con `work.operational_receipts`.

Los resultados v1 de §1 siguen congelados como instantánea del 2026-12-17. Una medición retrospectiva con v2 se reportaría como tal, sin reemplazarlos.

