# F0 — Agent authorization lab: evidencia PG17 (2026-11-19)

**PR:** [#14](https://github.com/Seyllc/ariel-os-beta4/pull/14), apilada sobre PR #13. **Código probado SHA:** `4eee4e9e1d9ca5e372e5a17db439d6355565bb3d`.

### Resultados de CI ejecutados

- [Run F0 Authorization #44592490591](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44592490591), job `135801896665`: `completed / success`. Log de PostgreSQL 17 desechable incluye:
  - `F0 PASS: 1 durable raw event, idempotent replay, conflict, immutable canon, 3 audit transitions, denied external role, forced RLS`
  - `F0 HARDENING PASS: TRUNCATE blocked on 3 tables (plain, CASCADE, multi-table), per-agent source scope without cross-agent oracle, anon/authenticated/service_role denied incl. PUBLIC ACLs, BYPASSRLS needs GRANTs`
  - `F0 AUTH PASS: verified scoped agent, no impersonation, denied 4 invalid pathways, grant/credential/agent revocation, immutable audit, RLS, privilege boundary`
- [Run F0 Foundation #44592490286](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44592490286), job `135801896610`: `completed / success` en el mismo SHA, ejecutó Foundation smoke + hardening.

### Qué valida y qué no

**Validado SOLO en fixture sintético:** token hash válido de un agente con permiso exacto de fuente puede capturar; retry idempotente; el agente viene de la credencial y no del payload; rechazos por canal/ámbito distinto, expiración de token, ausencia de concesión o token inválido; no se filtran IDs en denegación; se registra auditoría de permitir/denegar; concesiones, credenciales y agentes revocados se bloquean en solicitudes posteriores; gateway SQL de prueba no puede leer tablas, crear concesiones ni invocar la función interna sin control. Los tests también demuestran que los roles comparables a Supabase no tienen privilegios directos al momento de ejecución.

**No validado / no implementado:** Supabase Auth y sesión real del propietario, validación criptográfica real de un gateway de red, credenciales de producción, autenticar el canal `source_kind`, caducidad de JWT real, concurrencia/race con revocaciones, tokens perdidos, filtraciones indirectas, autorización multi-dominio, asignación segura de roles Supabase, migraciones en el proyecto alojado, MCP/ChatGPT Android, P1.

**Riesgo:** la función privada `SECURITY DEFINER` corre con privilegios elevados y depende de sus comprobaciones SQL. RLS por sí solo no protege frente a `BYPASSRLS`; `f0_gateway` es `NOLOGIN` de laboratorio y NO demuestra un transporte real. El test no prueba privilegios de futuras funciones; el dueño de migraciones y default privileges siguen pendientes de seguridad.

**Alcance:** ningún despliegue, secretos reales ni datos reales. Beta 3 sin modificaciones. No convertir estos PASS en autorización de merge ni de exposición de gateway.
