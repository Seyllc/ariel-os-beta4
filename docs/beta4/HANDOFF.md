# HANDOFF — Ariel OS Beta 4

**Actualizado 2026-11-19. Estado:** priorización E2E / P1 documentada en rama `design/e2e-mvp-supabase-20261119`, pendiente revisión; no aplicada en `main`. Fuente: PDF de 15 páginas *Ariel OS Beta 4 — Diseño base en Supabase (desde cero)* proporcionado por el propietario. Documento objetivo: [E2E_SUPABASE_TARGET](E2E_SUPABASE_TARGET.md). CORE y B4-D01–D13 siguen siendo autoridad; las propuestas físicas nuevas quedan abiertas.

## 1. Qué quedó hecho y verificado

- [VERIFIED — GitHub] PR #10 fusionada en `main` (SHA `c9d162a3e1eb63e0a8d4f8ee7910722850d9ed50`), integra Foundation + Identity 3A y cambio B4-D13. Las pruebas históricas **28 escenarios, 23 PASS / 5 PARTIAL** corresponden únicamente a `ef1afb8`, anterior a B4-D13.
- [VERIFIED — GitHub] PR #11 `impl/tramo-3ab-event-lifecycle-20261117` sigue abierta en **DRAFT** sin merge. Incluye SQL 004–006, borrador 3AB con Work fixture, recepción, estado, confirmación, reintentos e incidentes; **sin ejecutar**.
- [VERIFIED — inspección read-only 19-nov-2026] La cuenta Supabase accesible muestra un proyecto `SSPM OS`, sin ramas Supabase. Tiene runtime Beta 2/Beta 3 y documentación de arquitectura Beta 4; no se localizó despliegue autónomo de Beta 4. Ningún cambio hecho a Supabase ni Beta 3.
- [VERIFIED — publicación de diseño, no implementación] Se preparó la propuesta [P1 / E2E Supabase](E2E_SUPABASE_TARGET.md) y se actualizaron GOALS, ARCHITECTURE, ROADMAP, DECISIONS, SOURCES y README. Se conservaron las decisiones aprobadas anteriores y el historial de tramos.
- [REPORTED / DESIGN SOURCE] Meta del propietario: disponer de Beta 4 E2E utilizable y, después, archivar Beta 3 y decidir la limpieza o sustitución de su Supabase. El PDF propone un proyecto nuevo, tres autoridades, fachada MCP de siete funciones, append-only y P1 con cinco actos/10 preguntas; son **propuestas no aprobadas en bloque**.

## 2. Qué quedó a medias

- [OPEN — P-E2E-01] Destino final y costo: nuevo proyecto Supabase dedicado (PDF) **versus** reutilizar SSPM OS tras respaldo, restauración probada y cutover. Ningún proyecto creado ni coste aprobado.
- [OPEN — P-E2E-02] Datos reales/piloto, snapshot de propiedades y momento de archivo/migración de Beta 3. Nada autorizado; seguir solo con fixtures sintéticos.
- [OPEN — P-E2E-03] Diseño físico: append-only estricto versus `UPDATE` operacional de SQL 3AB; seguridad de gateway y secret keys que omiten RLS; formato de idempotencia, worker, identidad y permisos. No afirmar que la PR #11 cumple la propuesta del PDF.
- [OPEN — P-E2E-04] Portar/reutilizar selectivamente contratos y pruebas de 3A/3AB, o reemplazar su implementación física para Supabase. Conservar el trabajo existente y el resultado real de las pruebas.
- [DOCUMENTARY] La PR de diseño queda pendiente de revisión/merge autorizado y podría solaparse documentalmente con la PR #11 (ROADMAP, HANDOFF, DECISIONS). Resolver explícitamente la secuencia antes de integrar ambas; sin force push destructivo.
- [NOT RUN] Suite de B4-D13, toda prueba 3AB, T2C-16/17, T3AB-01–12, E2E/P1, canal ChatGPT Android, Supabase Auth/Data API, RLS real, gateway MCP y seguridad pública. 3B T2C-18/19 NOT RUN.
- [UNKNOWN] Registros de costes/provisión y posibilidad exacta de integrar ChatGPT Android con la futura entrada MCP hasta probar canal y cuenta; no asumir que el PDF acredita capacidad técnica.

## 3. Siguiente paso exacto

1. Revisar la PR documental actual y las cuatro decisiones P-E2E-01–04 con el propietario; **no atribuir aprobación por aceptar editar documentos**. Registrar decisión posterior explícita antes de crear proyecto, pagar, desplegar o cambiar fronteras de seguridad.
2. En **ambiente local sintético**, confirmar el canal de entrada desde Android como experimento sin datos reales; estudiar técnica de autenticación/gateway. Priorizar esta prueba de integración antes de construir todo el modelo.
3. Validar B4-D13 de 3A y pruebas/contratos existentes de 3AB, escribir runners y CI PG17 si se autoriza; rediseñar código donde no cumpla captura-first, append-only acordado, RLS y API candidata. Reportar resultados reales por SHA.
4. Entregar F0–F4 por puertas: entorno reproducible, captura segura, Identity, Work mínimo, MCP + P1 con fixtures y diez preguntas. No empezar dominios fuera de P1.
5. **Solo después de P1 y nueva autorización**, inventariar y respaldar Beta 3 (DB + objetos Storage + funciones Edge + configuración/credenciales, sin guardar secretos en Git), verificar restauración y decidir piloto/cutover. No borrar, resetear ni limpiar el proyecto activo sin una autorización de destrucción separada.

**Reglas permanentes:** cero escritura de esta iniciativa a Beta 3/SSPM OS; sin cloud o costes no aprobados; sin datos reales ni producción; no fusionar PR de implementación por publicación, no afirmar pruebas no ejecutadas, no activar 3B.
