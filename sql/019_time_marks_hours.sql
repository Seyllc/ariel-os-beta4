-- Canonical clean-build migration 019 / Ariel OS Beta 4.
-- Synthetic acceptance only until owner authorizes real data.
-- W5 (docs/beta4/WORK_V1.md): arrival/departure marks with their origin and
-- hours derived from them. Hours are never typed in.
--
-- Contract (interpretation, domain work; requires `job` in the same revision):
--   time_marks[1..10] = {
--     visit_key  an existing visit of the job, or this revision's visit
--     kind       ARRIVAL | DEPARTURE
--     at         timestamp
--     origin     STATED (the owner said it) | INFERRED | MESSAGE_TIME
--     basis      1..300; required unless STATED ("I'm all done for today" 16:20)
--   }
-- Owner decisions (2026-11-20/21): inferred times are estimates, not facts;
-- only STATED marks and marks the owner confirmed count; hours are time on
-- site (arrival -> departure), travel excluded, no rounding.
-- Unconfirmed marks wait in work.time_mark_inbox() without holding the rest
-- of the revision. The owner's answer is an owner_confirmation event
--   raw_payload {"synthetic":true,"owner_confirmation":
--                {"time_mark_id":"<uuid>","answer":"YES"|"NO"|"UNSURE"}}
-- decided with work.decide_time_mark. A newer counted mark of the same kind
-- replaces an older one for that visit; nothing is overwritten.

create table work.time_mark (
  id uuid primary key default gen_random_uuid(),
  visit_id uuid not null references work.visit(id),
  kind text not null check (kind in ('ARRIVAL','DEPARTURE')),
  at timestamptz not null,
  origin text not null check (origin in ('STATED','INFERRED','MESSAGE_TIME')),
  basis text check (basis is null or length(btrim(basis)) between 1 and 300),
  source_event_id uuid not null references foundation.event(id),
  source_interpretation_id uuid not null references foundation.interpretation(id),
  recorded_at timestamptz not null default clock_timestamp(),
  check (origin='STATED' or basis is not null),
  constraint time_mark_once_per_revision unique (visit_id,kind,source_interpretation_id)
);
create index time_mark_latest on work.time_mark(visit_id,kind,recorded_at desc,id desc);
create trigger time_mark_immutable before update or delete on work.time_mark
  for each row execute function foundation.deny_canonical_mutation();
create trigger time_mark_no_truncate before truncate on work.time_mark
  for each statement execute function foundation.deny_canonical_mutation();

create table work.time_mark_decision (
  time_mark_id uuid primary key references work.time_mark(id),
  decision text not null check (decision in ('CONFIRMED','REJECTED')),
  owner_confirmation_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp()
);
create trigger time_mark_decision_immutable before update or delete on work.time_mark_decision
  for each row execute function foundation.deny_canonical_mutation();
create trigger time_mark_decision_no_truncate before truncate on work.time_mark_decision
  for each statement execute function foundation.deny_canonical_mutation();

-- Every mark with its standing: COUNTED (stated or confirmed), PENDING, REJECTED.
create view work.time_mark_status as
select m.*,
       case when m.origin='STATED' or d.decision='CONFIRMED' then 'COUNTED'
            when d.decision='REJECTED' then 'REJECTED'
            else 'PENDING' end as standing,
       d.owner_confirmation_event_id,d.recorded_at as decided_at
  from work.time_mark m
  left join work.time_mark_decision d on d.time_mark_id=m.id;

-- Hours per visit from the latest COUNTED arrival and departure.
create view work.visit_hours as
select c.visit_id,c.visit_key,c.job_id,c.job_system,c.job_ref,c.job_title,c.site,c.unit,
       j.organization_id,o.label as organization,c.state as visit_state,
       a.at as arrival,a.origin as arrival_origin,
       d.at as departure,d.origin as departure_origin,
       case when a.at is not null and d.at is not null and d.at>a.at
                 and d.at-a.at<=interval '24 hours'
            then (extract(epoch from d.at-a.at)/60)::integer end as minutes,
       (select count(*) from work.time_mark_status p
         where p.visit_id=c.visit_id and p.standing='PENDING') as pending_marks,
       case when a.at is not null and d.at is not null
                 and (d.at<=a.at or d.at-a.at>interval '24 hours') then 'INVALID'
            when a.at is not null and d.at is not null then 'COMPLETE'
            when exists(select 1 from work.time_mark_status p
                         where p.visit_id=c.visit_id and p.standing='PENDING') then 'PENDING_CONFIRMATION'
            else 'MISSING' end as hours_status
  from work.visit_current c
  join work.job j on j.id=c.job_id
  left join identity.entity o on o.id=j.organization_id
  left join lateral (
    select s.at,s.origin from work.time_mark_status s
     where s.visit_id=c.visit_id and s.kind='ARRIVAL' and s.standing='COUNTED'
     order by s.recorded_at desc,s.id desc limit 1) a on true
  left join lateral (
    select s.at,s.origin from work.time_mark_status s
     where s.visit_id=c.visit_id and s.kind='DEPARTURE' and s.standing='COUNTED'
     order by s.recorded_at desc,s.id desc limit 1) d on true;

-- Rejects malformed time marks at submission, before anything is stored.
create function foundation.validate_time_marks()
returns trigger
language plpgsql security invoker set search_path=''
as $body$
declare v_m jsonb; v_seen text[]:='{}'; v_k text; v_at timestamptz; v_state text;
        v_arr jsonb:='{}'::jsonb; v_dep jsonb:='{}'::jsonb;
begin
  if not (new.interpretation ? 'time_marks') then return new; end if;
  if new.interpretation->>'domain' is distinct from 'work'
     or jsonb_typeof(new.interpretation->'job') is distinct from 'object'
     or new.interpretation ?| array['facts','claim_review']
     or jsonb_typeof(new.interpretation->'time_marks') is distinct from 'array'
     or jsonb_array_length(new.interpretation->'time_marks') not between 1 and 10 then
    raise exception 'time_marks requires domain work, a job and 1..10 marks (no facts/claim_review)'
      using errcode='22023';
  end if;
  for v_m in select x.value from jsonb_array_elements(new.interpretation->'time_marks') x
  loop
    v_k:=(v_m->>'visit_key')||'/'||(v_m->>'kind');
    if jsonb_typeof(v_m) is distinct from 'object'
       or jsonb_typeof(v_m->'visit_key') is distinct from 'string'
       or (v_m->>'visit_key') !~ '^[a-z0-9][a-z0-9_-]{0,39}$'
       or coalesce(v_m->>'kind','') not in ('ARRIVAL','DEPARTURE')
       or coalesce(v_m->>'origin','') not in ('STATED','INFERRED','MESSAGE_TIME')
       or jsonb_typeof(v_m->'at') is distinct from 'string'
       or (v_m ? 'basis' and (jsonb_typeof(v_m->'basis') is distinct from 'string'
            or length(btrim(v_m->>'basis')) not between 1 and 300))
       or (v_m->>'origin'<>'STATED' and not v_m ? 'basis')
       or v_k=any(v_seen) then
      raise exception 'Invalid time mark (visit_key, kind, at, origin; basis unless STATED; one per visit and kind)'
        using errcode='22023';
    end if;
    v_seen:=v_seen||v_k;
    begin
      v_at:=(v_m->>'at')::timestamptz;
    exception when others then
      raise exception 'time mark "at" must be a timestamp' using errcode='22023';
    end;
    select c.state into v_state from work.visit_current c
     where c.job_system=new.interpretation #>> '{job,system}'
       and c.job_ref=btrim(new.interpretation #>> '{job,ref}')
       and c.visit_key=v_m->>'visit_key';
    if v_state is null and (new.interpretation #>> '{visit,key}') is distinct from (v_m->>'visit_key') then
      raise exception 'Time mark names an unknown visit %',v_m->>'visit_key' using errcode='22023';
    end if;
    if v_state='CANCELLED' then
      raise exception 'Visit % was cancelled; it has no time on site',v_m->>'visit_key' using errcode='22023';
    end if;
    if v_m->>'kind'='ARRIVAL' then
      v_arr:=v_arr||jsonb_build_object(v_m->>'visit_key',v_at);
    else
      v_dep:=v_dep||jsonb_build_object(v_m->>'visit_key',v_at);
    end if;
  end loop;
  if exists(select 1 from jsonb_each_text(v_arr) a join jsonb_each_text(v_dep) d on d.key=a.key
             where d.value::timestamptz<=a.value::timestamptz
                or d.value::timestamptz-a.value::timestamptz>interval '24 hours') then
    raise exception 'Departure must follow arrival within 24 h' using errcode='22023';
  end if;
  return new;
end;
$body$;

create trigger interpretation_validate_time_marks
  before insert on foundation.interpretation
  for each row execute function foundation.validate_time_marks();

-- Records the marks of an applied revision (after its visit, if any).
create function work.apply_time_marks(
  p_event_id uuid, p_interpretation_id uuid, p_job_id uuid, p_marks jsonb
) returns integer
language plpgsql security invoker set search_path=''
as $body$
declare v_m jsonb; v_visit uuid; v_n integer:=0;
begin
  if not exists(select 1 from foundation.interpretation i
                 where i.id=p_interpretation_id and i.event_id=p_event_id
                   and i.interpretation->'time_marks'=p_marks) then
    raise exception 'Time marks must belong to the revision being applied' using errcode='22023';
  end if;
  for v_m in select x.value from jsonb_array_elements(p_marks) x
  loop
    select id into v_visit from work.visit where job_id=p_job_id and visit_key=v_m->>'visit_key';
    if v_visit is null then
      raise exception 'Time mark names an unknown visit %',v_m->>'visit_key' using errcode='22023';
    end if;
    insert into work.time_mark(visit_id,kind,at,origin,basis,source_event_id,source_interpretation_id)
    values (v_visit,v_m->>'kind',(v_m->>'at')::timestamptz,v_m->>'origin',
            nullif(btrim(v_m->>'basis'),''),p_event_id,p_interpretation_id)
    on conflict (visit_id,kind,source_interpretation_id) do nothing;
    if found then v_n:=v_n+1; end if;
  end loop;
  return v_n;
end;
$body$;

-- Owner decision on an estimated mark. Only a clear YES/NO decides.
create function work.decide_time_mark(p_time_mark_id uuid, p_confirmation_event_id uuid)
returns text
language plpgsql security invoker set search_path=''
as $body$
declare v_m work.time_mark%rowtype; v_e foundation.event%rowtype; v_d work.time_mark_decision%rowtype;
        v_answer text;
begin
  select * into v_m from work.time_mark where id=p_time_mark_id;
  if not found then
    raise exception 'Unknown time mark' using errcode='22023';
  end if;
  if v_m.origin='STATED' then
    raise exception 'A stated time needs no confirmation' using errcode='22023';
  end if;
  select * into v_e from foundation.event where id=p_confirmation_event_id;
  if not found or v_e.source_kind<>'owner_confirmation'
     or not (v_e.raw_payload @> '{"synthetic":true}'::jsonb)
     or v_e.raw_payload #>> '{owner_confirmation,time_mark_id}' is distinct from p_time_mark_id::text
     or nullif(btrim(v_e.raw_text),'') is null then
    raise exception 'Decision needs an owner_confirmation event (verbatim answer) for this time mark'
      using errcode='22023';
  end if;
  select * into v_d from work.time_mark_decision where time_mark_id=p_time_mark_id;
  if v_d.time_mark_id is not null then
    if v_d.owner_confirmation_event_id=p_confirmation_event_id then
      return 'DUPLICATE';
    end if;
    raise exception 'Time mark already decided with different evidence' using errcode='23505';
  end if;
  v_answer:=v_e.raw_payload #>> '{owner_confirmation,answer}';
  if v_answer is distinct from 'YES' and v_answer is distinct from 'NO' then
    raise exception 'Only a clear YES or NO decides; the time mark stays pending'
      using errcode='22023';
  end if;
  insert into work.time_mark_decision(time_mark_id,decision,owner_confirmation_event_id)
  values (p_time_mark_id,case v_answer when 'YES' then 'CONFIRMED' else 'REJECTED' end,
          p_confirmation_event_id);
  update foundation.event_processing
     set technical_state='DONE',lease_until=null
   where event_id=p_confirmation_event_id
     and technical_state in ('QUEUED','WAITING_INTERPRETATION');
  return case v_answer when 'YES' then 'CONFIRMED' else 'REJECTED' end;
end;
$body$;

-- Estimated marks waiting for the owner, with the question to ask.
create function work.time_mark_inbox(p_limit integer default 50)
returns table(time_mark_id uuid, visit_id uuid, job_title text, site text, unit text,
              kind text, at timestamptz, origin text, basis text, question text,
              recorded_at timestamptz)
language plpgsql stable security invoker set search_path=''
as $body$
begin
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception 'Limit must be 1..200' using errcode='22023';
  end if;
  return query
  select s.id,s.visit_id,c.job_title,c.site,c.unit,s.kind,s.at,s.origin,s.basis,
         format('¿%s en %s %s a las %s? (%s: %s)',
           case s.kind when 'ARRIVAL' then 'Llegaste' else 'Te fuiste' end,
           c.site,c.unit,to_char(s.at at time zone 'America/Chicago','YYYY-MM-DD HH24:MI'),
           case s.origin when 'MESSAGE_TIME' then 'hora del mensaje' else 'deducido' end,s.basis),
         s.recorded_at
    from work.time_mark_status s
    join work.visit_current c on c.visit_id=s.visit_id
   where s.standing='PENDING'
   order by s.recorded_at,s.id
   limit p_limit;
end;
$body$;

-- Hours per job and per company. Only COMPLETE visits are counted; the
-- other visits are reported so a total is never silently partial.
create function work.job_hours(p_job_id uuid default null)
returns table(job_id uuid, job_system text, job_ref text, job_title text, organization text,
              counted_minutes bigint, counted_hours numeric, complete_visits bigint,
              incomplete_visits bigint, pending_marks bigint)
language sql stable security invoker set search_path=''
as $body$
select h.job_id,h.job_system,h.job_ref,h.job_title,h.organization,
       coalesce(sum(h.minutes) filter (where h.hours_status='COMPLETE'),0)::bigint,
       round(coalesce(sum(h.minutes) filter (where h.hours_status='COMPLETE'),0)/60.0,2),
       count(*) filter (where h.hours_status='COMPLETE'),
       count(*) filter (where h.hours_status<>'COMPLETE' and h.visit_state<>'CANCELLED'),
       coalesce(sum(h.pending_marks),0)::bigint
  from work.visit_hours h
 where p_job_id is null or h.job_id=p_job_id
 group by h.job_id,h.job_system,h.job_ref,h.job_title,h.organization
 order by h.job_title,h.job_id;
$body$;

-- By company over arrival dates in [p_from, p_to).
create function work.company_hours(p_from timestamptz default null, p_to timestamptz default null)
returns table(organization_id uuid, organization text, counted_minutes bigint, counted_hours numeric,
              complete_visits bigint, jobs bigint)
language sql stable security invoker set search_path=''
as $body$
select h.organization_id,coalesce(h.organization,'(sin compañía)'),
       sum(h.minutes)::bigint,round(sum(h.minutes)/60.0,2),count(*),count(distinct h.job_id)
  from work.visit_hours h
 where h.hours_status='COMPLETE'
   and (p_from is null or h.arrival>=p_from)
   and (p_to is null or h.arrival<p_to)
 group by h.organization_id,h.organization
 order by 2;
$body$;

-- Processor: time marks after the visit (018 otherwise unchanged).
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
  v_upd jsonb;
  v_evidence uuid[];
  v_visit jsonb;
  v_admission text;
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
        -- W3b: and assess earlier hypotheses, in the same step.
        -- W4: a visit is admitted first; a question holds the whole revision.
        -- W5: time marks are recorded after the visit; they never hold it.
        if v_interpretation_id is not null
           and v_interpretation->>'domain'='work'
           and (jsonb_typeof(v_interpretation->'items')='array'
                or jsonb_typeof(v_interpretation->'job')='object'
                or jsonb_typeof(v_interpretation->'hypothesis_updates')='array') then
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
          v_visit:=v_interpretation->'visit';
          if not v_missing and jsonb_typeof(v_visit)='object' then
            v_admission:=work.admit_visit(p_event_id,v_interpretation_id,v_job,v_visit);
          end if;
          if v_missing then
            v_result:='WAITING_IDENTITY';
          elsif v_admission in ('NEEDS_DATA','CONFLICT','USER_DECISION') then
            v_result:='AWAITING_CONFIRMATION';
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
            -- W3b: hypothesis assessments, after this revision's claims exist
            -- so they can cite them as evidence.
            for v_upd in select x.value from jsonb_array_elements(
                coalesce(v_interpretation->'hypothesis_updates','[]'::jsonb)) x
            loop
              select coalesce(array_agg(distinct ev.id),'{}') into v_evidence
                from (
                  select (x.value #>> '{}')::uuid as id
                    from jsonb_array_elements(coalesce(v_upd->'evidence_claims','[]'::jsonb)) x
                  union all
                  select c.id from jsonb_array_elements_text(
                           coalesce(v_upd->'evidence_items','[]'::jsonb)) k
                    join work.claim c on c.source_event_id=p_event_id and c.item_key=k
                ) ev;
              if cardinality(v_evidence)<
                 coalesce(jsonb_array_length(v_upd->'evidence_items'),0) then
                raise exception 'Hypothesis evidence item has no claim in this revision'
                  using errcode='22023';
              end if;
              insert into work.hypothesis_assessment(
                hypothesis_claim_id,status,rationale,evidence_claim_ids,
                source_event_id,source_interpretation_id
              ) values (
                (v_upd->>'hypothesis_claim_id')::uuid,v_upd->>'status',
                btrim(v_upd->>'rationale'),v_evidence,p_event_id,v_interpretation_id
              ) on conflict (hypothesis_claim_id,source_interpretation_id) do nothing;
            end loop;
            if jsonb_typeof(v_visit)='object' then
              perform work.apply_visit(p_event_id,v_interpretation_id,v_job_id,v_visit,v_admission);
            end if;
            if jsonb_typeof(v_interpretation->'time_marks')='array' then
              perform work.apply_time_marks(p_event_id,v_interpretation_id,v_job_id,
                                            v_interpretation->'time_marks');
            end if;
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

-- Receipts: a marks-only revision is APPLIED / TIME_MARK_RECORDED.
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

-- Job timeline: time marks with their standing.
create or replace function work.job_timeline(p_job_id uuid)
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
  -- W3b: hypotheses are their own entry kind, never a work_claim.
  select c.interpreted_at,
         case when c.fact_kind='HYPOTHESIS' then 'hypothesis' else 'work_claim' end,
         c.summary,
         jsonb_build_object('claim_id',c.id,'item_key',c.item_key,'action',c.action_code,
                            'category',c.repair_category,'unit_id',c.unit_id,
                            'equipment_id',c.equipment_id,'fact_kind',c.fact_kind),
         c.source_event_id
    from work.claim c where c.source_interpretation_id in (select id from job_interp)
  union all
  select h.recorded_at,'hypothesis_assessed',h.status||': '||h.rationale,
         jsonb_build_object('hypothesis_claim_id',h.hypothesis_claim_id,'status',h.status,
                            'evidence_claim_ids',to_jsonb(h.evidence_claim_ids)),
         h.source_event_id
    from work.hypothesis_assessment h
   where h.source_interpretation_id in (select id from job_interp)
      or h.hypothesis_claim_id in (select c.id from work.claim c
                                    where c.source_interpretation_id in (select id from job_interp))
  union all
  select p.opened_at,'pending_opened',p.pending_label,
         jsonb_build_object('pending_id',p.id,'site',p.site_label,'unit',p.unit_label,
                            'equipment',p.equipment_label,
                            'pending_type',coalesce(d.pending_type,'VERIFY'),'reason',d.reason,
                            'options',d.options,'decider',d.decider,'resource',d.resource),
         p.source_event_id
    from job_pending p left join work.pending_detail d on d.pending_id=p.id
  union all
  select pc.closed_at,'pending_closed',pc.resolution_summary,
         jsonb_build_object('pending_id',pc.pending_id,'chosen',dc.chosen,
                            'matched_option',dc.matched_option,'decided_by',dc.decided_by),
         pc.resolution_event_id
    from work.pending_closure pc
    left join work.pending_decision dc on dc.pending_id=pc.pending_id
   where pc.pending_id in (select id from job_pending)
  union all
  -- W4: visits of this job and their calendar copy.
  select vs.recorded_at,'visit',
         v.visit_key||': '||vs.state
           ||coalesce(' '||to_char(vs.window_start at time zone 'America/Chicago','YYYY-MM-DD HH24:MI')
                      ||coalesce('–'||to_char(vs.window_end at time zone 'America/Chicago','HH24:MI'),''),'')
           ||coalesce(' ('||vs.availability||')','')||coalesce(': '||vs.reason,''),
         jsonb_build_object('visit_id',v.id,'state',vs.state,'start',vs.window_start,'end',vs.window_end,
                            'availability',vs.availability,'admission',vs.admission,
                            'travel_buffer_minutes',vs.travel_buffer_minutes),
         vs.source_event_id
    from work.visit v join work.visit_state vs on vs.visit_id=v.id
   where v.job_id=v_job.id
  union all
  select r.recorded_at,'calendar',t.action||' '||r.status||coalesce(': '||r.error,''),
         jsonb_build_object('task_id',t.id,'visit_id',t.visit_id,'calendar_event_id',r.calendar_event_id,
                            'reported_agent',r.reported_agent),
         null::uuid
    from work.calendar_receipt r join work.calendar_task t on t.id=r.task_id
    join work.visit v on v.id=t.visit_id
   where v.job_id=v_job.id
  union all
  -- W5: arrival/departure marks and their standing.
  select s.recorded_at,'time_mark',
         v.visit_key||': '||s.kind||' '||to_char(s.at at time zone 'America/Chicago','YYYY-MM-DD HH24:MI')
           ||' ('||s.origin||', '||s.standing||')',
         jsonb_build_object('time_mark_id',s.id,'visit_id',v.id,'kind',s.kind,'at',s.at,
                            'origin',s.origin,'basis',s.basis,'standing',s.standing),
         s.source_event_id
    from work.time_mark_status s join work.visit v on v.id=s.visit_id
   where v.job_id=v_job.id
  order by 1,2;
end;
$body$;

-- Bootstrap: hours contract and marks waiting for the owner.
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
        'Give every item a kind: OBSERVATION (seen or said), HYPOTHESIS (a possible cause; never a fact), ACTION (done).',
        'Never invent a site, unit or equipment. If the scope is ambiguous, declare it (v1 facts.scope_status=AMBIGUOUS with scope_candidates) or name the alias; the server asks the owner.',
        'Do not add pending to an ambiguous revision; add them in the revision that names the scope.'),
      'v2_items_example',jsonb_build_object(
        'domain','work','summary','Short summary of the whole capture',
        'items',jsonb_build_array(
          jsonb_build_object('key','symptom-hot-water','category','plumbing','action','report_symptom',
            'summary','Water does not get hot enough','site','Fictional Site','unit','9Z','equipment','Water heater',
            'kind','OBSERVATION','pending',jsonb_build_array('measure_outlet_temperature')),
          jsonb_build_object('key','thermostat-raised','category','plumbing','action','adjust_thermostat',
            'summary','Thermostat raised yesterday','site','Fictional Site','unit','9Z','equipment','Water heater',
            'kind','ACTION'))),
      'v1_ambiguous_example',jsonb_build_object(
        'domain','work','summary','Heater filter changed, scope unclear',
        'facts',jsonb_build_object('category','plumbing','action','replace_filter','scope_status','AMBIGUOUS',
          'scope_candidates',jsonb_build_array('Site / Unit / Heater A','Site / Unit / Heater B'),
          'confirmation_question','Which heater?')),
      'close_pending','Add "resolved_pending_ids": ["<pending uuid>"] in a revision of a DIFFERENT event that evidences the closure and names the same site/unit/equipment (in facts, an item, or the job).'),
    'reasoning',jsonb_build_object(
      'hypotheses','An item with kind HYPOTHESIS starts OPEN. current_claims and history never list hypotheses.',
      'assess','Move a hypothesis in a later revision: "hypothesis_updates": [{"hypothesis_claim_id":"<uuid>","status":"OPEN|FAVORED|DISCARDED|CONFIRMED","rationale":"...","evidence_claims":["<claim uuid>"],"evidence_items":["<item key of this revision>"]}]. Any status but OPEN needs at least one OBSERVATION/ACTION evidence on the same site.',
      'typed_pending','An item pending may be a string (VERIFY) or an object: {"key":"...","type":"VERIFY"} | {"key":"...","type":"DECISION","options":["A","B","C"],"decider":"who decides","reason":"why it waits"} | {"key":"...","type":"RESOURCE","resource":"tall ladder","reason":"..."}.',
      'decide','Close a DECISION with resolved_pending_ids plus "decision_outcomes": [{"pending_id":"<uuid>","chosen":"the option chosen","decided_by":"..."}]. A choice outside the options is kept with matched_option=false.',
      'read',jsonb_build_array(
        'select * from work.hypothesis_list(status, site, unit);  -- status null = OPEN and FAVORED',
        'select * from work.pending_board(status, type, site, unit);  -- typed follow-ups and decisions')),
    'read',jsonb_build_array(
      'select * from foundation.confirmation_inbox(''OPEN'');  -- questions waiting for the owner',
      'select * from work.pending_list(''OPEN'', site, unit, equipment);',
      'select * from work.current_claims(site, unit, equipment);',
      'select * from work.history(site, unit, equipment);',
      'select * from work.operational_receipts(event_id, 200);',
      'select * from work.claim_state_at(root_claim_id, as_of);',
      'select * from foundation.interpretation_history(event_id);',
      'select * from identity.resolve_mention(kind, mention, site, unit);'),
    'visits',jsonb_build_object(
      'envelope','Add "visit": {"key":"<stable per job>","state":"PROPOSED|AWAITING_TENANT|CONFIRMED|DONE|CANCELLED","start":"<timestamp>","end":"<timestamp>","availability":"tenant words","reason":"...","deferred":false,"travel_buffer_minutes":45} next to the "job" it belongs to.',
      'rules',jsonb_build_array(
        'Vague availability ("tomorrow any time") is AWAITING_TENANT with availability; never invent a time.',
        'CONFIRMED needs start and end: without an end the server asks the owner (NEEDS_DATA). Never assume a duration.',
        'Confirmed visits cannot be closer than the travel buffer (default 45 min): CONFLICT. An overlap with a tentative visit is USER_DECISION. Both are questions in confirmation_inbox; nothing in that revision is applied until a later revision answers it.',
        'Set accept_tentative_overlap only after the owner said to keep both visits.',
        'Ariel OS is the authority. Copy confirmed visits to the calendar: read calendar_queue, create/update (prior_calendar_event_id) or delete the calendar event, then record_calendar_receipt.'),
      'read',jsonb_build_array(
        'select * from work.visit_list(state, from, to);  -- state null = active',
        'select * from work.calendar_queue(50);',
        'select * from work.record_calendar_receipt(task_id, ''DONE''|''FAILED'', calendar_event_id, calendar_id, error, agent);')),
    'hours',jsonb_build_object(
      'envelope','Add "time_marks": [{"visit_key":"v1","kind":"ARRIVAL|DEPARTURE","at":"<timestamp>","origin":"STATED|INFERRED|MESSAGE_TIME","basis":"why (required unless STATED)"}] next to the "job" (and its "visit" if it is new).',
      'rules',jsonb_build_array(
        'STATED only when the owner said the time. A message timestamp ("I''m all done for today" at 16:20) is MESSAGE_TIME; anything deduced is INFERRED.',
        'Only STATED and owner-confirmed marks count. Ask the owner the time_mark_inbox question, capture the verbatim answer as owner_confirmation with raw_payload {"synthetic":true,"owner_confirmation":{"time_mark_id":"<id>","answer":"YES|NO|UNSURE"}}, then call decide_time_mark. If the owner gives another time, submit it as a new STATED mark.',
        'Hours are time on site (arrival to departure), travel excluded, no rounding. Never type hours in.'),
      'read',jsonb_build_array(
        'select * from work.time_mark_inbox(50);',
        'select * from work.visit_hours where job_id = <job>;',
        'select * from work.job_hours(job_id);  -- null = all jobs',
        'select * from work.company_hours(from, to);',
        'select work.decide_time_mark(time_mark_id, owner_confirmation_event_id);')),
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
      'open_hypotheses',(select count(*) from work.hypothesis_current
                          where status in ('OPEN','FAVORED')),
      'open_decisions',(select count(*) from work.pending_typed
                         where status='OPEN' and pending_type='DECISION'),
      'active_visits',(select count(*) from work.visit_current
                        where state not in ('DONE','CANCELLED')),
      'calendar_pending',(select count(*) from work.calendar_queue(200)),
      'pending_time_marks',(select count(*) from work.time_mark_status where standing='PENDING'),
      'needs_agent',(select count(*) from foundation.event_processing
                      where technical_state in ('QUEUED','WAITING_INTERPRETATION',
                        'WAITING_IDENTITY','AWAITING_CONFIRMATION','INCIDENT'))),
    'lists_note','Lists are capped: open_confirmations and open_proposals 50 oldest first; open_pending and open_jobs 50 newest first; needs_agent 20 newest first; active_visits 30 soonest first; calendar_queue and pending_time_marks 20 oldest first. Hypotheses are counted only: read them with work.hypothesis_list. Compare with totals.',
    'active_visits',coalesce((
      select jsonb_agg(to_jsonb(v) order by v.window_start nulls last)
        from (select visit_id,visit_key,job_system,job_ref,job_title,site,unit,state,
                     window_start,window_end,availability,reason,calendar_pending
                from work.visit_current
               where state not in ('DONE','CANCELLED')
               order by window_start nulls last,state_at limit 30) v),'[]'::jsonb),
    'pending_time_marks',coalesce((
      select jsonb_agg(to_jsonb(t) order by t.recorded_at)
        from (select * from work.time_mark_inbox(20)) t),'[]'::jsonb),
    'calendar_queue',coalesce((
      select jsonb_agg(to_jsonb(q) order by q.created_at)
        from (select * from work.calendar_queue(20)) q),'[]'::jsonb),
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
        from (select l.pending_id,l.pending_key,l.pending_type,l.site,l.unit,l.equipment,
                     l.reason,l.options,l.decider,l.resource,l.source_event_id,l.opened_at
                from work.pending_typed l
               where l.status='OPEN'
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

revoke all on work.time_mark, work.time_mark_decision, work.time_mark_status, work.visit_hours
  from public,anon,authenticated,service_role;
revoke all on function foundation.validate_time_marks()
  from public,anon,authenticated,service_role;
revoke all on function work.apply_time_marks(uuid,uuid,uuid,jsonb)
  from public,anon,authenticated,service_role;
revoke all on function work.decide_time_mark(uuid,uuid)
  from public,anon,authenticated,service_role;
revoke all on function work.time_mark_inbox(integer)
  from public,anon,authenticated,service_role;
revoke all on function work.job_hours(uuid)
  from public,anon,authenticated,service_role;
revoke all on function work.company_hours(timestamptz,timestamptz)
  from public,anon,authenticated,service_role;
revoke all on function foundation.process_event(uuid)
  from public,anon,authenticated,service_role;
revoke all on function work.operational_receipts(uuid,integer)
  from public,anon,authenticated,service_role;
revoke all on function work.job_timeline(uuid)
  from public,anon,authenticated,service_role;
revoke all on function foundation.bootstrap()
  from public,anon,authenticated,service_role;
