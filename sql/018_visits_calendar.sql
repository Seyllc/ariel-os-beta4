-- Canonical clean-build migration 018 / Ariel OS Beta 4.
-- Synthetic acceptance only until owner authorizes real data.
-- W4 (docs/beta4/WORK_V1.md): visits, deterministic admission, no
-- overlapping confirmed visits, and an outbox for the calendar copy.
--
-- Contract (interpretation, domain work; requires `job` in the same revision):
--   visit = {
--     key        ^[a-z0-9][a-z0-9_-]{0,39}$, unique within the job
--     state      PROPOSED | AWAITING_TENANT | CONFIRMED | DONE | CANCELLED
--     start, end optional timestamps (end requires start; end > start; <= 24 h)
--     availability optional 1..300 (the tenant's words: "tomorrow any time")
--     reason     optional 1..500; required for CANCELLED and for deferred
--     deferred   optional boolean: the tenant postponed (state AWAITING_TENANT)
--     travel_buffer_minutes optional 0..240 (default 45, owner 2026-11-21)
--     accept_tentative_overlap optional boolean, only after the owner says so
--   }
-- Admission is closed and decided by the database, never by a model:
--   NEEDS_DATA     CONFIRMED without an end time (owner 2026-11-21: always ask)
--   CONFLICT       a CONFIRMED visit within the travel buffer of another
--                  confirmed (or done) visit
--   USER_DECISION  an overlap where one side is still tentative
--   DEFER          the tenant postponed; recorded, nothing to ask
--   DIRECT         everything else
-- NEEDS_DATA, CONFLICT and USER_DECISION open a SERVER question in
-- foundation.confirmation_inbox() and hold the whole revision (nothing is
-- applied) until a later revision answers it. Ariel OS is the authority:
-- Google Calendar is a copy fed by work.calendar_queue() and receipts.

create function work.default_travel_buffer_minutes()
returns integer language sql immutable set search_path='' as $body$ select 45 $body$;

create table work.visit (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references work.job(id),
  visit_key text not null check (visit_key ~ '^[a-z0-9][a-z0-9_-]{0,39}$'),
  opened_by_event_id uuid not null references foundation.event(id),
  opened_by_interpretation_id uuid not null references foundation.interpretation(id),
  recorded_at timestamptz not null default clock_timestamp(),
  constraint visit_job_key_unique unique (job_id,visit_key)
);
create trigger visit_immutable before update or delete on work.visit
  for each row execute function foundation.deny_canonical_mutation();
create trigger visit_no_truncate before truncate on work.visit
  for each statement execute function foundation.deny_canonical_mutation();

create table work.visit_state (
  id uuid primary key default gen_random_uuid(),
  visit_id uuid not null references work.visit(id),
  state text not null check (state in ('PROPOSED','AWAITING_TENANT','CONFIRMED','DONE','CANCELLED')),
  window_start timestamptz,
  window_end timestamptz,
  availability text check (availability is null or length(btrim(availability)) between 1 and 300),
  reason text check (reason is null or length(btrim(reason)) between 1 and 500),
  travel_buffer_minutes integer not null check (travel_buffer_minutes between 0 and 240),
  admission text not null check (admission in ('DIRECT','DEFER')),
  source_event_id uuid not null references foundation.event(id),
  source_interpretation_id uuid not null references foundation.interpretation(id),
  recorded_at timestamptz not null default clock_timestamp(),
  check (window_end is null or (window_start is not null and window_end>window_start)),
  check (state<>'CONFIRMED' or window_end is not null),
  check (state<>'CANCELLED' or reason is not null),
  constraint visit_state_once_per_revision unique (visit_id,source_interpretation_id)
);
create index visit_state_latest on work.visit_state(visit_id,recorded_at desc,id desc);
create trigger visit_state_immutable before update or delete on work.visit_state
  for each row execute function foundation.deny_canonical_mutation();
create trigger visit_state_no_truncate before truncate on work.visit_state
  for each statement execute function foundation.deny_canonical_mutation();

-- Projection: time blocked by CONFIRMED/DONE visits, window plus travel
-- buffer. Rebuildable from work.visit_state; the exclusion constraint is the
-- last line of defence behind the deterministic admission check.
create table work.visit_booking (
  visit_id uuid primary key references work.visit(id),
  slot tstzrange not null,
  constraint visit_booking_no_overlap exclude using gist (slot with &&)
);

-- Every admission decision, including DIRECT, with what it was based on.
create table work.visit_admission (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references foundation.event(id),
  interpretation_id uuid not null unique references foundation.interpretation(id),
  job_system text not null,
  job_ref text not null,
  visit_key text not null,
  requested_state text not null,
  outcome text not null check (outcome in ('DIRECT','USER_DECISION','NEEDS_DATA','CONFLICT','DEFER')),
  detail jsonb not null default '{}'::jsonb,
  confirmation_id uuid references foundation.confirmation(id),
  recorded_at timestamptz not null default clock_timestamp(),
  check ((outcome in ('USER_DECISION','NEEDS_DATA','CONFLICT'))=(confirmation_id is not null))
);
create trigger visit_admission_immutable before update or delete on work.visit_admission
  for each row execute function foundation.deny_canonical_mutation();
create trigger visit_admission_no_truncate before truncate on work.visit_admission
  for each statement execute function foundation.deny_canonical_mutation();

-- Calendar outbox: one task per visit revision that changes the copy.
create table work.calendar_task (
  id uuid primary key default gen_random_uuid(),
  visit_id uuid not null references work.visit(id),
  visit_state_id uuid not null unique references work.visit_state(id),
  action text not null check (action in ('UPSERT','DELETE')),
  payload jsonb not null,
  created_at timestamptz not null default clock_timestamp()
);
create index calendar_task_latest on work.calendar_task(visit_id,created_at desc,id desc);
create trigger calendar_task_immutable before update or delete on work.calendar_task
  for each row execute function foundation.deny_canonical_mutation();
create trigger calendar_task_no_truncate before truncate on work.calendar_task
  for each statement execute function foundation.deny_canonical_mutation();

create table work.calendar_receipt (
  id uuid primary key default gen_random_uuid(),
  task_id uuid not null references work.calendar_task(id),
  status text not null check (status in ('DONE','FAILED')),
  calendar_event_id text check (calendar_event_id is null or length(btrim(calendar_event_id)) between 1 and 300),
  calendar_id text check (calendar_id is null or length(btrim(calendar_id)) between 1 and 300),
  error text check (error is null or length(btrim(error)) between 1 and 500),
  reported_agent text not null check (length(btrim(reported_agent)) between 1 and 120),
  recorded_at timestamptz not null default clock_timestamp(),
  check (status<>'FAILED' or error is not null)
);
create unique index calendar_receipt_done_once on work.calendar_receipt(task_id) where status='DONE';
create trigger calendar_receipt_immutable before update or delete on work.calendar_receipt
  for each row execute function foundation.deny_canonical_mutation();
create trigger calendar_receipt_no_truncate before truncate on work.calendar_receipt
  for each statement execute function foundation.deny_canonical_mutation();

create view work.visit_current as
select v.id as visit_id,v.visit_key,j.id as job_id,j.system as job_system,j.ref as job_ref,
       j.title as job_title,s.label as site,u.label as unit,
       st.state,st.window_start,st.window_end,st.availability,st.reason,
       st.travel_buffer_minutes,st.admission,st.recorded_at as state_at,
       v.recorded_at as opened_at,
       (select r.calendar_event_id from work.calendar_receipt r
          join work.calendar_task t on t.id=r.task_id
         where t.visit_id=v.id and r.status='DONE' and r.calendar_event_id is not null
         order by r.recorded_at desc,r.id desc limit 1) as calendar_event_id,
       exists(select 1 from work.calendar_task t
               where t.visit_id=v.id
                 and t.id=(select t2.id from work.calendar_task t2 where t2.visit_id=v.id
                            order by t2.created_at desc,t2.id desc limit 1)
                 and not exists(select 1 from work.calendar_receipt r
                                 where r.task_id=t.id and r.status='DONE')) as calendar_pending
  from work.visit v
  join work.job j on j.id=v.job_id
  join identity.entity s on s.id=j.site_id
  join identity.entity u on u.id=j.unit_id
  join lateral (
    select x.* from work.visit_state x where x.visit_id=v.id
     order by x.recorded_at desc,x.id desc limit 1) st on true;

-- Rejects a malformed visit envelope at submission, before anything is stored.
create function foundation.validate_visit()
returns trigger
language plpgsql security invoker set search_path=''
as $body$
declare v jsonb; v_start timestamptz; v_end timestamptz; v_cur text;
begin
  if not (new.interpretation ? 'visit') then return new; end if;
  v:=new.interpretation->'visit';
  if new.interpretation->>'domain' is distinct from 'work'
     or jsonb_typeof(new.interpretation->'job') is distinct from 'object'
     or new.interpretation ?| array['facts','claim_review']
     or jsonb_typeof(v) is distinct from 'object'
     or jsonb_typeof(v->'key') is distinct from 'string'
     or (v->>'key') !~ '^[a-z0-9][a-z0-9_-]{0,39}$'
     or coalesce(v->>'state','') not in ('PROPOSED','AWAITING_TENANT','CONFIRMED','DONE','CANCELLED')
     or (v ? 'availability' and (jsonb_typeof(v->'availability') is distinct from 'string'
          or length(btrim(v->>'availability')) not between 1 and 300))
     or (v ? 'reason' and (jsonb_typeof(v->'reason') is distinct from 'string'
          or length(btrim(v->>'reason')) not between 1 and 500))
     or (v ? 'deferred' and jsonb_typeof(v->'deferred') is distinct from 'boolean')
     or (v ? 'accept_tentative_overlap' and jsonb_typeof(v->'accept_tentative_overlap') is distinct from 'boolean')
     or (v ? 'travel_buffer_minutes' and (jsonb_typeof(v->'travel_buffer_minutes') is distinct from 'number'
          or (v->>'travel_buffer_minutes')!~'^[0-9]{1,3}$'
          or (v->>'travel_buffer_minutes')::int>240))
     or (v->>'state'='CANCELLED' and not v ? 'reason')
     or (coalesce((v->>'deferred')::boolean,false) and (v->>'state'<>'AWAITING_TENANT' or not v ? 'reason'))
     or (v->>'state'='CONFIRMED' and not v ? 'start') then
    raise exception 'Invalid visit (job, key, state, availability, reason, deferred, buffer; CONFIRMED needs start; CANCELLED/deferred need reason)'
      using errcode='22023';
  end if;
  begin
    v_start:=(v->>'start')::timestamptz;
    v_end:=(v->>'end')::timestamptz;
  exception when others then
    raise exception 'visit start/end must be timestamps' using errcode='22023';
  end;
  if (v ? 'start' and v_start is null) or (v ? 'end' and v_end is null)
     or (v_end is not null and (v_start is null or v_end<=v_start or v_end-v_start>interval '24 hours')) then
    raise exception 'visit end requires start, after it and within 24 h' using errcode='22023';
  end if;
  select c.state into v_cur from work.visit_current c
   where c.job_system=new.interpretation #>> '{job,system}'
     and c.job_ref=btrim(new.interpretation #>> '{job,ref}')
     and c.visit_key=v->>'key';
  if v_cur in ('DONE','CANCELLED') then
    raise exception 'Visit % is closed (%); create another visit key',v->>'key',v_cur
      using errcode='22023';
  end if;
  return new;
end;
$body$;

create trigger interpretation_validate_visit
  before insert on foundation.interpretation
  for each row execute function foundation.validate_visit();

-- Deterministic admission. Records the decision; for NEEDS_DATA, CONFLICT and
-- USER_DECISION it also opens the SERVER question (superseding an older one).
create function work.admit_visit(
  p_event_id uuid, p_interpretation_id uuid, p_job jsonb, p_visit jsonb
) returns text
language plpgsql security invoker set search_path=''
as $body$
declare
  v_job_id uuid; v_visit_id uuid;
  v_state text:=p_visit->>'state';
  v_start timestamptz:=(p_visit->>'start')::timestamptz;
  v_end timestamptz:=(p_visit->>'end')::timestamptz;
  v_buf integer;
  v_slot tstzrange;
  v_outcome text:='DIRECT';
  v_label text; v_question text; v_cand jsonb; v_detail jsonb:='{}'::jsonb;
  v_hard jsonb; v_soft jsonb; v_conf uuid;
begin
  perform pg_advisory_xact_lock(hashtextextended('work.visit_schedule',0));
  select j.id into v_job_id from work.job j
   where j.system=p_job->>'system' and j.ref=btrim(p_job->>'ref');
  if v_job_id is not null then
    select v.id into v_visit_id from work.visit v
     where v.job_id=v_job_id and v.visit_key=p_visit->>'key';
  end if;
  select coalesce((p_visit->>'travel_buffer_minutes')::int,c.travel_buffer_minutes,
                  work.default_travel_buffer_minutes())
    into v_buf from (select 1) d
    left join work.visit_current c on c.visit_id=v_visit_id;
  v_label:=coalesce(nullif(btrim(p_job->>'title'),''),
                    (select title from work.job where id=v_job_id),
                    (p_job->>'system')||' '||btrim(p_job->>'ref'))||' / '||(p_visit->>'key');

  if v_state='CONFIRMED' and v_end is null then
    v_outcome:='NEEDS_DATA';
    v_question:=format('Visita %s: empieza %s. ¿A qué hora termina?',v_label,
      to_char(v_start at time zone 'America/Chicago','YYYY-MM-DD HH24:MI'));
    v_cand:='["1 h","2 h","4 h","Otra hora de fin"]'::jsonb;
  elsif coalesce((p_visit->>'deferred')::boolean,false) then
    v_outcome:='DEFER';
  elsif v_start is not null and v_end is not null
        and v_state in ('PROPOSED','AWAITING_TENANT','CONFIRMED') then
    v_slot:=tstzrange(v_start,v_end+make_interval(mins=>v_buf));
    -- Time already blocked by confirmed or done visits.
    select jsonb_agg(jsonb_build_object('visit_id',c.visit_id,'job',c.job_title,'visit_key',c.visit_key,
             'state',c.state,'start',c.window_start,'end',c.window_end) order by c.window_start)
      into v_hard
      from work.visit_booking b join work.visit_current c on c.visit_id=b.visit_id
     where b.slot && v_slot and b.visit_id is distinct from v_visit_id;
    -- Tentative visits with a window.
    select jsonb_agg(jsonb_build_object('visit_id',c.visit_id,'job',c.job_title,'visit_key',c.visit_key,
             'state',c.state,'start',c.window_start,'end',c.window_end) order by c.window_start)
      into v_soft
      from work.visit_current c
     where c.state in ('PROPOSED','AWAITING_TENANT')
       and c.window_start is not null and c.window_end is not null
       and c.visit_id is distinct from v_visit_id
       and tstzrange(c.window_start,c.window_end+make_interval(mins=>c.travel_buffer_minutes)) && v_slot;
    if v_state='CONFIRMED' and v_hard is not null then
      v_outcome:='CONFLICT';
      v_detail:=jsonb_build_object('conflicts',v_hard,'travel_buffer_minutes',v_buf);
      v_question:=left(format('Visita %s (%s–%s) choca con %s visita(s) confirmada(s), contando %s min de traslado. ¿Cuál se mueve?',
        v_label,to_char(v_start at time zone 'America/Chicago','YYYY-MM-DD HH24:MI'),
        to_char(v_end at time zone 'America/Chicago','HH24:MI'),jsonb_array_length(v_hard),v_buf),500);
      select jsonb_build_array('Mover esta visita ('||v_label||')')
             ||coalesce(jsonb_agg(to_jsonb('Mover '||(x.value->>'job')||' / '||(x.value->>'visit_key'))),'[]'::jsonb)
        into v_cand
        from (select value from jsonb_array_elements(v_hard) limit 9) x;
    elsif (v_hard is not null or v_soft is not null)
          and not coalesce((p_visit->>'accept_tentative_overlap')::boolean,false) then
      v_outcome:='USER_DECISION';
      v_detail:=jsonb_build_object('confirmed',coalesce(v_hard,'[]'::jsonb),
                                   'tentative',coalesce(v_soft,'[]'::jsonb),'travel_buffer_minutes',v_buf);
      v_question:=left(format('Visita %s (%s–%s) se cruza con una visita tentativa o por confirmar. ¿Mantener ambas, mover esta o cancelar la otra?',
        v_label,to_char(v_start at time zone 'America/Chicago','YYYY-MM-DD HH24:MI'),
        to_char(v_end at time zone 'America/Chicago','HH24:MI')),500);
      v_cand:='["Mantener ambas","Mover esta visita","Cancelar la otra"]'::jsonb;
    end if;
  end if;

  if v_outcome in ('NEEDS_DATA','CONFLICT','USER_DECISION') then
    update foundation.confirmation
       set status='SUPERSEDED',closed_by_interpretation_id=p_interpretation_id,
           closed_at=clock_timestamp()
     where event_id=p_event_id and status='OPEN'
       and opened_by_interpretation_id<>p_interpretation_id;
    insert into foundation.confirmation(event_id,opened_by_interpretation_id,question,candidates,detected_by)
    values (p_event_id,p_interpretation_id,'['||v_outcome||'] '||left(v_question,480),v_cand,'SERVER')
    on conflict (opened_by_interpretation_id) do nothing
    returning id into v_conf;
    if v_conf is null then
      select id into v_conf from foundation.confirmation
       where opened_by_interpretation_id=p_interpretation_id;
    end if;
  end if;
  insert into work.visit_admission(event_id,interpretation_id,job_system,job_ref,visit_key,
                                   requested_state,outcome,detail,confirmation_id)
  values (p_event_id,p_interpretation_id,p_job->>'system',btrim(p_job->>'ref'),p_visit->>'key',
          v_state,v_outcome,v_detail,v_conf)
  on conflict (interpretation_id) do nothing;
  return v_outcome;
end;
$body$;

-- Applies an admitted visit revision: state, booking projection, calendar task.
create function work.apply_visit(
  p_event_id uuid, p_interpretation_id uuid, p_job_id uuid, p_visit jsonb, p_outcome text
) returns uuid
language plpgsql security invoker set search_path=''
as $body$
declare
  v_visit_id uuid; v_prev work.visit_current%rowtype; v_state_id uuid;
  v_state text:=case when coalesce((p_visit->>'deferred')::boolean,false)
                     then 'AWAITING_TENANT' else p_visit->>'state' end;
  v_start timestamptz:=(p_visit->>'start')::timestamptz;
  v_end timestamptz:=(p_visit->>'end')::timestamptz;
  v_buf integer; v_last work.calendar_task%rowtype; v_job work.job%rowtype;
begin
  if p_outcome not in ('DIRECT','DEFER') then
    raise exception 'Only an admitted visit can be applied' using errcode='22023';
  end if;
  if not exists(select 1 from foundation.interpretation i
                 where i.id=p_interpretation_id and i.event_id=p_event_id
                   and i.interpretation->'visit'=p_visit) then
    raise exception 'Visit must belong to the revision being applied' using errcode='22023';
  end if;
  select * into v_job from work.job where id=p_job_id;
  insert into work.visit(job_id,visit_key,opened_by_event_id,opened_by_interpretation_id)
  values (p_job_id,p_visit->>'key',p_event_id,p_interpretation_id)
  on conflict (job_id,visit_key) do nothing;
  select id into v_visit_id from work.visit where job_id=p_job_id and visit_key=p_visit->>'key';
  select * into v_prev from work.visit_current where visit_id=v_visit_id;
  -- DONE without times keeps the agreed window.
  if v_state='DONE' and v_start is null then
    v_start:=v_prev.window_start; v_end:=v_prev.window_end;
  end if;
  v_buf:=coalesce((p_visit->>'travel_buffer_minutes')::int,v_prev.travel_buffer_minutes,
                  work.default_travel_buffer_minutes());
  insert into work.visit_state(visit_id,state,window_start,window_end,availability,reason,
                               travel_buffer_minutes,admission,source_event_id,source_interpretation_id)
  values (v_visit_id,v_state,v_start,v_end,nullif(btrim(p_visit->>'availability'),''),
          nullif(btrim(p_visit->>'reason'),''),v_buf,p_outcome,p_event_id,p_interpretation_id)
  on conflict (visit_id,source_interpretation_id) do nothing
  returning id into v_state_id;
  if v_state_id is null then return v_visit_id; end if;

  if v_state in ('CONFIRMED','DONE') and v_end is not null then
    insert into work.visit_booking(visit_id,slot)
    values (v_visit_id,tstzrange(v_start,v_end+make_interval(mins=>v_buf)))
    on conflict (visit_id) do update set slot=excluded.slot;
  else
    delete from work.visit_booking where visit_id=v_visit_id;
  end if;

  select * into v_last from work.calendar_task where visit_id=v_visit_id
   order by created_at desc,id desc limit 1;
  if v_state='CONFIRMED'
     and (v_last.id is null or v_last.action='DELETE'
          or (v_last.payload->>'start')::timestamptz is distinct from v_start
          or (v_last.payload->>'end')::timestamptz is distinct from v_end) then
    insert into work.calendar_task(visit_id,visit_state_id,action,payload)
    values (v_visit_id,v_state_id,'UPSERT',jsonb_build_object(
      'title',v_job.title||' — '||(select label from identity.entity where id=v_job.unit_id),
      'start',v_start,'end',v_end,
      'location',(select label from identity.entity where id=v_job.site_id)||', '||
                 (select label from identity.entity where id=v_job.unit_id),
      'description',format('Ariel OS · %s %s · visita %s',v_job.system,v_job.ref,p_visit->>'key'),
      'visit_id',v_visit_id));
  elsif v_state in ('CANCELLED','PROPOSED','AWAITING_TENANT')
        and v_last.id is not null and v_last.action='UPSERT' then
    insert into work.calendar_task(visit_id,visit_state_id,action,payload)
    values (v_visit_id,v_state_id,'DELETE',jsonb_build_object(
      'visit_id',v_visit_id,'reason',coalesce(nullif(btrim(p_visit->>'reason'),''),v_state)));
  end if;
  return v_visit_id;
end;
$body$;

-- Calendar outbox for the agent with the calendar connector: the latest
-- task of each visit that has no DONE receipt yet. prior_calendar_event_id
-- says which calendar event to update or delete (null = create).
create function work.calendar_queue(p_limit integer default 50)
returns table(task_id uuid, visit_id uuid, action text, payload jsonb,
              prior_calendar_event_id text, attempts bigint, last_error text,
              created_at timestamptz)
language plpgsql stable security invoker set search_path=''
as $body$
begin
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception 'Limit must be 1..200' using errcode='22023';
  end if;
  return query
  select t.id,t.visit_id,t.action,t.payload,c.calendar_event_id,
         (select count(*) from work.calendar_receipt r where r.task_id=t.id),
         (select r.error from work.calendar_receipt r where r.task_id=t.id and r.status='FAILED'
           order by r.recorded_at desc,r.id desc limit 1),
         t.created_at
    from work.calendar_task t
    join work.visit_current c on c.visit_id=t.visit_id
   where t.id=(select t2.id from work.calendar_task t2 where t2.visit_id=t.visit_id
                order by t2.created_at desc,t2.id desc limit 1)
     and not exists(select 1 from work.calendar_receipt r where r.task_id=t.id and r.status='DONE')
   order by t.created_at,t.id
   limit p_limit;
end;
$body$;

-- The agent reports what the calendar did. DONE is once per task: the same
-- calendar event again is DUPLICATE, a different one is refused (23505).
create function work.record_calendar_receipt(
  p_task_id uuid, p_status text, p_calendar_event_id text default null,
  p_calendar_id text default null, p_error text default null,
  p_reported_agent text default 'unverified agent'
) returns table(receipt_id uuid, receipt_status text)
language plpgsql security invoker set search_path=''
as $body$
declare v_task work.calendar_task%rowtype; v_done work.calendar_receipt%rowtype; v_id uuid;
begin
  select * into v_task from work.calendar_task where id=p_task_id;
  if not found then
    raise exception 'Unknown calendar task' using errcode='22023';
  end if;
  if p_status not in ('DONE','FAILED')
     or (p_status='FAILED' and nullif(btrim(p_error),'') is null)
     or (p_status='DONE' and v_task.action='UPSERT' and nullif(btrim(p_calendar_event_id),'') is null) then
    raise exception 'Receipt needs DONE (with calendar_event_id for UPSERT) or FAILED with error'
      using errcode='22023';
  end if;
  select * into v_done from work.calendar_receipt where task_id=p_task_id and status='DONE';
  if v_done.id is not null then
    if p_status='DONE' and v_done.calendar_event_id is not distinct from nullif(btrim(p_calendar_event_id),'') then
      return query select v_done.id,'DUPLICATE'::text;
      return;
    end if;
    raise exception 'Calendar task already done with another result' using errcode='23505';
  end if;
  insert into work.calendar_receipt(task_id,status,calendar_event_id,calendar_id,error,reported_agent)
  values (p_task_id,p_status,nullif(btrim(p_calendar_event_id),''),nullif(btrim(p_calendar_id),''),
          nullif(btrim(p_error),''),coalesce(nullif(btrim(p_reported_agent),''),'unverified agent'))
  returning id into v_id;
  return query select v_id,'RECORDED'::text;
end;
$body$;

-- p_state null = active visits (not DONE/CANCELLED); 'ALL' or one state.
create function work.visit_list(
  p_state text default null, p_from timestamptz default null, p_to timestamptz default null
) returns setof work.visit_current
language plpgsql stable security invoker set search_path=''
as $body$
begin
  if p_state is not null and p_state not in
     ('PROPOSED','AWAITING_TENANT','CONFIRMED','DONE','CANCELLED','ALL') then
    raise exception 'Unknown visit state %',p_state using errcode='22023';
  end if;
  return query
  select * from work.visit_current c
   where (case when p_state is null then c.state not in ('DONE','CANCELLED')
               when p_state='ALL' then true else c.state=p_state end)
     and (p_from is null or c.window_end is null or c.window_end>p_from)
     and (p_to is null or c.window_start is null or c.window_start<p_to)
   order by c.window_start nulls last,c.state_at,c.visit_id
   limit 200;
end;
$body$;

-- Processor: visits are admitted before anything applies (017 otherwise unchanged).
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

-- Receipts: a visit revision is APPLIED / VISIT_RECORDED.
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
               or hyp_fx.n > 0 or visit_fx.n > 0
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
 where (p_event_id is null or e.id=p_event_id)
 order by e.recorded_at,e.id,i.revision nulls first
 limit p_limit;
end;
$body$;

-- Job timeline: visits and calendar receipts.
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
  order by 1,2;
end;
$body$;

-- Bootstrap: visits contract, active visits and calendar queue.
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
      'needs_agent',(select count(*) from foundation.event_processing
                      where technical_state in ('QUEUED','WAITING_INTERPRETATION',
                        'WAITING_IDENTITY','AWAITING_CONFIRMATION','INCIDENT'))),
    'lists_note','Lists are capped: open_confirmations and open_proposals 50 oldest first; open_pending and open_jobs 50 newest first; needs_agent 20 newest first; active_visits 30 soonest first; calendar_queue 20 oldest first. Hypotheses are counted only: read them with work.hypothesis_list. Compare with totals.',
    'active_visits',coalesce((
      select jsonb_agg(to_jsonb(v) order by v.window_start nulls last)
        from (select visit_id,visit_key,job_system,job_ref,job_title,site,unit,state,
                     window_start,window_end,availability,reason,calendar_pending
                from work.visit_current
               where state not in ('DONE','CANCELLED')
               order by window_start nulls last,state_at limit 30) v),'[]'::jsonb),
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

revoke all on work.visit, work.visit_state, work.visit_booking, work.visit_admission,
  work.calendar_task, work.calendar_receipt, work.visit_current
  from public,anon,authenticated,service_role;
revoke all on function work.default_travel_buffer_minutes()
  from public,anon,authenticated,service_role;
revoke all on function foundation.validate_visit()
  from public,anon,authenticated,service_role;
revoke all on function work.admit_visit(uuid,uuid,jsonb,jsonb)
  from public,anon,authenticated,service_role;
revoke all on function work.apply_visit(uuid,uuid,uuid,jsonb,text)
  from public,anon,authenticated,service_role;
revoke all on function work.calendar_queue(integer)
  from public,anon,authenticated,service_role;
revoke all on function work.record_calendar_receipt(uuid,text,text,text,text,text)
  from public,anon,authenticated,service_role;
revoke all on function work.visit_list(text,timestamptz,timestamptz)
  from public,anon,authenticated,service_role;
revoke all on function foundation.process_event(uuid)
  from public,anon,authenticated,service_role;
revoke all on function work.operational_receipts(uuid,integer)
  from public,anon,authenticated,service_role;
revoke all on function work.job_timeline(uuid)
  from public,anon,authenticated,service_role;
revoke all on function foundation.bootstrap()
  from public,anon,authenticated,service_role;
