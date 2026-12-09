-- EDL1.3 synthetic only; EDL2 already authorized the fixture rule.
do $edl3$
declare k1 text; k2 text; a1 uuid; a2 uuid; r jsonb; c foundation.learned_rule_current%rowtype;
 e uuid; bad uuid; site uuid; j uuid; v uuid; m uuid; m2 uuid; m3 uuid; g uuid; h text; p jsonb; q jsonb;
 job constant jsonb:='{"system":"internal","ref":"fictional-edl3","title":"Fictional EDL3","site":"Fictional EDL3 Site","unit":"1"}';
begin
 select access_key,agent_id into k1,a1 from foundation.connector_issue_key('edl3-fixture-a');
 select access_key,agent_id into k2,a2 from foundation.connector_issue_key('edl3-fixture-b');
 select * into c from foundation.learned_rule_current where lane='synthetic';
 if c.state is distinct from 'TEMPORARY' then raise exception 'EDL3 requires EDL2 fixture'; end if;
 site:=identity.register('site','Fictional EDL3 Site'); perform identity.register('unit','1',site);
 select event_id into e from foundation.capture_event_internal('fixture','fictional:edl3:visit','SYNTHETIC marks',
  '{"synthetic":true,"domains":["work"]}',null,a1);
 perform foundation.submit_interpretation(e,'fictional:edl3:visit:1','fixture',
 jsonb_build_object('domain','work','summary','Fictional EDL3 visit','job',job,
  'visit',jsonb_build_object('key','v1','state','DONE','start','2026-12-12T08:00:00-06:00','end','2026-12-12T09:00:00-06:00'),
  'time_marks',jsonb_build_array(
   jsonb_build_object('visit_key','v1','kind','ARRIVAL','at','2026-12-12T08:00:00-06:00','origin','INFERRED','basis','estimate'),
   jsonb_build_object('visit_key','v1','kind','DEPARTURE','at','2026-12-12T09:00:00-06:00','origin','INFERRED','basis','estimate'))));
 select job_id into j from work.find_job('internal','fictional-edl3');
 select visit_id into v from work.visit_current where job_id=j and visit_key='v1';
 select id into m from work.time_mark_status where visit_id=v and kind='ARRIVAL' and standing='PENDING';
 select id into m2 from work.time_mark_status where visit_id=v and kind='DEPARTURE' and standing='PENDING';
 if m is null or m2 is null then raise exception 'EDL3 missing fixture marks'; end if;
 p:=jsonb_build_object('rule_id',c.rule_id,'version',c.version,'definition_hash',c.definition_hash,'input_event_id',e,
  'mark_ids',jsonb_build_array(m,m2),'attempt_ref','fictional:edl3:group1');
 r:=public.ariel_os_connector(k1,'call',jsonb_build_object('fn','work.reserve_time_group','args',p||jsonb_build_object('p_verified_agent_id',a2)));
 if r#>>'{result,status}' is distinct from 'RESERVED' then raise exception 'EDL3 reserve: %',r; end if;
 g:=(r#>>'{result,group_id}')::uuid; h:=r#>>'{result,manifest_hash}';
 if jsonb_array_length(r#>'{result,manifest}')<>2 or (select agent_id from work.time_group where id=g)<>a1 or exists(select 1 from foundation.learned_application) then raise exception 'EDL3 reservation receipt/identity'; end if;
 r:=public.ariel_os_connector(k2,'call',jsonb_build_object('fn','work.reserve_time_group','args',p));
 if r#>>'{result,status}' is distinct from 'EXISTING' or r#>>'{result,may_present}' is distinct from 'false' then raise exception 'EDL3 replay: %',r; end if;
 r:=public.ariel_os_connector(k2,'call',jsonb_build_object('fn','work.reserve_time_group','args',p||'{"attempt_ref":"fictional:edl3:group2"}'));
 if r#>>'{result,status}' is distinct from 'OVERLAP' then raise exception 'EDL3 overlapping agents: %',r; end if;
 q:=jsonb_build_object('group_id',g,'manifest_hash',h);
 r:=public.ariel_os_connector(k2,'call',jsonb_build_object('fn','work.present_time_group','args',q));
 if r->>'status' is distinct from 'error' then raise exception 'EDL3 wrong presenter'; end if;
 r:=public.ariel_os_connector(k1,'call',jsonb_build_object('fn','work.present_time_group','args',q||jsonb_build_object('manifest_hash',repeat('0',64))));
 if r->>'status' is distinct from 'error' then raise exception 'EDL3 stale hash'; end if;
 r:=public.ariel_os_connector(k1,'call',jsonb_build_object('fn','work.present_time_group','args',q));
 if r#>>'{result,status}' is distinct from 'APPLIED' or r#>>'{result,owner_utility_verified}' is distinct from 'false' then raise exception 'EDL3 presentation: %',r; end if;
 r:=public.ariel_os_connector(k2,'call',jsonb_build_object('fn','work.present_time_group','args',q));
 if r#>>'{result,status}' is distinct from 'ALREADY_PRESENTED' or (select count(*) from foundation.learned_application)<>1 then raise exception 'EDL3 repeated presentation'; end if;
 if exists(select 1 from work.time_mark_decision where time_mark_id in (m,m2)) then raise exception 'EDL3 grouping confirmed hours'; end if;
 -- Unknown item fails atomically; normal operational source cannot be reused.
 select event_id into bad from foundation.capture_event_internal('owner_confirmation','fictional:edl3:bad','SYNTHETIC yes',
  jsonb_build_object('synthetic',true,'time_group_decision',q||jsonb_build_object('items',jsonb_build_object(m::text,'YES','00000000-0000-4000-8000-000000000001','YES'))),null,a2);
 r:=public.ariel_os_connector(k2,'call',jsonb_build_object('fn','work.decide_time_group','args',jsonb_build_object('owner_response_event_id',bad)));
 if r->>'status' is distinct from 'error' or exists(select 1 from work.time_mark_decision where time_mark_id in (m,m2)) then raise exception 'EDL3 unexpected item accepted'; end if;
 select event_id into e from foundation.capture_event_internal('owner_confirmation','fictional:edl3:partial','SYNTHETIC confirm arrival only',
  jsonb_build_object('synthetic',true,'time_group_decision',q||jsonb_build_object('items',jsonb_build_object(m::text,'YES',m2::text,'UNSURE'))),null,a2);
 r:=public.ariel_os_connector(k2,'call',jsonb_build_object('fn','work.decide_time_group','args',jsonb_build_object('owner_response_event_id',e)));
 if r#>>'{result,status}' is distinct from 'PROCESSED' or not exists(select 1 from work.time_mark_decision where time_mark_id=m and decision='CONFIRMED')
   or exists(select 1 from work.time_mark_decision where time_mark_id=m2) then raise exception 'EDL3 partial reply: %',r; end if;
 r:=public.ariel_os_connector(k1,'call',jsonb_build_object('fn','work.decide_time_group','args',jsonb_build_object('owner_response_event_id',e)));
 if r#>>'{result,status}' is distinct from 'PROCESSED' or (select count(*) from work.time_mark_decision where time_mark_id=m)<>1 then raise exception 'EDL3 repeat reply: %',r; end if;
 select event_id into e from foundation.capture_event_internal('owner_confirmation','fictional:edl3:remainder','SYNTHETIC departure no',
  jsonb_build_object('synthetic',true,'time_group_decision',q||jsonb_build_object('items',jsonb_build_object(m2::text,'NO'))),null,a2);
 r:=public.ariel_os_connector(k2,'call',jsonb_build_object('fn','work.decide_time_group','args',jsonb_build_object('owner_response_event_id',e)));
 if r#>>'{result,status}' is distinct from 'PROCESSED' or not exists(select 1 from work.time_mark_decision where time_mark_id=m2 and decision='REJECTED') then raise exception 'EDL3 no reply: %',r; end if;
 if foundation.inspect_learning(c.rule_id,true)->>'work_group_enabled' is distinct from 'true' then raise exception 'EDL3 active group capability missing'; end if;
 -- A second reservation becomes stale if normal W12 decides a mark before delivery.
 select event_id into e from foundation.capture_event_internal('fixture','fictional:edl3:visit2','SYNTHETIC marks',
  '{"synthetic":true,"domains":["work"]}',null,a1);
 perform foundation.submit_interpretation(e,'fictional:edl3:visit:2','fixture',
 jsonb_build_object('domain','work','summary','Fictional EDL3 visit 2','job',job,
  'visit',jsonb_build_object('key','v2','state','DONE','start','2026-12-13T08:00:00-06:00','end','2026-12-13T09:00:00-06:00'),
  'time_marks',jsonb_build_array(
   jsonb_build_object('visit_key','v2','kind','ARRIVAL','at','2026-12-13T08:00:00-06:00','origin','INFERRED','basis','estimate'),
   jsonb_build_object('visit_key','v2','kind','DEPARTURE','at','2026-12-13T09:00:00-06:00','origin','INFERRED','basis','estimate'))));
 select visit_id into v from work.visit_current where job_id=j and visit_key='v2';
 select id into m from work.time_mark_status where visit_id=v and kind='ARRIVAL' and standing='PENDING';
 select id into m2 from work.time_mark_status where visit_id=v and kind='DEPARTURE' and standing='PENDING';
 p:=p||jsonb_build_object('input_event_id',e,'mark_ids',jsonb_build_array(m,m2),'attempt_ref','fictional:edl3:stale');
 r:=public.ariel_os_connector(k1,'call',jsonb_build_object('fn','work.reserve_time_group','args',p));
 if r#>>'{result,status}' is distinct from 'RESERVED' then raise exception 'EDL3 stale fixture reserve: %',r; end if;
 g:=(r#>>'{result,group_id}')::uuid; h:=r#>>'{result,manifest_hash}';
 select event_id into e from foundation.capture_event_internal('owner_confirmation','fictional:edl3:normal-w12','SYNTHETIC yes',
 jsonb_build_object('synthetic',true,'owner_confirmation',jsonb_build_object('time_mark_id',m,'answer','YES')),null,a2);
 if work.decide_time_mark(m,e)<>'CONFIRMED' then raise exception 'EDL3 normal W12 fallback failed'; end if;
 r:=public.ariel_os_connector(k1,'call',jsonb_build_object('fn','work.present_time_group','args',jsonb_build_object('group_id',g,'manifest_hash',h)));
 if r#>>'{result,status}' is distinct from 'STALE' or (select count(*) from foundation.learned_application)<>1 or exists(select 1 from work.time_group_delivery where group_id=g) then raise exception 'EDL3 stale group delivered: %',r; end if;
 if exists(select 1 from foundation.learned_application_review) or has_table_privilege('authenticated','work.time_group','SELECT')
    or has_function_privilege('service_role','work.decide_time_group(uuid,uuid)','EXECUTE') then raise exception 'EDL3 utility or privacy breach'; end if;
 raise notice 'EDL3 PASS: manifest reservation, concurrency dedup, reported delivery, distinct partial W12 reply, stale reservation, replay, no semantic verification';
end $edl3$;
