# Beta 4 F2 — bounded WAITING_IDENTITY retries and durable INCIDENT reason

**Verified 2026-11-19 US Central / 2026-11-20 UTC.** Only the two requested behaviors were changed.

## Deployed on Beta 4, not Beta 3

- Project: `Ariel OS Beta 4`, Supabase ref `lgobfwjdtdnbwcarnlil`.
- Migration: **`20261120010943_beta4_f2_identity_retry_incident_reason`** — Supabase `apply_migration` returned `success:true`, confirmed in `list_migrations`.
- Exact source: `experiments/f2/pilot_retry_identity_incident.sql`, Git blob `3dfc366306952a66eb50b542e08d209a2a134d31`.
- No changes to SSPM OS / Beta 3, no real data, no custom MCP transport, no PR merge.

## 1. Entity registration retries WAITING_IDENTITY, bounded at 25

- An `AFTER INSERT` trigger on `identity.pilot_entity` runs for **both** `identity.pilot_register` and direct inserts.
- Selects **only matching synthetic events** whose technical state is exactly `WAITING_IDENTITY`; matches new site's actual scope, unit under site, or equipment under unit. `ORDER BY ... LIMIT 25 FOR UPDATE OF p SKIP LOCKED` bounds each trigger invocation; does not create entities or reinterpret the original event. `WAITING_INTERPRETATION` and `DONE` are excluded.
- Each retry is isolated by nested exception handling; an error is handled without aborting the entity INSERT. On a caught error, the event moves to `INCIDENT` with diagnostic if the error state can be persisted. A failed diagnostic write is swallowed rather than undoing the entity.
- The existing Foundation `AFTER INSERT` pilot dispatcher was similarly protected so a pilot processing exception cannot roll back the raw capture.
- Work claim idempotence stays enforced by `source_event_id` unique key and `work.pilot_interpret`. Events beyond a 25-event batch remain pending and can be explicitly retried later via existing `foundation.pilot_process_event(event_id)`.

**Hosted existing pending case:** `synthetic-beta4-20261119-f2-unknown-unit-001` originally `WAITING_IDENTITY`, `attempts=1`. Calling `identity.pilot_register('unit','DEMO-999Z',existing_north_site_id)` registered synthetic unit `1806d85a-7322-400d-81d7-ad0c64d8b626`; an independent query returned **`DONE`, `attempts=2`, exactly one Work claim**, with no manual call to `pilot_process_event`.

**Direct INSERT hosted case:** created a separate synthetic event `09f40bfe-210e-4590-ab5a-95ebbff7d9ff` with unknown `DEMO-F2R-DIRECT`; direct SQL `INSERT INTO identity.pilot_entity` created unit `13b1d5ea-feb5-4043-8c16-4ffca3af675e`; independently verified **`DONE`, `attempts=2`, one Work claim**.

**Explicit non-goal hosted check:** `synthetic-beta4-20261119-f2-text-only-001` remains **`WAITING_INTERPRETATION`, `attempts=1`, zero claims**. Registration did not retry or mutate it.

## 2. Persistent SQLSTATE + message for INCIDENT

- Added one nullable JSONB column `foundation.event_processing.incident_reason`. Format `{"sqlstate":"22023","message":"Invalid interpretation"}`.
- CHECK validates SQLSTATE as 5 uppercase letters/digits, string diagnostic message at most **500 characters**. The processor stores only the PostgreSQL diagnostic, never concatenates `raw_text` or `raw_payload` into it. Raw source and payload stay in immutable Foundation event.
- `foundation.stamp_processing_update` clears `incident_reason` whenever the technical state transitions to `DONE` — also applies when updated by tools other than the pilot processor.
- **Hosted forced invalid interpretation fixture:** `synthetic-beta4-f2r-incident-20261119`, `event_id=de087ddd-cb50-4b21-8221-de9e35b1b64a`, yielded `INCIDENT`, `attempts=1`, JSONB `{"sqlstate":"22023","message":"Invalid interpretation"}`. Message length 22, no original raw-text marker nor `pilot_work` payload key in the stored reason.
- A hosted isolated PL/pgSQL rollback probe temporarily asserted that an update to `DONE` clears the column, **then rolled back the temporary change**. Final independent query confirms the deliberately malformed event still exists as `INCIDENT` with its reason, and other events remain intact.

## Lab regression evidence

[GitHub Actions PG17 run #44651361194](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44651361194) `completed/success` at tested implementation SHA `ed7a9a39c8e909541072a3d53fbf27e20d73949b`:

- `F0 PASS`, `F1 VERTICAL PASS`, `F2 AUTO PASS` remained green.
- `F2R FLOW PASS`: site registration, direct unit insert, equipment registration, scoped matching; `WAITING_INTERPRETATION` ignored; `DONE` untouched.
- `F2R CAP PASS`: one insert retried exactly 25 out of 26 matching events; the 26th stayed durable and could be retried explicitly.
- `F2R INCIDENT PASS`: real SQLSTATE 22023 and message persisted without source copy.
- `F2R ISOLATION PASS`: injected 720-character retry exception; entity and event both survived, incident message truncated to **exactly 500** characters with SQLSTATE P0001.
- `F2R CLEAR PASS`: subsequent recovery to DONE cleared diagnostic while maintaining one Work effect.

**Status:** validated in isolated CI and real hosted Supabase Beta 4 with synthetic data. Identity/Work remain the existing pilot tables, not a production authorization pipeline. No unrelated features were implemented.
