# F3 hosted proof — versioned agent interpretations consumed by Work

**Date:** 2026-11-19 Central / 2026-11-20 UTC. **PASS** for the synthetic Work pilot, NOT production Work semantic `APPLIED` or verified agent authentication.

## Environment, code, migrations

- Supabase project **Ariel OS Beta 4**: `lgobfwjdtdnbwcarnlil` (Beta 3 unchanged).
- Hosted migration `20261120041919_beta4_f3_apply_versioned_interpretations_work` applied successfully via the connected Supabase plugin; confirmed by `list_migrations`.
- SQL: `experiments/f3/versioned_to_work_bridge.sql`, blob SHA `9c84cd6e297a240e17fc5529087df334baee82f7`.
- [PR #19](https://github.com/Seyllc/ariel-os-beta4/pull/19) (draft, unmerged).
- [F0–F3 PostgreSQL 17 regression run #44673514089](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44673514089) **success**. Assertions include: scoped entity registration and retries, immutable Foundation, exact interpretation-to-Work provenance, DONE non-reprocessing, incomplete-to-complete interpretation versions, cross-domain rejection, Work failure isolation, and reconciling earlier interpretation versions.

## 1. Real Claude-reported interpretation now applied to synthetic Work

Original source event captured independently by ChatGPT:
- `foundation.event.id=6a291ad4-9d47-4ecf-aaa8-ae18fc01ac92`
- `source_ref=f3-claude-read-probe-20261119-001`
- Original raw text remains unchanged (fictional Faro Azul / unit DEMO-F3-19 / demo ventilation filter).

Versioned interpretation actually written from Claude's connected Supabase session and **previously read back independently** by ChatGPT:
- `foundation.pilot_interpretation.id=a087126c-0062-4de8-a193-a6b88df32cb2`
- `revision=1`, `reported_agent=Claude (autodeclarado)`, `server_role_observed=postgres`, `agent_identity_verified=false`.
- Structured scope `Faro Azul` / `DEMO-F3-19` / `equipo de ventilación de prueba`; action `replace_filter`; pending array `verify_airflow`.

After applying this migration, an explicit read-only reconciliation called `foundation.pilot_reconcile_versioned(25)`. The source went from `WAITING_INTERPRETATION` to `WAITING_IDENTITY`; the backend **did not fabricate entities**.

Three **explicit synthetic identity registrations**, not implicit identity creation from events:
- site `Faro Azul`: `d53229c6-3abd-44fd-8525-045081196df1`
- unit `DEMO-F3-19`: `71f2c7ae-f544-4acc-affb-7492865f540f`
- equipment `equipo de ventilación de prueba`: `c874f4ee-5701-4788-95ba-4b75f6122ad6`.

The existing entity-insert retry mechanism detected the versioned source and automatically resolved the pending event to:
- technical `DONE`, `attempts=5`.
- **Exactly one immutable Work pilot claim**: `45705a83-7f98-4a3e-9547-280d209e7c4e`
- `work.pilot_claim.source_interpretation_id=a087126c-0062-4de8-a193-a6b88df32cb2`: **exactly Claude's original version 1**, enforced by same-event composite FK.
- `repair_category=uncategorized` (the interpretation did **not** provide a category; the processor did not invent HVAC).
- `action_code=replace_filter`.
- `work.pilot_history('Faro Azul','DEMO-F3-19','equipo de ventilación de prueba')` independently returned the claim and original raw source, proving full cycle.

**Important:** `verify_airflow` is preserved in the structured Foundation interpretation and included in the Work summary; a separate native Work pending-task model was **not** implemented.

## 2. A fresh versioned interpretation now triggers Work automatically

Synthetic source `ebcb1233-21d2-44df-96a9-3a9403c5defd` captured via Foundation without `pilot_work`, initially pending interpretation.

Single `foundation.pilot_submit_interpretation` from a *simulated* agent (not Claude) wrote:
- interpretation v1 `3be14129-d079-4bcd-8dfd-338949aed4b6`, receipt `RECORDED`.
- In a **separate read-only SQL query**, source state `DONE`, attempts `2`; exactly **one** Work claim `12270684-32a4-422f-bfc9-6c37ea8fef98` pointing to that version 1. No second manual Work call.
- Exact retry of same interpretation submission returned `DUPLICATE` with same ID/version.
- A second synthetic agent appended version 2 `18c1d632-b77e-48fe-a515-e8c68a67f312`; state remained `DONE`, **one** Work claim pointing to version 1, while version history length was **two**. Foundation source raw text/payload remained intact.

## Scope boundaries

1. **Success:** provider-neutral, synthetic-only Foundation event → versioned interpretation from connected agent → scoped Identity → provenance-linked Work history. Original event immutable and domain-specific Work effect idempotent.
2. **NOT DONE:** authenticated per-provider identities (`postgres` observed), real Work/tenant information, correction/revalidation of an already applied Work effect, multi-domain consumers, actual Work semantic `APPLIED` status, creating a separate Work task from `pending`, or automatic LLM interpretation when no connected agent acts.
3. **No automatic identity creation:** synthetic site/unit/equipment were explicitly registered in three separate calls to validate F2 retry. F2 max-25 bound remains in effect.
4. **No PR merge and no Beta 3 changes.** Do not construe a synthetic Work pilot claim as real maintenance.

