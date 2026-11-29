-- Canonical clean-build migration 046 / Ariel OS Beta 4.
-- Gate W10 (owner 2026-11-28 22:01-22:02 CST): "cuando sean tentativos o que no
-- tengan una hora exacta, dejarlos como un task en ese día en vez de como un
-- evento con una hora determinada" — "Genera el cambio".
--
-- The connected Google Calendar tool cannot create Google Tasks, so a
-- tentative visit becomes an all-day event on its day ("Tentativo ·" title,
-- approximate time in the title). It reserves no time and is not checked for
-- overlaps. When the visit is confirmed with a window, the same event becomes
-- timed; when it is cancelled (or loses its date), the event is deleted.
-- Replaces work.apply_visit whole (036 + the DONE rule of 044, kept as is).
-- Calendar executors: an UPSERT payload with "all_day": true is created or
-- updated as an all-day event on "date"; the contract of work.visits says so.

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
  v_base jsonb; v_payload jsonb; v_title text; v_local timestamp;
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

  -- 046 (W10): the calendar mirrors the visit; the database never reads it.
  --   CONFIRMED            -> timed event (window).
  --   DONE                 -> timed event at the real window, only if the visit
  --                           already had an event (044); history stays out.
  --   PROPOSED / AWAITING_TENANT with a date -> all-day event on that day,
  --                           "Tentativo ·" title, approximate time in the title;
  --                           it reserves no time.
  --   anything else with an event (CANCELLED, or no date) -> DELETE.
  -- An UPSERT is queued only when the event would change; a later UPSERT for
  -- the same visit updates the same event (prior_calendar_event_id).
  select * into v_last from work.calendar_task where visit_id=v_visit_id
   order by created_at desc,id desc limit 1;
  v_base:=jsonb_build_object(
      'location',(select label from identity.entity where id=v_job.site_id)||', '||
                 (select label from identity.entity where id=v_job.unit_id),
      'description',format('Ariel OS · %s %s · visita %s',v_job.system,v_job.ref,p_visit->>'key'),
      'visit_id',v_visit_id);
  v_title:=v_job.title||' — '||(select label from identity.entity where id=v_job.unit_id);
  if v_state='CONFIRMED' and v_end is not null then
    v_payload:=v_base||jsonb_build_object('title',v_title,'start',v_start,'end',v_end);
  elsif v_state='DONE' and v_start is not null and v_end is not null and v_last.action='UPSERT' then
    v_payload:=v_base||jsonb_build_object('title',v_title,'start',v_start,'end',v_end);
  elsif v_state in ('PROPOSED','AWAITING_TENANT') and v_start is not null then
    v_local:=v_start at time zone 'America/Chicago';
    v_payload:=v_base||jsonb_build_object(
      'all_day',true,
      'date',to_char(v_local,'YYYY-MM-DD'),
      'title','Tentativo · '||v_title||
              case when v_local::time<>'00:00' then ' (~'||to_char(v_local,'FMHH24:MI')||')' else '' end,
      'start',v_start,'end',null);
  end if;
  if v_payload is not null then
    if v_last.id is null or v_last.action='DELETE' or v_last.payload is distinct from v_payload then
      insert into work.calendar_task(visit_id,visit_state_id,action,payload)
      values (v_visit_id,v_state_id,'UPSERT',v_payload);
    end if;
  elsif v_state<>'DONE' and v_last.id is not null and v_last.action='UPSERT' then
    insert into work.calendar_task(visit_id,visit_state_id,action,payload)
    values (v_visit_id,v_state_id,'DELETE',jsonb_build_object(
      'visit_id',v_visit_id,'reason',coalesce(nullif(btrim(p_visit->>'reason'),''),v_state)));
  end if;
  return v_visit_id;
end;
$function$;

update foundation.capability
   set contract=jsonb_set(
         jsonb_set(contract,'{calendar}',to_jsonb(
           'Ariel OS is the source of truth; Google Calendar is only an output. Run work.calendar_queue(): UPSERT with "all_day": true -> all-day event on "date" (tentative visit, reserves no time); UPSERT with start/end -> timed event. If prior_calendar_event_id is set, update that event (all-day may become timed); otherwise create one. DELETE -> delete the event. Then work.record_calendar_receipt(task, DONE|FAILED, calendar_event_id, calendar).'::text)),
         '{rules}',
         (contract->'rules')||to_jsonb('Tentative visit, or no firm time or duration: PROPOSED with start on that day (the approximate time if there is one, else midnight). It goes to the calendar as an all-day event and reserves no time; confirm it later with start and end.'::text))
 where area='work.visits';
