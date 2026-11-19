# Beta 4 — F1 Identity + Work minimal hosted pilot

**Date:** 2026-11-19. **Result:** **PASS** for a *manual, plugin-mediated synthetic* capture → interpretation → linkage → retrieval vertical slice. This is **NOT** an autonomous worker, production Identity resolution, semantic `APPLIED`, or real data ingestion.

## Exact environment and deployment

- Project: **Ariel OS Beta 4** `lgobfwjdtdnbwcarnlil` (not SSPM OS / Beta 3).
- Transport: connected **Supabase plugin inside ChatGPT**, not a custom MCP server.
- F0 deployed from prior step: `20261119225009_beta4_f0_foundation_capture_pilot`.
- F1 deployed by `mcp__Supabase__apply_migration`: `20261119234950_beta4_f1_identity_work_synthetic_pilot`; returned `success: true`.
- Exact code: `experiments/f1/identity_work_pilot.sql`, Git blob SHA `0e12ffa3c65af185f38e6088bcb5604be129470a`.
- Lab: [GitHub Actions F1 PG17 run #44640746725](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44640746725), job `f1-vertical` `completed/success` with synthetic assertions; PR #15 remains draft, not merged.
- Two private schemas, four explicit functions, and pilot tables `identity.pilot_entity` and `work.pilot_claim`; no agent-auth prototype, Identity canonical migration, production worker, Edge Functions, or Storage deployed. The pilot tables are deliberately **not** named `identity.entities` / `work.job`.

## Actual synthetic fixture in hosted Supabase

Explicitly registered with `identity.pilot_register`:
- Site A `Beta4 Synthetic North Site`: `f18912e6-9f16-4496-87d6-c9f677733478`.
- Site B `Beta4 Synthetic South Site`: `28a5a269-80e1-4287-9c3b-e981b2c222a5`.
- Unit `DEMO-706A` under A: `96378e92-7d86-4670-9786-255d07a56fad`.
- Unit `DEMO-706A` under B: `b0a097bc-ab9a-4ecf-9fa4-b6dcaa5ed91d`.
- Equipment `Demo water heater #1` under unit A: `f245d0c0-0fce-4abc-b262-979775968f57`.

`identity.pilot_resolve('unit','DEMO-706A')` returned `AMBIGUOUS` / **2** candidates, while adding site `Beta4 Synthetic North Site` returned `RESOLVED` / **1** candidate. No cross-site merge.

### Source event and Work interpretation

Captured through `foundation.capture_event_internal`:
- `source_kind='chatgpt-plugin-f1-pilot'`
- `source_ref='b4-f1-hosted-20261119-demo-valve-001'`
- Synthetic original: “Synthetic example: At Beta4 Synthetic North Site, unit DEMO-706A, I replaced the inlet valve on demo water heater #1.”
- `event_id=5bfc100a-9022-4192-a317-ecc43615e82e`
- Receipt `RECEIVED`, SHA-256 `b2cb6533625892ee0c8bc4993f9e402951eb906609d00cca34fde567c810637f`.

Then the agent *explicitly* called `work.pilot_interpret` with category `plumbing`, action `replace_valve`, site/unit/equipment UUIDs obtained from the pilot Identity tables. Response:
- `claim_id=3ee187c3-df09-41ac-8254-768ccc60649c`
- `receipt_status=INTERPRETED`, `link_status=EQUIPMENT_LINKED`.

An independent call to `work.pilot_history('Beta4 Synthetic North Site','DEMO-706A','Demo water heater #1')` **returned the exact source event ID, source text, classification, action, correct site, unit and equipment**. Query against South site and same unit label returned **zero** claims.

Repeating the identical `work.pilot_interpret` returned `DUPLICATE` with **same claim ID**.

### Unresolved case

Previously captured F0 synthetic event `0170cbb1-ff53-4261-8a5c-948dd43fb718` was interpreted without site/unit/equipment:
- `claim_id=eddc4afd-bab1-4ef7-a51f-1c4206e506c2`
- `receipt_status=INTERPRETED`, `link_status=UNRESOLVED`.
- No property was fabricated or assigned.

Final independent SQL assertion: **1** event for valve demo source, **1** structured claim for that event, **1** unresolved claim, **2** Foundation queue rows still `QUEUED` (not falsely marked `APPLIED`). `anon` cannot use Work schema or execute the pilot interpretation function. `list_tables`: **2** Foundation events, **2** queue rows, **2** transitions, **5** Identity pilot entities, **2** Work pilot claims.

Supabase security advisors report five `INFO / rls_enabled_no_policy` lints for private, intentionally denied-by-default pilot/Foundation tables: [Supabase linter reference](https://supabase.com/docs/guides/database/database-linter?lint=0008_rls_enabled_no_policy). These are not hidden, nor evidence of an exposed table.

## Honest boundaries / next iteration

1. **Working:** natural-language user input can be manually parsed into structured plugin calls within a ChatGPT conversation. Durable event, scoped identity, Work claim, equipment-specific history and ambiguity are verified on hosted Supabase.
2. **Not yet automated:** no queue consumer, no NLP service, no semantic `APPLIED`/confirmation inbox, no corrections/as_of, cross-agent memory testing, attachment processing or real tenant data. Foundation event_processing remains `QUEUED` even after a pilot claim.
3. **Pilot not canonical:** entities/claims are synthetic and isolated in `pilot_*` tables; no Work jobs/operational history have been imported or attributed. Do not interpret the fixture as a repair at a real 706A.
4. **Authorization unresolved:** the plugin SQL executes under `postgres`; the test agent UUID is fictitious. Do not represent this as verified per-agent identity or least-privilege.
5. **Operational boundary:** Beta 3 untouched; PR #15 draft/open, no automatic merge; GitHub repo visibility is still public.

**Recommended next:** make the existing chat-plugin path ergonomic (single structured capture+interpret orchestration and robust progressive retrieval) and formalize semantic event processing, then corrections and cross-session tests; keep all initial trials synthetic.
