# F4 hosted verification — pending and evidence-based resolution (PASS)

**Date:** 2026-11-20 UTC. All fixtures synthetic. No real maintenance actions were carried out and none are asserted.

## Deployed and tested

- Supabase project **Ariel OS Beta 4**, ref `lgobfwjdtdnbwcarnlil`; **Beta 3 unchanged**.
- Migration `beta4_f4_pending_followups_synthetic_pilot` applied via Supabase plugin, returned `success:true`. SQL Git blob `68938e446cf6e5c0d75ea73c2d5a28eb39f1223e`.
- [PR #20](https://github.com/Seyllc/ariel-os-beta4/pull/20) draft, unmerged. [PG17 CI #44685492697](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44685492697) success with full F0–F4 regression: pre-identity pending, dedup across agents/revisions, normalized key, scoped OPEN/RESOLVED queries, later Work identity linking, new independent closure evidence, exact retry DUPLICATE, conflicting closure persisted as separate failure with original untouched, unconfirmed text does not close, earlier-interpretation reconciliation once only.
- `work.pilot_pending` stores **immutable open evidence**, `work.pilot_pending_closure` stores immutable distinct source event and resolution interpretation. `work.pilot_pending_failure` persists dispatch errors without losing an interpretation. `pilot_pending_list` returns OPEN/RESOLVED/ALL by optional site/unit/equipment labels. The `pending` array in a Work interpretation opens items; the explicit `resolved_pending_ids` array in a *different* synthetic event's Work interpretation resolves the matching item.

## 1. Previously saved Claude interpretation recovered as pending

- Original synthetic Foundation event `6a291ad4-9d47-4ecf-aaa8-ae18fc01ac92`, interpreted by Claude as self-reported, original interpretation `a087126c-0062-4de8-a193-a6b88df32cb2`.
- `work.pilot_reconcile_pending(25)` found five older F3 interpretations, created **three independent pending items**; later revisions of the same event did not create another copy. Repeating reconciliation returned no rows.
- Originating Claude item `pending_id=2c12d755-6eb6-4e78-b626-af2d4c44a2d6`, `pending_key=verify_airflow`, site `Faro Azul`, unit `DEMO-F3-19`, equipment `equipo de ventilación de prueba`. Initially `OPEN`.
- A separate synthetic source event `ebcb1233-21d2-44df-96a9-3a9403c5defd` independently produced `pending_id=9918cbcc-f7f5-4de1-a3cf-af0d8968e646` for `verify_airflow` at the same scope. **These are deliberately separate because their original events differ; F4 dedups by (source_event_id,pending_key), NOT by a guessed cross-event equivalence.**

## 2. Completed synthetic follow-up and preserved closure evidence

A new explicitly fictional confirmation event was captured, **not a real airflow measurement**:
- Closure event `009f98b8-bfac-4b09-a81a-f5b9a05805c0`, raw text: synthetic verification of airflow after the filter replacement in fictional Faro Azul.
- Versioned closure interpretation `1982ad84-8668-47c7-a01e-b37b1556e925`, `domain=work`, explicit `resolved_pending_ids=["2c12d755-6eb6-4e78-b626-af2d4c44a2d6"]`, receipt `RECORDED`.
- Automatic F4 insert trigger added immutable resolution `81e982c4-7856-4031-93ac-a9a0b445fd7a` for the Claude-origin pending.
- Independent `work.pilot_pending_list('ALL','Faro Azul','DEMO-F3-19','equipo de ventilación de prueba')` read: Claude-origin pending `RESOLVED`, separately sourced other pending `OPEN`. Both retain their exact source-event and interpretation UUIDs.
- Independent JOIN from pending to closure and Foundation events returned unchanged *original raw text* and *closure raw text* with both source references intact.
- Explicit replay `work.pilot_resolve_pending(same_id,same_interpretation_id)` returned `DUPLICATE` and the **same** resolution ID.

## 3. Hosted summary / known limits

At time of verification: **3** independent pending, **1 RESOLVED**, **2 OPEN**, **0** pending-dispatch failures. No automatic generic NLP was added; an agent must provide a structured versioned interpretation. A pending is resolved only with another synthetic event and an explicit UUID link, never through similar-looking raw words.

This F4 pilot **does not** deduplicate semantically equivalent pending tasks across **distinct original events**, since that could incorrectly merge separate jobs. Neither `site_label` nor `unit_label` implies an implicitly created canonical Identity row; labels are taken from interpretation and stored without needing Identity to exist. **Status `RESOLVED` means a closure was reported and linked with synthetic evidence; it is not independent verification of a real-world repair.**

**No main merge or Beta 3 changes.**
