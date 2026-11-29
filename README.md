# Ariel OS — Beta 4

**Proyecto:** Ariel OS, puente contextual entre el mundo personal de su propietario y el ecosistema digital.

**Documento rector:** [CORE v1.0](docs/beta4/CORE.md). Es el **primer documento rector de todo el proyecto Ariel OS**, no únicamente de Beta 4.

**Estado (2026-11-28):** Beta 4 funciona con datos reales en el proyecto Supabase dedicado `lgobfwjdtdnbwcarnlil` (Ohio, `us-east-2`), separado de Beta 3.

- **Esquema:** migraciones canónicas sin huecos en [`sql/`](sql); el HANDOFF dice cuáles están aplicadas en alojado. En la auditoría del 2026-11-28 el esquema vivo era idéntico a una base limpia construida desde el repo ([auditoría](docs/beta4/evidence/2026-11-28-sync-audit.md)).
- **Dominios:** Foundation e Identity (núcleo), Work (funcional, tres ciclos reales de ticket a pagado), Office v1 (cerrado: facturas en PDF, correo desde Gmail, archivo en Drive), Finance (pagos y saldos), Therapy (T1 cerrado; siguiente T2).
- **Datos reales:** bajo el piloto W6, que cubre work, identity, office, finance y therapy. Las pruebas usan solo datos ficticios.
- **Pruebas:** CI PostgreSQL 17 en cada PR (cadena limpia y regresión por etapas), más las pruebas de `tools/office`.

Estado detallado y siguiente paso: [HANDOFF](docs/beta4/HANDOFF.md) · [ROADMAP](docs/beta4/ROADMAP.md).

## Punto de entrada para agentes

- **Para usar Ariel OS** (leer o escribir contexto): `select public.ariel_os_probe();` → `select foundation.index();`, y `foundation.index('<dominio>')` solo para el dominio que toca la conversación. Seguir las `owner_rules` del índice.
- **Para desarrollar Beta 4:**
  1. Leer [CORE](docs/beta4/CORE.md): propósito, experiencia y criterios centrales.
  2. Leer [AGENTS](AGENTS.md): límites, métodos, autoridad y reglas de trabajo.
  3. Leer [DECISIONS](docs/beta4/DECISIONS.md) y [FUNCTIONAL_REQUIREMENTS](docs/beta4/FUNCTIONAL_REQUIREMENTS.md): decisiones aprobadas, requisitos y pruebas esperadas.
  4. Consultar [HANDOFF](docs/beta4/HANDOFF.md) y [ROADMAP](docs/beta4/ROADMAP.md). **Ningún agente inicia un gate nuevo sin autorización expresa del propietario.**

## Documentos

| Ruta | Contenido |
| --- | --- |
| `docs/beta4/CORE.md` | Aprobado v1.0: primer documento rector de todo Ariel OS |
| `AGENTS.md` | Reglas persistentes para agentes de desarrollo |
| `docs/beta4/DECISIONS.md` | Decisiones de arquitectura y de cada gate |
| `docs/beta4/FUNCTIONAL_REQUIREMENTS.md` | Requisitos y pruebas, incluidos router multidominio y Progressive Retrieval |
| `docs/beta4/HANDOFF.md` | Estado verificado, pendientes y siguiente paso exacto |
| `docs/beta4/ROADMAP.md` | Bloques y gates por dominio |
| `docs/beta4/WORK_V1.md`, `OFFICE_V1.md`, `THERAPY_V1.md` | Diseño de cada dominio |
| `docs/beta4/SINGLE_OWNER_DOMAIN_SCOPE.md` | Alcance de un solo propietario |
| `docs/beta4/SOURCES.md` | Fuentes verificadas de Beta 3 |
| `docs/beta4/evidence/` | Evidencia de cada aplicación en alojado y de las auditorías |
| `docs/beta4/HISTORY.md` | HANDOFF y ROADMAP anteriores, literales; no son instrucciones vigentes |
| `sql/` | Migraciones canónicas, sin huecos |
| `tests/` | Pruebas por gate (SQL) y de `tools/office` (Python) |
| `tools/office/` | PDF y correo de factura |

Documentos históricos de los tramos 1–3 (ya no vigentes como instrucciones): `CODEX_START.md`, `docs/beta4/CODEX_3A_START.md`, `CODEX_3AB_START.md`, `IMPLEMENTATION_3A.md`, `INTEGRATION_3A_V1.md`, `IDENTITY_2C.md`, `E2E_SUPABASE_TARGET.md`, `GOALS.md`, `ARCHITECTURE.md`. Codex ya no participa en el desarrollo (2026-11-27).

## Alcance y límites

- **Un solo propietario**, varios agentes; no diseñar como SaaS multi-tenant. Sin muros de acceso entre dominios ni agentes; lo que importa es la pertinencia al cargar y el límite de salida hacia terceros.
- Git es autoridad de **diseño y código**. Los datos operacionales viven en Supabase Beta 4.
- Todo cambio hecho en alojado desde el chat también va al repo (migración, prueba y evidencia).
- `Seyllc/SSPM-OS` y Supabase Beta 3 (`tfxgsndeaebctdatueox`) son **solo lectura**, salvo autorización explícita del propietario para una operación concreta.
- Nunca en Git: secretos, dumps, datos personales ni datos de los dominios sensibles (therapy, finance, health, personal).
