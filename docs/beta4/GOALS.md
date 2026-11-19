# GOALS — Ariel OS Beta 4


> **Objetivo operativo actualizado, 2026-11-19 — [DECIDED en sus elecciones arquitectónicas]:** priorizar una Beta 4 mínima **E2E utilizable** con Work como primer dominio, sin depender de él en el núcleo. El nuevo [diseño objetivo P1](E2E_SUPABASE_TARGET.md) establece captura-first, recuperación entre agentes, identidad ambigua, corrección con historial, auditoría y aislamiento. Esta sección es posterior al cierre histórico de 2A que se conserva íntegro más abajo; las autorizaciones limitadas de 2A **no** describen el alcance actual del proyecto.
>
> **Prueba de producto P1 [NOT RUN]:** cinco actos (captura por el canal real desde Android, recuperación interagente, ambigüedad legítima, corrección append-only y denegación segura), diez preguntas de referencia preescritas con dos ambiguas y un evento Personal sintético para demostrar generalidad. Fixtures 821C/706A Bracewood y 313 Magnolia, **sin datos reales**.
>
> **Ruta de entrega:** F0 entorno seguro y reproducible; F1 captura real; F2 Identity; F3 Work mínimo corregible; F4 MCP/P1; F5 piloto/cutover **solo con autorización nueva**. [DECIDED] Proyecto Supabase propio y dedicado P-E2E-01; **datos B**: sintéticos hasta P1, piloto Work real limitado después y solo con permiso; **persistencia B**: canon append-only y estado técnico mutable/auditable; **autenticación C**: Auth propietario + gateway agente + validación Foundation; **reescritura B**: nueva implementación 3A/3AB desde cero, sin portar SQL. El proyecto Supabase dedicado **ya fue creado por autorización expresa** (`lgobfwjdtdnbwcarnlil`, Seyll, Ohio, costo cotizado $0/mes); **no** hay autorización de migrar datos, desplegar código, aceptar cargos posteriores o modificar Beta 3.
>
> **Estado confirmado:** PR #10 (3A) ya fusionada en main; corrección B4-D13 **NOT RUN**. PR #11 (3AB) abierta en draft con SQL sintético **NOT RUN**. El documento físico Supabase propone un diseño distinto y no debe confundirse con código ya validado.


**Edición:** Tramo 2A, cierre documental 2026-11-13. Diseño documental; sin implementación.
**Autoridad:** [CORE v1.0](CORE.md), [decisiones aprobadas](DECISIONS.md) y [requisitos funcionales](FUNCTIONAL_REQUIREMENTS.md). Estado y continuidad: [ROADMAP](ROADMAP.md) / [HANDOFF](HANDOFF.md).

## Alcance autorizado

- [DECIDED] El propietario autorizó únicamente **2A — Autoridades, identidad y límites del Runtime**. Permite esta especificación, actualizar continuidad, commit/push y PR; no permite otras unidades, SQL, migraciones ni Runtime ejecutable.
- [VERIFIED] Tramo 1 integrado en `main` mediante PR #1, merge `c7ec9c2cfa04da4e04f30ab343ac7191bd011147`; comprobado por Git y GitHub. Rama de 2A: `design/tramo-2a-authority-identity`, creada desde ese merge.
- [DECIDED] Beta 3 y el repositorio SSPM-OS conservan solo lectura. Esta unidad utiliza la evidencia ya registrada de Tramo 1; no requiere repetir probe/bootstrap ni diagnosticar ingesta.
- [PROPOSED] La descomposición contractual de [ARCHITECTURE](ARCHITECTURE.md) es candidata a aprobación. Autorizar su elaboración no significa aprobar cada asignación de responsabilidad ni conceder capacidades a agentes.

## Resultados observables de diseño

| Objetivo | Entregable y trazabilidad | Criterio de aceptación documental |
| --- | --- | --- |
| G-2A-01 — Autoridades inequívocas | Matrices A/B y contratos FND/ID/RUN/DOM/REL | Cada componente tiene propiedad canónica, lectura, propuesta/mutación, aprobación, exclusiones, procedencia/corrección y manejo de incertidumbre. |
| G-2A-02 — Gobierno independiente de inferencias | FND, ID; CORE 4.6, B4-D03/D04/D06, FR-AUT/FR-ID | Ningún paso convierte confianza, identidad o clasificación en permiso; resolución canónica precede al efecto de dominio. |
| G-2A-03 — Runtime coordinador | RUN/DOM; CORE 4.5/5.1/5.7, FR-RUN/FR-ROUTE | Cada resultado semántico procede de una autoridad; el Runtime conserva coordinación y referencias, no una copia canónica competidora. |
| G-2A-04 — Aislamiento y continuidad | FND/RUN/DOM; FR-RUN-03/04, FR-RETRIEVAL-03/07 | Otro agente puede reconstruir solo el estado permitido; denegación no expone existencia sensible, payloads, candidatos ni motivos restringidos. |
| G-2A-05 — Contradicciones acotadas | C02/C04/C06 y pendientes P-2A | Versiones observadas no implican equivalencia; técnico/semántico/humano separados; relaciones siguen B4-D10; pendientes no se presentan como decisiones. |
| G-2A-06 — Verificación futura preparada | Escenarios S01–S19 | Cada contrato tiene invariantes y escenarios sintéticos con resultados y fallos observables. Estado de ejecución explícito. |

[PROPOSED] Estos criterios evalúan la suficiencia del documento para revisión. No sustituyen la conformidad de una implementación. Los escenarios se **diseñan**, no se ejecutan en 2A.

## Exclusiones y dependencias posteriores

- [DECIDED] 2B: diagnóstico detallado de ingesta; en 2A no se leen eventos/errores operativos ni se infieren causas de estancamiento.
- [DECIDED] 2C y demás unidades: no iniciadas. La frontera mínima de identidad sí es entregable de 2A; algoritmos, resolución detallada y diseño de mecanismos permanecen fuera de esta unidad.
- [DECIDED] 2E: modelo detallado de relaciones; aquí solo se delimita su autoridad conforme a CORE/B4-D10, sin tablas, predicados definitivos, índices o profundidad de recorridos.
- [UNKNOWN] Mecanismo de autenticación, representación física de políticas, revocación concurrente, atomicidad entre autoridades, parámetros de retención, plazos y presupuestos de retrieval. Se identifican como dependencias de implementación, no se eligen en esta unidad.
- [DECIDED] GPS, exposición pública, multi-tenancy, migración de datos y ejecución SQL no forman parte de 2A.

## Cierre de 2A

[PROPOSED] Cerrar la entrega documental cuando G-2A-01–06 tengan cobertura revisada, las decisiones previas estén preservadas, SOURCES/ROADMAP/HANDOFF reflejen la base y el alcance, y exista commit remoto comprobado con PR. La aprobación de contratos pendientes y el inicio de 2B requieren autorización separada.

[DECIDED] Detenerse después de la entrega. La primera acción recomendada para una futura 2B autorizada es verificar las columnas y contratos de ingesta pertinentes antes de obtener conteos agregados por estado/antigüedad; no exportar payloads ni ejecutar recuperación.
