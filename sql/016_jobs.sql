-- Canonical clean-build migration 016 / Ariel OS Beta 4.
-- Synthetic acceptance only until owner authorizes real data.
-- W3a (docs/beta4/WORK_V1.md): jobs (tickets) with an external reference,
-- internal state, observed external state, and the facts/follow-ups that
-- belong to them.
--
-- Contract (interpretation, domain work; combinable with `items`):
--   job = {
--     system   ^[a-z0-9][a-z0-9_-]{0,39}$  e.g. "buildium", or "internal"
--     ref      1..80 chars: the ticket number (or an internal key)
--     title    optional 1..200 (stored when the job is first created)
--     site, unit  required scope of the job
--     state    optional {state: OPEN|SCHEDULED|IN_PROGRESS|WAITING|DONE|CANCELLED,
--                        reason: required for WAITING}
--     external_status optional {status, changed_by?, assigned_to?, observed_at?}
--   }
-- (system, ref) is unique: several screenshots of the same ticket resolve
-- to ONE job. The same ref with a different site/unit is a conflict
-- (technical INCIDENT), never a silent merge.
-- Internal state and the client's platform status are separate histories:
-- an external "Completed" never closes the internal job, and vice versa.
-- Membership is derived, not copied: a claim or follow-up belongs to a job
-- because the interpretation that produced it names that job.

create table work.job (
  id uuid primary key default gen_random_uuid(),
  system text not null check (system ~ '^[a-z0-9][a-z0-9_-]{0,39}$'),
  ref text not null check (length(btrim(ref)) between 1 and 80),
  title text not null check (length(btrim(title)) between 1 and 200),
  site_id uuid not null references identity.entity(id),
  unit_id uuid not null references identity.entity(id),
  organization_id uuid references identity.entity(id),
  opened_by_event_id uuid not null references foundation.event(id),
  opened_by_interpretation_id uuid not null references foundation.interpretation(id),
  recorded_at timestamptz not null default clock_timestamp(),
  constraint job_system_ref_unique unique (system,ref)
);
create trigger job_immutable before update or delete on work.job
  for each row execute function foundation.deny_canonical_mutation();
create trigger job_no_truncate before truncate on work.job
  for each statement execute function foundation.deny_canonical_mutation();

create table work.job_state (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references work.job(id),
  state text not null check (state in ('OPEN','SCHEDULED','IN_PROGRESS','WAITING','DONE','CANCELLED')),
  reason text check (reason is null or length(btrim(reason)) between 1 and 500),
  source_event_id uuid not null references foundation.event(id),
  source_interpretation_id uuid not null references foundation.interpretation(id),
  recorded_at timestamptz not null default clock_timestamp(),
  check (state<>'WAITING' or reason is not null),
  constraint job_state_once_per_revision unique (job_id,source_interpretation_id)
);
create index job_state_latest on work.job_state(job_id,recorded_at desc,id desc);
create trigger job_state_immutable before update or delete on work.job_state
  for each row execute function foundation.deny_canonical_mutation();
create trigger job_state_no_truncate before truncate on work.job_state
  for each statement execute function foundation.deny_canonical_mutation();

create table work.job_external_status (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references work.job(id),
  status text not null check (length(btrim(status)) between 1 and 80),
  changed_by text check (changed_by is null or length(btrim(changed_by)) between 1 and 120),
  assigned_to text check (assigned_to is null or length(btrim(assigned_to)) between 1 and 120),
  observed_at timestamptz,
  source_event_id uuid not null references foundation.event(id),
  source_interpretation_id uuid not null references foundation.interpretation(id),
  recorded_at timestamptz not null default clock_timestamp()
);
-- The same platform status at the same moment, seen in two screenshots, is one fact.
create unique index job_external_status_once
  on work.job_external_status(job_id,lower(btrim(status)),observed_at) nulls not distinct;
create trigger job_external_status_immutable before update or delete on work.job_external_status
  for each row execute function foundation.deny_canonical_mutation();
create trigger job_external_status_no_truncate before truncate on work.job_external_status
  for each statement execute function foundation.deny_canonical_mutation();

-- Lookup used to derive membership from interpretations.
create index interpretation_job_ref on foundation.interpretation(
  (interpretation #>> '{job,system}'),(interpretation #>> '{job,ref}'))
  where interpretation ? 'job';

-- Rejects a malformed job envelope at submission, before anything is stored.
create function foundation.validate_job()
returns trigger
language plpgsql security invoker set search_path=''
as $body$
declare v_job jsonb; v_state jsonb; v_ext jsonb; v_ts timestamptz;
begin
  if not (new.interpretation ? 'job') then return new; end if;
  v_job:=new.interpretation->'job';
  if new.interpretation->>'domain' is distinct from 'work'
     or jsonb_typeof(v_job) is distinct from 'object'
     or new.interpretation ?| array['facts','claim_review']
     or jsonb_typeof(v_job->'system') is distinct from 'string'
     or (v_job->>'system') !~ '^[a-z0-9][a-z0-9_-]{0,39}$'
     or jsonb_typeof(v_job->'ref') is distinct from 'string'
     or length(btrim(v_job->>'ref')) not between 1 and 80
     or jsonb_typeof(v_job->'site') is distinct from 'string'
     or length(btrim(v_job->>'site')) not between 1 and 120
     or jsonb_typeof(v_job->'unit') is distinct from 'string'
     or length(btrim(v_job->>'unit')) not between 1 and 120
     or (v_job ? 'title' and (jsonb_typeof(v_job->'title') is distinct from 'string'
          or length(btrim(v_job->>'title')) not between 1 and 200)) then
    raise exception 'Invalid job (domain work, system, ref, site, unit, optional title; not with facts/claim_review)'
      using errcode='22023';
  end if;
  if v_job ? 'state' then
    v_state:=v_job->'state';
    if jsonb_typeof(v_state) is distinct from 'object'
       or coalesce(v_state->>'state','') not in ('OPEN','SCHEDULED','IN_PROGRESS','WAITING','DONE','CANCELLED')
       or (v_state->>'state'='WAITING' and length(btrim(coalesce(v_state->>'reason','')))=0)
       or (v_state ? 'reason' and (jsonb_typeof(v_state->'reason') is distinct from 'string'
            or length(btrim(v_state->>'reason')) not between 1 and 500)) then
      raise exception 'Invalid job state (WAITING requires a reason)' using errcode='22023';
    end if;
  end if;
  if v_job ? 'external_status' then
    v_ext:=v_job->'external_status';
    if jsonb_typeof(v_ext) is distinct from 'object'
       or jsonb_typeof(v_ext->'status') is distinct from 'string'
       or length(btrim(v_ext->>'status')) not between 1 and 80
       or (v_ext ? 'changed_by' and length(btrim(coalesce(v_ext->>'changed_by',''))) not between 1 and 120)
       or (v_ext ? 'assigned_to' and length(btrim(coalesce(v_ext->>'assigned_to',''))) not between 1 and 120) then
      raise exception 'Invalid job external_status' using errcode='22023';
    end if;
    if v_ext ? 'observed_at' then
      begin
        v_ts:=(v_ext->>'observed_at')::timestamptz;
      exception when others then
        raise exception 'external_status.observed_at must be a timestamp' using errcode='22023';
      end;
    end if;
  end if;
  return new;
end;
$body$;

create trigger interpretation_validate_job
  before insert on foundation.interpretation
  for each row execute function foundation.validate_job();

-- Creates or resolves the job of a revision and records its state and
-- external status. Called by process_event once the scope is resolved.
create function work.apply_job(
  p_event_id uuid, p_interpretation_id uuid, p_job jsonb,
  p_site_id uuid, p_unit_id uuid
) returns uuid
language plpgsql security invoker set search_path=''
as $body$
declare v_job work.job%rowtype; v_org uuid; v_created boolean:=false;
        v_ext jsonb; v_state jsonb;
begin
  if not exists(select 1 from foundation.interpretation i
                 where i.id=p_interpretation_id and i.event_id=p_event_id
                   and i.interpretation->'job'=p_job) then
    raise exception 'Job must belong to the revision being applied' using errcode='22023';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(
    'work.job:'||(p_job->>'system')||':'||btrim(p_job->>'ref'),0));
  select * into v_job from work.job
   where system=p_job->>'system' and ref=btrim(p_job->>'ref');
  if not found then
    -- Default company: the single organization that currently manages the site.
    select case when count(*)=1 then min(r.subject_id::text)::uuid end into v_org
      from identity.relation_current r
     where r.predicate='manages' and r.object_id=p_site_id;
    insert into work.job(system,ref,title,site_id,unit_id,organization_id,
                         opened_by_event_id,opened_by_interpretation_id)
    values(p_job->>'system',btrim(p_job->>'ref'),
           coalesce(nullif(btrim(p_job->>'title'),''),(p_job->>'system')||' '||btrim(p_job->>'ref')),
           p_site_id,p_unit_id,v_org,p_event_id,p_interpretation_id)
    returning * into v_job;
    v_created:=true;
  elsif v_job.site_id<>p_site_id or v_job.unit_id<>p_unit_id then
    raise exception 'Job %/% already belongs to another site/unit; owner must resolve',
      v_job.system,v_job.ref using errcode='23505';
  end if;

  v_state:=p_job->'state';
  if jsonb_typeof(v_state)='object' then
    insert into work.job_state(job_id,state,reason,source_event_id,source_interpretation_id)
    values(v_job.id,v_state->>'state',nullif(btrim(v_state->>'reason'),''),
           p_event_id,p_interpretation_id)
    on conflict (job_id,source_interpretation_id) do nothing;
  elsif v_created then
    insert into work.job_state(job_id,state,source_event_id,source_interpretation_id)
    values(v_job.id,'OPEN',p_event_id,p_interpretation_id)
    on conflict (job_id,source_interpretation_id) do nothing;
  end if;

  v_ext:=p_job->'external_status';
  if jsonb_typeof(v_ext)='object' then
    insert into work.job_external_status(job_id,status,changed_by,assigned_to,observed_at,
                                         source_event_id,source_interpretation_id)
    values(v_job.id,btrim(v_ext->>'status'),nullif(btrim(v_ext->>'changed_by'),''),
           nullif(btrim(v_ext->>'assigned_to'),''),(v_ext->>'observed_at')::timestamptz,
           p_event_id,p_interpretation_id)
    on conflict do nothing;
  end if;
  return v_job.id;
end;
$body$;

-- Processor: the job joins the atomic items step (013/015 behaviour otherwise unchanged).
create or replace function foundation.process_event(p_event_id uuid)
returns text
language plpgsql security invoker set search_path = ''
as $body$
declare
  v_event foundation.event%rowtype;
  v_state text;
  v_payload jsonb;
  v_site_label text;
  v_unit_label text;
  v_equipment_label text;
  v_site_id uuid;
  v_unit_id uuid;
  v_equipment_id uuid;
  v_claim_id uuid;
  v_receipt text;
  v_result text;
  v_error_state text;
  v_error_message text;
  v_interpretation_id uuid;
  v_interpretation jsonb;
  v_facts jsonb;
  v_items jsonb;
  v_item jsonb;
  v_scopes jsonb:='[]'::jsonb;
  v_missing boolean:=false;
  v_job jsonb;
  v_job_site uuid;
  v_job_unit uuid;
  v_job_id uuid;
begin
  select * into v_event from foundation.event where id=p_event_id;
  if not found then
    raise exception 'Unknown source event' using errcode='22023';
  end if;

  -- The automatic route is restricted to synthetic pilot events. Real and
  -- sensitive domain events are not classified by this experimental function.
  if v_event.raw_payload @> '{"synthetic":true}'::jsonb is not true then
    return 'NOT_PILOT';
  end if;

  select p.technical_state into v_state
    from foundation.event_processing p
   where p.event_id=p_event_id for update;
  if not found then
    raise exception 'Missing Foundation technical projection' using errcode='23503';
  end if;
  if v_state='DONE' then return 'DONE'; end if;
  if v_state='INCIDENT' then return 'INCIDENT'; end if;

  update foundation.event_processing
     set technical_state='PROCESSING', attempts=attempts+1,
         lease_until=clock_timestamp()+interval '1 minute'
   where event_id=p_event_id;

  begin
    -- Historical F1 events may already have been manually interpreted.
    if exists (select 1 from work.claim
                where source_event_id=p_event_id) then
      v_result := 'DONE';
    else
      v_payload:=v_event.raw_payload->'work';
      if jsonb_typeof(v_payload) is distinct from 'object' then
        -- For text-only captures, a separate append-only agent
        -- interpretation is the source of Work's structured fields.
        -- Only the latest revision is considered while still pending.
        select i.id,i.interpretation
          into v_interpretation_id,v_interpretation
          from foundation.interpretation i
         where i.event_id=p_event_id
         order by i.revision desc
         limit 1;
        -- W1: a versioned interpretation may carry several typed items.
        -- They resolve and apply atomically: all items or none.
        -- W3a: it may also name its job; the job scope resolves in the
        -- same all-or-nothing step, before any item is applied.
        if v_interpretation_id is not null
           and v_interpretation->>'domain'='work'
           and (jsonb_typeof(v_interpretation->'items')='array'
                or jsonb_typeof(v_interpretation->'job')='object') then
          v_items:=coalesce(v_interpretation->'items','[]'::jsonb);
          v_job:=v_interpretation->'job';
          if jsonb_typeof(v_job)='object' then
            select id into v_job_site from identity.entity
             where kind='site' and parent_id is null
               and normalized_label=lower(btrim(v_job->>'site'));
            if v_job_site is not null then
              select id into v_job_unit from identity.entity
               where kind='unit' and parent_id=v_job_site
                 and normalized_label=lower(btrim(v_job->>'unit'));
            end if;
            if v_job_site is null or v_job_unit is null then
              v_missing:=true;
            end if;
          end if;
          for v_item in select x.value from jsonb_array_elements(v_items) x
          where not v_missing
          loop
            v_site_id:=null; v_unit_id:=null; v_equipment_id:=null;
            v_site_label:=nullif(btrim(v_item->>'site'),'');
            v_unit_label:=nullif(btrim(v_item->>'unit'),'');
            v_equipment_label:=nullif(btrim(v_item->>'equipment'),'');
            select id into v_site_id from identity.entity
             where kind='site' and parent_id is null
               and normalized_label=lower(v_site_label);
            if v_site_id is not null then
              select id into v_unit_id from identity.entity
               where kind='unit' and parent_id=v_site_id
                 and normalized_label=lower(v_unit_label);
            end if;
            if v_unit_id is not null and v_equipment_label is not null then
              select id into v_equipment_id from identity.entity
               where kind='equipment' and parent_id=v_unit_id
                 and normalized_label=lower(v_equipment_label);
            end if;
            if v_site_id is null or v_unit_id is null
               or (v_equipment_label is not null and v_equipment_id is null) then
              v_missing:=true;
              exit;
            end if;
            v_scopes:=v_scopes||jsonb_build_array(jsonb_build_object(
              'item',v_item,'site_id',v_site_id,'unit_id',v_unit_id,
              'equipment_id',v_equipment_id));
          end loop;
          if v_missing then
            v_result:='WAITING_IDENTITY';
          else
            if jsonb_typeof(v_job)='object' then
              v_job_id:=work.apply_job(p_event_id,v_interpretation_id,v_job,
                                       v_job_site,v_job_unit);
            end if;
            for v_item in select x.value from jsonb_array_elements(v_scopes) x
            loop
              select c.claim_id,c.receipt_status into v_claim_id,v_receipt
                from work.apply_item(
                  p_event_id,v_interpretation_id,v_item->'item',
                  (v_item->>'site_id')::uuid,(v_item->>'unit_id')::uuid,
                  (v_item->>'equipment_id')::uuid
                ) c;
              if v_claim_id is null
                 or v_receipt not in ('INTERPRETED','DUPLICATE') then
                raise exception 'Item interpretation did not return a claim'
                  using errcode='P0001';
              end if;
            end loop;
            v_result:='DONE';
          end if;
        elsif v_interpretation_id is not null
           and v_interpretation->>'domain'='work'
           and jsonb_typeof(v_interpretation->'facts')='object' then
          v_facts:=v_interpretation->'facts';
          v_payload:=jsonb_build_object(
            'category',coalesce(
               nullif(btrim(v_facts->>'category'),''),
               'uncategorized'
            ),
            'action',v_facts->>'action',
            'summary',v_interpretation->>'summary',
            'site',v_facts->>'site',
            'unit',v_facts->>'unit',
            'equipment',v_facts->>'equipment'
          );
        end if;
      end if;
      if v_result is not null then
        null; -- decided by the W1 items branch above
      elsif jsonb_typeof(v_payload) is distinct from 'object' then
        v_result := 'WAITING_INTERPRETATION';
      elsif nullif(btrim(v_payload->>'category'),'') is null
         or nullif(btrim(v_payload->>'action'),'') is null
         or nullif(btrim(v_payload->>'summary'),'') is null then
        v_result := 'WAITING_INTERPRETATION';
      else
        v_site_label:=nullif(btrim(v_payload->>'site'),'');
        v_unit_label:=nullif(btrim(v_payload->>'unit'),'');
        v_equipment_label:=nullif(btrim(v_payload->>'equipment'),'');
        if v_site_label is null or v_unit_label is null then
          -- An incomplete *versioned interpretation* requires another
          -- interpretation revision; entity registration cannot fix
          -- missing labels in an immutable interpretation.
          v_result := case when v_interpretation_id is not null
                            then 'WAITING_INTERPRETATION'
                            else 'WAITING_IDENTITY' end;
        else
          -- NEVER create an identity from an event. Match explicit scope
          -- against previously registered synthetic site/unit/equipment.
          select id into v_site_id from identity.entity
           where kind='site' and parent_id is null
             and normalized_label=lower(v_site_label);

          if v_site_id is not null then
            select id into v_unit_id from identity.entity
             where kind='unit' and parent_id=v_site_id
               and normalized_label=lower(v_unit_label);
          end if;
          if v_unit_id is not null and v_equipment_label is not null then
            select id into v_equipment_id from identity.entity
             where kind='equipment' and parent_id=v_unit_id
               and normalized_label=lower(v_equipment_label);
          end if;

          if v_site_id is null or v_unit_id is null
             or (v_equipment_label is not null and v_equipment_id is null) then
            v_result := 'WAITING_IDENTITY';
          else
            if v_interpretation_id is not null then
              select c.claim_id,c.receipt_status
                into v_claim_id,v_receipt
                from work.apply_versioned(
                  p_event_id,v_interpretation_id,v_site_id,
                  v_unit_id,v_equipment_id
                ) c;
            else
              select c.claim_id,c.receipt_status
                into v_claim_id,v_receipt
                from work.interpret(
                  p_event_id,v_payload->>'category',v_payload->>'action',
                  v_payload->>'summary',v_site_id,v_unit_id,v_equipment_id
                ) c;
            end if;
            if v_claim_id is null
               or v_receipt not in ('INTERPRETED','DUPLICATE') then
              raise exception 'Pilot interpretation did not return a claim'
                using errcode='P0001';
            end if;
            v_result := 'DONE';
          end if;
        end if;
      end if;
    end if;

    update foundation.event_processing
       set technical_state=v_result, lease_until=null,
           incident_reason=null
     where event_id=p_event_id;
    return v_result;
  exception when others then
    -- Store only the PostgreSQL diagnostic, never raw_text or raw_payload.
    -- The exception subtransaction rolls back any partial Work write.
    get stacked diagnostics v_error_state = returned_sqlstate,
                            v_error_message = message_text;
    update foundation.event_processing
       set technical_state='INCIDENT',
           lease_until=null,
           incident_reason=jsonb_build_object(
             'sqlstate',v_error_state,
             'message',left(v_error_message,500)
           )
     where event_id=p_event_id;
    return 'INCIDENT';
  end;
end;
$body$;

-- Identity retry: the job may name the newly registered scope.
create or replace function identity.retry_waiting_identity()
returns trigger
language plpgsql security invoker set search_path = ''
as $body$
declare
  v_site_key text;
  v_unit_key text;
  v_event_id uuid;
  v_error_state text;
  v_error_message text;
begin
  begin
    if new.kind='site' then
      v_site_key:=new.normalized_label;
    elsif new.kind='unit' then
      select s.normalized_label into v_site_key
        from identity.entity s
       where s.id=new.parent_id and s.kind='site';
      v_unit_key:=new.normalized_label;
    elsif new.kind='equipment' then
      select s.normalized_label,u.normalized_label
        into v_site_key,v_unit_key
        from identity.entity u
        join identity.entity s on s.id=u.parent_id
       where u.id=new.parent_id and u.kind='unit'
         and s.kind='site';
    end if;

    if v_site_key is null then return new; end if;

    for v_event_id in
      select p.event_id
      from foundation.event_processing p
      join foundation.event e on e.id=p.event_id
      left join lateral (
        select i.interpretation as interp
          from foundation.interpretation i
         where i.event_id=e.id
           and i.interpretation->>'domain'='work'
         order by i.revision desc limit 1
      ) agent on true
      where p.technical_state='WAITING_IDENTITY'
        and e.raw_payload @> '{"synthetic":true}'::jsonb
        -- W1/W3a: raw work payload, single facts, the job or any item may name the scope.
        and exists (
          select 1 from (
            select e.raw_payload->'work'
             where jsonb_typeof(e.raw_payload->'work')='object'
            union all
            select agent.interp->'facts'
             where jsonb_typeof(agent.interp->'facts')='object'
            union all
            select agent.interp->'job'
             where jsonb_typeof(agent.interp->'job')='object'
            union all
            select x.value from jsonb_array_elements(
              case when jsonb_typeof(agent.interp->'items')='array'
                   then agent.interp->'items' else '[]'::jsonb end) x
          ) s(sc)
          where lower(btrim(s.sc->>'site'))=v_site_key
            and (new.kind='site' or lower(btrim(s.sc->>'unit'))=v_unit_key)
            and (new.kind<>'equipment'
                 or lower(btrim(s.sc->>'equipment'))=new.normalized_label)
        )
      order by e.recorded_at,p.event_id
      limit 25
      for update of p skip locked
    loop
      begin
        perform foundation.process_event(v_event_id);
      exception when others then
        get stacked diagnostics v_error_state=returned_sqlstate,
                                v_error_message=message_text;
        begin
          update foundation.event_processing
             set technical_state='INCIDENT',
                 lease_until=null,
                 incident_reason=jsonb_build_object(
                   'sqlstate',v_error_state,
                   'message',left(v_error_message,500)
                 )
           where event_id=v_event_id;
        exception when others then
          -- A diagnostic write may fail too. Never abort the new entity.
          null;
        end;
      end;
    end loop;
  exception when others then
    -- Trigger-side SQL errors (including selection/lock errors) must not
    -- roll back a successfully inserted site/unit/equipment.
    null;
  end;
  return new;
end;
$body$;

-- Confirmations/proposals: the job scope is checked like an item.
create or replace function foundation.route_confirmation()
returns trigger
language plpgsql security invoker set search_path=''
as $body$
declare
  v_interp foundation.interpretation%rowtype;
  v_facts jsonb;
  v_candidates jsonb;
  v_question text;
  v_detected_by text;
  v_open foundation.confirmation%rowtype;
  v_item jsonb;
  v_scopes jsonb;
begin
  if old.technical_state is distinct from 'PROCESSING'
     or new.technical_state not in
        ('WAITING_INTERPRETATION','WAITING_IDENTITY','DONE') then
    return new;
  end if;

  -- Only versioned interpretations can open or answer a question.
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
    v_detected_by:='AGENT';
    v_candidates:=v_facts->'scope_candidates';
    v_question:=coalesce(
      nullif(btrim(v_facts->>'confirmation_question'),''),
      'Alcance ambiguo: elegir uno de los candidatos'
    );
  elsif new.technical_state='WAITING_IDENTITY'
        and (jsonb_typeof(v_interp.interpretation->'items')='array'
             or jsonb_typeof(v_interp.interpretation->'job')='object') then
    -- W1/W3a: the job scope and then each item; the first shared alias
    -- raises the question.
    v_scopes:=case when jsonb_typeof(v_interp.interpretation->'job')='object'
                   then jsonb_build_array(jsonb_build_object(
                          'key','job','site',v_interp.interpretation#>>'{job,site}',
                          'unit',v_interp.interpretation#>>'{job,unit}'))
                   else '[]'::jsonb end
              ||coalesce(v_interp.interpretation->'items','[]'::jsonb);
    for v_item in select x.value from jsonb_array_elements(v_scopes) x
    loop
      select d.question,d.candidates into v_question,v_candidates
        from foundation.detect_scope_ambiguity(v_item) d;
      if v_candidates is not null then
        v_question:=left(format('[%s] %s',v_item->>'key',v_question),500);
        v_detected_by:='SERVER';
        exit;
      end if;
    end loop;
  elsif new.technical_state='WAITING_IDENTITY' then
    select d.question,d.candidates into v_question,v_candidates
      from foundation.detect_scope_ambiguity(v_facts) d;
    if v_candidates is not null then v_detected_by:='SERVER'; end if;
  end if;

  if v_detected_by is not null then
    if v_open.id is not null
       and v_open.opened_by_interpretation_id<>v_interp.id then
      update foundation.confirmation
         set status='SUPERSEDED',closed_by_interpretation_id=v_interp.id,
             closed_at=clock_timestamp()
       where id=v_open.id;
    end if;
    insert into foundation.confirmation(
      event_id,opened_by_interpretation_id,question,candidates,detected_by
    ) values (new.event_id,v_interp.id,v_question,v_candidates,v_detected_by)
    on conflict (opened_by_interpretation_id) do nothing;

    new.technical_state:='AWAITING_CONFIRMATION';
    return new;
  end if;

  -- W2: an unknown scope (not a shared alias) opens an identity proposal
  -- for the first missing level, so WAITING_IDENTITY is never mute.
  if new.technical_state='WAITING_IDENTITY' then
    if jsonb_typeof(v_interp.interpretation->'items')='array'
       or jsonb_typeof(v_interp.interpretation->'job')='object' then
      if jsonb_typeof(v_interp.interpretation->'job')='object' then
        perform identity.propose_missing_scope(v_interp.interpretation->'job',new.event_id);
      end if;
      for v_item in select x.value
                      from jsonb_array_elements(
                        coalesce(v_interp.interpretation->'items','[]'::jsonb)) x
      loop
        perform identity.propose_missing_scope(v_item,new.event_id);
      end loop;
    else
      perform identity.propose_missing_scope(v_facts,new.event_id);
    end if;
  end if;

  -- Latest revision raises no question: it answers any older open one.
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

-- Receipts: a job-only revision is APPLIED / JOB_RECORDED.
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
          when job_fx.n>0
            then 'JOB_RECORDED'::text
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
 where (p_event_id is null or e.id=p_event_id)
 order by e.recorded_at,e.id,i.revision nulls first
 limit p_limit;
end;
$body$;

-- Read side. Projections only: rebuildable from the tables above and the
-- interpretations that name each job.
create view work.job_current as
select j.id as job_id,j.system,j.ref,j.title,
       s.label as site,u.label as unit,o.label as organization,
       st.state as internal_state,st.reason as internal_reason,st.recorded_at as state_at,
       ex.status as external_status,ex.changed_by as external_changed_by,
       ex.assigned_to as external_assigned_to,
       coalesce(ex.observed_at,ex.recorded_at) as external_observed_at,
       j.recorded_at as opened_at,
       greatest(j.recorded_at,st.recorded_at,ex.recorded_at) as last_change
  from work.job j
  join identity.entity s on s.id=j.site_id
  join identity.entity u on u.id=j.unit_id
  left join identity.entity o on o.id=j.organization_id
  left join lateral (
    select x.state,x.reason,x.recorded_at from work.job_state x
     where x.job_id=j.id order by x.recorded_at desc,x.id desc limit 1) st on true
  left join lateral (
    select x.status,x.changed_by,x.assigned_to,x.observed_at,x.recorded_at
      from work.job_external_status x
     where x.job_id=j.id
     order by coalesce(x.observed_at,x.recorded_at) desc,x.recorded_at desc,x.id desc
     limit 1) ex on true;

create function work.find_job(p_system text, p_ref text)
returns setof work.job_current
language sql stable security invoker set search_path=''
as $body$
select * from work.job_current where system=p_system and ref=btrim(p_ref);
$body$;

-- p_state null = every job that is not DONE/CANCELLED.
create function work.job_list(
  p_state text default null, p_site text default null, p_unit text default null
) returns setof work.job_current
language plpgsql stable security invoker set search_path=''
as $body$
begin
  if p_state is not null and p_state not in
     ('OPEN','SCHEDULED','IN_PROGRESS','WAITING','DONE','CANCELLED','ALL') then
    raise exception 'Unknown job state %',p_state using errcode='22023';
  end if;
  return query
  select * from work.job_current c
   where (case when p_state is null then c.internal_state not in ('DONE','CANCELLED')
               when p_state='ALL' then true
               else c.internal_state=p_state end)
     and (p_site is null or lower(c.site)=lower(btrim(p_site)))
     and (p_unit is null or lower(c.unit)=lower(btrim(p_unit)))
   order by c.last_change desc,c.job_id;
end;
$body$;

-- One ordered story of a job: openings, internal states, platform states,
-- facts and follow-ups whose interpretation names this job.
create function work.job_timeline(p_job_id uuid)
returns table(at timestamptz, entry_kind text, summary text, detail jsonb,
              source_event_id uuid)
language plpgsql stable security invoker set search_path=''
as $body$
declare v_job work.job%rowtype;
begin
  select * into v_job from work.job where id=p_job_id;
  if not found then
    raise exception 'Unknown job' using errcode='22023';
  end if;
  return query
  with job_interp as (
    select i.id from foundation.interpretation i
     where i.interpretation ? 'job'
       and i.interpretation #>> '{job,system}'=v_job.system
       and btrim(i.interpretation #>> '{job,ref}')=v_job.ref
  ), job_pending as (
    select p.* from work.pending p where p.source_interpretation_id in (select id from job_interp)
  )
  select v_job.recorded_at,'job_opened'::text,v_job.title,
         jsonb_build_object('system',v_job.system,'ref',v_job.ref),v_job.opened_by_event_id
  union all
  select s.recorded_at,'internal_state',s.state||coalesce(': '||s.reason,''),
         jsonb_build_object('state',s.state,'reason',s.reason),s.source_event_id
    from work.job_state s where s.job_id=v_job.id
  union all
  select coalesce(x.observed_at,x.recorded_at),'external_status',x.status,
         jsonb_build_object('status',x.status,'changed_by',x.changed_by,
                            'assigned_to',x.assigned_to,'observed_at',x.observed_at),
         x.source_event_id
    from work.job_external_status x where x.job_id=v_job.id
  union all
  select c.interpreted_at,'work_claim',c.summary,
         jsonb_build_object('claim_id',c.id,'item_key',c.item_key,'action',c.action_code,
                            'category',c.repair_category,'unit_id',c.unit_id,
                            'equipment_id',c.equipment_id),
         c.source_event_id
    from work.claim c where c.source_interpretation_id in (select id from job_interp)
  union all
  select p.opened_at,'pending_opened',p.pending_label,
         jsonb_build_object('pending_id',p.id,'site',p.site_label,'unit',p.unit_label,
                            'equipment',p.equipment_label),
         p.source_event_id
    from job_pending p
  union all
  select pc.closed_at,'pending_closed',pc.resolution_summary,
         jsonb_build_object('pending_id',pc.pending_id),pc.resolution_event_id
    from work.pending_closure pc where pc.pending_id in (select id from job_pending)
  order by 1,2;
end;
$body$;

-- Bootstrap: job contract and open jobs.
create or replace function foundation.bootstrap()
returns jsonb
language plpgsql stable security invoker set search_path=''
as $body$
declare
  v_contract jsonb;
  v_state jsonb;
begin
  v_contract:=jsonb_build_object(
    'owner_language','es',
    'data_policy','SYNTHETIC ONLY until the owner authorizes gate W6. Every capture must include raw_payload {"synthetic":true}.',
    'capture',jsonb_build_object(
      'call','select * from foundation.capture_event_internal(p_source_kind, p_source_ref, p_raw_text, p_raw_payload, p_occurred_at, p_verified_agent_id);',
      'rules',jsonb_build_array(
        'Capture the original text exactly; never put your interpretation inside the capture.',
        '(verified_agent_id, source_kind, source_ref) is the idempotency key: a replay returns DUPLICATE, different content under the same ref is refused (23505).',
        'occurred_at = when it happened (for example the message time), not when you capture it; null if unknown.')),
    'interpret',jsonb_build_object(
      'call','select * from foundation.submit_interpretation(p_event_id, p_submission_ref, p_reported_agent, p_interpretation jsonb);',
      'rules',jsonb_build_array(
        'Interpretations are append-only revisions that point to the event; never edit the event.',
        'submission_ref is your idempotency key for that revision.',
        'Several facts in one capture: use items (v2). One fact: facts (v1) is still accepted.',
        'Never invent a site, unit or equipment. If the scope is ambiguous, declare it (v1 facts.scope_status=AMBIGUOUS with scope_candidates) or name the alias; the server asks the owner.',
        'Do not add pending to an ambiguous revision; add them in the revision that names the scope.'),
      'v2_items_example',jsonb_build_object(
        'domain','work','summary','Short summary of the whole capture',
        'items',jsonb_build_array(
          jsonb_build_object('key','symptom-hot-water','category','plumbing','action','report_symptom',
            'summary','Water does not get hot enough','site','Fictional Site','unit','9Z','equipment','Water heater',
            'pending',jsonb_build_array('measure_outlet_temperature')),
          jsonb_build_object('key','thermostat-raised','category','plumbing','action','adjust_thermostat',
            'summary','Thermostat raised yesterday','site','Fictional Site','unit','9Z','equipment','Water heater'))),
      'v1_ambiguous_example',jsonb_build_object(
        'domain','work','summary','Heater filter changed, scope unclear',
        'facts',jsonb_build_object('category','plumbing','action','replace_filter','scope_status','AMBIGUOUS',
          'scope_candidates',jsonb_build_array('Site / Unit / Heater A','Site / Unit / Heater B'),
          'confirmation_question','Which heater?')),
      'close_pending','Add "resolved_pending_ids": ["<pending uuid>"] in a revision of a DIFFERENT event that evidences the closure.'),
    'read',jsonb_build_array(
      'select * from foundation.confirmation_inbox(''OPEN'');  -- questions waiting for the owner',
      'select * from work.pending_list(''OPEN'', site, unit, equipment);',
      'select * from work.current_claims(site, unit, equipment);',
      'select * from work.history(site, unit, equipment);',
      'select * from work.operational_receipts(event_id, 200);',
      'select * from work.claim_state_at(root_claim_id, as_of);',
      'select * from foundation.interpretation_history(event_id);',
      'select * from identity.resolve_mention(kind, mention, site, unit);'),
    'jobs',jsonb_build_object(
      'rule','A ticket is a job keyed by (system, ref): every screenshot of the same ticket names the same job. Jobs without a ticket use system "internal" and a stable ref you choose.',
      'envelope','Add "job": {"system":"buildium","ref":"<ticket #>","title":"...","site":"...","unit":"...","state":{"state":"OPEN|SCHEDULED|IN_PROGRESS|WAITING|DONE|CANCELLED","reason":"required for WAITING"},"external_status":{"status":"New","changed_by":"...","assigned_to":"...","observed_at":"<timestamp>"}} next to (or instead of) items.',
      'separation','external_status records what the client''s platform shows; it never changes the internal state.',
      'read',jsonb_build_array(
        'select * from work.job_list(state, site, unit);  -- state null = all open (not DONE/CANCELLED)',
        'select * from work.job_timeline(job_id);',
        'select * from work.find_job(system, ref);')),
    'identity',jsonb_build_object(
      'nodes','site, unit, equipment, person, organization. Places are unique by name within their parent; people and organizations are NOT (homonyms): they are identified by phone/email.',
      'resolve',jsonb_build_array(
        'select * from identity.resolve_identifier(''phone'', value);  -- strongest key',
        'select * from identity.resolve_mention(kind, mention, site, unit);  -- names and aliases (weak)',
        'select * from identity.neighbors(entity_id, depth, predicates);  -- graph, depth 1..3'),
      'write',jsonb_build_array(
        'identity.register_party(kind, label, identifiers, basis, source_event_id)  -- needs >=1 phone/email; basis source_document|owner_stated',
        'identity.assert_relation(subject, predicate, object, basis, source_event_id, valid_from)  -- basis source_document|owner_stated',
        'identity.propose_entity(kind, label, parent, identifiers, source_event_id, proposed_by)  -- anything inferred or without identifiers',
        'identity.propose_relation(subject, predicate, object, source_event_id, proposed_by, valid_from)  -- anything inferred',
        'identity.decide_proposal(proposal_id, owner_confirmation_event_id)',
        'identity.end_relation(relation_id, valid_to, reason, source_event_id)'),
      'predicates','tenant_of person->unit; works_for person->organization; coordinates_for person->organization; manages organization->site; above unit->unit',
      'owner_confirmation','Ask the owner the proposal question. Capture the verbatim answer with source_kind owner_confirmation and raw_payload {"synthetic":true,"owner_confirmation":{"proposal_id":"<id>","answer":"YES|NO|UNSURE"}}; then call decide_proposal. Only a clear YES/NO decides; UNSURE keeps it open. The owner''s clear YES is sufficient evidence.',
      'proposals_inbox','select * from identity.proposal_inbox(''OPEN'');'),
    'technical_states',jsonb_build_object(
      'WAITING_INTERPRETATION','No usable interpretation yet: interpret it.',
      'WAITING_IDENTITY','Scope not registered: do not invent it; tell the owner.',
      'AWAITING_CONFIRMATION','Question open in confirmation_inbox: ask the owner, then submit a revision with the answer.',
      'INCIDENT','Technical failure; see incident_reason. Never mark it REJECTED.',
      'DONE','Applied.')
  );

  select jsonb_build_object(
    'generated_at',clock_timestamp(),
    'events_by_state',coalesce((
      select jsonb_object_agg(s.technical_state,s.n)
        from (select technical_state,count(*) n
                from foundation.event_processing group by 1) s),'{}'::jsonb),
    'totals',jsonb_build_object(
      'events',(select count(*) from foundation.event),
      'work_claims',(select count(*) from work.claim),
      'open_pending',(select count(*) from work.pending p
                       where not exists(select 1 from work.pending_closure c
                                         where c.pending_id=p.id)),
      'open_confirmations',(select count(*) from foundation.confirmation
                             where status='OPEN'),
      'open_proposals',(select count(*) from identity.proposal where status='OPEN'),
      'open_jobs',(select count(*) from work.job_current
                    where internal_state not in ('DONE','CANCELLED')),
      'needs_agent',(select count(*) from foundation.event_processing
                      where technical_state in ('QUEUED','WAITING_INTERPRETATION',
                        'WAITING_IDENTITY','AWAITING_CONFIRMATION','INCIDENT'))),
    'lists_note','Lists are capped: open_confirmations and open_proposals 50 oldest first; open_pending and open_jobs 50 newest first; needs_agent 20 newest first. Compare with totals.',
    'open_jobs',coalesce((
      select jsonb_agg(to_jsonb(j) order by j.last_change desc)
        from (select job_id,system,ref,title,site,unit,internal_state,
                     internal_reason,external_status,last_change
                from work.job_current
               where internal_state not in ('DONE','CANCELLED')
               order by last_change desc limit 50) j),'[]'::jsonb),
    'open_proposals',coalesce((
      select jsonb_agg(to_jsonb(p) order by p.opened_at)
        from (select proposal_id,proposal_kind,question,source_event_id,proposed_by,opened_at
                from identity.proposal_inbox('OPEN') limit 50) p),'[]'::jsonb),
    'open_confirmations',coalesce((
      select jsonb_agg(to_jsonb(c) order by c.opened_at)
        from (select confirmation_id,event_id,source_ref,question,candidates,
                     detected_by,opened_revision,opened_at
                from foundation.confirmation_inbox('OPEN') limit 50) c),'[]'::jsonb),
    'open_pending',coalesce((
      select jsonb_agg(to_jsonb(p) order by p.opened_at desc)
        from (select l.pending_id,l.pending_key,l.site,l.unit,l.equipment,
                     l.source_event_id,l.opened_at
                from work.pending_list('OPEN') l
               order by l.opened_at desc limit 50) p),'[]'::jsonb),
    'needs_agent',coalesce((
      select jsonb_agg(to_jsonb(x) order by x.recorded_at desc)
        from (select e.id event_id,e.source_kind,e.source_ref,e.recorded_at,
                     p.technical_state,p.attempts,p.incident_reason,
                     (select max(i.revision) from foundation.interpretation i
                       where i.event_id=e.id) latest_revision,
                     left(e.raw_text,300) text_excerpt
                from foundation.event e
                join foundation.event_processing p on p.event_id=e.id
               where p.technical_state in ('QUEUED','WAITING_INTERPRETATION',
                       'WAITING_IDENTITY','AWAITING_CONFIRMATION','INCIDENT')
               order by e.recorded_at desc limit 20) x),'[]'::jsonb),
    'recent_events',coalesce((
      select jsonb_agg(to_jsonb(r) order by r.recorded_at desc)
        from (select e.id event_id,e.source_kind,e.source_ref,e.recorded_at,
                     p.technical_state,
                     (select count(*) from work.claim c
                       where c.source_event_id=e.id) work_claims
                from foundation.event e
                join foundation.event_processing p on p.event_id=e.id
               order by e.recorded_at desc limit 10) r),'[]'::jsonb)
  ) into v_state;

  return jsonb_build_object(
    'system','Ariel OS Beta 4','protocol','ariel-os','protocol_version',2,
    'contract',v_contract,'state',v_state);
end;
$body$;

revoke all on work.job, work.job_state, work.job_external_status, work.job_current
  from public,anon,authenticated,service_role;
revoke all on function foundation.validate_job()
  from public,anon,authenticated,service_role;
revoke all on function work.apply_job(uuid,uuid,jsonb,uuid,uuid)
  from public,anon,authenticated,service_role;
revoke all on function work.find_job(text,text)
  from public,anon,authenticated,service_role;
revoke all on function work.job_list(text,text,text)
  from public,anon,authenticated,service_role;
revoke all on function work.job_timeline(uuid)
  from public,anon,authenticated,service_role;
revoke all on function foundation.process_event(uuid)
  from public,anon,authenticated,service_role;
revoke all on function identity.retry_waiting_identity()
  from public,anon,authenticated,service_role;
revoke all on function foundation.route_confirmation()
  from public,anon,authenticated,service_role;
revoke all on function work.operational_receipts(uuid,integer)
  from public,anon,authenticated,service_role;
revoke all on function foundation.bootstrap()
  from public,anon,authenticated,service_role;
