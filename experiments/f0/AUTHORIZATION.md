# F0 Auth — Scoped agent authorization (synthetic-only)

**State:** PostgreSQL 17 lab package **PASS sintético en CI**, [run 44592490591](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44592490591), código SHA `4eee4e9e1d9ca5e372e5a17db439d6355565bb3d`. **No es prueba de Supabase real**. This PR is stacked on [PR #13](https://github.com/Seyllc/ariel-os-beta4/pull/13). It implements a focused Foundation step toward architecture `P-E2E-03b = C` (hybrid Auth) and `P-E2E-04 = B` (fresh implementation).

## Included
- `foundation.agent`, credentials (SHA-256 only), grants by agent/domain/operation/purpose/source-kind, immutable revocations and `access_audit`.
- Private `foundation.capture_event_authorized` requires valid credential + exact current grant **before** forwarding to `foundation.capture_event_internal`. It ignores any actor identity claimed in the payload; the stored actor is derived from the credential, never the caller's input.
- SECURITY DEFINER only for the private gateway entrypoint, explicitly restricted to the synthetic `f0_gateway NOLOGIN` role. It is **not** exposed in `public`, to `anon`, `authenticated`, `service_role`, or to the internet. The gateway cannot directly read Foundation tables, issue grants or call the earlier internal capture method.
- Each ALLOW/DENY is recorded in an immutable journal (without raw token, hash, payload or source reference). Denial returns `DENIED` rather than throwing: otherwise the audit insert would roll back. Technical failure during allowed capture still rolls back and requires external observability.
- Scope is source-kind ONLY for this F0 lab; other domains and context scopes require a separately reviewed contract. A malicious client can lie about source-kind, so **the future gateway MUST bind an authenticated channel/provider to that value**.
- Credential/revocation lookups run on each request and are revalidated after prior grant/credential/agent revocation. Strict simultaneous revocation races under transaction isolation are **NOT YET TESTED**. No claims of instant global revocation are made.

## Synthetic test coverage — [PG17 CI PASS 2026-11-19]
`tests/f0/agent_auth_smoke.sql` checks that a scoped token captures, replays idempotently, and cannot be changed into a different actor by forging `claimed_agent_id` in JSON. It rejects wrong scope, expired token, ungranted authenticated agent and invalid token; confirms durable denial audit; prevents unauthorized raw table access, direct capture, grant self-issuance, audit deletion; verifies grant, credential and agent revocations affect later operations.

### Important: owner half of hybrid Auth is NOT yet implemented
Grant inserts in this test are performed by the PostgreSQL fixture administrator with synthetic owner-decision UUIDs. **This does not prove owner decisions or Supabase Auth validity.** A real grant-issuance path must verify Supabase Auth identity, session freshness and explicit owner decision server-side, while remaining inaccessible to agents. `f0_gateway` here is a NONLOGIN test role, not a production transport mapping for Supabase.

**Security constraints:** `service_role` and secret keys bypass RLS; FORCE RLS is defense-in-depth, not authorization for privileged code. This narrow SECURITY DEFINER function checks permission explicitly; it must undergo threat modeling, permission review and real Supabase RLS/Auth tests before deployment. No real credentials or user data in repo, logs or CI.

**Deployment:** NOTHING deployed to project `lgobfwjdtdnbwcarnlil`. These are experiments, not CLI migrations. Beta 3 untouched. Owner's `🟢` authorized continued controlled F0 laboratory development, not hosted deployment or automatic PR merge.

References: [Supabase API keys](https://supabase.com/docs/guides/getting-started/api-keys), [RLS guide](https://supabase.com/docs/guides/database/postgres/row-level-security), [Auth guidance](https://supabase.com/docs/guides/auth).

## 19-Nov continuation: protected auth canon and Android ingress gate

**Verified new lab revision:** On branch `feat/f0-agent-authorization-20261119`, commit `a0a321d12d12314397c3195607cd230e7567a1bc`, both GitHub CI workflows completed successfully:
- [Scoped agent authorization PG17 #44628478045](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44628478045): `completed/success`.
- [Foundation PG17 #44628477544](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44628477544): `completed/success`.

**Change:** Seven new canonical authorization, grant, revocation and access-audit tables now reject statement-level `TRUNCATE` (including `CASCADE`), not just row UPDATE/DELETE. A post-install security test runs *after* all authorization objects exist; it checks effective function/table/sequence permissions for simulated `anon`, `authenticated`, `service_role`, untrusted and gateway roles, and verifies only the gated capture RPC is executable by the gateway.

**Precisely limited assertion:** These tests validate the current synthetic schema under the PostgreSQL 17 GitHub runner. They do **not** fix global default `PUBLIC EXECUTE` grants for future functions; a protected migration owner and post-migration ACL check are still required before Supabase deployment. They do not prove Supabase Auth, network origin, concurrency-safe revocation, or protection from a privileged database administrator disabling triggers.

### Canal de acceso aprobado: plugin de Supabase en ChatGPT (sin MCP personalizado)

**[DECIDED — corrección expresa del propietario, 19-nov-2026]** ChatGPT accederá a Ariel OS Beta 4 mediante la **conexión existente del plugin de Supabase**. No construir un servidor MCP personalizado ni condicionar F1 a la disponibilidad de custom MCP en Android. La restricción sobre servidores MCP personalizados documentada anteriormente no aplica al canal elegido. Se ha comprobado desde una conversación de ChatGPT la capacidad del plugin para consultar los metadatos del proyecto Supabase Beta 4, **solo en lectura**. No se ha comprobado todavía una captura F1 E2E a través del plugin.

**Canal y autoridad son diferentes:** el plugin es el transporte de ChatGPT hacia Supabase; Foundation sigue siendo responsable del control de capacidades, procedencia, recibos durables y auditoría. La conexión actual permite operaciones administrativas SQL, por lo que **su existencia no demuestra aislamiento de privilegios por agente ni identidad criptográfica del llamante**. No exponer un token real dentro del modelo, ni suponer que el rol SQL del plugin identifica inequívocamente al agente ChatGPT. Mantener autenticación híbrida (P-E2E-03b=C) como requisito; revisar cómo aplicar de manera comprobable la identidad del agente usando las capacidades efectivas del plugin, sin inventar un gateway MCP externo.

**F1 acceptance gate:** primero validar las operaciones concretas que puede ejecutar el plugin conectado, con consultas de solo lectura y sin secretos. Una vez aprobado el despliegue aislado del esquema y una estrategia segura de autorización de llamadas, probar con un evento sintético `RECEIVED`, replay `DUPLICATE`, denegación, auditoría y lectura por el mismo plugin. **No** instalar migraciones alojadas ni enviar datos reales usando únicamente esta decisión de transporte.

**Repository visibility notice:** GitHub metadata presently reports `Seyllc/ariel-os-beta4` as `public`, in conflict with older documents describing it as private. No visibility change was authorized or attempted; never add tokens, credentials, real tenants, or private records to this repository.

**Permissions:** no merge, Supabase hosted migration, Beta 3 write, secrets or real data was authorized by the green light. These remain separately gated.
