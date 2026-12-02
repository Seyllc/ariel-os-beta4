-- Canonical clean-build migration 050 / Ariel OS Beta 4.
-- Pilot W6 also covers Personal, so the owner's real goals, preferences and
-- life events can be recorded (owner authorization below). Same mechanism as
-- 043 (Therapy) and 048 (Health). Replaying it is a no-op.

select foundation.widen_pilot('W6','personal',
  'owner 2026-12-01 18:22 CST: "1 🟢" to "Datos reales en Personal ... abrir el piloto W6 a Personal" (chat:2026-12-01:p1-real-personal-data)');

update foundation.capability
   set contract=jsonb_set(contract,'{data_policy}',to_jsonb(
     'Real records under pilot W6 (raw_payload {"pilot":"W6"}); tests carry {"synthetic":true}. Nothing from Personal goes into outputs for third parties.'::text))
 where area='personal.life';
