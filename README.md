# Ariel OS — Beta 4

**Proyecto:** Ariel OS, puente contextual entre el mundo personal de su propietario y el ecosistema digital.

**Documento rector:** [CORE v1.0](docs/beta4/CORE.md). Es el **primer documento rector de todo el proyecto Ariel OS**, no únicamente de Beta 4.

**Estado:** repositorio privado de desarrollo inicial. Aquí se documenta la visión y los contratos; **Beta 4 no está implementada** y no se ha migrado ningún dato real.

## Punto de entrada para agentes de desarrollo

1. Leer [CORE](docs/beta4/CORE.md): propósito, experiencia y criterios centrales.
2. Leer [AGENTS](AGENTS.md): límites, métodos, autoridad y reglas de trabajo.
3. Leer [DECISIONS](docs/beta4/DECISIONS.md) y [FUNCTIONAL_REQUIREMENTS](docs/beta4/FUNCTIONAL_REQUIREMENTS.md): decisiones de diseño ya aprobadas, requisitos y pruebas esperadas.
4. Para iniciar Codex, seguir [CODEX_START](CODEX_START.md). Ejecutar **únicamente Tramo 1** y dejar evidencia de lo hecho.

## Documentos publicados

| Ruta | Estado |
| --- | --- |
| `docs/beta4/CORE.md` | Aprobado v1.0: primer documento rector de todo Ariel OS |
| `AGENTS.md` | Reglas persistentes para agentes de desarrollo |
| `CODEX_START.md` | Instrucciones de inicio para Codex (Tramo 1) |
| `docs/beta4/DECISIONS.md` | Decisiones de arquitectura y aclaraciones vigentes |
| `docs/beta4/FUNCTIONAL_REQUIREMENTS.md` | Requisitos y pruebas, incluidos router multidominio y Progressive Retrieval |
| `docs/beta4/SOURCES.md` | Inventario de fuentes; necesita verificación y ampliación en Tramo 1 |
| `docs/beta4/ROADMAP.md` | Etapas y criterios de cierre; Tramo 1 en curso |
| `docs/beta4/HANDOFF.md` | Estado verificado, pendientes y siguiente paso exacto |

**Los nueve documentos ya existen y están publicados.** Codex debe leerlos, contrastarlos con las fuentes y actualizarlos cuando corresponda; **no recrearlos ni sobrescribirlos a ciegas**. Que existan archivos no significa que el Tramo 1 esté cerrado: falta validar políticas de Beta 3 y completar la procedencia. Las especificaciones funcionales están sujetas a pruebas futuras, no a implementación actual.

## Alcance y límites

- **Un solo propietario**, múltiples agentes autorizados; no diseñar como SaaS multi-tenant.
- Git es autoridad de **diseño y código**. La futura información operacional tendrá sus propias autoridades canónicas.
- `Seyllc/SSPM-OS` y Supabase Beta 3 (`tfxgsndeaebctdatueox`) son **solo lectura durante el desarrollo**, salvo autorización explícita del propietario para una operación concreta.
- No migrar datos reales, escribir en Beta 3, publicar secretos o subir datos personales/sensibles en este repositorio.
- No implementar esquemas SQL de Beta 4 en Tramo 1; diseñar las bases primero y probar posteriormente con fixtures sintéticos y entornos aislados.
