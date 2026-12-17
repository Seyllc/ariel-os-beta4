-- Ariel OS Beta 4 — Work fidelity baseline (issue #144). Definitions v1, FROZEN: produced the 2026-12-17 15:35 CST results (reproduced by GPT). Superseded by work_fidelity_baseline.sql (v2); kept unchanged for reproducibility.
-- READ ONLY. Aggregate counts only: no raw text, names, places or case ids.
-- Authorized by the owner on 2026-12-17 15:34 CST as an EXCEPTIONAL read-only
-- audit, scoped to this investigation. It does not make free SQL a normal path:
-- operational reads and writes keep going through the F4 connector.
--
-- How to run: in a read-only transaction against the hosted project, after
-- setting the cutoff in params.until (the instant the baseline is frozen):
--   begin transaction read only;  <this query>;  commit;
-- Only real pilot data is counted (raw_payload ? 'pilot'); synthetic is excluded.
--
-- Definitions (also in docs/beta4/WORK_FIDELITY_BASELINE.md):
--  agent      = foundation.connector_key.label for event.verified_agent_id;
--               'other' when the capture did not come through a connector key.
--  M1  Work-declared events (raw_payload.domains ? 'work') in DONE that were
--      closed CONTEXT_ONLY / Work-declared events in DONE.
--  M1b All real events closed CONTEXT_ONLY, by agent (context, no denominator).
--  M2  Work interpretation revisions with no derived Work row (claim, job,
--      job_state, visit, visit_state, time_mark, pending, pending_closure,
--      hypothesis_assessment, claim_review) / Work interpretation revisions.
--  M3  Open pendings whose job's last state at the cutoff is DONE or CANCELLED
--      / open pendings; plus median age in days.
--  M4  Open pendings with no derivable job / open pendings.
--  M5  Connector calls to Work and event functions: failed / total by fn.
--  M6  Hypotheses older than 7 days with >= 1 assessment / hypotheses older
--      than 7 days.
--  M7  Events currently in WAITING_INTERPRETATION for more than 24 h
--      (current state, not reconstructed as of the cutoff).
--  M8  Formal corrections recorded (work.claim_review).
-- Windows: 'all' = from the first real event; 'f4' = from the start of the
-- connector log (2026-12-05 21:15:37Z). Weeks are ISO weeks in America/Chicago.

with params as (
  select timestamptz '2026-12-17 15:35:00-06' as until,
         timestamptz '2026-12-05 21:15:37+00' as f4_from
),
agent as (
  select k.agent_id, min(k.label) as label from foundation.connector_key k group by k.agent_id
),
ev as (
  select e.id, e.recorded_at,
         coalesce(a.label, 'other') as agent,
         to_char(e.recorded_at at time zone 'America/Chicago', 'IYYY-"W"IW') as week,
         coalesce(e.raw_payload->'domains' ? 'work', false) as declared_work,
         p.technical_state,
         exists(select 1 from foundation.event_note n where n.event_id = e.id
                  and n.kind = 'CONTEXT_ONLY' and n.recorded_at <= params.until) as context_only
    from foundation.event e
    join foundation.event_processing p on p.event_id = e.id
    cross join params
    left join agent a on a.agent_id = e.verified_agent_id
   where e.raw_payload ? 'pilot' and e.recorded_at <= params.until
),
wi as (
  select i.id, i.event_id, i.recorded_at, coalesce(a.label, 'other') as agent,
         to_char(i.recorded_at at time zone 'America/Chicago', 'IYYY-"W"IW') as week,
         not (
              exists(select 1 from work.claim x where x.source_interpretation_id = i.id)
           or exists(select 1 from work.job x where x.opened_by_interpretation_id = i.id)
           or exists(select 1 from work.job_state x where x.source_interpretation_id = i.id)
           or exists(select 1 from work.visit x where x.opened_by_interpretation_id = i.id)
           or exists(select 1 from work.visit_state x where x.source_interpretation_id = i.id)
           or exists(select 1 from work.time_mark x where x.source_interpretation_id = i.id)
           or exists(select 1 from work.pending x where x.source_interpretation_id = i.id)
           or exists(select 1 from work.pending_closure x where x.resolution_interpretation_id = i.id)
           or exists(select 1 from work.hypothesis_assessment x where x.source_interpretation_id = i.id)
           or exists(select 1 from work.claim_review x where x.review_interpretation_id = i.id)
         ) as no_effect
    from foundation.interpretation i
    join foundation.event e on e.id = i.event_id
    cross join params
    left join agent a on a.agent_id = e.verified_agent_id
   where i.interpretation->>'domain' = 'work' and e.raw_payload ? 'pilot'
     and i.recorded_at <= params.until
),
last_job as (
  select distinct on (s.job_id) s.job_id, s.state
    from work.job_state s cross join params
   where s.recorded_at <= params.until
   order by s.job_id, s.recorded_at desc, s.id desc
),
open_p as (
  select p.id, p.opened_at, lj.state as job_state, j.id as job_id
    from work.pending p
    cross join params
    left join foundation.interpretation i on i.id = p.source_interpretation_id
    left join work.job j on j.system = i.interpretation->'job'->>'system'
                        and j.ref = btrim(i.interpretation->'job'->>'ref')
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
    from work.claim c cross join params
   where c.fact_kind = 'HYPOTHESIS' and c.interpreted_at <= params.until - interval '7 days'
)
select jsonb_build_object(
  'cutoff', (select until from params),
  'events_real', (select count(*) from ev),
  'M1_all', (select jsonb_agg(x order by x.agent) from (
       select agent, count(*) filter (where context_only) as closed_context,
              count(*) as declared_work_done
         from ev where declared_work and technical_state = 'DONE' group by agent) x),
  'M1_by_week', (select jsonb_agg(x order by x.week, x.agent) from (
       select week, agent, count(*) filter (where context_only) as closed_context,
              count(*) as declared_work_done
         from ev where declared_work and technical_state = 'DONE' group by week, agent) x),
  'M1b_context_only_all_events', (select jsonb_agg(x order by x.agent) from (
       select agent, count(*) filter (where context_only) as closed_context, count(*) as events
         from ev group by agent) x),
  'M2_all', (select jsonb_agg(x order by x.agent) from (
       select agent, count(*) filter (where no_effect) as no_effect, count(*) as revisions
         from wi group by agent) x),
  'M2_by_week', (select jsonb_agg(x order by x.week, x.agent) from (
       select week, agent, count(*) filter (where no_effect) as no_effect, count(*) as revisions
         from wi group by week, agent) x),
  'M3_M4', (select jsonb_build_object(
       'open_pendings', count(*),
       'on_done_or_cancelled_job', count(*) filter (where job_state in ('DONE','CANCELLED')),
       'without_job', count(*) filter (where job_id is null),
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
  'M7_waiting_over_24h', (select count(*) from ev
       where technical_state = 'WAITING_INTERPRETATION'
         and recorded_at < (select until from params) - interval '24 hours'),
  'M8_claim_reviews', (select count(*) from work.claim_review r, params
       where r.recorded_at <= params.until)
) as baseline;
