-- W12 baseline: deliberately verify the failure on schema 058, before 059.
-- This test runs ONLY in staged regression and leaves no fixtures.
begin;
do $w12baseline$
declare
 k text; kid uuid; s uuid; e uuid; j uuid; v uuid; m uuid; r jsonb;
 job constant jsonb:='{"system":"internal","ref":"fictional-w12-baseline","title":"Fictional baseline","site":"Fictional W12 Baseline","unit":"1"}';
 agent constant uuid:='00000000-0000-4000-8000-00000000c008';
begin
 select access_key,key_id into k,kid from foundation.connector_issue_key('w12-baseline-fixture');
 s:=identity.register('site','Fictional W12 Baseline');
 perform identity.register('unit','1',s);
 select event_id into e from foundation.capture_event_internal('w12-chat','fictional:w12:baseline:arrival',
   'SYNTHETIC: ya llegue','{"synthetic":true}'::jsonb,'2026-12-11T08:00:00-06:00',agent);
 perform foundation.submit_interpretation(e,'fictional:w12:baseline:arrival:1','fixture',
   jsonb_build_object('domain','work','summary','Fictional baseline','job',job,
    'visit',jsonb_build_object('key','v1','state','DONE','start','2026-12-11T08:00:00-06:00','end','2026-12-11T09:00:00-06:00'),
    'time_marks',jsonb_build_array(jsonb_build_object('visit_key','v1','kind','ARRIVAL','at','2026-12-11T08:00:00-06:00','origin','MESSAGE_TIME','basis','message time'))));
 select job_id into j from work.find_job('internal','fictional-w12-baseline');
 select visit_id into v from work.visit_current where job_id=j and visit_key='v1';
 select time_mark_id into m from work.time_mark_inbox() where visit_id=v and kind='ARRIVAL';
 if m is null then raise exception 'W12 BASELINE FAIL: expected pending fixture'; end if;
 r:=public.ariel_os_connector(k,'call',jsonb_build_object('fn','foundation.capture_event_internal','args',
   jsonb_build_object('source_kind','owner_confirmation','source_ref','fictional:w12:baseline:yes',
    'raw_text','SYNTHETIC: si, a las ocho','raw_payload',jsonb_build_object('synthetic',true,
     'owner_confirmation',jsonb_build_object('time_mark_id',m,'answer','YES')),'occurred_at',null)));
 e:=(r#>>'{result,0,event_id}')::uuid;
 if r->>'status' is distinct from 'ok' or e is null or r ? 'confirmation'
    or (select technical_state from foundation.event_processing where event_id=e) is distinct from 'WAITING_INTERPRETATION'
    or not exists(select 1 from work.time_mark_inbox() where time_mark_id=m) then
   raise exception 'W12 BASELINE FAIL: expected captured but unapplied confirmation: %',r;
 end if;
 raise notice 'W12 BASELINE REPRODUCED: 058 captures YES and returns ok; mark stays pending and event unused';
end;
$w12baseline$;
rollback;
