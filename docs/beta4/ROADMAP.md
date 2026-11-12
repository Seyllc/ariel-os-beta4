# ROADMAP — Ariel OS Beta 4

Estado general: **diseño preparado; implementación no iniciada.** Nada de Beta 3 debe ser modificado durante el desarrollo de Beta 4 sin autorización explícita por operación.

## Tramo 1 — Bootstrap y continuidad (COMPLETADO EN RAMA; REVISIÓN PENDIENTE)

**Objetivo:** crear/verificar repositorio privado, validar acceso de lectura a fuentes y persistir contexto mínimo.

**Verificado por Codex al 2026-11-11:** repo privado, base `main=583d80636c738e3963027793ca213391911cc9bc`, rama nueva `docs/tramo-1-codex-20261111` con push inicial confirmado. CORE v1.0 rige **todo Ariel OS**. Probe → bootstrap → cuatro políticas recuperados con transacciones de solo lectura; decisiones y arquitectura consultadas progresivamente; siete esquemas inspeccionados por metadatos. Fuentes en [SOURCES](SOURCES.md) y [consultas reproducibles](evidence/2026-11-11-tramo1.md); discrepancias C01–C06 en [DECISIONS](DECISIONS.md#contraste-de-fuentes-en-tramo-1-2026-11-11).

**Criterios de cierre cumplidos:** fuentes/políticas verificadas, contradicciones C01–C06 visibles, HANDOFF vigente, validación documental y checkpoint remoto `38bf89e6d34a7c3ea5506b97c8ff31230fbad418` comprobados; [PR #1](https://github.com/Seyllc/ariel-os-beta4/pull/1) abierta hacia `main`, sin merge. El commit posterior que registra este cierre se identifica por el HEAD de esa PR y se comprueba con la secuencia de HANDOFF. La revisión/integración permanece pendiente de autorización; no impide el cierre técnico de Tramo 1, cuyo criterio exige PR preparada. **Tramo 2 no iniciado.**

**Cierre:** repo privado con commit remoto verificado; políticas resumidas y clasificadas en SOURCES; conflictos visibles; HANDOFF actualizado; cero escrituras en Beta 3. **No implementar SQL.**

## Tramo 2 — Contratos y límites + diagnóstico de ingesta

**Objetivo:** identificar autoridades de datos, dependencias de módulos y causas verificadas de eventos pendientes en Beta 3.

Tareas: arquitectura y contratos de Foundation/Identity/Runtime, **incluidos `FR-ROUTE` y `FR-RETRIEVAL` con pruebas de clasificación multidominio, contexto histórico, procedencia y aislamiento**; leer decisiones necesarias; inspección read-only de esquemas `identity`, `work`, `projects`, `relations`, `communication`, `system_b2`, `admin`; investigar agregados por estado, clasificaciones, fallas de identidad y workers en `system_b2.ingestion_inbox`; identificar causas probadas vs hipótesis; especificar máquinas de estados, confirmaciones e identidad; proponer plazos de liveness y pruebas.

**Cierre:** crear `GOALS.md` y `ARCHITECTURE.md`; **actualizar `DECISIONS.md` existente preservando decisiones aprobadas**; diagnóstico read-only de ingesta con fuentes y conflictos; contratos propuestos de router, retrieval, autoridades y estado técnico de incidentes; pruebas diseñadas (no implementadas) y commit/push a rama para revisión. Si sobrepasa contexto, dividir Tramo 2 en subtramos sin saltar el handoff.

## Tramo 3 — Modelo físico Foundation/Identity

**Objetivo:** traducir contratos aprobados a SQL versionado y pruebas en entorno aislado.

**Cierre:** esquema y restricciones, identidad, fixtures sintéticos, pruebas verificadas, commit/push; ninguna migración de producción.

## Paquetes posteriores (orden según dependencias)

- **P4-ING — Ingestion/Event Lifecycle:** tres resultados **semánticos** estables (`APPLIED`, `REJECTED`, `AWAITING_CONFIRMATION`); incidentes técnicos operacionales pendientes con watchdog, reintentos y recuperación, sin rechazo ficticio ni eventos abandonados.
- **P4-IDENTITY — Identity Proposals:** desconocidos/ambiguos; nuevas unidades bajo edificios conocidos; propuestas, confirmación e idempotencia.
- **P4-POLICY — B+ Evidence/Policy/Execution:** reglas de autonomía autorizadas por el propietario, ámbitos estrechos, auditoría, revocación global.
- **P4-CONFIRM — Bandeja híbrida:** preguntas bloqueantes en línea, pendientes compartidos, deduplicación y reanudación.
- **P4-RUNTIME — Universal Agent Continuity:** ChatGPT, Claude, Codex y otros clientes; `FR-ROUTE` multidominio y `FR-RETRIEVAL` progresivo R0–R4; procedencia, control de agentes, privacidad y concurrencia.
- **P4-REL — Relations/Operational Retrieval:** patrón de reparaciones entre propiedades, sin grafo paralelo.
- **P4-WORK/PROJECTS/ADMIN/etc. — Dominios:** cada módulo con autoridad canónica y contratos explícitos.
- **P4-GPS — GPS, Time & Travel:** ubicación, tiempo, traslados y facturabilidad con consentimiento y privacidad; no antes de cerrar diseño de seguridad.
- **P4-CUTOVER — Validación y migración de datos:** **fuera de alcance actual**, no autorizado; no ejecutar sin nueva decisión explícita.

## Regla de cierre

Cada tramo: objetivo, límites, fuentes, pruebas, evidencia, commit remoto a rama de tarea y HANDOFF con secciones fijas; revisión/autorización antes de integrar a `main`. No declarar PASS sin ejecutar la prueba.
