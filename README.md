# Ariel OS — Beta 4

**Proyecto:** Ariel OS, puente contextual entre el mundo personal de su propietario y el ecosistema digital.

**Documento rector:** [CORE v1.0](docs/beta4/CORE.md). Es el **primer documento rector de todo el proyecto Ariel OS**, no únicamente de Beta 4.

**Estado actualizado (2026-11-19):** objetivo operativo propuesto: **Beta 4 E2E / P1** (captura durable desde ChatGPT, contexto recuperable entre agentes, correcciones con historia y acceso autorizado), con Work mínimo y un núcleo no dependiente de Work. [Objetivos E2E](docs/beta4/GOALS.md) · [Diseño físico candidato para Supabase y decisiones abiertas](docs/beta4/E2E_SUPABASE_TARGET.md) · [Roadmap](docs/beta4/ROADMAP.md) · [Handoff](docs/beta4/HANDOFF.md).

**Estado de implementación verificable:** PR #10 **fusionada en main** (3A Foundation+Identity, commit c9d162a3e1eb63e0a8d4f8ee7910722850d9ed50). Su suite histórica 23 PASS/5 PARTIAL acredita solo ef1afb8; los cambios posteriores B4-D13 **NOT RUN**. PR #11: 3AB sintético, abierta **en borrador y sin merge**, SQL 004–006 **NOT RUN**. No hay E2E demostrado ni SQL Beta 4 desplegado en Supabase. **F0 nuevo:** PR #13 contiene Foundation sintético, con CI PostgreSQL 17 PASS acotado [run 44581842950](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44581842950); P1 y autenticación de agentes NOT RUN.

**Decisiones aprobadas P-E2E-01–04 (2026-11-19):** Beta 4 tendrá proyecto Supabase **nuevo y dedicado** separado de SSPM OS/Beta 3. Opciones elegidas: datos **B** (sintéticos hasta P1, piloto limitado después solo por nueva autorización), persistencia **B** (canon inmutable, estados técnicos mutables con log inmutable), autenticación **C** (Auth propietario + gateway para agentes + verificación Foundation), implementación **B** (**reescribir desde cero 3A/3AB**, no portar su SQL). Historial y requisitos CORE v1.0/B4-D01–D13 permanecen. **Se autorizó posteriormente y ya se creó el proyecto dedicado** (`lgobfwjdtdnbwcarnlil`, Seyll, Ohio `us-east-2`, costo cotizado $0/mes). **No se autorizó desplegar código, cargar datos reales, modificar Beta 3 ni hacer merge.** Diseño detallado y pruebas siguen pendientes; véase [E2E_SUPABASE_TARGET](docs/beta4/E2E_SUPABASE_TARGET.md).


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
| `docs/beta4/ROADMAP.md` | Prioridad P1 E2E / fases F0–F5; 3A integrada, 3AB draft no ejecutado |
| `docs/beta4/HANDOFF.md` | Estado verificado, pendientes y siguiente paso exacto |
| `docs/beta4/HISTORY.md` | Antecedentes preservados del HANDOFF y ROADMAP anteriores; no instrucciones vigentes |
| `docs/beta4/CODEX_3A_START.md` | Brief de **Foundation + Identity** (3A), implementado/probado; revisión pendiente |
| `docs/beta4/CODEX_3AB_START.md` | Brief histórico de 3AB; SQL propuesto en PR #11, pruebas NOT RUN |
| `docs/beta4/E2E_SUPABASE_TARGET.md` | Objetivo P1 y decisiones P-E2E-01–04 aprobadas; implementación técnica y P1 NOT RUN |

**Tramos 1, 2A, 2B y 2C integrados en `main`.** PR #6 (2C): `deeee8e6468884d5f3499e8b881428093388918e`. PR #1: `c7ec9c2cfa04da4e04f30ab343ac7191bd011147`; PR #3: `d131ca6f36efc1c7518d51487a87cee32cc9cebf`; PR #4 (cierre documental de 2B): `b39f21874dc8d580ac5138baf5f1dba70d0c781e`. [GOALS](docs/beta4/GOALS.md) y [ARCHITECTURE](docs/beta4/ARCHITECTURE.md) documentan autoridades aprobadas como principios y mecanismos pendientes; en aquellos cierres documentales no se ejecutaron pruebas sintéticas. **2B quedó cerrado como diagnóstico documental de solo lectura**, mediante revisión de la [PR #4](https://github.com/Seyllc/ariel-os-beta4/pull/4). Se conservan fuentes, límites de evidencia y nueve pruebas sintéticas diseñadas [aquí](docs/beta4/evidence/2026-11-14-tramo2b-initial-ingestion-diagnostic.md); no se ejecutaron. [HANDOFF](docs/beta4/HANDOFF.md) fija el siguiente paso. **2C fue revisado documentalmente e integrado** mediante [PR #6](https://github.com/Seyllc/ariel-os-beta4/pull/6); contrato en [IDENTITY_2C](docs/beta4/IDENTITY_2C.md). Al cierre documental de 2C los 19 casos estaban sin ejecutar; la cobertura posterior de 3A está en la matriz de resultados enlazada arriba. **No** autoriza Tramo 3, 3A/3B, ejecución ni migraciones. Los briefs [CODEX_3A_START](docs/beta4/CODEX_3A_START.md) y [CODEX_3AB_START](docs/beta4/CODEX_3AB_START.md), integrados mediante [PR #8](https://github.com/Seyllc/ariel-os-beta4/pull/8) (`abdffad37e445f2bc86b36fcbb0b07bc3daaac63`), únicamente **preparan** el trabajo de Codex tras la separación aprobada; cada ejecución requiere permiso específico, 3AB depende de 3A probado e integrado, y ninguno autoriza cloud ni datos reales.

## Alcance y límites

- **Un solo propietario**, múltiples agentes autorizados; no diseñar como SaaS multi-tenant.
- Git es autoridad de **diseño y código**. La futura información operacional tendrá sus propias autoridades canónicas.
- `Seyllc/SSPM-OS` y Supabase Beta 3 (`tfxgsndeaebctdatueox`) son **solo lectura durante el desarrollo**, salvo autorización explícita del propietario para una operación concreta.
- No migrar datos reales, escribir en Beta 3, publicar secretos o subir datos personales/sensibles en este repositorio.
- No implementar esquemas SQL de Beta 4 en Tramo 1; diseñar las bases primero y probar posteriormente con fixtures sintéticos y entornos aislados.
