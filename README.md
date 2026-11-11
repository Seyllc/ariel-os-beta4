# Ariel OS — Beta 4

**Proyecto:** Ariel OS, puente contextual entre el mundo personal de su propietario y el ecosistema digital.

**Documento rector:** [CORE v1.0](docs/beta4/CORE.md). Es el **primer documento rector de todo el proyecto Ariel OS**, no únicamente de Beta 4.

**Estado:** repositorio privado de desarrollo inicial. Aquí se documenta la visión y los contratos; **Beta 4 no está implementada** y no se ha migrado ningún dato real.

## Punto de entrada para agentes de desarrollo

1. Leer [CORE](docs/beta4/CORE.md): propósito, experiencia y criterios centrales.
2. Leer [AGENTS](AGENTS.md): límites, métodos, autoridad y reglas de trabajo.
3. Leer [DECISIONS](docs/beta4/DECISIONS.md) y [FUNCTIONAL_REQUIREMENTS](docs/beta4/FUNCTIONAL_REQUIREMENTS.md): decisiones de diseño ya aprobadas, requisitos y pruebas esperadas.
4. Para iniciar Codex, seguir [CODEX_START](CODEX_START.md). Ejecutar **únicamente Tramo 1** y dejar evidencia de lo hecho.

## Archivos actuales

| Ruta | Estado |
| --- | --- |
| `docs/beta4/CORE.md` | Aprobado v1.0: documento rector |
| `AGENTS.md` | Instrucciones persistentes de desarrollo |
| `CODEX_START.md` | Arranque de Codex, ajustado al repositorio existente |
| `docs/beta4/DECISIONS.md` | Decisiones previas recopiladas |
| `docs/beta4/FUNCTIONAL_REQUIREMENTS.md` | Contratos funcionales y pruebas de aceptación recopilados |

## Documentos pendientes para Tramo 1

**Estos archivos no forman parte todavía del conjunto publicado.** Codex deberá crearlos y fundamentarlos con consultas verificadas, sin inventar contenido:

- `docs/beta4/SOURCES.md`: fuentes y evidencia clasificada como `[VERIFIED]`, `[DECIDED]`, `[PROPOSED]` o `[UNKNOWN]`.
- `docs/beta4/ROADMAP.md`: tramos, objetivos, dependencias y criterios de cierre.
- `docs/beta4/HANDOFF.md`: **Qué quedó hecho y verificado / Qué quedó a medias / Siguiente paso exacto**.

La visión de enrutamiento contextual **multidominio** y Progressive Retrieval está formalizada en el CORE; los contratos funcionales especializados deben evolucionar para cubrirla con pruebas explícitas, sin modificar a ciegas decisiones previas.

## Alcance y límites

- **Un solo propietario**, múltiples agentes autorizados; no diseñar como SaaS multi-tenant.
- Git es autoridad de **diseño y código**. La futura información operacional tendrá sus propias autoridades canónicas.
- `Seyllc/SSPM-OS` y Supabase Beta 3 (`tfxgsndeaebctdatueox`) son **solo lectura durante el desarrollo**, salvo autorización explícita del propietario para una operación concreta.
- No migrar datos reales, escribir en Beta 3, publicar secretos o subir datos personales/sensibles en este repositorio.
- No implementar esquemas SQL de Beta 4 en Tramo 1; diseñar las bases primero y probar posteriormente con fixtures sintéticos y entornos aislados.
