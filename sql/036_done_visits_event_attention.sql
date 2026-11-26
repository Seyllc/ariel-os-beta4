-- Canonical clean-build migration 036 / Ariel OS Beta 4.
-- Gate W6-exit, part 1 (owner 2026-11-26 00:39 CST: «¿Puedes encargarte tú de
-- los ajustes para reparar el bug y los 33 eventos en espera, diagnosticarlos
-- y encontrarles una solución?»). Two findings from the real pilot W6:
--
-- 1. A DONE visit blocked its window PLUS the travel buffer, and the
--    exclusion constraint treated it like a reservation. Real history then
--    collided with the next real visit and the event went to INCIDENT:
--    815C (arrived 20 min after leaving Magnolia, buffer 45), the flooring
--    morning at 2632 Rolling Oaks (821B ended 10:09, "booked" to 10:54) and
--    218 Teasley (a stale CONFIRMED 5-7 PM window, buffer 45).
--    Fix: work.visit_booking.firm. Only CONFIRMED visits are firm: they keep
--    window + buffer and the exclusion constraint. A DONE visit stays in the
--    projection with its exact window (no buffer) and is not firm: what
--    happened is never refused. Admission of a new CONFIRMED visit still sees
--    DONE windows as conflicts, because they are real occupied time.
--
-- 2. WAITING_INTERPRETATION mixed two things. 25 of the 33 real events
--    waiting on 2026-11-26 were the evidence of Office, Finance, Identity and
--    owner-rule writes, which take source_event_id directly and never pass
--    through a Work interpretation; 8 were context already covered by later
--    events. Nothing was lost, but nothing told an agent which events really
--    need attention.
--    Fix, without touching technical states (they stay what the dispatcher
--    wrote): foundation.event_uses(event) lists every row that cites an event
--    as its source; foundation.event_note records an agent's closing note
--    (CONTEXT_ONLY) or an incident reopening (REOPENED), append-only;
--    foundation.event_attention(hours) is what actually needs someone:
--    incidents, open confirmations, and waiting events older than N hours
--    that nothing uses and nobody closed.
--
-- 3. An INCIDENT could not be retried on the same event (HANDOFF open
--    question). foundation.reopen_incident(event, reason, by) puts it back in
--    WAITING_INTERPRETATION, keeps the reason and the old incident_reason in
--    event_note, and runs the dispatcher on the latest revision.
--
-- work.overdue_visits(hours): CONFIRMED visits whose window ended more than N
-- hours ago and were never marked DONE or CANCELLED (218 Teasley's diagnostic).

-- 1. Visits ---------------------------------------------------------------
alter table work.visit_booking add column firm boolean not null default true;
alter table work.visit_booking drop constraint visit_booking_no_overlap;
-- Backfill before the new constraint: DONE visits keep their exact window.
update work.visit_booking b
   set firm=false, slot=tstzrange(c.window_start,c.window_end)
  from work.visit_current c
 where c.visit_id=b.visit_id and c.state='DONE';
alter table work.visit_booking add constraint visit_booking_no_overlap
  exclude using gist (slot with &&) where (firm);
comment on table work.visit_booking is
  'Projection of occupied time. firm=true: CONFIRMED, window + travel buffer, no overlap allowed. firm=false: DONE, exact window, history is never refused.';

create or replace function work.apply_visit(p_event_id uuid, p_interpretation_id uuid, p_job_id uuid, p_visit jsonb, p_outcome text)
 returns uuid
 language plpgsql
 set search_path to ''
as $function$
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

  -- 036: only a CONFIRMED visit reserves time (window + buffer, firm). A DONE
  -- visit is history: exact window, not firm, never refused.
  if v_state='CONFIRMED' and v_end is not null then
    insert into work.visit_booking(visit_id,slot,firm)
    values (v_visit_id,tstzrange(v_start,v_end+make_interval(mins=>v_buf)),true)
    on conflict (visit_id) do update set slot=excluded.slot, firm=true;
  elsif v_state='DONE' and v_start is not null and v_end is not null then
    insert into work.visit_booking(visit_id,slot,firm)
    values (v_visit_id,tstzrange(v_start,v_end),false)
    on conflict (visit_id) do update set slot=excluded.slot, firm=false;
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
$function$;

-- CONFIRMED visits that ended long ago without DONE or CANCELLED.
create function work.overdue_visits(p_hours integer default 12)
returns table(visit_id uuid, job_title text, job_ref text, visit_key text,
              window_start timestamptz, window_end timestamptz, question text)
language sql stable security invoker set search_path='' as $body$
  select c.visit_id,c.job_title,c.job_ref,c.visit_key,c.window_start,c.window_end,
         format('La visita %s / %s (%s–%s) sigue CONFIRMED: ¿se hizo (DONE con horas reales), se canceló o se movió?',
           c.job_title,c.visit_key,
           to_char(c.window_start at time zone 'America/Chicago','YYYY-MM-DD HH24:MI'),
           to_char(c.window_end at time zone 'America/Chicago','HH24:MI'))
    from work.visit_current c
   where c.state='CONFIRMED' and c.window_end is not null
     and c.window_end < clock_timestamp()-make_interval(hours=>greatest(coalesce(p_hours,12),0))
   order by c.window_end
$body$;

-- 2. Event attention --------------------------------------------------------
create table foundation.event_note (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references foundation.event(id),
  kind text not null check (kind in ('CONTEXT_ONLY','REOPENED')),
  note text not null check (length(btrim(note)) between 3 and 1000),
  noted_by text not null check (length(btrim(noted_by)) between 1 and 200),
  detail jsonb not null default '{}'::jsonb,
  recorded_at timestamptz not null default clock_timestamp()
);
create index event_note_event on foundation.event_note(event_id,recorded_at);
create trigger event_note_immutable before update or delete on foundation.event_note
  for each row execute function foundation.deny_canonical_mutation();
create trigger event_note_no_truncate before truncate on foundation.event_note
  for each statement execute function foundation.deny_canonical_mutation();

-- Every table outside the event queue that cites an event as its source.
-- Built at call time from the catalog, so new domains are covered without
-- touching this function.
create function foundation.event_uses(p_event_id uuid default null)
returns table(event_id uuid, used_in text, n bigint)
language plpgsql stable security invoker set search_path='' as $body$
declare v_sql text;
begin
  select string_agg(format(
           'select %I as event_id, %L::text as used_in from %I.%I where %I is not null',
           c.column_name, c.table_schema||'.'||c.table_name, c.table_schema, c.table_name, c.column_name),
         ' union all ')
    into v_sql
    from information_schema.columns c
    join pg_class k on k.relname=c.table_name
    join pg_namespace n on n.oid=k.relnamespace and n.nspname=c.table_schema
   where c.column_name in ('source_event_id','opened_by_event_id','evidence_event_id')
     and c.data_type='uuid' and k.relkind='r'
     and c.table_schema in ('foundation','identity','work','office','finance');
  if v_sql is null then return; end if;
  return query execute
    'select u.event_id, u.used_in, count(*) from ('||v_sql||') u
      where $1 is null or u.event_id=$1 group by 1,2 order by 1,2' using p_event_id;
end;
$body$;

-- What really needs someone. Technical states are not rewritten.
create function foundation.event_attention(p_hours integer default 24, p_include_synthetic boolean default false)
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
           when p.technical_state='WAITING_IDENTITY' then 'Scope not registered'
           else 'Not interpreted, not used as a source, not closed'
         end,
         left(e.raw_text,160)
    from foundation.event_processing p
    join foundation.event e on e.id=p.event_id
    left join closed cl on cl.event_id=e.id
   where foundation.event_admitted(e.raw_payload)
     and (p_include_synthetic or not (e.raw_payload ? 'synthetic'))
     and (
       p.technical_state='INCIDENT'
       or (p.technical_state in ('AWAITING_CONFIRMATION','WAITING_IDENTITY')
           and p.updated_at < clock_timestamp()-make_interval(hours=>greatest(coalesce(p_hours,24),0)))
       or (p.technical_state='WAITING_INTERPRETATION'
           and p.updated_at < clock_timestamp()-make_interval(hours=>greatest(coalesce(p_hours,24),0))
           and e.id not in (select event_id from used)
           and (cl.kind is distinct from 'CONTEXT_ONLY' or cl.recorded_at < p.updated_at)))
   order by p.updated_at
$body$;

-- An agent closes an event that only carried context.
create function foundation.close_as_context(p_event_id uuid, p_note text, p_noted_by text)
returns text
language plpgsql security invoker set search_path='' as $body$
declare v_state text;
begin
  select technical_state into v_state from foundation.event_processing where event_id=p_event_id;
  if v_state is null then raise exception 'Unknown event' using errcode='22023'; end if;
  if v_state<>'WAITING_INTERPRETATION' then
    raise exception 'Only a WAITING_INTERPRETATION event can be closed as context (state %)',v_state
      using errcode='22023';
  end if;
  if exists(select 1 from foundation.event_note where event_id=p_event_id and kind='CONTEXT_ONLY'
             and note=btrim(p_note)) then
    return 'DUPLICATE';
  end if;
  insert into foundation.event_note(event_id,kind,note,noted_by)
  values (p_event_id,'CONTEXT_ONLY',btrim(p_note),btrim(p_noted_by));
  return 'CLOSED';
end;
$body$;

-- 3. Reopen an incident ------------------------------------------------------
create function foundation.reopen_incident(p_event_id uuid, p_reason text, p_noted_by text)
returns text
language plpgsql security invoker set search_path='' as $body$
declare v_p foundation.event_processing%rowtype; v_result text;
begin
  select * into v_p from foundation.event_processing where event_id=p_event_id for update;
  if not found then raise exception 'Unknown event' using errcode='22023'; end if;
  if v_p.technical_state<>'INCIDENT' then
    raise exception 'Only an INCIDENT can be reopened (state %)',v_p.technical_state using errcode='22023';
  end if;
  if not exists(select 1 from foundation.interpretation where event_id=p_event_id) then
    raise exception 'An incident without an interpretation cannot be retried' using errcode='22023';
  end if;
  insert into foundation.event_note(event_id,kind,note,noted_by,detail)
  values (p_event_id,'REOPENED',btrim(p_reason),btrim(p_noted_by),
          jsonb_build_object('previous_incident',v_p.incident_reason,'attempts',v_p.attempts));
  update foundation.event_processing
     set technical_state='WAITING_INTERPRETATION', lease_until=null, incident_reason=null
   where event_id=p_event_id;
  -- Same path as a new revision: the dispatcher runs on the latest one.
  begin
    v_result:=foundation.process_event(p_event_id);
  exception when others then
    update foundation.event_processing
       set technical_state='INCIDENT', lease_until=null,
           incident_reason=jsonb_build_object('sqlstate',sqlstate,'message',left(sqlerrm,500))
     where event_id=p_event_id;
    v_result:='INCIDENT';
  end;
  return coalesce((select technical_state from foundation.event_processing where event_id=p_event_id),v_result);
end;
$body$;

-- 4. Contract: agents read this before acting on events.
update foundation.capability
   set contract=jsonb_set(jsonb_set(jsonb_set(contract,
     '{technical_states,WAITING_INTERPRETATION}',
     to_jsonb('No Work interpretation. Other domains may use it directly (foundation.event_uses). Interpret it or foundation.close_as_context(event, note, agent).'::text)),
     '{technical_states,INCIDENT}',
     to_jsonb('Technical failure (event_source.incident_reason); never REJECTED. Fix the cause, then foundation.reopen_incident(event, reason, agent).'::text)),
     '{attention}',
     to_jsonb('foundation.event_attention(24), work.overdue_visits(12)'::text))
 where area='foundation.events';

revoke all on foundation.event_note from public,anon,authenticated,service_role;
revoke all on function foundation.event_uses(uuid), foundation.event_attention(integer,boolean),
  foundation.close_as_context(uuid,text,text), foundation.reopen_incident(uuid,text,text),
  work.overdue_visits(integer)
  from public,anon,authenticated,service_role;
