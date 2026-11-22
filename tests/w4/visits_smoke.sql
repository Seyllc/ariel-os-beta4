-- W4 acceptance (docs/beta4/WORK_V1.md): visits, deterministic admission,
-- no overlapping confirmed visits (45 min travel buffer) and an idempotent
-- calendar outbox. Synthetic data only. Run after sql/018. Counts only its own
-- site's calendar tasks, so other tests' data does not interfere.
-- Area entries of every domain (PR3 groups the R1 index by domain).
create or replace function pg_temp.areas_index() returns jsonb language sql stable as $f$
  select jsonb_build_object('areas',coalesce(jsonb_agg(a.value order by d.ordinality,a.ordinality),'[]'::jsonb))
    from jsonb_array_elements(foundation.index()->'domains') with ordinality d,
         jsonb_array_elements(foundation.index(d.value->>'domain')->'areas') with ordinality a
$f$;
do $w4$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-00000000c007';
 v_site uuid; v_j1 uuid; v_j2 uuid; v_v1 uuid; v_v2 uuid; v_task uuid; v_task2 uuid;
 v_e1 uuid; v_e2 uuid; v_e3 uuid; v_e4 uuid; v_e5 uuid; v_e6 uuid; v_e7 uuid; v_e8 uuid; v_e9 uuid;
 v_i uuid; v_bad jsonb; v_boot jsonb; v_r record; v_n integer;
 j1 constant jsonb:='{"system":"internal","ref":"elm-1-heater","title":"Heater not heating","site":"Fictional Elm Yard","unit":"1"}';
 j2 constant jsonb:='{"system":"buildium","ref":"900300","title":"Leak under sink","site":"Fictional Elm Yard","unit":"2"}';
begin
 v_site:=identity.register('site','Fictional Elm Yard');
 perform identity.register('unit','1',v_site);
 perform identity.register('unit','2',v_site);

 -- Malformed visits are rejected at submission; nothing is stored.
 select event_id into v_e1 from foundation.capture_event_internal('w4-sms','fictional:w4:any-time',
   'SYNTHETIC FICTION: tenant of 1: tomorrow any time works','{"synthetic":true}'::jsonb,
   '2026-11-30T18:00:00-06:00',v_agent);
 foreach v_bad in array array[
   '{"domain":"work","summary":"x","visit":{"key":"v1","state":"AWAITING_TENANT"}}'::jsonb,
   jsonb_build_object('domain','work','summary','x','job',j1,'visit',jsonb_build_object('key','V 1','state','PROPOSED')),
   jsonb_build_object('domain','work','summary','x','job',j1,'visit',jsonb_build_object('key','v1','state','MAYBE')),
   jsonb_build_object('domain','work','summary','x','job',j1,'visit',jsonb_build_object('key','v1','state','PROPOSED','start','2026-12-01T12:00:00-06:00','end','2026-12-01T10:00:00-06:00')),
   jsonb_build_object('domain','work','summary','x','job',j1,'visit',jsonb_build_object('key','v1','state','PROPOSED','end','2026-12-01T10:00:00-06:00')),
   jsonb_build_object('domain','work','summary','x','job',j1,'visit',jsonb_build_object('key','v1','state','CONFIRMED')),
   jsonb_build_object('domain','work','summary','x','job',j1,'visit',jsonb_build_object('key','v1','state','CANCELLED')),
   jsonb_build_object('domain','work','summary','x','job',j1,'visit',jsonb_build_object('key','v1','state','AWAITING_TENANT','deferred',true)),
   jsonb_build_object('domain','work','summary','x','job',j1,'visit',jsonb_build_object('key','v1','state','PROPOSED','travel_buffer_minutes',500)),
   jsonb_build_object('domain','work','summary','x','job',j1,'visit',jsonb_build_object('key','v1','state','PROPOSED','start','soon'))
 ] loop
   begin
     perform foundation.submit_interpretation(v_e1,'fictional:w4:bad','Agent M (unverified)',v_bad);
     raise exception 'W4 FAIL: malformed visit accepted: %',left(v_bad::text,160);
   exception when sqlstate '22023' then null;
   end;
 end loop;
 if exists(select 1 from foundation.interpretation where event_id=v_e1) then
   raise exception 'W4 FAIL: rejected visit stored';
 end if;
 raise notice 'W4 ENVELOPE PASS: 10 malformed visits rejected, nothing stored';

 -- "Tomorrow any time" -> AWAITING_TENANT, no time invented.
 perform foundation.submit_interpretation(v_e1,'fictional:w4:any-time:1','Agent M (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: tenant available tomorrow any time','job',j1,
     'visit',jsonb_build_object('key','v1','state','AWAITING_TENANT','availability','tomorrow any time')));
 select job_id into v_j1 from work.find_job('internal','elm-1-heater');
 select visit_id into v_v1 from work.visit_current where job_id=v_j1 and visit_key='v1';
 if (select technical_state from foundation.event_processing where event_id=v_e1)<>'DONE'
    or (select state||'/'||availability from work.visit_current where visit_id=v_v1)<>'AWAITING_TENANT/tomorrow any time'
    or (select window_start from work.visit_current where visit_id=v_v1) is not null
    or exists(select 1 from work.visit_booking where visit_id=v_v1)
    or exists(select 1 from work.calendar_task where visit_id=v_v1)
    or (select outcome from work.visit_admission where event_id=v_e1)<>'DIRECT'
    or not exists(select 1 from work.operational_receipts(v_e1,10) r
                   where r.domain_status='APPLIED' and r.domain_effect='VISIT_RECORDED') then
   raise exception 'W4 FAIL: vague availability';
 end if;
 raise notice 'W4 AWAITING PASS: "tomorrow any time" -> AWAITING_TENANT, no time invented, no calendar task';

 -- Start without end -> NEEDS_DATA: the owner is asked, nothing applied.
 select event_id into v_e2 from foundation.capture_event_internal('w4-sms','fictional:w4:ten-am',
   'SYNTHETIC FICTION: tenant of 1: 10am works','{"synthetic":true}'::jsonb,'2026-11-30T18:20:00-06:00',v_agent);
 perform foundation.submit_interpretation(v_e2,'fictional:w4:ten-am:1','Agent M (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: tenant confirms 10am','job',j1,
     'visit',jsonb_build_object('key','v1','state','CONFIRMED','start','2026-12-01T10:00:00-06:00'),
     'items',jsonb_build_array(jsonb_build_object('key','avail','kind','OBSERVATION','category','scheduling',
       'action','tenant_confirms','summary','Tenant confirms 10am','site','Fictional Elm Yard','unit','1'))));
 if (select technical_state from foundation.event_processing where event_id=v_e2)<>'AWAITING_CONFIRMATION'
    or not exists(select 1 from foundation.confirmation_inbox('OPEN') c where c.event_id=v_e2
                   and c.detected_by='SERVER' and c.question like '[NEEDS_DATA]%termina%')
    or (select state from work.visit_current where visit_id=v_v1)<>'AWAITING_TENANT'
    or exists(select 1 from work.claim where source_event_id=v_e2)
    or (select outcome from work.visit_admission where event_id=v_e2)<>'NEEDS_DATA' then
   raise exception 'W4 FAIL: missing end time not asked';
 end if;
 -- The owner says two hours: a new revision of the same event answers it.
 perform foundation.submit_interpretation(v_e2,'fictional:w4:ten-am:2','Agent M (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: tenant confirms 10am; owner: two hours','job',j1,
     'visit',jsonb_build_object('key','v1','state','CONFIRMED','start','2026-12-01T10:00:00-06:00','end','2026-12-01T12:00:00-06:00'),
     'items',jsonb_build_array(jsonb_build_object('key','avail','kind','OBSERVATION','category','scheduling',
       'action','tenant_confirms','summary','Tenant confirms 10am','site','Fictional Elm Yard','unit','1'))));
 select * into v_r from work.visit_current where visit_id=v_v1;
 if (select technical_state from foundation.event_processing where event_id=v_e2)<>'DONE'
    or exists(select 1 from foundation.confirmation_inbox('OPEN') c where c.event_id=v_e2)
    or not exists(select 1 from foundation.confirmation_inbox('ANSWERED') c where c.event_id=v_e2)
    or v_r.state<>'CONFIRMED' or v_r.window_end<>'2026-12-01T12:00:00-06:00'::timestamptz
    or v_r.travel_buffer_minutes<>45
    or (select upper(slot) from work.visit_booking where visit_id=v_v1)<>'2026-12-01T12:45:00-06:00'::timestamptz
    or (select count(*) from work.claim where source_event_id=v_e2)<>1
    or (select count(*) from (select q.* from work.calendar_queue(200) q join work.visit_current c on c.visit_id=q.visit_id where c.site='Fictional Elm Yard') mine)<>1 then
   raise exception 'W4 FAIL: answered NEEDS_DATA';
 end if;
 raise notice 'W4 NEEDS_DATA PASS: no end -> question to the owner, revision held; answer -> CONFIRMED with 45 min buffer and one calendar task';

 -- Calendar outbox is idempotent.
 select task_id into v_task from (select q.* from work.calendar_queue(200) q join work.visit_current c on c.visit_id=q.visit_id where c.site='Fictional Elm Yard') mine;
 perform foundation.submit_interpretation(v_e2,'fictional:w4:ten-am:2','Agent M (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: tenant confirms 10am; owner: two hours','job',j1,
     'visit',jsonb_build_object('key','v1','state','CONFIRMED','start','2026-12-01T10:00:00-06:00','end','2026-12-01T12:00:00-06:00'),
     'items',jsonb_build_array(jsonb_build_object('key','avail','kind','OBSERVATION','category','scheduling',
       'action','tenant_confirms','summary','Tenant confirms 10am','site','Fictional Elm Yard','unit','1'))));
 perform foundation.process_event(v_e2);
 if (select count(*) from work.calendar_task where visit_id=v_v1)<>1
    or (select action||'|'||(payload->>'title') from work.calendar_queue() where task_id=v_task)<>'UPSERT|Heater not heating — 1'
    or (select prior_calendar_event_id from work.calendar_queue() where task_id=v_task) is not null then
   raise exception 'W4 FAIL: replay created calendar work';
 end if;
 begin
   perform work.record_calendar_receipt(v_task,'DONE',null,null,null,'Agent M');
   raise exception 'W4 FAIL: UPSERT receipt without event id';
 exception when sqlstate '22023' then null; end;
 perform work.record_calendar_receipt(v_task,'FAILED',null,null,'connector timeout','Agent M');
 if (select attempts||'|'||last_error from work.calendar_queue() where task_id=v_task)<>'1|connector timeout' then
   raise exception 'W4 FAIL: failed attempt not visible';
 end if;
 -- Calls with effects run as separate statements (OR evaluation order is not guaranteed).
 select receipt_status into v_r from work.record_calendar_receipt(v_task,'DONE','gcal-fict-1','primary',null,'Agent M');
 if v_r.receipt_status<>'RECORDED' then raise exception 'W4 FAIL: first DONE receipt'; end if;
 select receipt_status into v_r from work.record_calendar_receipt(v_task,'DONE','gcal-fict-1','primary',null,'Agent N');
 if v_r.receipt_status<>'DUPLICATE' then raise exception 'W4 FAIL: replayed DONE receipt'; end if;
 if exists(select 1 from (select q.* from work.calendar_queue(200) q join work.visit_current c on c.visit_id=q.visit_id where c.site='Fictional Elm Yard') mine)
    or (select calendar_event_id from work.visit_current where visit_id=v_v1)<>'gcal-fict-1' then
   raise exception 'W4 FAIL: calendar receipt';
 end if;
 begin
   perform work.record_calendar_receipt(v_task,'DONE','gcal-other','primary',null,'Agent N');
   raise exception 'W4 FAIL: second calendar event accepted';
 exception when sqlstate '23505' then null; end;
 raise notice 'W4 CALENDAR PASS: one task per confirmed revision; replay adds none; failure visible; DONE once, DUPLICATE, other id refused';

 -- Two confirmed visits closer than the buffer -> CONFLICT; nothing applied.
 select event_id into v_e3 from foundation.capture_event_internal('w4-ticket','fictional:w4:clash',
   'SYNTHETIC FICTION: 900300 leak under sink, unit 2; tenant can do 12:30','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e3,'fictional:w4:clash:1','Agent M (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: leak visit 12:30','job',j2,
     'visit',jsonb_build_object('key','v1','state','CONFIRMED','start','2026-12-01T12:30:00-06:00','end','2026-12-01T13:30:00-06:00'),
     'items',jsonb_build_array(jsonb_build_object('key','leak','kind','OBSERVATION','category','plumbing',
       'action','report_symptom','summary','Leak under the sink','site','Fictional Elm Yard','unit','2'))));
 if (select technical_state from foundation.event_processing where event_id=v_e3)<>'AWAITING_CONFIRMATION'
    or not exists(select 1 from foundation.confirmation_inbox('OPEN') c where c.event_id=v_e3
                   and c.question like '[CONFLICT]%45 min%' and c.candidates::text like '%Heater not heating / v1%')
    or (select outcome from work.visit_admission where event_id=v_e3)<>'CONFLICT'
    or (select jsonb_array_length(detail->'conflicts') from work.visit_admission where event_id=v_e3)<>1
    or exists(select 1 from work.job where ref='900300')
    or exists(select 1 from work.claim where source_event_id=v_e3) then
   raise exception 'W4 FAIL: overlap not surfaced as CONFLICT';
 end if;
 -- The database itself refuses an overlapping booking.
 -- A probe visit of its own (rolled back with this block) keeps the check
 -- independent of other tests' data.
 begin
   insert into work.visit(job_id,visit_key,opened_by_event_id,opened_by_interpretation_id)
   select v_j1,'probe',v_e1,id from foundation.interpretation where event_id=v_e1 limit 1;
   insert into work.visit_booking(visit_id,slot)
   select id,tstzrange('2026-12-01T11:00:00-06:00','2026-12-01T13:00:00-06:00') from work.visit
    where job_id=v_j1 and visit_key='probe';
   raise exception 'W4 FAIL: exclusion constraint missing';
 exception when sqlstate '23P01' then null; end;
 -- Other direction: ending 30 min before the 10:00 visit is also too close;
 -- the new question supersedes the previous one.
 perform foundation.submit_interpretation(v_e3,'fictional:w4:clash:early','Agent M (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: leak visit 9:00','job',j2,
     'visit',jsonb_build_object('key','v1','state','CONFIRMED','start','2026-12-01T09:00:00-06:00','end','2026-12-01T09:30:00-06:00'),
     'items',jsonb_build_array(jsonb_build_object('key','leak','kind','OBSERVATION','category','plumbing',
       'action','report_symptom','summary','Leak under the sink','site','Fictional Elm Yard','unit','2'))));
 if (select technical_state from foundation.event_processing where event_id=v_e3)<>'AWAITING_CONFIRMATION'
    or (select count(*) from foundation.confirmation_inbox('OPEN') c where c.event_id=v_e3)<>1
    or (select count(*) from foundation.confirmation_inbox('SUPERSEDED') c where c.event_id=v_e3)<>1
    or (select count(*) from work.visit_admission where event_id=v_e3 and outcome='CONFLICT')<>2 then
   raise exception 'W4 FAIL: visit ending inside the buffer before another';
 end if;
 -- Owner: do the leak at 13:00 (12:00 + 45 min buffer is free).
 perform foundation.submit_interpretation(v_e3,'fictional:w4:clash:2','Agent M (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: leak visit moved to 13:00','job',j2,
     'visit',jsonb_build_object('key','v1','state','CONFIRMED','start','2026-12-01T13:00:00-06:00','end','2026-12-01T14:00:00-06:00'),
     'items',jsonb_build_array(jsonb_build_object('key','leak','kind','OBSERVATION','category','plumbing',
       'action','report_symptom','summary','Leak under the sink','site','Fictional Elm Yard','unit','2'))));
 select job_id into v_j2 from work.find_job('buildium','900300');
 select visit_id into v_v2 from work.visit_current where job_id=v_j2 and visit_key='v1';
 if (select technical_state from foundation.event_processing where event_id=v_e3)<>'DONE'
    or (select state from work.visit_current where visit_id=v_v2)<>'CONFIRMED'
    or exists(select 1 from foundation.confirmation_inbox('OPEN') c where c.event_id=v_e3)
    or (select count(*) from work.claim where source_event_id=v_e3)<>1
    or (select count(*) from (select q.* from work.calendar_queue(200) q join work.visit_current c on c.visit_id=q.visit_id where c.site='Fictional Elm Yard') mine)<>1 then
   raise exception 'W4 FAIL: conflict answered';
 end if;
 raise notice 'W4 CONFLICT PASS: 12:30 inside 12:00+45 min -> CONFLICT in the inbox, revision held, DB exclusion backs it; 13:00 accepted';

 -- Overlap with a tentative visit -> USER_DECISION; owner keeps both.
 select event_id into v_e4 from foundation.capture_event_internal('w4-chat','fictional:w4:tentative',
   'SYNTHETIC FICTION: I told the tenant of 2 maybe 15:00 for the follow-up','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e4,'fictional:w4:tentative:1','Agent M (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: proposed follow-up','job',j2,
     'visit',jsonb_build_object('key','v2','state','PROPOSED','start','2026-12-01T15:00:00-06:00','end','2026-12-01T16:00:00-06:00')));
 select event_id into v_e5 from foundation.capture_event_internal('w4-sms','fictional:w4:overlap-soft',
   'SYNTHETIC FICTION: tenant of 1 asks for a second visit 15:30-16:30','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e5,'fictional:w4:overlap-soft:1','Agent M (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: second visit','job',j1,
     'visit',jsonb_build_object('key','v2','state','CONFIRMED','start','2026-12-01T15:30:00-06:00','end','2026-12-01T16:30:00-06:00')));
 if (select technical_state from foundation.event_processing where event_id=v_e5)<>'AWAITING_CONFIRMATION'
    or (select outcome from work.visit_admission where event_id=v_e5)<>'USER_DECISION'
    or not exists(select 1 from foundation.confirmation_inbox('OPEN') c where c.event_id=v_e5
                   and c.question like '[USER_DECISION]%' and c.candidates ? 'Mantener ambas') then
   raise exception 'W4 FAIL: tentative overlap not a USER_DECISION';
 end if;
 perform foundation.submit_interpretation(v_e5,'fictional:w4:overlap-soft:2','Agent M (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: owner keeps both','job',j1,
     'visit',jsonb_build_object('key','v2','state','CONFIRMED','start','2026-12-01T15:30:00-06:00','end','2026-12-01T16:30:00-06:00',
       'accept_tentative_overlap',true)));
 if (select technical_state from foundation.event_processing where event_id=v_e5)<>'DONE'
    or (select state from work.visit_current where job_id=v_j1 and visit_key='v2')<>'CONFIRMED' then
   raise exception 'W4 FAIL: owner-accepted overlap';
 end if;
 raise notice 'W4 USER_DECISION PASS: overlap with a tentative visit asks the owner; accepted overlap applies';

 -- Reschedule and cancel: the calendar copy follows; the queue shows the latest task.
 select event_id into v_e6 from foundation.capture_event_internal('w4-sms','fictional:w4:move',
   'SYNTHETIC FICTION: tenant of 1: can we do Wednesday 8-10 instead?','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e6,'fictional:w4:move:1','Agent M (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: rescheduled','job',j1,
     'visit',jsonb_build_object('key','v1','state','CONFIRMED','start','2026-12-02T08:00:00-06:00','end','2026-12-02T10:00:00-06:00')));
 select task_id into v_task2 from work.calendar_queue() where visit_id=v_v1;
 if v_task2 is null or v_task2=v_task
    or (select action||'|'||prior_calendar_event_id from work.calendar_queue() where task_id=v_task2)<>'UPSERT|gcal-fict-1'
    or (select lower(slot) from work.visit_booking where visit_id=v_v1)<>'2026-12-02T08:00:00-06:00'::timestamptz then
   raise exception 'W4 FAIL: reschedule';
 end if;
 select event_id into v_e7 from foundation.capture_event_internal('w4-sms','fictional:w4:cancel',
   'SYNTHETIC FICTION: tenant of 1: heater works again, cancel','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e7,'fictional:w4:cancel:1','Agent M (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: cancelled','job',j1,
     'visit',jsonb_build_object('key','v1','state','CANCELLED','reason','Tenant says the heater works again')));
 select count(*) into v_n from work.calendar_queue() where visit_id=v_v1;
 if v_n<>1 or (select action||'|'||prior_calendar_event_id from work.calendar_queue() where visit_id=v_v1)<>'DELETE|gcal-fict-1'
    or exists(select 1 from work.visit_booking where visit_id=v_v1)
    or exists(select 1 from work.visit_list() where visit_id=v_v1) then
   raise exception 'W4 FAIL: cancellation';
 end if;
 perform work.record_calendar_receipt((select task_id from work.calendar_queue() where visit_id=v_v1),'DONE',null,'primary',null,'Agent M');
 begin
   perform foundation.submit_interpretation(v_e7,'fictional:w4:cancel:2','Agent M (unverified)',
     jsonb_build_object('domain','work','summary','x','job',j1,
       'visit',jsonb_build_object('key','v1','state','CONFIRMED','start','2026-12-03T08:00:00-06:00','end','2026-12-03T09:00:00-06:00')));
   raise exception 'W4 FAIL: closed visit reopened';
 exception when sqlstate '22023' then null; end;
 raise notice 'W4 RESCHEDULE PASS: move -> UPSERT of the same calendar event; cancel -> DELETE supersedes it; closed visits stay closed';

 -- The tenant postpones: DEFER, recorded, nothing asked.
 select event_id into v_e8 from foundation.capture_event_internal('w4-sms','fictional:w4:defer',
   'SYNTHETIC FICTION: tenant of 2: I will let you know next week for the follow-up','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e8,'fictional:w4:defer:1','Agent M (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: postponed','job',j2,
     'visit',jsonb_build_object('key','v2','state','AWAITING_TENANT','deferred',true,'reason','Tenant will confirm next week')));
 if (select technical_state from foundation.event_processing where event_id=v_e8)<>'DONE'
    or (select outcome from work.visit_admission where event_id=v_e8)<>'DEFER'
    or (select state||'/'||admission from work.visit_current where job_id=v_j2 and visit_key='v2')<>'AWAITING_TENANT/DEFER'
    or exists(select 1 from foundation.confirmation_inbox('OPEN') c where c.event_id=v_e8) then
   raise exception 'W4 FAIL: defer';
 end if;
 raise notice 'W4 DEFER PASS: tenant postpones -> AWAITING_TENANT (DEFER), no question';

 -- Done: the time stays booked; timeline, bootstrap, immutability.
 select event_id into v_e9 from foundation.capture_event_internal('w4-chat','fictional:w4:done',
   'SYNTHETIC FICTION: leak fixed, all done','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e9,'fictional:w4:done:1','Agent M (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: visit done','job',j2||'{"state":{"state":"DONE"}}',
     'visit',jsonb_build_object('key','v1','state','DONE')));
 v_boot:=pg_temp.areas_index();
 if (select state||'/'||window_start::text from work.visit_current where visit_id=v_v2)
      <>'DONE/'||'2026-12-01T13:00:00-06:00'::timestamptz::text
    or not exists(select 1 from work.visit_booking where visit_id=v_v2)
    or exists(select 1 from work.calendar_task t where t.visit_id=v_v2 and t.action='DELETE')
    or (select count(*) from work.job_timeline(v_j1) where entry_kind='visit')<>5
    or (select count(*) from work.job_timeline(v_j1) where entry_kind='calendar')<>3
    or not (foundation.contract('work.visits')->'contract' ? 'envelope')
    or ((select x.value->'n' from jsonb_array_elements(v_boot->'areas') x where x.value->>'area'='work.visits')->>'active_visits')::int<>(select count(*) from work.visit_list())
    or ((select x.value->'n' from jsonb_array_elements(v_boot->'areas') x where x.value->>'area'='work.visits')->>'calendar_pending')::int<>(select count(*) from work.calendar_queue(200)) then
   raise exception 'W4 FAIL: done / timeline / bootstrap';
 end if;
 begin
   update work.visit_state set state='DONE' where visit_id=v_v1;
   raise exception 'W4 FAIL: visit history editable';
 exception when sqlstate '55000' then null; end;
 begin
   delete from work.calendar_receipt where task_id=v_task;
   raise exception 'W4 FAIL: calendar receipt deletable';
 exception when sqlstate '55000' then null; end;
 raise notice 'W4 PASS: visits, closed admission, no overlapping confirmed visits, idempotent calendar outbox';
end;
$w4$;
