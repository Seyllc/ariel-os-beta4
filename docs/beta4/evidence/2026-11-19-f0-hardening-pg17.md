# F0 hardening — resultado PostgreSQL 17 (2026-11-19)

**Procedencia:** archivo recibido del propietario `f0-hardening.patch`, aplicado a [PR #13](https://github.com/Seyllc/ariel-os-beta4/pull/13). Tres hallazgos H1–H3 formulados en el parche. La afirmación del archivo sobre pruebas PostgreSQL 16 locales es **información aportada por el archivo**, no ejecución verificada por esta sesión.

**Ejecución propia verificada:** [GitHub Actions run 44591925375](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44591925375), job `135799907134`, `completed/success`, SHA **`7e3c1808b880a11d79a80743ca63238d627bc927`** en PostgreSQL 17 desechable. Log:

```
F0 PASS: 1 durable raw event, idempotent replay, conflict, immutable canon, 3 audit transitions, denied external role, forced RLS
F0 HARDENING PASS: TRUNCATE blocked on 3 tables (plain, CASCADE, multi-table), per-agent source scope without cross-agent oracle, anon/authenticated/service_role denied incl. PUBLIC ACLs, BYPASSRLS needs GRANTs
```

## Hallazgos y límites

- **H1 TRUNCATE:** triggers por sentencia protegen las tres tablas frente a TRUNCATE directo, CASCADE y multitabla, además del UPDATE/DELETE ya denegado. **No** impiden desactivar triggers/replicación como rol de privilegios superiores.
- **H2 Referencia de fuente:** `(verified_agent_id,source_kind,source_ref)` es la nueva clave única; replay/conflicto se restringen al mismo agente. Evita que el ID/evento de A sea un oráculo para B a través de `capture_event_internal`; deduplicación real interagente aún requiere un contrato Runtime.
- **H3 Roles Supabase simulados:** `anon`, `authenticated`, `service_role BYPASSRLS` no tienen acceso a los **objetos existentes al momento de ejecutar las pruebas**. El test concede temporalmente SELECT a BYPASSRLS para demostrar que RLS no lo detiene cuando un privilegio sí existe, y posteriormente lo revoca.
- **CONTROL PENDIENTE**: crear futuras funciones SQL introduce por defecto `EXECUTE` para `PUBLIC` a nivel global del creador salvo configurar defaults efectivos; una revocación específica del esquema no neutraliza ese default global. La prueba H3 no comprueba funciones aún inexistentes. Requiere decisión del rol propietario de migraciones, default privileges comprobados y CI de ACL de cada nuevo objeto.
- **NO EJECUTADO:** concurrencia/revocación, gateway de red, Supabase Auth real, migraciones alojadas o P1 E2E.

**No se ejecutó SQL en Supabase** `lgobfwjdtdnbwcarnlil` ni en Beta 3 `SSPM OS` durante esta prueba. Estado exacto se revisa por PR y SHA, sin heredar el PASS automáticamente para futuros cambios de código.
