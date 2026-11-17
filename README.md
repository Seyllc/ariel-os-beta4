# Ariel OS — Beta 4

**Proyecto:** Ariel OS, puente contextual entre el mundo personal de su propietario y el ecosistema digital.

**Documento rector:** [CORE v1.0](docs/beta4/CORE.md). Es el **primer documento rector de todo el proyecto Ariel OS**, no únicamente de Beta 4.

**Estado:** repositorio privado. **3A Foundation + Identity mínimo está implementado y probado en PostgreSQL 17 local con fixtures sintéticos**, pendiente de revisión e integración. No se ha migrado ningún dato real; los demás tramos de implementación no se han iniciado.

**Entrega 2026-11-17:** misma [PR #10](https://github.com/Seyllc/ariel-os-beta4/pull/10), sin merge. [Suite: 23 PASS y 5 PARTIAL](docs/beta4/evidence/2026-11-17-tramo3a-results.md), [contrato SQL v1](docs/beta4/INTEGRATION_3A_V1.md) y [continuidad](docs/beta4/HANDOFF.md). Reproducción: `python scripts/run_3a.py --stage all --report work/verification.json`. Docker local, contenedor nuevo/desechable y cero datos reales; 3AB/3B no autorizados.

**Revisión pendiente:** `explicit_attestation` y la separación B+/confirmación expresa están reservadas a revisión externa; el oráculo sintético no acredita existencia física. La publicación de la PR no es aprobación técnica. Este cierre conserva la evidencia existente, sin repetir pruebas ni cambiar código; el SHA probado y el SHA documental se distinguen en los resultados y la PR. [Historia y antecedentes](docs/beta4/HISTORY.md).

## Punto de entrada para agentes de desarrollo

1. Leer [CORE](docs/beta4/CORE.md): propósito, experiencia y criterios centrales.
2. Leer [AGENTS](AGENTS.md): límites, métodos, autoridad y reglas de trabajo.
3. Leer [DECISIONS](docs/beta4/DECISIONS.md) y [FUNCTIONAL_REQUIREMENTS](docs/beta4/FUNCTIONAL_REQUIREMENTS.md): decisiones de diseño ya aprobadas, requisitos y pruebas esperadas.
4. Consultar [HANDOFF](docs/beta4/HANDOFF.md) y [ROADMAP](docs/beta4/ROADMAP.md), que determinan el estado actual y el siguiente tramo autorizado. [CODEX_START](CODEX_START.md) conserva las instrucciones históricas del primer arranque; no implica repetir un tramo completado. **Ningún agente puede iniciar un tramo nuevo sin autorización expresa del propietario.**

## Documentos publicados

| Ruta | Estado |
| --- | --- |
| `docs/beta4/CORE.md` | Aprobado v1.0: primer documento rector de todo Ariel OS |
| `AGENTS.md` | Reglas persistentes para agentes de desarrollo |
| `CODEX_START.md` | Instrucciones de inicio para Codex (Tramo 1) |
| `docs/beta4/DECISIONS.md` | Decisiones de arquitectura y aclaraciones vigentes |
| `docs/beta4/FUNCTIONAL_REQUIREMENTS.md` | Requisitos y pruebas, incluidos router multidominio y Progressive Retrieval |
| `docs/beta4/SOURCES.md` | Fuentes verificadas por Codex en Tramo 1, con políticas, alcance y pendientes |
| `docs/beta4/ROADMAP.md` | Tramos **1/2A/2B/2C integrados**; **3A implementado/probado, revisión pendiente** |
| `docs/beta4/HANDOFF.md` | Estado verificado, pendientes y siguiente paso exacto |
| `docs/beta4/HISTORY.md` | Antecedentes preservados del HANDOFF y ROADMAP anteriores; no instrucciones vigentes |
| `docs/beta4/CODEX_3A_START.md` | Brief de **Foundation + Identity** (3A), implementado/probado; revisión pendiente |
| `docs/beta4/CODEX_3AB_START.md` | Brief de **Event Lifecycle** (3AB), dependiente de 3A integrado, no autorizado para ejecutar |

**Tramos 1, 2A, 2B y 2C integrados en `main`.** PR #6 (2C): `deeee8e6468884d5f3499e8b881428093388918e`. PR #1: `c7ec9c2cfa04da4e04f30ab343ac7191bd011147`; PR #3: `d131ca6f36efc1c7518d51487a87cee32cc9cebf`; PR #4 (cierre documental de 2B): `b39f21874dc8d580ac5138baf5f1dba70d0c781e`. [GOALS](docs/beta4/GOALS.md) y [ARCHITECTURE](docs/beta4/ARCHITECTURE.md) documentan autoridades aprobadas como principios y mecanismos pendientes; en aquellos cierres documentales no se ejecutaron pruebas sintéticas. **2B quedó cerrado como diagnóstico documental de solo lectura**, mediante revisión de la [PR #4](https://github.com/Seyllc/ariel-os-beta4/pull/4). Se conservan fuentes, límites de evidencia y nueve pruebas sintéticas diseñadas [aquí](docs/beta4/evidence/2026-11-14-tramo2b-initial-ingestion-diagnostic.md); no se ejecutaron. [HANDOFF](docs/beta4/HANDOFF.md) fija el siguiente paso. **2C fue revisado documentalmente e integrado** mediante [PR #6](https://github.com/Seyllc/ariel-os-beta4/pull/6); contrato en [IDENTITY_2C](docs/beta4/IDENTITY_2C.md). Al cierre documental de 2C los 19 casos estaban sin ejecutar; la cobertura posterior de 3A está en la matriz de resultados enlazada arriba. **No** autoriza Tramo 3, 3A/3B, ejecución ni migraciones. Los briefs [CODEX_3A_START](docs/beta4/CODEX_3A_START.md) y [CODEX_3AB_START](docs/beta4/CODEX_3AB_START.md), integrados mediante [PR #8](https://github.com/Seyllc/ariel-os-beta4/pull/8) (`abdffad37e445f2bc86b36fcbb0b07bc3daaac63`), únicamente **preparan** el trabajo de Codex tras la separación aprobada; cada ejecución requiere permiso específico, 3AB depende de 3A probado e integrado, y ninguno autoriza cloud ni datos reales.

## Alcance y límites

- **Un solo propietario**, múltiples agentes autorizados; no diseñar como SaaS multi-tenant.
- Git es autoridad de **diseño y código**. La futura información operacional tendrá sus propias autoridades canónicas.
- `Seyllc/SSPM-OS` y Supabase Beta 3 (`tfxgsndeaebctdatueox`) son **solo lectura durante el desarrollo**, salvo autorización explícita del propietario para una operación concreta.
- No migrar datos reales, escribir en Beta 3, publicar secretos o subir datos personales/sensibles en este repositorio.
- No implementar esquemas SQL de Beta 4 en Tramo 1; diseñar las bases primero y probar posteriormente con fixtures sintéticos y entornos aislados.
