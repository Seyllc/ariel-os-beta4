-- Canonical migration 076 / Ariel OS Beta 4 — WF0 G0: Work contracts and
-- connector signatures (issue #144). Owner 🟢 2026-12-17 17:04 CST for the
-- content C1–C6 with GPT's corrections (#144 turn 17) and for a local
-- branch + CI; NOT for hosted application, which needs its own approval,
-- B1 RESTORE PASS and PAR-01.
-- Number 076 is provisional: stacked on #143 (074/075) only for contiguous
-- migrations; renumber if the integration order changes.
--
-- What changes is what agents read, not the data model:
--  C1 work.facts: investigation is registrable; a question alone adds no fact;
--     an adopted suggestion is a decision or hypothesis, not proof of work.
--  C2 work.facts: how to correct/dispute with claim_review (legacy facts, NOT
--     items: 013 refuses items + claim_review) and its limits.
--  C3 work.jobs: the system example is an instruction, not "buildium";
--     never a second job; wrong key/site/unit/company -> tell the owner.
--  C4 foundation.connector_signatures: names come from the contract text AND
--     the registered R3/R4 pointers (list_fns, detail_fns), still filtered by
--     foundation.connector_callable(): no new exposure.
--  C5 work.hours: first rule rewritten (plan vs plan in action, said in
--     passing, ETA in G0 = preserve + optional INFERRED + tell the owner);
--     the other rules stay.
--  C6 foundation.events: interpret rules compressed to stay within R2
--     (2,500 chars); DONE points to claim_review.
-- Rollback: sql/rollback/076_work_g0_contracts_down.sql (not canonical).
begin;

-- C1 + C2 -----------------------------------------------------------------
update foundation.capability
   set contract=jsonb_set(contract,'{rules}',(contract->'rules')||jsonb_build_array(
     'Record Work-relevant investigation before, during and after visits: symptoms, tests and results, hypotheses, options, missing resources or help, changed plans; keep uncertainty and source. A question alone adds no fact; an adopted suggestion is a decision or hypothesis, not proof of work.',
     'Correct or dispute an applied root claim from a NEW event: legacy "facts" {"site","unit","equipment","category","action"} on the same scope, NOT items, plus "claim_review":{"target_claim_id","kind":"CORRECTION|CONTRADICTION","reason","expected_current_review_id":null or the current correction id}. Always pass it; check the receipt. Another site/unit is unsupported: tell the owner.'))
 where area='work.facts';

-- C3 ----------------------------------------------------------------------
update foundation.capability
   set contract=jsonb_set(contract,'{envelope}',to_jsonb(replace(contract->>'envelope',
         '"system":"buildium"','"system":"<ticket platform per owner rules>"')))
                || jsonb_build_object('amend',
         'Key, site, unit and company cannot be amended yet: if one is wrong, keep the evidence and tell the owner; never open a second job for the same ticket.')
 where area='work.jobs';

-- C5 ----------------------------------------------------------------------
update foundation.capability
   set contract=jsonb_set(contract,'{rules,0}',to_jsonb(
     'STATED only for an explicit owner time. MESSAGE_TIME + direct_report:true only for explicit arriving/leaving now, identifiable visit, at=event.occurred_at (not capture time); one mark. Said in passing counts the same; do not ask again. No mark from agenda, drafts, plans or "salgo en N". ETA "llego en N": preserve the owner report; optionally INFERRED pending at message time + N, basis owner ETA N; tell the owner it cannot count yet (WF0-01). Never direct_report for ETA, ambiguous scope or historical guess.'::text))
 where area='work.hours';

-- C6 ----------------------------------------------------------------------
update foundation.capability
   set contract=jsonb_set(jsonb_set(contract,
     '{technical_states,DONE}',
     to_jsonb('Applied; new job/visit/items refused: capture a new event (fact fixes: work.facts claim_review).'::text)),
     '{interpret,rules}',
     jsonb_build_array(
       'Append-only; never edit the event; submission_ref = idempotency key.',
       'Read foundation.contract(area) before writing Work; apply work.facts investigation rule before closing Work context.',
       'Then work.operational_receipts(event_id, 10): only APPLIED was written; report the rest, and at a pause what Work recorded vs context.'))
 where area='foundation.events';

-- C4 ----------------------------------------------------------------------
-- Exact signatures of the functions an area names (live, never stale): from
-- the contract text and from its R3/R4 pointers. Exposure is unchanged: only
-- functions foundation.connector_callable() already allows.
create or replace function foundation.connector_signatures(p_area text)
returns jsonb
language sql stable set search_path='' as $f$
  select coalesce(jsonb_object_agg(x.fn, x.args), '{}'::jsonb)
    from (
      select distinct nm.fn,
             (select string_agg(pg_get_function_arguments(p.oid), ' | ' order by pg_get_function_arguments(p.oid))
                from pg_proc p join pg_namespace n on n.oid=p.pronamespace
               where n.nspname=split_part(nm.fn,'.',1) and p.proname=split_part(nm.fn,'.',2)) as args
        from (
          select coalesce(m[1], c.domain)||'.'||m[2] as fn
            from foundation.capability c
            cross join lateral regexp_matches(c.contract::text, '(?:\m([a-z]+)\.)?\m([a-z][a-z_0-9]*)\s*\(', 'g') m
           where c.area = p_area
          union
          select n.nspname||'.'||p.proname
            from foundation.capability c
            cross join lateral unnest(c.list_fns || c.detail_fns) r(fn)
            join pg_proc p on p.oid=r.fn::oid
            join pg_namespace n on n.oid=p.pronamespace
           where c.area = p_area
        ) nm
        join foundation.connector_callable() cf on cf.fn = nm.fn
    ) x
$f$;
revoke all on function foundation.connector_signatures(text) from public, anon, authenticated, service_role;

commit;
