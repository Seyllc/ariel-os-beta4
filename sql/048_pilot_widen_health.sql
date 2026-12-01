-- Canonical clean-build migration 048 / Ariel OS Beta 4.
-- Pilot W6 also covers Health, so the owner's real uses, urges and pain can
-- be recorded (owner authorization below). Same mechanism as 043 (Therapy).
-- Replaying it is a no-op.
-- A pilot could cover at most 5 domains; W6 already covers 5, so the limit
-- goes to 10 (the number of domains Ariel OS plans, with room).

alter table foundation.pilot drop constraint pilot_domains_check;
alter table foundation.pilot add constraint pilot_domains_check
  check (cardinality(domains) between 1 and 10);

select foundation.widen_pilot('W6','health',
  'owner 2026-12-01 08:22 CST: "Te autorizo a uso de datos reales" (chat:2026-12-01:h1-real-health-data)');

update foundation.capability
   set contract=jsonb_set(contract,'{data_policy}',to_jsonb(
     'Real records under pilot W6 (raw_payload {"pilot":"W6"}); tests carry {"synthetic":true}. Nothing from Health goes into outputs for third parties.'::text))
 where area='health.records';
