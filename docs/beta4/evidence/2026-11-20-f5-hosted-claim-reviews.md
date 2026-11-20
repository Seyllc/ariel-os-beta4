# F5 — Corrections, contradictions and current Work projection (hosted PASS)

**Verified:** 2026-11-20 UTC, PostgreSQL 17. **Synthetic-only pilot** in Supabase project **Ariel OS Beta 4** `lgobfwjdtdnbwcarnlil`. Beta 3 was not touched.

## Implementation and continuous verification

- Migration **`20261120091713_beta4_f5_claim_corrections_disputes_pilot`** installed successfully; verified with `list_migrations`. Source Git blob: `108d77e97d41271984bc0cc558b0db53c851ad64` (`experiments/f5/claim_corrections.sql`).
- [PR #24](https://github.com/Seyllc/ariel-os-beta4/pull/24). [GitHub Actions full F0–F5 PG17 PASS](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44709261235), including F5 CHAIN PASS, SCOPE PASS, RECONCILE PASS and F0–F4 regression suites.
- New append-only `work.pilot_claim_review` plus immutable `work.pilot_claim_review_failure`; `work.pilot_apply_claim_review` for explicit review evidence; triggers on interpretation/work claim insertion and a reconciliation function; `work.pilot_current_claims(site,unit,equipment)` derives the active state; `work.pilot_claim_review_history(root_claim_id)` preserves every review source.
- For a correction, `claim_review` in a *new versioned Work interpretation of a separate synthetic event* must contain `target_claim_id`, `kind=CORRECTION`, `reason`, and the `expected_current_review_id` when a prior correction exists. For a contradiction, use `kind=CONTRADICTION` with the correct active expected revision. Each review must match the original registered site/unit/equipment. A correction never mutates `foundation.event`, `foundation.pilot_interpretation`, or old `work.pilot_claim`; it changes a derived current projection only. A contradiction produces `DISPUTED` without electing the last writer as truth.
- No individual-agent identification is an acceptance gate, per owner decision. Access to the project's private functions still requires an authorized connection.

## Real cross-provider chain, all **fictional** repairs

The original source event was previously written by ChatGPT, interpreted by Claude through its own Supabase connection, and connected to Work in F3:
- Original event `6a291ad4-9d47-4ecf-aaa8-ae18fc01ac92`, original interpretation `a087126c-0062-4de8-a193-a6b88df32cb2`.
- Root Work claim `45705a83-7f98-4a3e-9547-280d209e7c4e`, `action_code=replace_filter`, site `Faro Azul`, unit `DEMO-F3-19`, equipment `equipo de ventilación de prueba`.

**First explicit correction (new synthetic evidence):**
- Event `e54522ec-a269-4b5b-beda-1fde686f5226`; interpretation `ff8f8f68-d869-4514-9d0d-e4fa807cf764`.
- New Work evidence claim `c4cf729c-2866-4b24-bd1e-2e11f4376e78`, `action_code=clean_filter`.
- New immutable `CORRECTION` review `fa41442d-4b67-41a9-8372-a6f5dd9e5e5d` points to original root claim; current projection became **`CORRECTED` / `clean_filter`**.
- Independent read confirmed original `foundation.event.raw_text` and original Work `replace_filter` still unchanged.

**Contradiction (independent synthetic source):**
- Event `3dbd9437-1476-4da5-ab90-6608e70132f5`, interpretation `406b8089-d314-495c-b716-2dbf08bf94d7`.
- New immutable `CONTRADICTION` review `23c95ce7-b5b0-4a29-97c9-5e88aecac164` references the current correction id `fa41442d-4b67-41a9-8372-a6f5dd9e5e5d`.
- Independent current-state query: **`current_state=DISPUTED`**, `current_action=clean_filter`, `active_contradictions=1`, `total_review_events=2`. New conflicting action `replace_filter` was NOT silently promoted to current.

**Stale correction rejected, source retained:**
- Event `5a86f355-7348-4b99-a8cc-b91a2628f306`, interpretation `28ba8c22-bf5a-4ed6-9bf6-0c10e64a6d32` was submitted without the current correction ID.
- F5 recorded **`SQLSTATE=23505`** and diagnostic `Stale or incorrect expected current correction` in `work.pilot_claim_review_failure` (expected test failure); the new source and interpretation survived.
- There was NO accepted review for this rejected input. Current remained **`DISPUTED` / `clean_filter`** with exactly 2 accepted review records.

**Unrelated F4 state unchanged:** at verification time, 3 synthetic pending records, 1 closed. The F5 deliberate stale-correction fixture produces 1 logged review failure by design (not a system outage).

## Security and limits

Supabase Security Advisor emitted only `INFO rls_enabled_no_policy` for the internal/private pilot tables: enabled and forced RLS with no public policies, plus revoked public role grants. See [Supabase RLS guide](https://supabase.com/docs/guides/database/postgres/row-level-security). No change was made to public policies.

This F5 pilot covers **corrections to already registered scoped Work claims about the same asset**. It does not fix mistaken Identity associations or apply directly to real jobs. The status `DISPUTED` means contradictory assertions were submitted, not that either is independently verified. The Work projections are technical interpretations of synthetic evidence, NOT production claims of completed maintenance.
