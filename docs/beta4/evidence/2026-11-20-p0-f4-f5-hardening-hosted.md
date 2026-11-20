# P0 F4/F5 — hosted hardening evidence (PASS)

**Date:** 2026-11-20 UTC. **Scope:** Supabase **Ariel OS Beta 4** only (`lgobfwjdtdnbwcarnlil`), synthetic/fictional maintenance only. Beta 3 unchanged.

## Code, tests and deployment

- SQL: `experiments/hardening/f4_f5_operational_safety.sql`, exact Git blob `88220a06f8cbd90603bc3522ee3bf7e4ba6ea25b`.
- Test: `tests/hardening/f4_f5_operational_safety_smoke.sql`.
- Workflow: `.github/workflows/p0-f4-f5-operational-safety.yml`.
- [PR #26](https://github.com/Seyllc/ariel-os-beta4/pull/26) and [GitHub Actions PG17 run #44722502012](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44722502012), **PASS**, including every F0–F5 previous regression.
- Hosted migration **`20261120105059_beta4_p0_f4_f5_scope_and_semantic_receipts`** successfully applied. Verified with Supabase `list_migrations`. It **replaces one private F4 function** and adds **one private read-only receipt function**; no canonical event, interpretation, existing claim or pending-history rows were overwritten.

## A. F4 rejects wrong-property / wrong-unit / wrong-equipment closure

`work.pilot_resolve_pending(p_pending_id,p_resolution_interpretation_id)` now requires:
- An immutable pending referencing an original **synthetic** event, and new **synthetic** Work interpretation from a **different** Foundation event with explicit `resolved_pending_ids` containing this exact pending UUID.
- **Both original and closure must identify a non-empty site and unit**.
- The case-folded trimmed `site`, `unit`, and **nullable equipment** scope labels must exactly match; absence versus presence of equipment counts as different scope. No automatic fallback from site-only source to guessed unit.
- If any scope check fails, `SQLSTATE=22023` is caught by F4's existing interpreter dispatcher and saved in `work.pilot_pending_failure`, retaining the interpretation and source, leaving pending open.
- If a valid closure already exists, repeating the identical reference returns `DUPLICATE`; incompatible subsequent evidence remains rejected.

### Hosted synthetic scenario

- Original event `db3f84e3-e90f-46db-a04c-188304e30e4f`, interpretation `5939852a-8bc4-4564-8dd1-d3c7904b5fe6`, pending `4b322415-2a07-4be2-9a89-da63877bd1c8` / `verify_demo_pressure`, on fictional `Faro Azul` / `DEMO-F3-19` / `equipo de ventilación de prueba`. Initially OPEN.
- Wrong site `Faro Rojo`: event `ca8f5e86-4bbd-414f-9b14-4e5b01b88a90`, interpretation `d0f31023-f6d1-4209-b0c6-c7efe042fe9c` → **REJECTED**, `PENDING_OPERATION_REJECTED`, SQLSTATE `22023`.
- Wrong unit `DEMO-F3-99`: event `4b178859-3a24-47fd-848d-5e166a3577ec`, interpretation `69d9f1be-3306-469f-9f41-2ab8b2269ce7` → **REJECTED**, `22023`.
- Wrong equipment `otro equipo de prueba`: event `c3a22a7f-dc05-478b-817c-af0dd5bf2f3d`, interpretation `c059d07d-ee37-4a15-b02c-ffa2e51279b8` → **REJECTED**, `22023`.
- Three independent SQL receipts confirmed **closure_count=0** while the three invalid interpretations and Foundation source events persisted.
- Matching normalized scope (case/whitespace differences intentionally included): event `5d1ddcae-6fec-4131-9688-5987d59a26d9`, interpretation `388952f3-ba2b-4aa3-a33a-f795db4b5a18`, immutable closure `27f1444e-f3d6-4a40-88e5-be741ab200e2` → **RESOLVED**, receipt `domain_status=APPLIED`, `domain_effect=PENDING_RESOLUTION_RECORDED`, technical state `DONE`.
- Replaying that same closure returned **`DUPLICATE`** with unchanged resolution ID.
- The older synthetic Claude-origin Faro Azul closure, predating hardening, was independently replayed and also returned **`DUPLICATE`** with unchanged ID.

## B. F5: technical DONE must not claim Work semantic success

New read-only function:

```sql
select * from work.pilot_operational_receipts(
  '5a86f355-7348-4b99-a8cc-b91a2628f306'::uuid,
  200
);
```

Returns **one row per stored interpretation version**, or one source-only row when none exists:
- `technical_state` from Foundation (unchanged), **separate** from `domain_status` and `domain_effect` derived from Work tables.
- A persisted F5 rejected review or F4 failed follow-up **takes precedence over a Work claim** for the same interpretation.
- Includes `work_claim_id`, `review_id`, new/resolved pending counts, `error_sqlstate` and `error_message`.
- **Actual hosted historical F5 negative sample:** original source ref `f5-faro-azul-stale-correction-20261120-001`, interpretation `28ba8c22-bf5a-4ed6-9bf6-0c10e64a6d32`, technical `DONE`, Work claim ID `ac0a450a-f374-494c-a9a7-a644c63a023d`, but **`domain_status=REJECTED`**, **`domain_effect=REVIEW_REJECTED`**, `error_sqlstate=23505` and diagnostic `Stale or incorrect expected current correction`.
- Original hosted successful F5 correction `e54522ec-a269-4b5b-beda-1fde686f5226` independently returned `APPLIED` and `CORRECTION_RECORDED`.
- Invalid F4 hosted closure interpretations above returned `REJECTED / PENDING_OPERATION_REJECTED` even where technical state was `WAITING_IDENTITY`.

These are **database effect statuses**, not physical proof that maintenance happened.

## Access, residual limits, next gates

- Supabase privileges checked: **anon, authenticated, and service_role have no direct EXECUTE** on the new read-only receipt function; anonymous roles also cannot execute F4 closing function. RLS remains forced on internal pilot tables. Security advisor: only 11 `INFO rls_enabled_no_policy` for deliberately closed internal tables; [Supabase linter explanation](https://supabase.com/docs/guides/database/database-linter?lint=0008_rls_enabled_no_policy).
- Hosted final state after fixture tests: **19 events, all synthetic**, 4 independent pending records, 2 closure records, 3 intentionally rejected invalid pending closure attempts, 1 existing intentionally rejected F5 review. The three pending failures are **expected negative-test artifacts**, not production incidents.
- **Known strictness tradeoff:** this pilot compares *reported normalized scope labels* in interpretations. It does **not** independently prove canonical Identity association. Site-only or unit-unknown pending cannot be auto-closed; it must be resolved explicitly. For real data, move to versioned canonical asset identity links and authorized task linkage.
- `work.pilot_operational_receipts` is a **per-interpretation operational truth** function with a limit of 200 and no cursor-based pagination; consumer agents must not assume a raw `technical_state=DONE` equals Work semantic `APPLIED`.
- **Real data remains NO GO:** no supported real-data intake processing, no full cross-domain runtime/Identity correction contract, GitHub repository is public, current F0–F5 system still synthetic. Individual agent authentication is NOT required by owner decision.
- This verification **did not modify Beta 3**, did not use any real property or tenant data, and did not claim real-world completion.
