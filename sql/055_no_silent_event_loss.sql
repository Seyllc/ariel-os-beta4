-- Canonical migration 055 / Ariel OS Beta 4 — E1: no silent event loss.
-- Real cases (owner pilot W6, 2026-12-04): three ways a capture looked saved
-- and was not. Synthetic tests only in Git (tests/e1).
--
-- 1. A revision submitted to an event that is already DONE was stored as
--    RECORDED and never applied: the auto-apply trigger only runs
--    process_event while the event waits. Now such a revision is refused
--    (22023) with the way out, if it carries anything process_event applies
--    (job, visit, items, facts, time_marks, hypothesis_updates).
--    claim_review, pending, resolved_pending_ids and decision_outcomes still
--    work on DONE events: other triggers apply them. INCIDENT is untouched:
--    a revision there is held on purpose until foundation.reopen_incident
--    applies the latest one (W7), and event_attention already lists it.
-- 2. operational_receipts reported RECORDED / PENDING_CREATED for a revision
--    the event was holding (WAITING_IDENTITY): the pending list opens even
--    while the job and items wait. Now the event state is reported first.
-- 3. After the owner rejects an identity proposal, the event stays in
--    WAITING_IDENTITY with nothing to release it. Receipts now say
--    IDENTITY_REJECTED and event_attention lists it at once (not after 24 h).
-- Technical states are not rewritten (DECISIONS E1-01).

-- 1. Refuse revisions that would be ignored.
create or replace function foundation.refuse_ignored_revision()
returns trigger
language plpgsql set search_path='' as $body$
declare
  v_state text;
begin
  select p.technical_state into v_state
    from foundation.event_processing p where p.event_id=new.event_id;
  if v_state='DONE'
     and not (new.interpretation ? 'claim_review')
     and new.interpretation ?| array['job','visit','items','facts','time_marks','hypothesis_updates'] then
    raise exception 'Event % is already %: this revision would never be applied',
      new.event_id, v_state
      using errcode='22023',
            hint='Capture a new event for new facts (one envelope per event), or use claim_review to correct what was applied.';
  end if;
  return new;
end;
$body$;

create trigger interpretation_refuse_ignored
  before insert on foundation.interpretation
  for each row execute function foundation.refuse_ignored_revision();

-- 2 and 3. Receipts: the event state comes before side effects.
create or replace function work.operational_receipts(
  p_event_id uuid default null,
  p_limit integer default 200
) returns table (
  event_id uuid,
  source_ref text,
  technical_state text,
  interpretation_id uuid,
  interpretation_revision integer,
  domain_status text,
  domain_effect text,
  work_claim_id uuid,
  review_id uuid,
  created_pending_count bigint,
  resolved_pending_count bigint,
  error_sqlstate text,
  error_message text,
  recorded_at timestamptz,
  work_claim_count bigint
)
language plpgsql stable security invoker set search_path=''
as $body$
begin
 if p_limit is null or p_limit not between 1 and 200 then
  raise exception 'Limit must be 1..200' using errcode='22023';
 end if;
 return query
 select e.id,e.source_ref,p.technical_state,
        i.id,i.revision,
        case
          when fr.review_interpretation_id is not null
               or fp.source_interpretation_id is not null
            then 'REJECTED'::text
          when review.id is not null
               or closed.n > 0 or claim.id is not null or job_fx.n > 0
               or hyp_fx.n > 0 or visit_fx.n > 0 or time_fx.n > 0
            then 'APPLIED'::text
          -- E1: a held revision is never reported as recorded, even when
          -- its pending list was opened. The event state comes first.
          when p.technical_state='INCIDENT'
            then 'INCIDENT'::text
          when p.technical_state='AWAITING_CONFIRMATION'
            then 'AWAITING_CONFIRMATION'::text
          when p.technical_state in (
            'WAITING_INTERPRETATION','WAITING_IDENTITY','QUEUED','PROCESSING'
          ) then 'WAITING'::text
          when opened.n > 0
            then 'RECORDED'::text
          else 'NO_DOMAIN_EFFECT'::text
        end,
        case
          when fr.review_interpretation_id is not null
            then 'REVIEW_REJECTED'::text
          when fp.source_interpretation_id is not null
            then 'PENDING_OPERATION_REJECTED'::text
          when review.review_kind='CORRECTION'
            then 'CORRECTION_RECORDED'::text
          when review.review_kind='CONTRADICTION'
            then 'CONTRADICTION_RECORDED'::text
          -- E1: say why the revision is held before any side effect.
          when p.technical_state='WAITING_IDENTITY'
               and claim.id is null and review.id is null
               and coalesce(job_fx.n,0)+coalesce(visit_fx.n,0)+coalesce(time_fx.n,0)
                  +coalesce(hyp_fx.n,0)+coalesce(closed.n,0)=0
               and exists(select 1 from identity.proposal pr
                           where pr.source_event_id=e.id and pr.status='REJECTED')
               and not exists(select 1 from identity.proposal pr
                               where pr.source_event_id=e.id and pr.status='OPEN')
            then 'IDENTITY_REJECTED'::text
          when p.technical_state in (
            'WAITING_INTERPRETATION','WAITING_IDENTITY','AWAITING_CONFIRMATION'
          )
               and claim.id is null and review.id is null
               and coalesce(job_fx.n,0)+coalesce(visit_fx.n,0)+coalesce(time_fx.n,0)
                  +coalesce(hyp_fx.n,0)+coalesce(closed.n,0)=0
            then p.technical_state
          when p.technical_state='INCIDENT'
               and claim.id is null and review.id is null
               and coalesce(job_fx.n,0)+coalesce(visit_fx.n,0)+coalesce(time_fx.n,0)
                  +coalesce(hyp_fx.n,0)+coalesce(closed.n,0)=0
            then 'TECHNICAL_INCIDENT'::text
          when closed.n>0
            then 'PENDING_RESOLUTION_RECORDED'::text
          when opened.n>0
            then 'PENDING_CREATED'::text
          when claim.id is not null
            then 'WORK_CLAIM_RECORDED'::text
          when visit_fx.n>0
            then 'VISIT_RECORDED'::text
          when time_fx.n>0
            then 'TIME_MARK_RECORDED'::text
          when job_fx.n>0
            then 'JOB_RECORDED'::text
          when hyp_fx.n>0
            then 'HYPOTHESIS_ASSESSED'::text
          when p.technical_state='INCIDENT'
            then 'TECHNICAL_INCIDENT'::text
          when p.technical_state in (
            'WAITING_INTERPRETATION','WAITING_IDENTITY','AWAITING_CONFIRMATION'
          ) then p.technical_state
          else 'NONE'::text
        end,
        claim.id,review.id,opened.n,closed.n,
        coalesce(fr.sqlstate,fp.sqlstate,p.incident_reason->>'sqlstate'),
        coalesce(fr.error_message,fp.error_message,p.incident_reason->>'message'),
        e.recorded_at,
        coalesce(claim.n,0)
 from foundation.event e
 join foundation.event_processing p on p.event_id=e.id
 left join foundation.interpretation i on i.event_id=e.id
 -- W1: one row per interpretation even when it produced several claims.
 left join lateral (
   select min(c.id::text)::uuid as id,count(*) as n
     from work.claim c
    where c.source_event_id=e.id
      and (
        c.source_interpretation_id=i.id
        or (i.id is null and c.source_interpretation_id is null)
      )
   having count(*)>0
 ) claim on true
 left join work.claim_review review
   on review.review_interpretation_id=i.id
 left join work.claim_review_failure fr
   on fr.review_interpretation_id=i.id
 left join work.pending_failure fp
   on fp.source_interpretation_id=i.id
 left join lateral (
   select count(*) n from work.pending x
   where x.source_interpretation_id=i.id
 ) opened on true
 left join lateral (
   select count(*) n from work.pending_closure x
   where x.resolution_interpretation_id=i.id
 ) closed on true
 -- W3a: job creation, internal state or observed external status.
 left join lateral (
   select (select count(*) from work.job j where j.opened_by_interpretation_id=i.id)
        + (select count(*) from work.job_state s where s.source_interpretation_id=i.id)
        + (select count(*) from work.job_external_status x where x.source_interpretation_id=i.id) n
 ) job_fx on true
 -- W3b: hypothesis assessments.
 left join lateral (
   select count(*) n from work.hypothesis_assessment h
    where h.source_interpretation_id=i.id
 ) hyp_fx on true
 -- W4: visit state recorded by this revision.
 left join lateral (
   select count(*) n from work.visit_state vs
    where vs.source_interpretation_id=i.id
 ) visit_fx on true
 -- W5: arrival/departure marks recorded by this revision.
 left join lateral (
   select count(*) n from work.time_mark tm
    where tm.source_interpretation_id=i.id
 ) time_fx on true
 where (p_event_id is null or e.id=p_event_id)
 order by e.recorded_at,e.id,i.revision nulls first
 limit p_limit;
end;
$body$;

-- 3. Attention: a rejected identity is listed at once with what to do.
create or replace function foundation.event_attention(p_hours integer default 24, p_include_synthetic boolean default false)
returns table(event_id uuid, source_kind text, technical_state text, waiting_since timestamptz,
              reason text, raw_excerpt text)
language sql stable security invoker set search_path='' as $body$
  with used as (select distinct u.event_id from foundation.event_uses() u),
  closed as (
    select distinct on (x.event_id) x.event_id, x.kind, x.recorded_at
      from foundation.event_note x order by x.event_id, x.recorded_at desc)
  select e.id, e.source_kind, p.technical_state, p.updated_at,
         case
           when p.technical_state='INCIDENT' then 'INCIDENT: '||coalesce(p.incident_reason->>'message','see event_source')
           when p.technical_state='AWAITING_CONFIRMATION' then 'Open question in confirmation_inbox'
           when p.technical_state='WAITING_IDENTITY' and rj.event_id is not null
             then 'IDENTITY_REJECTED: the owner said no to '||rj.labels||'; submit a corrected revision without it, or close as context'
           when p.technical_state='WAITING_IDENTITY' then 'Scope not registered'
           else 'Not interpreted, not used as a source, not closed'
         end,
         left(e.raw_text,160)
    from foundation.event_processing p
    join foundation.event e on e.id=p.event_id
    left join closed cl on cl.event_id=e.id
    -- E1: an identity the owner rejected holds the event until a corrected
    -- revision arrives; nothing else will ever release it, so say so now.
    left join lateral (
      select pr.source_event_id as event_id,
             string_agg('«'||pr.label||'»', ', ' order by pr.decided_at) as labels
        from identity.proposal pr
       where pr.source_event_id=e.id and pr.status='REJECTED'
         and not exists(select 1 from identity.proposal o
                         where o.source_event_id=e.id and o.status='OPEN')
       group by pr.source_event_id
    ) rj on p.technical_state='WAITING_IDENTITY'
   where foundation.event_admitted(e.raw_payload)
     and (p_include_synthetic or not (e.raw_payload ? 'synthetic'))
     and (
       p.technical_state='INCIDENT'
       or rj.event_id is not null
       or (p.technical_state in ('AWAITING_CONFIRMATION','WAITING_IDENTITY')
           and p.updated_at < clock_timestamp()-make_interval(hours=>greatest(coalesce(p_hours,24),0)))
       or (p.technical_state='WAITING_INTERPRETATION'
           and p.updated_at < clock_timestamp()-make_interval(hours=>greatest(coalesce(p_hours,24),0))
           and e.id not in (select event_id from used)
           and (cl.kind is distinct from 'CONTEXT_ONLY' or cl.recorded_at < p.updated_at)))
   order by p.updated_at
$body$;


-- Contract: agents read this before acting on events (R2 budget 2,500 chars:
-- the interpret rules are rewritten shorter to make room).
update foundation.capability
   set contract=jsonb_set(jsonb_set(jsonb_set(contract,
     '{technical_states,WAITING_IDENTITY}',
     to_jsonb('Scope not registered: do not invent it; ask the owner. IDENTITY_REJECTED: send a revision without it.'::text)),
     '{technical_states,DONE}',
     to_jsonb('Applied. A new job/visit/items revision here is refused: capture a new event.'::text)),
     '{interpret,rules}',
     jsonb_build_array(
       'Append-only revisions that point to the event; never edit the event.',
       'submission_ref is your idempotency key for that revision.',
       'Read foundation.contract(''work.facts''|''work.jobs''|''work.visits''|''work.hours'') before writing there.',
       'Then check work.operational_receipts(event_id, 10): only APPLIED is written; anything else, tell the owner.'))
 where area='foundation.events';

revoke all on function foundation.refuse_ignored_revision()
  from public,anon,authenticated,service_role;
revoke all on function work.operational_receipts(uuid,integer)
  from public,anon,authenticated,service_role;
revoke all on function foundation.event_attention(integer,boolean)
  from public,anon,authenticated,service_role;
