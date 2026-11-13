# GOALS — Ariel OS Beta 4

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
