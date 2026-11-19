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
