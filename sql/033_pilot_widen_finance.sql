-- Canonical clean-build migration 033 / Ariel OS Beta 4.
-- Pilot W6 also covers Finance, so the real ClearRiver checks can be
-- recorded against the real invoices (owner authorization below). Same
-- mechanism as 025 (Office): foundation.widen_pilot keeps the history in
-- foundation.pilot_change.

select foundation.widen_pilot('W6','finance',
  'Owner in chat, 2026-11-24 04:17 CST: «si» (asked whether pilot W6 may cover Finance to record the real ClearRiver checks).');

update foundation.capability
   set contract=jsonb_set(contract,'{data_policy}',to_jsonb(
     'Real payments under pilot W6 (raw_payload {"pilot":"W6"}); tests carry {"synthetic":true}. A check photo is an Office document (hash + extracted text).'::text))
 where area='finance.payments';
