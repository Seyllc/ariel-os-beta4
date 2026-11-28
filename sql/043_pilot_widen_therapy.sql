-- Canonical clean-build migration 043 / Ariel OS Beta 4.
-- Pilot W6 also covers Therapy, so the owner's real accounts can be recorded
-- (owner authorization below). Same mechanism as 025 (Office) and 033
-- (Finance): foundation.widen_pilot keeps the history in
-- foundation.pilot_change. Replaying it is a no-op.

select foundation.widen_pilot('W6','therapy',
  'owner 2026-11-27 19:38 CST: "ahoritizo la expansión del piloto w6" (chat:2026-11-27:t1-apply-and-widen-therapy)');

update foundation.capability
   set contract=jsonb_set(contract,'{data_policy}',to_jsonb(
     'Real accounts under pilot W6 (raw_payload {"pilot":"W6"}); tests carry {"synthetic":true}. Nothing from Therapy goes into outputs for third parties.'::text))
 where area='therapy.episodes';
