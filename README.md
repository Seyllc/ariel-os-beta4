# Ariel OS — Beta 4

**Proyecto:** Ariel OS, puente contextual entre el mundo personal de su propietario y el ecosistema digital.

**Documento rector:** [CORE v1.0](docs/beta4/CORE.md). Es el **primer documento rector de todo el proyecto Ariel OS**, no únicamente de Beta 4.

**Estado:** repositorio privado de desarrollo inicial. Aquí se documenta la visión y los contratos; **Beta 4 no está implementada** y no se ha migrado ningún dato real.

## Punto de entrada para agentes de desarrollo

1. Leer [CORE](docs/beta4/CORE.md): propósito, experiencia y criterios centrales.
2. Leer [AGENTS](AGENTS.md): límites, métodos, autoridad y reglas de trabajo.
3. Leer [DECISIONS](docs/beta4/DECISIONS.md) y [FUNCTIONAL_REQUIREMENTS](docs/beta4/FUNCTIONAL_REQUIREMENTS.md): decisiones de diseño ya aprobadas, requisitos y pruebas esperadas.
4. Consultar [HANDOFF](docs/beta4/HANDOFF.md) y [ROADMAP](docs/beta4/ROADMAP.md), que determinan el estado actual y el siguiente tramo autorizado. [CODEX_START](CODEX_START.md) conserva las instrucciones históricas del primer arranque; no implica repetir un tramo completado. **Ningún agente puede iniciar Tramo 2 sin autorización expresa del propietario.**

## Documentos publicados

| Ruta | Estado |
| --- | --- |
| `docs/beta4/CORE.md` | Aprobado v1.0: primer documento rector de todo Ariel OS |
| `AGENTS.md` | Reglas persistentes para agentes de desarrollo |
| `CODEX_START.md` | Instrucciones de inicio para Codex (Tramo 1) |
| `docs/beta4/DECISIONS.md` | Decisiones de arquitectura y aclaraciones vigentes |
| `docs/beta4/FUNCTIONAL_REQUIREMENTS.md` | Requisitos y pruebas, incluidos router multidominio y Progressive Retrieval |
| `docs/beta4/SOURCES.md` | Fuentes verificadas por Codex en Tramo 1, con políticas, alcance y pendientes |
| `docs/beta4/ROADMAP.md` | Tramo 1 integrado; únicamente 2A autorizado, sin inicio de otras unidades |
| `docs/beta4/HANDOFF.md` | Estado verificado, pendientes y siguiente paso exacto |

**Los nueve documentos iniciales están integrados en `main`.** La [PR #1](https://github.com/Seyllc/ariel-os-beta4/pull/1) fue fusionada mediante `c7ec9c2cfa04da4e04f30ab343ac7191bd011147`. Sus fuentes y [consultas reproducibles](docs/beta4/evidence/2026-11-11-tramo1.md) siguen disponibles. El propietario autorizó únicamente **2A — Autoridades, identidad y límites del Runtime**: [GOALS](docs/beta4/GOALS.md) delimita el alcance y [ARCHITECTURE](docs/beta4/ARCHITECTURE.md) contiene propuestas de contratos y escenarios diseñados. [HANDOFF](docs/beta4/HANDOFF.md) indica el estado de publicación/revisión. No iniciar 2B, 2C u otras unidades sin nueva autorización; no hay implementación actual.

## Alcance y límites

- **Un solo propietario**, múltiples agentes autorizados; no diseñar como SaaS multi-tenant.
- Git es autoridad de **diseño y código**. La futura información operacional tendrá sus propias autoridades canónicas.
- `Seyllc/SSPM-OS` y Supabase Beta 3 (`tfxgsndeaebctdatueox`) son **solo lectura durante el desarrollo**, salvo autorización explícita del propietario para una operación concreta.
- No migrar datos reales, escribir en Beta 3, publicar secretos o subir datos personales/sensibles en este repositorio.
- No implementar esquemas SQL de Beta 4 en Tramo 1; diseñar las bases primero y probar posteriormente con fixtures sintéticos y entornos aislados.
