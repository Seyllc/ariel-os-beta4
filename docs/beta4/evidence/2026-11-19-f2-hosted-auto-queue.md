# Beta 4 — F2 automatic synthetic queue: hosted proof

**Verification time:** 2026-11-19 US Central (2026-11-20 UTC). **Result: PASS** for automatic trigger processing of **explicitly structured synthetic** `pilot_work` envelopes. **Do not confuse with automatic natural-language/AI interpretation.**

## Exact deployed setup

- Target: **Ariel OS Beta 4** Supabase project `lgobfwjdtdnbwcarnlil`, PostgreSQL 17.12, via the connected ChatGPT **Supabase plugin**; NO custom MCP, API keys or Edge Functions.
- Supabase migration verified by `list_migrations`: `20261120004713_beta4_f2_automatic_synthetic_queue`, applied successfully via `apply_migration`.
- Code source: `experiments/f2/pilot_auto_queue.sql`, Git blob SHA `46ba74e005aa2757c9c6da05a641a182ac6e32bc`.
- CI source: [PR #16](https://github.com/Seyllc/ariel-os-beta4/pull/16), [PG17 final test](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44648496830) `completed/success` on SHA `67e5790e2b3b024387fdb0c0150a1488ec2f0b99`.
- F0/F1 migrations remain; Beta 3 `SSPM OS` was **not** changed. PR #16 remains draft, unmerged.

## What runs automatically

PostgreSQL `AFTER INSERT` trigger `foundation.pilot_auto_process` executes `foundation.pilot_process_event(new.id)` when the event has `raw_payload.synthetic=true`. The dispatcher only consumes `raw_payload.pilot_work` with `category`, `action`, `summary` and scoped `site` + `unit` (+ optional `equipment`). It matches **already registered synthetic Identity pilot entities** and calls the existing idempotent Work interpretation function.

`foundation.event_processing` technical state transitions are audited in immutable `foundation.event_transition`. Technical `DONE` does **not** mean a production Work `APPLIED` semantic receipt.

`foundation.pilot_process_batch(25)` reconciled two prior synthetic events already interpreted manually; both changed from `QUEUED` to `DONE`, with audit transitions. Fresh eligible events run on INSERT without waiting for a scheduler. **No pg_cron or model runtime is installed.**

## Live hosted synthetic proof

### Structured event: no manual interpretation call

A single `foundation.capture_event_internal` call from ChatGPT's connected Supabase plugin supplied:
- `source_kind=chatgpt-plugin-f2-auto`, `source_ref=synthetic-beta4-20261119-f2-auto-001`
- Original raw text: “SYNTHETIC: At Beta4 Synthetic North Site, DEMO-706A, I inspected the demo water heater and replaced a demo temperature sensor.”
- `pilot_work={category:plumbing,action:replace_sensor,summary:"Synthetic test: replaced demo temperature sensor",site:"Beta4 Synthetic North Site",unit:"DEMO-706A",equipment:"Demo water heater #1"}`
- Fictional actor UUID, **not verified agent authentication**.

F0 returned `RECEIVED`, `event_id=25576d00-39ef-4858-89d5-00622bd88062`. A **separate query**, without calling `work.pilot_interpret`, verified:
- Technical state `DONE`, `attempts=1`, **3** audit transitions (`QUEUED→PROCESSING→DONE`).
- Work claim **automatically** created: `46deab2e-88d8-4e0d-9201-c5e80b2061c7`.
- Correct link: Beta4 Synthetic North Site → DEMO-706A → Demo water heater #1.
- `work.pilot_history(...)` returned both prior valve and new sensor events, **with their original raw text**.
- Exact replay of the same capture returned `DUPLICATE` and the original `event_id`; one Work claim for that event.

### Missing data: no fabricated identity or interpretation

1. `synthetic-beta4-20261119-f2-text-only-001`: source event `43ae3a37-b718-418d-8989-610dca64671d`; recorded `WAITING_INTERPRETATION`, **0** Work claims.
2. `synthetic-beta4-20261119-f2-unknown-unit-001`: source event `d43e665e-cf58-47dc-bd1c-2abc670878b4`; recorded `WAITING_IDENTITY`, **0** Work claims. Did **not** create DEMO-999Z or attribute to other units.

Final hosted counts: `foundation.event=5`, `event_processing=5`, `event_transition=15`, `identity.pilot_entity=5`, `work.pilot_claim=3`; status totals `DONE=3`, `WAITING_INTERPRETATION=1`, `WAITING_IDENTITY=1`. All data synthetic. Supabase Security Advisor shows five INFO `rls_enabled_no_policy` notices for intentionally private pilot/Foundation tables (not public API exposure); see https://supabase.com/docs/guides/database/database-linter?lint=0008_rls_enabled_no_policy.

## Limitations and next steps

- **Automatic routing != model-based extraction:** Free-text voice/photos can only be classified if **ChatGPT first extracts and supplies** the structured `pilot_work` envelope on capture, or if a later authorized model runtime processes the pending queue. This database trigger cannot by itself understand new phrases, infer previously unknown equipment, or resolve disputed properties.
- Waiting events are retained; after a validated interpretation or entity registration, call `foundation.pilot_process_event(event_id)` to retry. This prototype does not automatically discover that a missing identity has been added later.
- No production actor authentication, no privileged plugin agent identity, no ingestion of real tenant data, no automatic cross-session agent invocation, no final semantic `APPLIED` receipts, corrections, or worker scheduler. These are separate functionality milestones.
- Repository is publicly visible. Do not add real personal/work/tenant data to synthetic pilot tables or source fixtures.
- PR #16 and predecessors remain draft/unmerged. Supabase hosted F2 is a **pilot deployed** despite historical `NOT DEPLOY` statements in older F0/F1 documents; refer to current migration listing.

**Owner-facing conclusion:** ChatGPT using its connected Supabase plugin can now capture a *structured synthetic* event once and get an automatically populated, retrievable Work history without a second manual interpretation call. No laptop or owner-provided credentials required for this result.
