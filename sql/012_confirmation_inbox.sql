-- Canonical clean-build migration 012 / Ariel OS Beta 4.
-- Synthetic acceptance only until owner authorizes real data.
-- Durable confirmation inbox for ambiguous interpretations (hybrid
-- confirmation, CORE/DECISIONS). Found in Block 2 on 2026-11-20: an
-- interpretation that declared an ambiguous scope left its event in
-- WAITING_INTERPRETATION, which looks exactly like an event no agent has
-- touched yet. The question for the owner existed only inside the JSON.
--
-- Contract (opt-in, declared by the interpreting agent):
--   interpretation.facts.scope_status = 'AMBIGUOUS'
--   interpretation.facts.scope_candidates = 2..10 non-empty strings
--   interpretation.facts.confirmation_question = optional string <=500
-- Effects:
--   * the event gets the stable technical state AWAITING_CONFIRMATION
--     (a resumable wait, never REJECTED and never closed);
--   * one OPEN foundation.confirmation row stays in the shared inbox;
--   * the next non-ambiguous revision marks it ANSWERED and the event
--     continues through the normal path (DONE / WAITING_IDENTITY / ...);
--   * a newer ambiguous revision SUPERSEDES the previous open question.
-- foundation.event, interpretations and earlier migrations stay immutable.
-- A malformed ambiguity declaration is rejected (22023) at submission,
-- before anything is stored.

alter table foundation.event_processing
  drop constraint event_processing_technical_state_check;
alter table foundation.event_processing
  add constraint event_processing_technical_state_check
  check (technical_state in (
    'QUEUED','PROCESSING','INCIDENT','DONE',
    'WAITING_INTERPRETATION','WAITING_IDENTITY','AWAITING_CONFIRMATION'
  ));

create table foundation.confirmation (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references foundation.event(id),
  opened_by_interpretation_id uuid not null unique
    references foundation.interpretation(id),
  question text not null check (length(btrim(question)) between 1 and 500),
  candidates jsonb not null check (
    jsonb_typeof(candidates)='array'
    and jsonb_array_length(candidates) between 2 and 10
  ),
  status text not null default 'OPEN'
    check (status in ('OPEN','ANSWERED','SUPERSEDED')),
  closed_by_interpretation_id uuid references foundation.interpretation(id),
  opened_at timestamptz not null default clock_timestamp(),
  closed_at timestamptz,
  check (
    (status='OPEN' and closed_by_interpretation_id is null and closed_at is null)
    or (status<>'OPEN' and closed_by_interpretation_id is not null
        and closed_at is not null)
  )
);
-- At most one open question per event.
create unique index confirmation_one_open_per_event
  on foundation.confirmation(event_id) where status='OPEN';

create trigger confirmation_no_delete
  before delete on foundation.confirmation
  for each row execute function foundation.deny_canonical_mutation();
create trigger confirmation_no_truncate
  before truncate on foundation.confirmation
  for each statement execute function foundation.deny_canonical_mutation();

-- Rejects a malformed ambiguity declaration at submission time, before
-- anything is stored. An ambiguous revision may not carry a scope or
-- follow-ups: a pending created without its location could never be
-- re-scoped later (work.pending is unique per event and key).
create function foundation.validate_ambiguity()
returns trigger
language plpgsql security invoker set search_path=''
as $body$
declare v_facts jsonb; v_candidates jsonb;
begin
  v_facts:=new.interpretation->'facts';
  if jsonb_typeof(v_facts) is distinct from 'object'
     or v_facts->>'scope_status' is distinct from 'AMBIGUOUS' then
    return new;
  end if;
  v_candidates:=v_facts->'scope_candidates';
  if jsonb_typeof(v_candidates) is distinct from 'array'
     or jsonb_array_length(v_candidates) not between 2 and 10
     or exists (select 1 from jsonb_array_elements(v_candidates) x
                 where jsonb_typeof(x.value)<>'string'
                    or length(btrim(x.value #>> '{}')) not between 1 and 200) then
    raise exception 'Ambiguous interpretation requires 2..10 string scope_candidates'
      using errcode='22023';
  end if;
  if (select count(distinct lower(btrim(x.value #>> '{}')))
        from jsonb_array_elements(v_candidates) x)
     <> jsonb_array_length(v_candidates) then
    raise exception 'scope_candidates must be distinct' using errcode='22023';
  end if;
  if v_facts ? 'confirmation_question'
     and (jsonb_typeof(v_facts->'confirmation_question')<>'string'
          or length(btrim(v_facts->>'confirmation_question')) not between 1 and 500) then
    raise exception 'confirmation_question must be a 1..500 character string'
      using errcode='22023';
  end if;
  if nullif(btrim(coalesce(v_facts->>'site','')),'') is not null
     or nullif(btrim(coalesce(v_facts->>'unit','')),'') is not null
     or nullif(btrim(coalesce(v_facts->>'equipment','')),'') is not null then
    raise exception 'Ambiguous interpretation must not assert site, unit or equipment'
      using errcode='22023';
  end if;
  if new.interpretation ? 'pending'
     or new.interpretation ? 'resolved_pending_ids' then
    raise exception 'Ambiguous interpretation must not create or close pending follow-ups'
      using errcode='22023';
  end if;
  return new;
end;
$body$;

create trigger interpretation_validate_ambiguity
  before insert on foundation.interpretation
  for each row execute function foundation.validate_ambiguity();

-- Classifies the outcome of process_event without copying its body.
-- Runs on every projection update; acts only when a processing pass
-- ends (PROCESSING -> WAITING_INTERPRETATION/WAITING_IDENTITY/DONE).
create function foundation.route_confirmation()
returns trigger
language plpgsql security invoker set search_path=''
as $body$
declare
  v_interp foundation.interpretation%rowtype;
  v_facts jsonb;
  v_candidates jsonb;
  v_question text;
  v_open foundation.confirmation%rowtype;
begin
  if old.technical_state is distinct from 'PROCESSING'
     or new.technical_state not in
        ('WAITING_INTERPRETATION','WAITING_IDENTITY','DONE') then
    return new;
  end if;

  select * into v_interp from foundation.interpretation i
   where i.event_id=new.event_id
   order by i.revision desc limit 1;
  if not found then return new; end if;

  select * into v_open from foundation.confirmation c
   where c.event_id=new.event_id and c.status='OPEN'
   for update;

  v_facts:=v_interp.interpretation->'facts';
  if jsonb_typeof(v_facts)='object'
     and v_facts->>'scope_status'='AMBIGUOUS' then
    -- Envelope already validated by foundation.validate_ambiguity().
    if new.technical_state<>'WAITING_INTERPRETATION' then
      raise exception 'Ambiguous interpretation must not carry a resolvable scope'
        using errcode='22023';
    end if;
    v_candidates:=v_facts->'scope_candidates';
    v_question:=coalesce(
      nullif(btrim(v_facts->>'confirmation_question'),''),
      'Alcance ambiguo: elegir uno de los candidatos'
    );

    if v_open.id is not null
       and v_open.opened_by_interpretation_id<>v_interp.id then
      update foundation.confirmation
         set status='SUPERSEDED',closed_by_interpretation_id=v_interp.id,
             closed_at=clock_timestamp()
       where id=v_open.id;
    end if;
    insert into foundation.confirmation(
      event_id,opened_by_interpretation_id,question,candidates
    ) values (new.event_id,v_interp.id,v_question,v_candidates)
    on conflict (opened_by_interpretation_id) do nothing;

    new.technical_state:='AWAITING_CONFIRMATION';
    return new;
  end if;

  -- Latest revision is not ambiguous: it answers any older open question.
  if v_open.id is not null
     and v_open.opened_by_interpretation_id<>v_interp.id then
    update foundation.confirmation
       set status='ANSWERED',closed_by_interpretation_id=v_interp.id,
           closed_at=clock_timestamp()
     where id=v_open.id;
  end if;
  return new;
end;
$body$;

-- Alphabetically before processing_stamp; both are BEFORE UPDATE.
create trigger processing_confirmation
  before update on foundation.event_processing
  for each row execute function foundation.route_confirmation();

-- Only change: AWAITING_CONFIRMATION also accepts a new revision.
create or replace function foundation.on_interpretation_insert()
returns trigger
language plpgsql security invoker set search_path=''
as $body$
declare v_sqlstate text; v_message text;
begin
 if exists (
    select 1 from foundation.event_processing p
     where p.event_id=new.event_id
       and p.technical_state in
         ('WAITING_INTERPRETATION','WAITING_IDENTITY','AWAITING_CONFIRMATION')
 ) then
   begin
     perform foundation.process_event(new.event_id);
   exception when others then
     get stacked diagnostics v_sqlstate=returned_sqlstate,
                             v_message=message_text;
     begin
       update foundation.event_processing
        set technical_state='INCIDENT',lease_until=null,
            incident_reason=jsonb_build_object(
               'sqlstate',v_sqlstate,'message',left(v_message,500)
            )
        where event_id=new.event_id;
     exception when others then
       -- Never roll back a new interpretation due to its pilot consumer.
       null;
     end;
   end;
 end if;
 return null;
end;
$body$;
-- foundation.reconcile_versioned deliberately keeps excluding
-- AWAITING_CONFIRMATION: it is a stable human wait, not a stall.

-- Shared inbox any authorized agent reads to resume a pending question.
create function foundation.confirmation_inbox(p_status text default 'OPEN')
returns table(
  confirmation_id uuid,
  event_id uuid,
  source_ref text,
  source_kind text,
  technical_state text,
  question text,
  candidates jsonb,
  status text,
  opened_revision integer,
  opened_by_agent text,
  opened_at timestamptz,
  closed_revision integer,
  closed_at timestamptz
)
language plpgsql stable security invoker set search_path=''
as $body$
begin
 if p_status is not null and p_status not in ('OPEN','ANSWERED','SUPERSEDED') then
   raise exception 'Status must be OPEN, ANSWERED, SUPERSEDED or NULL'
     using errcode='22023';
 end if;
 return query
 select c.id,c.event_id,e.source_ref,e.source_kind,p.technical_state,
        c.question,c.candidates,c.status,
        oi.revision,oi.reported_agent,c.opened_at,
        ci.revision,c.closed_at
   from foundation.confirmation c
   join foundation.event e on e.id=c.event_id
   join foundation.event_processing p on p.event_id=c.event_id
   join foundation.interpretation oi on oi.id=c.opened_by_interpretation_id
   left join foundation.interpretation ci on ci.id=c.closed_by_interpretation_id
  where p_status is null or c.status=p_status
  order by c.opened_at,c.id;
end;
$body$;

-- Receipts: AWAITING_CONFIRMATION is a semantic wait, not NO_DOMAIN_EFFECT.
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
  recorded_at timestamptz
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
               or closed.n > 0 or claim.id is not null
            then 'APPLIED'::text
          when opened.n > 0
            then 'RECORDED'::text
          when p.technical_state='INCIDENT'
            then 'INCIDENT'::text
          when p.technical_state='AWAITING_CONFIRMATION'
            then 'AWAITING_CONFIRMATION'::text
          when p.technical_state in (
            'WAITING_INTERPRETATION','WAITING_IDENTITY','QUEUED','PROCESSING'
          ) then 'WAITING'::text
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
          when closed.n>0
            then 'PENDING_RESOLUTION_RECORDED'::text
          when opened.n>0
            then 'PENDING_CREATED'::text
          when claim.id is not null
            then 'WORK_CLAIM_RECORDED'::text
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
        e.recorded_at
 from foundation.event e
 join foundation.event_processing p on p.event_id=e.id
 left join foundation.interpretation i on i.event_id=e.id
 left join work.claim claim on claim.source_event_id=e.id
   and (
     claim.source_interpretation_id=i.id
     or (i.id is null and claim.source_interpretation_id is null)
   )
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
 where (p_event_id is null or e.id=p_event_id)
 order by e.recorded_at,e.id,i.revision nulls first
 limit p_limit;
end;
$body$;

revoke all on foundation.confirmation
  from public,anon,authenticated,service_role;
revoke all on function foundation.validate_ambiguity()
  from public,anon,authenticated,service_role;
revoke all on function foundation.route_confirmation()
  from public,anon,authenticated,service_role;
revoke all on function foundation.on_interpretation_insert()
  from public,anon,authenticated,service_role;
revoke all on function foundation.confirmation_inbox(text)
  from public,anon,authenticated,service_role;
revoke all on function work.operational_receipts(uuid,integer)
  from public,anon,authenticated,service_role;
