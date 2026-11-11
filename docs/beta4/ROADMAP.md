# ROADMAP — Ariel OS Beta 4

Estado general: **diseño preparado; implementación no iniciada.** Nada de Beta 3 debe ser modificado durante el desarrollo de Beta 4 sin autorización explícita por operación.

## Tramo 1 — Bootstrap y continuidad (EN CURSO)

**Objetivo:** crear/verificar repositorio privado, validar acceso de lectura a fuentes y persistir contexto mínimo.

**Verificado al 2026-11-11:** repositorio `Seyllc/ariel-os-beta4` privado creado, con permisos de escritura y documentación inicial publicada. CORE v1.0 aprobado como **primer documento rector de todo Ariel OS**. Esta verificación NO equivale al cierre del tramo.

Tareas restantes: (1) verificar Codex contra el remoto privado y el push; (2) `public.ariel_os_probe()` seguido de `public.ariel_os_bootstrap_r0()`; (3) recuperar selectivamente `write_policy`, `checkpoint_policy`, `deep_source_policy`, `fallback_policy`; (4) consultar títulos/índices de decisiones y arquitectura, nunca documentos masivos por defecto; (5) conciliar el paquete documental con el CORE v1.0 y registrar discrepancias; (6) actualizar SOURCES y HANDOFF con evidencia; (7) commit/push.

**Cierre:** repo privado con commit remoto verificado; políticas resumidas y clasificadas en SOURCES; conflictos visibles; HANDOFF actualizado; cero escrituras en Beta 3. **No implementar SQL.**

## Tramo 2 — Contratos y límites + diagnóstico de ingesta

**Objetivo:** identificar autoridades de datos, dependencias de módulos y causas verificadas de eventos pendientes en Beta 3.

Tareas: arquitectura y contratos de Foundation/Identity/Runtime; leer decisiones necesarias; inspección read-only de esquemas `identity`, `work`, `projects`, `relations`, `communication`, `system_b2`, `admin`; investigar agregados por estado, clasificaciones, fallas de identidad y workers en `system_b2.ingestion_inbox`; identificar causas probadas vs hipótesis; especificar máquinas de estados, confirmaciones e identidad; proponer plazos de liveness y pruebas.

**Cierre:** `GOALS.md`, `ARCHITECTURE.md`, `DECISIONS.md` y diagnóstico de ingesta con fuentes y conflictos; contratos propuestos; commit/push. Si sobrepasa contexto, dividir Tramo 2 en subtramos sin saltar el handoff.

## Tramo 3 — Modelo físico Foundation/Identity

**Objetivo:** traducir contratos aprobados a SQL versionado y pruebas en entorno aislado.

**Cierre:** esquema y restricciones, identidad, fixtures sintéticos, pruebas verificadas, commit/push; ninguna migración de producción.

## Paquetes posteriores (orden según dependencias)

- **P4-ING — Ingestion/Event Lifecycle:** resultados estables (`APPLIED`, `REJECTED`, `AWAITING_CONFIRMATION`), watchdog, reintentos y recuperación, sin eventos técnicamente abandonados.
- **P4-IDENTITY — Identity Proposals:** desconocidos/ambiguos; nuevas unidades bajo edificios conocidos; propuestas, confirmación e idempotencia.
- **P4-POLICY — B+ Evidence/Policy/Execution:** reglas de autonomía autorizadas por el propietario, ámbitos estrechos, auditoría, revocación global.
- **P4-CONFIRM — Bandeja híbrida:** preguntas bloqueantes en línea, pendientes compartidos, deduplicación y reanudación.
- **P4-RUNTIME — Universal Agent Continuity:** ChatGPT, Claude, Codex y otros clientes, contexto R0–R4, control de agentes y concurrencia.
- **P4-REL — Relations/Operational Retrieval:** patrón de reparaciones entre propiedades, sin grafo paralelo.
- **P4-WORK/PROJECTS/ADMIN/etc. — Dominios:** cada módulo con autoridad canónica y contratos explícitos.
- **P4-GPS — GPS, Time & Travel:** ubicación, tiempo, traslados y facturabilidad con consentimiento y privacidad; no antes de cerrar diseño de seguridad.
- **P4-CUTOVER — Validación y migración de datos:** **fuera de alcance actual**, no autorizado; no ejecutar sin nueva decisión explícita.

## Regla de cierre

Cada tramo: objetivo, límites, fuentes, pruebas, evidencia, commit remoto y HANDOFF con secciones fijas. No declarar PASS sin ejecutar la prueba.
