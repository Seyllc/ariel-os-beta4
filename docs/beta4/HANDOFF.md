# HANDOFF — Ariel OS Beta 4

**Actualizado:** 2026-11-11. **Tramo:** preparación documental y publicación inicial del Tramo 1. **No es un cierre del Tramo 1.**

## 1. Qué quedó hecho y verificado

- Repositorio privado `Seyllc/ariel-os-beta4`, rama `main`, accesible con permisos de escritura: verificado mediante `mcp__GitHub__get_repo`.
- `docs/beta4/CORE.md` v1.0: **primer documento rector de todo Ariel OS**, aprobado por su propietario; contenido del archivo GitHub cotejado íntegramente con el documento aprobado. Commit `bedeac1bcc2d466b177f31052efb1ad94e4ce52f`.
- Archivos publicados y verificados en GitHub: `README.md`, `AGENTS.md`, `CODEX_START.md`, `docs/beta4/DECISIONS.md`, `docs/beta4/FUNCTIONAL_REQUIREMENTS.md`.
- El propietario aportó `ariel-os-beta4-bootstrap.zip`; se inspeccionó y se comprobó que contiene ocho archivos, incluidos `SOURCES.md`, `ROADMAP.md` y `HANDOFF.md`.
- Se incorporaron los tres archivos de contexto que faltaban con **actualizaciones de estado verificable**: `SOURCES.md` mantiene la historia de consultas y añade repo/documentos actuales, `ROADMAP.md` reconoce que existe el repo pero el Tramo 1 no está terminado, y este `HANDOFF.md` reemplaza el estado obsoleto del ZIP.
- GitHub es autoridad del desarrollo Beta 4; Beta 3 / `Seyllc/SSPM-OS` se mantienen sin modificaciones intencionales por este proceso.
- No se han realizado pruebas SQL, migraciones o implementación de la nueva base Beta 4. **No declarar el Tramo 1 completo.**

## 2. Qué quedó a medias

- **Tramo 1:** pendiente de validación de la conexión de Codex a Supabase y bootstrap `public.ariel_os_probe()` + `public.ariel_os_bootstrap_r0()`, y extracción selectiva de las cuatro políticas del índice.
- Pendiente: investigar referencias arquitectónicas y títulos de decisiones con Progressive Retrieval, completar `SOURCES.md` y registrar contradicciones verificadas.
- Los contenidos iniciales `AGENTS.md` y `CODEX_START.md` fueron adecuados a la existencia real del repositorio y al CORE v1.0; los documentos del ZIP eran un paquete de preparación y contenían referencias históricas a un repo inexistente que ya no aplican.
- Propuestas sin aprobar: umbrales de evidencia, timeouts y contratos físicos B+; el diseño SQL y las pruebas son futuros.
- No se han verificado las capacidades de Codex, su remoto configurado ni permisos efectivos en su entorno.

## 3. Siguiente paso exacto

1. Codex inicia con `docs/beta4/CORE.md`, `AGENTS.md`, `CODEX_START.md`, `docs/beta4/DECISIONS.md` y `docs/beta4/FUNCTIONAL_REQUIREMENTS.md`.
2. Confirma que `Seyllc/ariel-os-beta4` es privado, que existe `main`, que tiene permisos de push, y revisa qué documentación ya está presente. **No vuelve a crear ni sustituir archivos sin compararlos**.
3. Ejecuta en Beta 3 solo consultas **read-only**: `public.ariel_os_probe()`, `public.ariel_os_bootstrap_r0()`; después recupera selectivamente `write_policy`, `checkpoint_policy`, `deep_source_policy`, `fallback_policy`.
4. Documenta resultados con fuentes y etiquetas `[VERIFIED]`, `[DECIDED]`, `[PROPOSED]`, `[UNKNOWN]`. Contrasta requisitos con el CORE, sin declarar decisiones aprobadas que no lo están.
5. Completa la documentación del **Tramo 1 únicamente**, actualiza estas tres secciones, ejecuta pruebas posibles y commit/push; no implementa SQL ni escribe en Beta 3.

**Criterio de aceptación:** fuentes y políticas recuperadas y resumidas, remoto verificado desde Codex, discrepancias registradas, HANDOFF actual y commit remoto. Ninguna afirmación de PASS sin evidencia.
