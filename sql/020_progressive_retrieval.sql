-- Canonical clean-build migration 020 / Ariel OS Beta 4.
-- Synthetic acceptance only until owner authorizes real data.
-- Gate PR (FR-RETRIEVAL, B2-03): Progressive Retrieval R0-R4 for every
-- domain, present and future. An agent loads the least context that answers:
--   R0 public.ariel_os_probe()       what this is and where the index is
--   R1 foundation.index()            per area: what it is for, open counts,
--                                    where to look. Bounded; no rules, no rows
--      foundation.about(entity)      the same, scoped to one site/unit/person/company
--   R2 foundation.contract(area)     rules of ONE area, only to write in it
--   R3 the capped list functions each area names (references, no raw text)
--   R4 the detail functions each area names (exact original text, full
--      timeline), only when the exact source is needed
-- Domains register in foundation.capability; adding a domain adds rows and
-- never rewrites the index. Function pointers are regprocedure, so a pointer
-- to a missing function cannot be registered. SENSITIVE areas are listed
-- without counts (FR-RETRIEVAL-03/07); access rules come later.
-- foundation.bootstrap() stays as an alias of the R1 index.

create table foundation.capability (
  area text primary key check (area ~ '^[a-z]+(\.[a-z_]+)?$'),
  domain text not null check (domain ~ '^[a-z]+$'),
  sort_order integer not null,
  sensitivity text not null default 'NORMAL' check (sensitivity in ('NORMAL','SENSITIVE')),
  purpose text not null check (length(btrim(purpose)) between 1 and 80),
  counter regprocedure,
  list_fns regprocedure[] not null default '{}',
  detail_fns regprocedure[] not null default '{}',
  about_fn regprocedure,
  contract jsonb not null check (jsonb_typeof(contract)='object'),
  check (cardinality(list_fns)<=4 and cardinality(detail_fns)<=3)
);

-- Counters: small jsonb objects of open counts, cheap to compute.
create function foundation.count_events() returns jsonb
language sql stable security invoker set search_path='' as $body$
select jsonb_build_object(
  'events',(select count(*) from foundation.event),
  'needs_agent',(select count(*) from foundation.event_processing
                  where technical_state in ('QUEUED','WAITING_INTERPRETATION',
                    'WAITING_IDENTITY','AWAITING_CONFIRMATION','INCIDENT')),
  'open_questions',(select count(*) from foundation.confirmation where status='OPEN'));
$body$;

create function identity.count_open() returns jsonb
language sql stable security invoker set search_path='' as $body$
select jsonb_build_object(
  'entities',(select count(*) from identity.entity),
  'open_proposals',(select count(*) from identity.proposal where status='OPEN'));
$body$;

create function work.count_facts() returns jsonb
language sql stable security invoker set search_path='' as $body$
select jsonb_build_object(
  'open_pending',(select count(*) from work.pending_typed where status='OPEN'),
  'open_decisions',(select count(*) from work.pending_typed
                     where status='OPEN' and pending_type='DECISION'),
  'live_hypotheses',(select count(*) from work.hypothesis_current
                      where status in ('OPEN','FAVORED')));
$body$;

create function work.count_jobs() returns jsonb
language sql stable security invoker set search_path='' as $body$
select jsonb_build_object('open_jobs',(select count(*) from work.job_current
                                        where internal_state not in ('DONE','CANCELLED')));
$body$;

create function work.count_visits() returns jsonb
language sql stable security invoker set search_path='' as $body$
select jsonb_build_object(
  'active_visits',(select count(*) from work.visit_current where state not in ('DONE','CANCELLED')),
  'calendar_pending',(select count(*) from work.calendar_queue(200)));
$body$;

create function work.count_hours() returns jsonb
language sql stable security invoker set search_path='' as $body$
select jsonb_build_object('pending_time_marks',
  (select count(*) from work.time_mark_status where standing='PENDING'));
$body$;

-- R3: events as references only (no raw text). p_state null = needing an agent.
create function foundation.event_list(p_state text default null, p_limit integer default 20)
returns table(event_id uuid, source_kind text, source_ref text, recorded_at timestamptz,
              technical_state text, latest_revision integer, work_claims bigint)
language plpgsql stable security invoker set search_path=''
as $body$
begin
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception 'Limit must be 1..200' using errcode='22023';
  end if;
  return query
  select e.id,e.source_kind,e.source_ref,e.recorded_at,p.technical_state,
         (select max(i.revision) from foundation.interpretation i where i.event_id=e.id),
         (select count(*) from work.claim c where c.source_event_id=e.id)
    from foundation.event e
    join foundation.event_processing p on p.event_id=e.id
   where (p_state is null and p.technical_state in ('QUEUED','WAITING_INTERPRETATION',
            'WAITING_IDENTITY','AWAITING_CONFIRMATION','INCIDENT'))
      or p_state='ALL' or p.technical_state=p_state
   order by e.recorded_at desc,e.id
   limit p_limit;
end;
$body$;

-- R4: the exact original capture, only when the source itself is needed.
create function foundation.event_source(p_event_id uuid)
returns table(event_id uuid, source_kind text, source_ref text, raw_text text,
              raw_payload jsonb, occurred_at timestamptz, recorded_at timestamptz,
              technical_state text, incident_reason jsonb)
language sql stable security invoker set search_path=''
as $body$
select e.id,e.source_kind,e.source_ref,e.raw_text,e.raw_payload,e.occurred_at,e.recorded_at,
       p.technical_state,p.incident_reason
  from foundation.event e join foundation.event_processing p on p.event_id=e.id
 where e.id=p_event_id;
$body$;

-- Entity-scoped R1 parts (counts and pointers, never rows).
create function identity.about(p_entity_id uuid) returns jsonb
language sql stable security invoker set search_path='' as $body$
select jsonb_build_object(
  'kind',e.kind,'label',e.label,
  'parent',(select p.label from identity.entity p where p.id=e.parent_id),
  'children',(select count(*) from identity.entity c where c.parent_id=e.id),
  'relations',(select count(*) from identity.graph_edge g
                where g.src_id=e.id or g.dst_id=e.id),
  'identifiers',(select count(*) from identity.identifier i where i.entity_id=e.id))
  from identity.entity e where e.id=p_entity_id;
$body$;

create function work.about(p_entity_id uuid) returns jsonb
language plpgsql stable security invoker set search_path='' as $body$
declare v_e identity.entity%rowtype; v_jobs uuid[]; v_site text; v_unit text;
begin
  select * into v_e from identity.entity where id=p_entity_id;
  if not found or v_e.kind not in ('site','unit','equipment','organization') then
    return null;
  end if;
  select coalesce(array_agg(j.id),'{}') into v_jobs from work.job j
   where (v_e.kind='site' and j.site_id=v_e.id)
      or (v_e.kind='unit' and j.unit_id=v_e.id)
      or (v_e.kind='equipment' and j.unit_id=v_e.parent_id)
      or (v_e.kind='organization' and j.organization_id=v_e.id);
  if v_e.kind='unit' then
    select s.label,v_e.label into v_site,v_unit from identity.entity s where s.id=v_e.parent_id;
  elsif v_e.kind='site' then
    v_site:=v_e.label;
  elsif v_e.kind='equipment' then
    select s.label,u.label into v_site,v_unit from identity.entity u
      join identity.entity s on s.id=u.parent_id where u.id=v_e.parent_id;
  end if;
  return jsonb_strip_nulls(jsonb_build_object(
    'jobs',cardinality(v_jobs),
    'open_jobs',(select count(*) from work.job_current c where c.job_id=any(v_jobs)
                  and c.internal_state not in ('DONE','CANCELLED')),
    'active_visits',(select count(*) from work.visit_current v where v.job_id=any(v_jobs)
                      and v.state not in ('DONE','CANCELLED')),
    'counted_minutes',(select coalesce(sum(h.minutes),0) from work.visit_hours h
                        where h.job_id=any(v_jobs) and h.hours_status='COMPLETE'),
    'facts',case when v_e.kind<>'organization' then
      (select count(*) from work.claim c
        where c.fact_kind is distinct from 'HYPOTHESIS'
          and ((v_e.kind='site' and c.site_id=v_e.id) or (v_e.kind='unit' and c.unit_id=v_e.id)
               or (v_e.kind='equipment' and c.equipment_id=v_e.id))) end,
    'open_pending',case when v_site is not null then
      (select count(*) from work.pending_typed t where t.status='OPEN'
        and lower(btrim(t.site))=lower(v_site)
        and (v_unit is null or lower(btrim(t.unit))=lower(v_unit))) end,
    'live_hypotheses',case when v_site is not null then
      (select count(*) from work.hypothesis_current h where h.status in ('OPEN','FAVORED')
        and lower(h.site)=lower(v_site) and (v_unit is null or lower(h.unit)=lower(v_unit))) end));
end;
$body$;

insert into foundation.capability(area,domain,sort_order,purpose,counter,list_fns,detail_fns,about_fn,contract) values
('foundation.events','foundation',10,
 'Incoming captures, their processing state, questions for the owner.',
 'foundation.count_events()',
 array['foundation.event_list(text,integer)','foundation.confirmation_inbox(text)','work.operational_receipts(uuid,integer)']::regprocedure[],
 array['foundation.event_source(uuid)','foundation.interpretation_history(uuid)']::regprocedure[],
 null,
 jsonb_build_object(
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
      'The body depends on the area: read foundation.contract(''work.facts''), (''work.jobs''), (''work.visits'') or (''work.hours'') before writing there.',
      'After writing, check work.operational_receipts(event_id, 10): APPLIED, WAITING, AWAITING_CONFIRMATION, REJECTED or INCIDENT.')),
  'technical_states',jsonb_build_object(
    'WAITING_INTERPRETATION','No usable interpretation yet: interpret it.',
    'WAITING_IDENTITY','Scope not registered: do not invent it; tell the owner (see identity).',
    'AWAITING_CONFIRMATION','Question open in confirmation_inbox: ask the owner, then submit a revision with the answer.',
    'INCIDENT','Technical failure; see event_source(event_id).incident_reason. Never mark it REJECTED.',
    'DONE','Applied.'))),
('identity','identity',20,
 'Places, equipment, people, companies; phone/email; relations; proposals.',
 'identity.count_open()',
 array['identity.proposal_inbox(text)','identity.resolve_mention(text,text,text,text)','identity.resolve_identifier(text,text)','identity.neighbors(uuid,integer,text[])']::regprocedure[],
 '{}',
 'identity.about(uuid)',
 jsonb_build_object(
  'nodes','site, unit, equipment, person, organization. Places are unique by name within their parent; people and organizations are NOT (homonyms): they are identified by phone/email.',
  'resolve','Strongest key first: resolve_identifier(phone/email); then resolve_mention(kind, mention, site, unit) for names and aliases (weak); neighbors(entity_id, depth 1..3, predicates) for the graph.',
  'write',jsonb_build_array(
    'identity.register_party(kind, label, identifiers, basis, source_event_id)  -- needs >=1 phone/email; basis source_document|owner_stated',
    'identity.assert_relation(subject, predicate, object, basis, source_event_id, valid_from)',
    'identity.propose_entity(kind, label, parent, identifiers, source_event_id, proposed_by)  -- anything inferred or without identifiers',
    'identity.propose_relation(subject, predicate, object, source_event_id, proposed_by, valid_from)  -- anything inferred',
    'identity.decide_proposal(proposal_id, owner_confirmation_event_id)',
    'identity.end_relation(relation_id, valid_to, reason, source_event_id)'),
  'predicates','tenant_of person->unit; works_for person->organization; coordinates_for person->organization; manages organization->site; above unit->unit',
  'owner_confirmation','Ask the owner the proposal question. Capture the verbatim answer with source_kind owner_confirmation and raw_payload {"synthetic":true,"owner_confirmation":{"proposal_id":"<id>","answer":"YES|NO|UNSURE"}}; then decide_proposal. Only a clear YES/NO decides. The owner''s clear YES is sufficient evidence.')),
('work.facts','work',30,
 'Facts by place/equipment, hypotheses, follow-ups, third-party decisions.',
 'work.count_facts()',
 array['work.current_claims(text,text,text)','work.pending_board(text,text,text,text)','work.hypothesis_list(text,text,text)']::regprocedure[],
 array['work.history(text,text,text)','work.claim_state_at(uuid,timestamp with time zone)']::regprocedure[],
 null,
 jsonb_build_object(
  'items','interpretation {"domain":"work","summary":"...","items":[{"key":"symptom","kind":"OBSERVATION|HYPOTHESIS|ACTION","category":"plumbing","action":"report_symptom","summary":"...","site":"...","unit":"...","equipment":"optional","pending":["measure_outlet_temperature"]}]}: 1..20 items, applied all or none.',
  'rules',jsonb_build_array(
    'Never invent a site, unit or equipment. If the scope is ambiguous, name the alias (the server asks) or use v1 {"facts":{...,"scope_status":"AMBIGUOUS","scope_candidates":[...]}} without pending.',
    'A HYPOTHESIS is never a fact: current_claims/history exclude it. Move it later with "hypothesis_updates":[{"hypothesis_claim_id","status":"FAVORED|DISCARDED|CONFIRMED|OPEN","rationale","evidence_claims":[...],"evidence_items":[...]}]; any status but OPEN needs OBSERVATION/ACTION evidence on the same site.',
    'A pending is a string (VERIFY) or {"key","type":"DECISION","options":[2..10],"decider","reason"} or {"key","type":"RESOURCE","resource","reason"}.',
    'Close with "resolved_pending_ids":["<id>"] from a DIFFERENT event naming the same site/unit/equipment (facts, an item or the job). A DECISION also needs "decision_outcomes":[{"pending_id","chosen","decided_by"}].'))),
('work.jobs','work',40,
 'Tickets/jobs: internal state, client platform status, job timeline.',
 'work.count_jobs()',
 array['work.job_list(text,text,text)','work.find_job(text,text)']::regprocedure[],
 array['work.job_timeline(uuid)']::regprocedure[],
 'work.about(uuid)',
 jsonb_build_object(
  'rule','A ticket is a job keyed by (system, ref): every screenshot of the same ticket names the same job. Jobs without a ticket use system "internal" and a stable ref you choose.',
  'envelope','Add "job": {"system":"buildium","ref":"<ticket #>","title":"...","site":"...","unit":"...","state":{"state":"OPEN|SCHEDULED|IN_PROGRESS|WAITING|DONE|CANCELLED","reason":"required for WAITING"},"external_status":{"status":"New","changed_by":"...","assigned_to":"...","observed_at":"<timestamp>"}} next to (or instead of) items.',
  'separation','external_status records what the client''s platform shows; it never changes the internal state. The same ref with another unit is an INCIDENT, never a merge.')),
('work.visits','work',50,
 'Visits: admission, overlaps (45 min buffer), calendar copy.',
 'work.count_visits()',
 array['work.visit_list(text,timestamp with time zone,timestamp with time zone)','work.calendar_queue(integer)']::regprocedure[],
 '{}',
 null,
 jsonb_build_object(
  'envelope','Add "visit": {"key":"<stable per job>","state":"PROPOSED|AWAITING_TENANT|CONFIRMED|DONE|CANCELLED","start":"<timestamp>","end":"<timestamp>","availability":"tenant words","reason":"...","deferred":false,"travel_buffer_minutes":45} next to its "job".',
  'rules',jsonb_build_array(
    'Vague availability ("tomorrow any time") is AWAITING_TENANT with availability; never invent a time.',
    'CONFIRMED needs start and end: without an end the server asks the owner (NEEDS_DATA). Never assume a duration.',
    'Confirmed visits closer than the travel buffer are a CONFLICT; an overlap with a tentative visit is a USER_DECISION. Both are questions in confirmation_inbox and hold that revision until a later one answers.',
    'Set accept_tentative_overlap only after the owner said to keep both visits.',
    'Calendar: read calendar_queue, create/update (prior_calendar_event_id) or delete the event, then work.record_calendar_receipt(task_id, DONE|FAILED, calendar_event_id, calendar_id, error, agent).'))),
('work.hours','work',60,
 'Arrival/departure and hours on site by visit, job, company.',
 'work.count_hours()',
 array['work.time_mark_inbox(integer)','work.job_hours(uuid)','work.company_hours(timestamp with time zone,timestamp with time zone)']::regprocedure[],
 '{}',
 null,
 jsonb_build_object(
  'envelope','Add "time_marks": [{"visit_key":"v1","kind":"ARRIVAL|DEPARTURE","at":"<timestamp>","origin":"STATED|INFERRED|MESSAGE_TIME","basis":"why (required unless STATED)"}] next to the "job" (and its "visit" if new).',
  'rules',jsonb_build_array(
    'STATED only when the owner said the time. A message timestamp is MESSAGE_TIME; anything deduced is INFERRED.',
    'Only STATED and owner-confirmed marks count. Ask the time_mark_inbox question, capture the verbatim answer as owner_confirmation with raw_payload {"synthetic":true,"owner_confirmation":{"time_mark_id":"<id>","answer":"YES|NO|UNSURE"}}, then work.decide_time_mark(time_mark_id, event_id). Another time from the owner is a new STATED mark.',
    'Hours are time on site (arrival to departure), travel excluded, no rounding. Never type hours in. Per visit: select * from work.visit_hours where job_id = <job>.')));

-- R1. Bounded: one short entry per area; counts only; pointers by name
-- (exact signatures and rules are R2).
create function foundation.index() returns jsonb
language plpgsql stable security invoker set search_path=''
as $body$
declare v_areas jsonb:='[]'::jsonb; c foundation.capability%rowtype; v_n jsonb;
begin
  for c in select * from foundation.capability order by sort_order,area
  loop
    v_n:=null;
    if c.sensitivity='NORMAL' and c.counter is not null then
      execute format('select %s()',c.counter::oid::regproc) into v_n;
    end if;
    v_areas:=v_areas||jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
      'area',c.area,'for',c.purpose,
      'n',case when c.sensitivity='SENSITIVE' then to_jsonb('on request'::text) else v_n end,
      'v',left(md5(c.contract::text),8),
      'r3',case when c.sensitivity='NORMAL' and cardinality(c.list_fns)>0 then
             (select jsonb_agg(f::oid::regproc::text) from unnest(c.list_fns) f) end,
      'r4',case when c.sensitivity='NORMAL' and cardinality(c.detail_fns)>0 then
             (select jsonb_agg(f::oid::regproc::text) from unnest(c.detail_fns) f) end)));
  end loop;
  return jsonb_build_object(
    'system','Ariel OS Beta 4','protocol','ariel-os','protocol_version',3,'level','R1',
    'owner_language','es',
    'data_policy','SYNTHETIC ONLY until the owner authorizes W6: raw_payload {"synthetic":true}.',
    'how','Stop once you can answer. R2 foundation.contract(area): rules and signatures, only to write. R3 capped lists. R4 exact source or full timeline, only if needed. One entity: foundation.about(id).',
    'areas',v_areas);
end;
$body$;

-- R2: the rules of one area, with exact signatures of its R3/R4 functions.
create function foundation.contract(p_area text) returns jsonb
language plpgsql stable security invoker set search_path=''
as $body$
declare c foundation.capability%rowtype;
begin
  select * into c from foundation.capability where area=p_area;
  if not found then
    raise exception 'Unknown area %; see foundation.index()',p_area using errcode='22023';
  end if;
  return jsonb_build_object('area',c.area,'level','R2','v',left(md5(c.contract::text),8),
    'sensitivity',c.sensitivity,'contract',c.contract,
    'r3',(select coalesce(jsonb_agg(f::text),'[]'::jsonb) from unnest(c.list_fns) f),
    'r4',(select coalesce(jsonb_agg(f::text),'[]'::jsonb) from unnest(c.detail_fns) f));
end;
$body$;

-- R1 for one entity: what each domain holds about it (counts only).
create function foundation.about(p_entity_id uuid) returns jsonb
language plpgsql stable security invoker set search_path=''
as $body$
declare c foundation.capability%rowtype; v jsonb; v_out jsonb:='{}'::jsonb;
begin
  if not exists(select 1 from identity.entity where id=p_entity_id) then
    raise exception 'Unknown entity' using errcode='22023';
  end if;
  for c in select * from foundation.capability where about_fn is not null order by sort_order,area
  loop
    if c.sensitivity='SENSITIVE' then
      v_out:=v_out||jsonb_build_object(c.area,'on request');
    else
      execute format('select %s($1)',c.about_fn::oid::regproc) into v using p_entity_id;
      if v is not null then v_out:=v_out||jsonb_build_object(c.area,v); end if;
    end if;
  end loop;
  return jsonb_build_object('level','R1','entity_id',p_entity_id,'about',v_out);
end;
$body$;

-- R0 points to R1; the old bootstrap name lands on the same light index.
create or replace function public.ariel_os_probe()
returns jsonb
language sql stable security invoker set search_path=''
as $body$
select jsonb_build_object(
  'system','Ariel OS Beta 4',
  'protocol','ariel-os',
  'protocol_version',3,
  'role','persistent-continuity-backend',
  'index','select foundation.index();'
);
$body$;

create or replace function foundation.bootstrap()
returns jsonb
language sql stable security invoker set search_path=''
as $body$ select foundation.index(); $body$;

revoke all on foundation.capability from public,anon,authenticated,service_role;
revoke all on function foundation.count_events() from public,anon,authenticated,service_role;
revoke all on function identity.count_open() from public,anon,authenticated,service_role;
revoke all on function work.count_facts() from public,anon,authenticated,service_role;
revoke all on function work.count_jobs() from public,anon,authenticated,service_role;
revoke all on function work.count_visits() from public,anon,authenticated,service_role;
revoke all on function work.count_hours() from public,anon,authenticated,service_role;
revoke all on function foundation.event_list(text,integer) from public,anon,authenticated,service_role;
revoke all on function foundation.event_source(uuid) from public,anon,authenticated,service_role;
revoke all on function identity.about(uuid) from public,anon,authenticated,service_role;
revoke all on function work.about(uuid) from public,anon,authenticated,service_role;
revoke all on function foundation.index() from public,anon,authenticated,service_role;
revoke all on function foundation.contract(text) from public,anon,authenticated,service_role;
revoke all on function foundation.about(uuid) from public,anon,authenticated,service_role;
revoke all on function public.ariel_os_probe() from public,anon,authenticated,service_role;
revoke all on function foundation.bootstrap() from public,anon,authenticated,service_role;
