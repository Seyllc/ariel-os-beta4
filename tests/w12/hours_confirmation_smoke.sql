-- W12: synthetic fixtures only, after 059. Connector keys represent two clients.
do $w12$
declare
 k1 text; k2 text; k1id uuid; k2id uuid; r jsonb; a jsonb; e uuid; v uuid; j uuid; m uuid; bad uuid;
 site uuid; job constant jsonb:='{"system":"internal","ref":"fictional-w12-hours","title":"Fictional W12 hours","site":"Fictional W12 Site","unit":"1"}';
 agent constant uuid:='00000000-0000-4000-8000-00000000c008';
begin
 select access_key,key_id into k1,k1id from foundation.connector_issue_key('w12-fixture-client-1');
 select access_key,key_id into k2,k2id from foundation.connector_issue_key('w12-fixture-client-2');
 site:=identity.register('site','Fictional W12 Site');
 perform identity.register('unit','1',site);

 -- User's actual arrival report; with exact timestamp and explicit authorization.
 r:=public.ariel_os_connector(k1,'call',jsonb_build_object('fn','foundation.capture_event_internal','args',
   jsonb_build_object('source_kind','w12-chat','source_ref','fictional:w12:arrival',
    'raw_text','SYNTHETIC: ya llegue','raw_payload',jsonb_build_object('synthetic',true),'occurred_at','2026-12-11T08:00:00-06:00')));
 e:=(r#>>'{result,0,event_id}')::uuid;
 a:=jsonb_build_object('domain','work','summary','Fictional arrival','job',job,
   'visit',jsonb_build_object('key','v1','state','DONE','start','2026-12-11T08:00:00-06:00','end','2026-12-11T09:00:00-06:00'),
   'time_marks',jsonb_build_array(jsonb_build_object('visit_key','v1','kind','ARRIVAL','at','2026-12-11T08:00:00-06:00','origin','MESSAGE_TIME','basis','owner reports arrival now','direct_report',true)));
 r:=public.ariel_os_connector(k1,'call',jsonb_build_object('fn','foundation.submit_interpretation','args',
   jsonb_build_object('p_event_id',e,'p_submission_ref','fictional:w12:arrival:1','p_reported_agent','fixture-1','p_interpretation',a)));
 select job_id into j from work.find_job('internal','fictional-w12-hours');
 select visit_id into v from work.visit_current where job_id=j and visit_key='v1';
 if v is null or not exists(select 1 from work.time_mark_status where visit_id=v and kind='ARRIVAL' and standing='COUNTED' and origin='MESSAGE_TIME' and auto_accepted) then
   raise exception 'W12 FAIL: realtime arrival not counted: %',r;
 end if;

 -- ETA remains inferred and cannot request direct-report authorization.
 select event_id into e from foundation.capture_event_internal('w12-chat','fictional:w12:eta','SYNTHETIC: ETA 15 min',
   '{"synthetic":true}'::jsonb,'2026-12-11T08:45:00-06:00',agent);
 a:=jsonb_build_object('domain','work','summary','Fictional inferred departure','job',job,
   'time_marks',jsonb_build_array(jsonb_build_object('visit_key','v1','kind','DEPARTURE','at','2026-12-11T09:00:00-06:00','origin','INFERRED','basis','estimate only','direct_report',true)));
 begin
   perform foundation.submit_interpretation(e,'fictional:w12:bad','fixture',a);
   raise exception 'W12 FAIL: inferred mark accepted as direct';
 exception when sqlstate '22023' then null; end;
 begin
   perform foundation.submit_interpretation(e,'fictional:w12:bad-time','fixture',
     jsonb_set(a,'{time_marks,0,origin}','"MESSAGE_TIME"'::jsonb));
   raise exception 'W12 FAIL: wrong timestamp accepted as direct';
 exception when sqlstate '22023' then null; end;
 a:=a #- '{time_marks,0,direct_report}';
 perform foundation.submit_interpretation(e,'fictional:w12:eta:1','fixture',a);
 select time_mark_id into m from work.time_mark_inbox() where visit_id=v and kind='DEPARTURE';
 if m is null or (select hours_status from work.visit_hours where visit_id=v) is distinct from 'PENDING_CONFIRMATION' then
   raise exception 'W12 FAIL: estimate counted without confirmation';
 end if;

 -- Regression: without 059, the capture alone returns ok, but leaves the mark pending.
 -- Different client completes the explicit confirmation in one call.
 a:=jsonb_build_object('fn','foundation.capture_event_internal','args',
   jsonb_build_object('source_kind','owner_confirmation','source_ref','fictional:w12:yes',
    'raw_text','SYNTHETIC: si, a las nueve','raw_payload',jsonb_build_object('synthetic',true,
     'owner_confirmation',jsonb_build_object('time_mark_id',m,'answer','YES')),'occurred_at',null));
 r:=public.ariel_os_connector(k2,'call',a);
 e:=(r#>>'{result,0,event_id}')::uuid;
 if r#>>'{confirmation,decision}' is distinct from 'CONFIRMED'
    or (select technical_state from foundation.event_processing where event_id=e) is distinct from 'DONE'
    or exists(select 1 from work.time_mark_inbox() where time_mark_id=m)
    or (select minutes from work.visit_hours where visit_id=v) is distinct from 60 then
   raise exception 'W12 FAIL: confirmation did not finish same call: %',r;
 end if;
 r:=public.ariel_os_connector(k2,'call',a);
 if r#>>'{confirmation,status}' is distinct from 'DUPLICATE'
    or r#>>'{confirmation,decision}' is distinct from 'CONFIRMED' then
   raise exception 'W12 FAIL: confirmation replay: %',r;
 end if;
 -- Invalid target returns an error, but the raw confirmation remains durably captured.
 a:=jsonb_set(a,'{args,source_ref}','"fictional:w12:invalid"'::jsonb);
 a:=jsonb_set(a,'{args,raw_payload,owner_confirmation,time_mark_id}','"00000000-0000-4000-8000-000000000001"'::jsonb);
 r:=public.ariel_os_connector(k2,'call',a);
 bad:=(r#>>'{result,0,event_id}')::uuid;
 if r->>'status' is distinct from 'error' or bad is null
    or not exists(select 1 from foundation.event where id=bad)
    or (select minutes from work.visit_hours where visit_id=v) is distinct from 60 then
   raise exception 'W12 FAIL: invalid confirmation hidden or capture lost: %',r;
 end if;
 -- A conflicting contemporaneous mark must remain pending, not replace counted time.
 select event_id into e from foundation.capture_event_internal('w12-chat','fictional:w12:conflict','SYNTHETIC: ya llegue',
   '{"synthetic":true}'::jsonb,'2026-12-11T08:10:00-06:00',agent);
 perform foundation.submit_interpretation(e,'fictional:w12:conflict:1','fixture',
   jsonb_build_object('domain','work','summary','Fictional conflicting arrival','job',job,
    'time_marks',jsonb_build_array(jsonb_build_object('visit_key','v1','kind','ARRIVAL','at','2026-12-11T08:10:00-06:00','origin','MESSAGE_TIME','basis','conflicts with prior counted arrival','direct_report',true))));
 select time_mark_id into m from work.time_mark_inbox() where visit_id=v and kind='ARRIVAL';
 if m is null or (select minutes from work.visit_hours where visit_id=v) is distinct from 60 then
   raise exception 'W12 FAIL: conflict replaced prior counted time';
 end if;
 a:=jsonb_build_object('fn','foundation.capture_event_internal','args',
   jsonb_build_object('source_kind','owner_confirmation','source_ref','fictional:w12:unsure',
    'raw_text','SYNTHETIC: no recuerdo','raw_payload',jsonb_build_object('synthetic',true,
     'owner_confirmation',jsonb_build_object('time_mark_id',m,'answer','UNSURE')),'occurred_at',null));
 r:=public.ariel_os_connector(k1,'call',a);
 if r#>>'{confirmation,status}' is distinct from 'PENDING' or not exists(select 1 from work.time_mark_inbox() where time_mark_id=m) then
   raise exception 'W12 FAIL: UNSURE did not preserve pending: %',r;
 end if;
 a:=jsonb_set(jsonb_set(jsonb_set(a,'{args,source_ref}','"fictional:w12:no"'::jsonb),'{args,raw_text}','"SYNTHETIC: no"'::jsonb),'{args,raw_payload,owner_confirmation,answer}','"NO"'::jsonb);
 r:=public.ariel_os_connector(k1,'call',a);
 if r#>>'{confirmation,decision}' is distinct from 'REJECTED' or exists(select 1 from work.time_mark_inbox() where time_mark_id=m) then
   raise exception 'W12 FAIL: NO did not reject: %',r;
 end if;
 -- Both arrival and departure direct, on a separate visit: no question or ETA.
 select event_id into e from foundation.capture_event_internal('w12-chat','fictional:w12:v2-arrival','SYNTHETIC: ya llegue',
   '{"synthetic":true}'::jsonb,'2026-12-12T08:00:00-06:00',agent);
 perform foundation.submit_interpretation(e,'fictional:w12:v2-arrival:1','fixture',
   jsonb_build_object('domain','work','summary','Fictional direct arrival','job',job,
    'visit',jsonb_build_object('key','v2','state','DONE','start','2026-12-12T08:00:00-06:00','end','2026-12-12T08:30:00-06:00'),
    'time_marks',jsonb_build_array(jsonb_build_object('visit_key','v2','kind','ARRIVAL','at','2026-12-12T08:00:00-06:00','origin','MESSAGE_TIME','basis','direct arrival report','direct_report',true))));
 select event_id into e from foundation.capture_event_internal('w12-chat','fictional:w12:v2-departure','SYNTHETIC: ya sali',
   '{"synthetic":true}'::jsonb,'2026-12-12T08:30:00-06:00',agent);
 perform foundation.submit_interpretation(e,'fictional:w12:v2-departure:1','fixture',
   jsonb_build_object('domain','work','summary','Fictional direct departure','job',job,
    'time_marks',jsonb_build_array(jsonb_build_object('visit_key','v2','kind','DEPARTURE','at','2026-12-12T08:30:00-06:00','origin','MESSAGE_TIME','basis','direct departure report','direct_report',true))));
 select visit_id into v from work.visit_current where job_id=j and visit_key='v2';
 if v is null or (select hours_status||'/'||minutes from work.visit_hours where visit_id=v) is distinct from 'COMPLETE/30'
     or (select count(*) from work.time_mark_status where visit_id=v and auto_accepted and standing='COUNTED')<>2
     or exists(select 1 from work.time_mark_inbox() where visit_id=v) then
   raise exception 'W12 FAIL: direct arrival and departure should count without questions';
 end if;
 perform foundation.connector_revoke_key(k1id,'W12 synthetic test');
 perform foundation.connector_revoke_key(k2id,'W12 synthetic test');
 raise notice 'W12 HOURS PASS: direct report, ETA pending, confirmation same call, replay, failure, conflict and UNSURE/NO';
end;
$w12$;
