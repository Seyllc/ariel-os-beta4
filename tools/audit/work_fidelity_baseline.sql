-- Ariel OS Beta 4 — Work fidelity baseline (issue #144). Definitions v2.
-- READ ONLY. Aggregate counts only: no raw text, names, places or case ids.
--
-- Authorization: the owner authorized an EXCEPTIONAL read-only audit scoped to
-- this investigation (2026-12-17). It does not make free SQL a normal path.
-- Running THIS v2 needs a new explicit owner authorization; until then its
-- results are NOT MEASURED. The frozen v1 results (cutoff 2026-12-17 15:35 CST,
-- reproduced by GPT) come from work_fidelity_baseline_v1.sql and are kept in
-- docs/beta4/WORK_FIDELITY_BASELINE.md.
--
-- How to run: begin transaction read only; <this query>; commit;
-- Population: real pilot data only (event raw_payload ? 'pilot'), on every
-- metric, including rows reached through a source event.
--
-- v2 changes after GPT review (#144, turn 4):
--  * As-of states: technical state = last foundation.event_transition at or
--    before the cutoff (journal written by trigger on event_processing).
--  * Every derived row is limited to the cutoff by its own timestamp.
--  * M1b splits events into declared work / declared other domains only /
--    undeclared.
--  * M7 reported for all real events and for work-declared events.
--  * M2 also counts work.job_external_status as an effect.
--  * M3, M4, M6, M8 filtered to pilot provenance.
--  * M5 is "Work and event functions", not a Work denominator; connector
--    calls cannot be tied to pilot events, so M5 stays outside pilot_event.
--  * After GPT turn 11: M1b numerator limited to as-of DONE; M4 splits job
--    references into absent / invalid / valid-not-found. M2 remains a proxy
--    (absence of rows), to be checked against operational_receipts,
--    distinguishing rejected or pending revisions and intentional no-effect.
--
-- Definitions:
--  agent  = foundation.connector_key.label for event.verified_agent_id;
--           'other' when the capture did not come through a connector key.
--  M1  events declaring 'work' whose as-of state is DONE and that were closed
--      CONTEXT_ONLY by the cutoff / events declaring 'work' with as-of DONE.
--  M1b events by declaration class (work / other domains only / undeclared):
--      as-of DONE and closed CONTEXT_ONLY / as-of DONE (same population as
--      M1). 'Closed CONTEXT_ONLY' = a CONTEXT_ONLY note recorded by the cutoff;
--      a note is append-only, so it marks how the event was closed then, not
--      whether a later revision reopened it (reopen leaves a REOPENED note).
--  M2  Work interpretation revisions with no derived Work row recorded by the
--      cutoff / Work interpretation revisions. Absence of rows, not the
--      receipt's semantic status: cross-check against operational_receipts.
--  M3  open pendings (opened and not closed by the cutoff) whose job's last
--      state by the cutoff is DONE or CANCELLED / open pendings; median age.
--      A signal to investigate, not a defect by itself.
--  M4  open pendings by job reference in their interpretation: valid (object
--      with non-empty system and ref), absent, invalid (present but null,
--      empty or malformed), and valid but not found at the cutoff.
--      Ownership not derived is a signal, not a failure by itself.
--  M5  connector calls to Work and event functions: failed / total, by
--      function and SQLSTATE.
--  M6  hypotheses older than 7 days at the cutoff with >= 1 assessment by the
--      cutoff / hypotheses older than 7 days (same cohort).
--  M7  events whose as-of state is WAITING_INTERPRETATION for more than 24 h
--      at the cutoff: all real events, and work-declared events.
--  M8  formal corrections (work.claim_review) recorded by the cutoff.

with params as (
  select timestamptz '2026-12-17 15:35:00-06' as until
),
agent as (
  select k.agent_id, min(k.label) as label from foundation.connector_key k group by k.agent_id
),
pilot_event as (
  select e.id from foundation.event e cross join params
   where e.raw_payload ? 'pilot' and e.recorded_at <= params.until
),
asof as (
  select distinct on (t.event_id) t.event_id, t.next_state as state, t.observed_at
    from foundation.event_transition t cross join params
   where t.observed_at <= params.until
   order by t.event_id, t.observed_at desc, t.id desc
),
ev as (
  select e.id, e.recorded_at,
         coalesce(a.label, 'other') as agent,
         case when e.raw_payload->'domains' ? 'work' then 'work'
              when jsonb_typeof(e.raw_payload->'domains') = 'array'
                   and jsonb_array_length(e.raw_payload->'domains') > 0 then 'other_domains'
              else 'undeclared' end as declared,
         s.state, s.observed_at as state_since,
         exists(select 1 from foundation.event_note n, params
                 where n.event_id = e.id and n.kind = 'CONTEXT_ONLY'
                   and n.recorded_at <= params.until) as context_only
    from foundation.event e
    join pilot_event pe on pe.id = e.id
    left join asof s on s.event_id = e.id
    left join agent a on a.agent_id = e.verified_agent_id
),
wi as (
  select i.id, coalesce(a.label, 'other') as agent,
         not (
              exists(select 1 from work.claim x where x.source_interpretation_id = i.id and x.interpreted_at <= p.until)
           or exists(select 1 from work.job x where x.opened_by_interpretation_id = i.id and x.recorded_at <= p.until)
           or exists(select 1 from work.job_state x where x.source_interpretation_id = i.id and x.recorded_at <= p.until)
           or exists(select 1 from work.job_external_status x where x.source_interpretation_id = i.id and x.recorded_at <= p.until)
           or exists(select 1 from work.visit x where x.opened_by_interpretation_id = i.id and x.recorded_at <= p.until)
           or exists(select 1 from work.visit_state x where x.source_interpretation_id = i.id and x.recorded_at <= p.until)
           or exists(select 1 from work.time_mark x where x.source_interpretation_id = i.id and x.recorded_at <= p.until)
           or exists(select 1 from work.pending x where x.source_interpretation_id = i.id and x.opened_at <= p.until)
           or exists(select 1 from work.pending_closure x where x.resolution_interpretation_id = i.id and x.closed_at <= p.until)
           or exists(select 1 from work.hypothesis_assessment x where x.source_interpretation_id = i.id and x.recorded_at <= p.until)
           or exists(select 1 from work.claim_review x where x.review_interpretation_id = i.id and x.recorded_at <= p.until)
         ) as no_effect
    from foundation.interpretation i
    join foundation.event e on e.id = i.event_id
    join pilot_event pe on pe.id = e.id
    cross join params p
    left join agent a on a.agent_id = e.verified_agent_id
   where i.interpretation->>'domain' = 'work' and i.recorded_at <= p.until
),
last_job as (
  select distinct on (s.job_id) s.job_id, s.state
    from work.job_state s cross join params
   where s.recorded_at <= params.until
   order by s.job_id, s.recorded_at desc, s.id desc
),
open_p as (
  select p.id, p.opened_at, lj.state as job_state, j.id as job_id,
         case when not (i.interpretation ? 'job') then 'absent'
              when jsonb_typeof(i.interpretation->'job') = 'object'
               and nullif(btrim(i.interpretation->'job'->>'system'), '') is not null
               and nullif(btrim(i.interpretation->'job'->>'ref'), '') is not null then 'valid'
              else 'invalid' end as job_ref
    from work.pending p
    join pilot_event pe on pe.id = p.source_event_id
    cross join params
    left join foundation.interpretation i on i.id = p.source_interpretation_id
    left join work.job j on j.system = i.interpretation->'job'->>'system'
                        and j.ref = btrim(i.interpretation->'job'->>'ref')
                        and j.recorded_at <= params.until
    left join last_job lj on lj.job_id = j.id
   where p.opened_at <= params.until
     and not exists(select 1 from work.pending_closure c
                     where c.pending_id = p.id and c.closed_at <= params.until)
),
calls as (
  select k.label as agent, c.fn, c.ok, c.sqlstate
    from foundation.connector_call c
    join foundation.connector_key k on k.id = c.key_id
    cross join params
   where c.called_at <= params.until and c.action = 'call'
     and (c.fn like 'work.%' or c.fn in ('foundation.submit_interpretation',
          'foundation.close_as_context', 'foundation.capture_event_internal'))
),
hyp as (
  select c.id,
         exists(select 1 from work.hypothesis_assessment h, params
                 where h.hypothesis_claim_id = c.id and h.recorded_at <= params.until) as assessed
    from work.claim c
    join pilot_event pe on pe.id = c.source_event_id
    cross join params
   where c.fact_kind = 'HYPOTHESIS' and c.interpreted_at <= params.until - interval '7 days'
)
select jsonb_build_object(
  'definitions', 'v2',
  'cutoff', (select until from params),
  'events_real', (select count(*) from ev),
  'events_without_asof_state', (select count(*) from ev where state is null),
  'M1', (select jsonb_agg(x order by x.agent) from (
       select agent, count(*) filter (where context_only) as closed_context, count(*) as done
         from ev where declared = 'work' and state = 'DONE' group by agent) x),
  'M1b', (select jsonb_agg(x order by x.declared, x.agent) from (
       select declared, agent, count(*) filter (where context_only and state = 'DONE') as closed_context,
              count(*) filter (where state = 'DONE') as done, count(*) as events
         from ev group by declared, agent) x),
  'M2', (select jsonb_agg(x order by x.agent) from (
       select agent, count(*) filter (where no_effect) as no_effect, count(*) as revisions
         from wi group by agent) x),
  'M3_M4', (select jsonb_build_object(
       'open_pendings', count(*),
       'on_done_or_cancelled_job', count(*) filter (where job_state in ('DONE','CANCELLED')),
       'job_ref_absent', count(*) filter (where job_ref = 'absent' or job_ref is null),
       'job_ref_invalid', count(*) filter (where job_ref = 'invalid'),
       'job_ref_valid_not_found', count(*) filter (where job_ref = 'valid' and job_id is null),
       'median_age_days_on_closed_job', round((percentile_cont(0.5) within group (
            order by extract(epoch from ((select until from params) - opened_at)) / 86400)
            filter (where job_state in ('DONE','CANCELLED')))::numeric, 1))
       from open_p),
  'M5', (select jsonb_agg(x order by x.agent, x.fn) from (
       select agent, fn, count(*) as calls, count(*) filter (where not ok) as failed,
              jsonb_object_agg(coalesce(sqlstate, 'ok'), n) as by_sqlstate
         from (select agent, fn, ok, sqlstate, count(*) over (partition by agent, fn, sqlstate) as n
                 from calls) q
        group by agent, fn) x),
  'M6', (select jsonb_build_object('hypotheses_older_7d', count(*),
                                   'with_assessment', count(*) filter (where assessed)) from hyp),
  'M7', (select jsonb_build_object(
       'all_real', count(*),
       'work_declared', count(*) filter (where declared = 'work'))
       from ev where state = 'WAITING_INTERPRETATION'
         and state_since < (select until from params) - interval '24 hours'),
  'M8_claim_reviews', (select count(*) from work.claim_review r
       join work.claim c on c.id = r.target_claim_id
       join pilot_event pe on pe.id = c.source_event_id
       cross join params where r.recorded_at <= params.until)
) as baseline;
