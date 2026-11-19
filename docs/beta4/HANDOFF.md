# HANDOFF — Ariel OS Beta 4

**Actualizado 2026-11-19. Estado:** priorización E2E / P1 documentada en rama `design/e2e-mvp-supabase-20261119`, pendiente revisión; no aplicada en `main`. Fuente: PDF de 15 páginas *Ariel OS Beta 4 — Diseño base en Supabase (desde cero)* proporcionado por el propietario. Documento objetivo: [E2E_SUPABASE_TARGET](E2E_SUPABASE_TARGET.md). CORE y B4-D01–D13 siguen siendo autoridad; **P-E2E-01–04 tienen elecciones de diseño aprobadas** (proyecto dedicado; datos B; persistencia B; autenticación C; reescritura B). Los mecanismos técnicos y permisos operativos posteriores siguen pendientes.

## 1. Qué quedó hecho y verificado

- [VERIFIED — GitHub] PR #10 fusionada en `main` (SHA `c9d162a3e1eb63e0a8d4f8ee7910722850d9ed50`), integra Foundation + Identity 3A y cambio B4-D13. Las pruebas históricas **28 escenarios, 23 PASS / 5 PARTIAL** corresponden únicamente a `ef1afb8`, anterior a B4-D13.
- [VERIFIED — GitHub] PR #11 `impl/tramo-3ab-event-lifecycle-20261117` sigue abierta en **DRAFT** sin merge. Incluye SQL 004–006, borrador 3AB con Work fixture, recepción, estado, confirmación, reintentos e incidentes; **sin ejecutar**.
- [VERIFIED — inspección read-only 19-nov-2026] La cuenta Supabase accesible muestra un proyecto `SSPM OS`, sin ramas Supabase. Tiene runtime Beta 2/Beta 3 y documentación de arquitectura Beta 4; no se localizó despliegue autónomo de Beta 4. Ningún cambio hecho a Supabase ni Beta 3.
- [VERIFIED — publicación de diseño, no implementación] Se preparó la propuesta [P1 / E2E Supabase](E2E_SUPABASE_TARGET.md) y se actualizaron GOALS, ARCHITECTURE, ROADMAP, DECISIONS, SOURCES y README. Se conservaron las decisiones aprobadas anteriores y el historial de tramos.
- [DECIDED / DESIGN SOURCE] Meta del propietario: Beta 4 E2E utilizable y más adelante archivo/retiro de Beta 3. **Aprobó explícitamente** destino Supabase propio, datos **B** (sintéticos hasta P1, luego piloto real limitado con nueva autorización), persistencia **B** (canon inmutable + estado técnico mutable y auditable), autenticación **C** (Supabase Auth propietario + gateway por agente + Foundation) y reutilización **B** (**reescritura íntegra desde cero de 3A/3AB**). El resto del diseño del PDF sigue sujeto a implementación y pruebas.

## 2. Qué quedó a medias

- [DECIDED — P-E2E-01, 2026-11-19] El propietario eligió **proyecto Supabase propio y dedicado para Beta 4**, sin reutilizar SSPM OS/Beta 3. **No provisionado**: quedan por comprobar organización, región, plan/costo y aprobación explícita de creación.
- [DECIDED — P-E2E-02 / datos B] Solo fixtures sintéticos hasta P1 aprobada; después piloto Work real **limitado y expresamente autorizado**. Alcance, datos y fecha del piloto permanecen sin permiso operativo; no hay importación de Beta 3.
- [DECIDED — P-E2E-03 / persistencia B, autenticación C] Canon append-only; cola/leases/proyecciones mutables **con transiciones durables inmutables**. Auth de propietario mediante Supabase Auth; agentes mediante gateway con credenciales individuales, capacidad vigente exigida por Foundation en cada operación. [OPEN] Contrato SQL/RLS/gateway/credenciales/worker y pruebas: service_role/secret puede omitir RLS; no confundir opción seleccionada con seguridad implementada.
- [DECIDED — P-E2E-04 / reutilización B] **Reescribir desde cero toda la implementación física 3A/3AB en nuevo proyecto Supabase**. No portar SQL 001–006, roles SCRAM, locks ni contrato del laboratorio por compatibilidad histórica. CORE, B4-D01–D13 y sus invariantes funcionales se conservan como requisitos; PR #10/11 y pruebas anteriores permanecen antecedentes; PR #11 sigue draft sin merge.
- [DOCUMENTARY] La PR #12 de diseño registra ahora las opciones aprobadas. Sigue pendiente autorización de merge y puede solaparse en documentos con la PR #11. Dado P-E2E-04=B, la PR #11 se conserva como antecedente **sin fusionar automáticamente**. No usar force push ni sustituir historial.
- [NOT RUN] Suite de B4-D13, toda prueba 3AB, T2C-16/17, T3AB-01–12, E2E/P1, canal ChatGPT Android, Supabase Auth/Data API, RLS real, gateway MCP y seguridad pública. 3B T2C-18/19 NOT RUN.
- [UNKNOWN] Registros de costes/provisión y posibilidad exacta de integrar ChatGPT Android con la futura entrada MCP hasta probar canal y cuenta; no asumir que el PDF acredita capacidad técnica.

## 3. Siguiente paso exacto

1. Mantener **P-E2E-01–04 [DECIDED]** con elecciones aprobadas B/B/C/B. Verificar organización, región, plan y costo del proyecto dedicado; obtener autorización **separada** antes de provisionarlo o aceptar cargos. No volver a preguntar por las cuatro elecciones ya aprobadas.
2. En **ambiente local sintético**, confirmar el canal de entrada desde Android como experimento sin datos reales; estudiar técnica de autenticación/gateway. Priorizar esta prueba de integración antes de construir todo el modelo.
3. **Diseñar código nuevo desde cero** para Supabase (Foundation, Identity, ciclo E2E y Work mínimo) con canon append-only, estado técnico mutable con registro histórico de transiciones, Auth propietario/gateway de agentes/validación Foundation. Escribir runners y CI PG17 sintéticos reproducibles. Usar CORE/B4-D01–D13 y casos históricos de 3A/3AB como requisitos y cobertura a reimplementar; **no portar sus migraciones**. Comprobar resultados reales por SHA, no heredar PASS.
4. Entregar F0–F4 por puertas: entorno reproducible, captura segura, Identity, Work mínimo, MCP + P1 con fixtures y diez preguntas. No empezar dominios fuera de P1.
5. **Solo después de P1 y nueva autorización**, inventariar y respaldar Beta 3 (DB + objetos Storage + funciones Edge + configuración/credenciales, sin guardar secretos en Git), verificar restauración y decidir piloto/cutover. No borrar, resetear ni limpiar el proyecto activo sin una autorización de destrucción separada.

**Reglas permanentes:** cero escritura de esta iniciativa a Beta 3/SSPM OS; destino Supabase dedicado aprobado pero **aún no autorizado para provisión, costo, despliegue o migración**; datos sintéticos hasta P1; piloto real requiere nueva autorización; no fusionar PR de implementación por publicación, no afirmar pruebas no ejecutadas, no activar 3B.
