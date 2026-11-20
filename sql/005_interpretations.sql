-- Canonical clean-build migration 005 / Ariel OS Beta 4.
-- Synthetic acceptance only until owner authorizes real data.
-- Rebuilt from verified experimental lineage; no production data copied.
-- Ariel OS Beta 4 — F3: provider-neutral, append-only interpretations.
-- Pilot is synthetic only. NOT verified author attribution or domain APPLIED.
-- Requires F0/F1/F2. Does not modify foundation.event or event_processing.
-- Server role is recorded as a DB-session observation, NOT as a provider ID.

create table foundation.interpretation (
    id uuid primary key default gen_random_uuid(),
    event_id uuid not null references foundation.event(id),
    revision integer not null check(revision >= 1),
    submission_ref text not null check(length(btrim(submission_ref)) between 1 and 128),
    reported_agent text not null check(length(btrim(reported_agent)) between 1 and 80),
    interpretation jsonb not null check(
      jsonb_typeof(interpretation)='object'
      and octet_length(interpretation::text)<=8192
      and jsonb_typeof(interpretation->'domain')='string'
      and length(btrim(interpretation->>'domain')) between 1 and 80
      and jsonb_typeof(interpretation->'summary')='string'
      and length(btrim(interpretation->>'summary')) between 1 and 1000
    ),
    server_role_observed text not null,
    -- Explicitly unverified in pilot: plugin SQL uses postgres without
    -- a server-verified individual agent principal.
    agent_identity_verified boolean not null default false check(not agent_identity_verified),
    recorded_at timestamptz not null default clock_timestamp(),
    constraint interpretation_revision_unique unique(event_id, revision),
    constraint interpretation_submission_unique unique(event_id, submission_ref)
);
create index interpretation_event_idx
    on foundation.interpretation(event_id, revision);

create function foundation.submit_interpretation(
    p_event_id uuid,
    p_submission_ref text,
    p_reported_agent text,
    p_interpretation jsonb
) returns table (
    interpretation_id uuid,
    version integer,
    receipt_status text,
    actor_verification text
)
language plpgsql security invoker set search_path=''
as $body$
declare
  v_locked_event uuid;
  v_previous foundation.interpretation%rowtype;
  v_version integer;
  v_interpretation_id uuid;
begin
  if p_event_id is null
    or p_submission_ref is null
    or length(btrim(p_submission_ref)) not between 1 and 128
    or p_reported_agent is null
    or length(btrim(p_reported_agent)) not between 1 and 80
    or p_interpretation is null
    or jsonb_typeof(p_interpretation) is distinct from 'object'
    or octet_length(p_interpretation::text)>8192
    or jsonb_typeof(p_interpretation->'domain') is distinct from 'string'
    or coalesce(length(btrim(p_interpretation->>'domain')),0) not between 1 and 80
    or jsonb_typeof(p_interpretation->'summary') is distinct from 'string'
    or coalesce(length(btrim(p_interpretation->>'summary')),0) not between 1 and 1000 then
    raise exception 'Invalid synthetic interpretation envelope' using errcode='22023';
  end if;

  -- Serialize submissions for a given source event, including concurrent
  -- submissions by different agents. Does NOT update the immutable event.
  select e.id into v_locked_event
    from foundation.event e
   where e.id=p_event_id
     and e.raw_payload @> '{"synthetic":true}'::jsonb
   for update;
  if v_locked_event is null then
    raise exception 'Source event absent or not synthetic' using errcode='22023';
  end if;

  select * into v_previous
    from foundation.interpretation i
   where i.event_id=p_event_id
     and i.submission_ref=btrim(p_submission_ref);

  if found then
    if v_previous.reported_agent <> btrim(p_reported_agent)
       or v_previous.interpretation is distinct from p_interpretation then
      raise exception 'Conflicting interpretation submission_ref'
        using errcode='23505';
    end if;
    return query select v_previous.id,v_previous.revision,
                        'DUPLICATE'::text,'UNVERIFIED'::text;
    return;
  end if;

  select coalesce(max(i.revision),0)+1 into v_version
    from foundation.interpretation i where i.event_id=p_event_id;

  insert into foundation.interpretation(
      event_id,revision,submission_ref,reported_agent,
      interpretation,server_role_observed,agent_identity_verified
  ) values (
      p_event_id,v_version,btrim(p_submission_ref),btrim(p_reported_agent),
      p_interpretation,current_user,false
  ) returning id into v_interpretation_id;

  return query select v_interpretation_id,v_version,
                      'RECORDED'::text,'UNVERIFIED'::text;
end;
$body$;

create function foundation.interpretation_history(
    p_event_id uuid
) returns table(
    interpretation_id uuid,
    source_event_id uuid,
    version integer,
    submission_ref text,
    reported_agent text,
    server_role_observed text,
    agent_identity_verified boolean,
    interpretation jsonb,
    recorded_at timestamptz
)
language sql stable security invoker set search_path=''
as $body$
  select i.id,i.event_id,i.revision,i.submission_ref,
         i.reported_agent,i.server_role_observed,
         i.agent_identity_verified,i.interpretation,i.recorded_at
    from foundation.interpretation i
   where i.event_id=p_event_id
   order by i.revision,i.id;
$body$;

-- Same F0 immutability rule as existing event and Work pilot tables.
create trigger interpretation_immutable
  before update or delete on foundation.interpretation
  for each row execute function foundation.deny_canonical_mutation();
create trigger interpretation_no_truncate
  before truncate on foundation.interpretation
  for each statement execute function foundation.deny_canonical_mutation();

alter table foundation.interpretation enable row level security;
alter table foundation.interpretation force row level security;

revoke all on foundation.interpretation
  from public,anon,authenticated,service_role;
revoke all on function foundation.submit_interpretation(uuid,text,text,jsonb)
  from public,anon,authenticated,service_role;
revoke all on function foundation.interpretation_history(uuid)
  from public,anon,authenticated,service_role;
