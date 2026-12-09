-- EDL1.2, synthetic only. Persisted in disposable CI to exercise B1 roundtrip.
do $edl$
declare k1 text; k2 text; a1 uuid; a2 uuid; r jsonb; e uuid; e2 uuid; bad uuid; rid uuid; h text; p jsonb; v text;
begin
 select access_key,agent_id into k1,a1 from foundation.connector_issue_key('edl2-fixture-a');
 select access_key,agent_id into k2,a2 from foundation.connector_issue_key('edl2-fixture-b');
 r:=public.ariel_os_connector(k1,'contract','{"area":"foundation.learning"}');
 if r->>'status' is distinct from 'ok' or not (r->'signatures' ? 'foundation.reserve_learning') then raise exception 'EDL2 contract: %',r; end if;
 r:=public.ariel_os_connector(k1,'call',jsonb_build_object('fn','foundation.capture_event_internal','args',
 jsonb_build_object('source_kind','fixture','source_ref','fictional:edl2:work','raw_text','SYNTHETIC: group confirmation questions','raw_payload','{"synthetic":true,"domains":["work"]}'::jsonb,'occurred_at',null)));
 e:=(r#>>'{result,0,event_id}')::uuid;
 if e is null then raise exception 'EDL2 capture: %',r; end if;
 select technical_state into v from foundation.event_processing where event_id=e;
 r:=public.ariel_os_connector(k1,'call',jsonb_build_object('fn','foundation.observe_learning','args',
 jsonb_build_object('origin_event_id',e,'submission_ref','fictional:edl2:observe','p_verified_agent_id',a2)));
 if r#>>'{result,status}' is distinct from 'OBSERVED' then raise exception 'EDL2 observe: %',r; end if;
 rid:=(r#>>'{result,rule_id}')::uuid; h:=r#>>'{result,definition_hash}';
 if rid is null or h is null or not exists(select 1 from foundation.learned_rule_version where rule_id=rid and created_by_agent=a1) then
  raise exception 'EDL2 server agent/hash failed'; end if;
 if (select technical_state from foundation.event_processing where event_id=e) is distinct from v then raise exception 'EDL2 evidence closed operational event'; end if;
 r:=public.ariel_os_connector(k2,'call',jsonb_build_object('fn','foundation.observe_learning','args',
 jsonb_build_object('origin_event_id',e,'submission_ref','fictional:edl2:observe2')));
 if r#>>'{result,status}' is distinct from 'EXISTING' or (r#>>'{result,rule_id}')::uuid<>rid
    or (select count(*) from foundation.learned_evidence where rule_id=rid)<>1 then raise exception 'EDL2 duplicate: %',r; end if;
 if jsonb_array_length(foundation.find_learning('work',false))<>0 then raise exception 'EDL2 fixture leaked to real lane'; end if;
 select event_id into bad from foundation.capture_event_internal('fixture','fictional:edl2:health','SYNTHETIC unrelated',
  '{"synthetic":true,"domains":["health"]}',null,a1);
 r:=public.ariel_os_connector(k1,'call',jsonb_build_object('fn','foundation.observe_learning','args',jsonb_build_object('origin_event_id',bad,'submission_ref','fictional:edl2:bad')));
 if r->>'status' is distinct from 'error' then raise exception 'EDL2 unrelated source accepted'; end if;
 p:=jsonb_build_object('rule_id',rid,'version',1,'definition_hash',h,'presentation_ref','fictional:edl2:p1');
 r:=public.ariel_os_connector(k1,'call',jsonb_build_object('fn','foundation.present_learning','args',p));
 if r->>'status' is distinct from 'error' then raise exception 'EDL2 unreserved presentation'; end if;
 r:=public.ariel_os_connector(k1,'call',jsonb_build_object('fn','foundation.reserve_learning','args',p));
 if r#>>'{result,status}' is distinct from 'RESERVED' then raise exception 'EDL2 reserve: %',r; end if;
 r:=public.ariel_os_connector(k2,'call',jsonb_build_object('fn','foundation.reserve_learning','args',p||'{"presentation_ref":"fictional:edl2:p2"}'));
 if r#>>'{result,status}' is distinct from 'ALREADY_RESERVED' then raise exception 'EDL2 duplicate presentation: %',r; end if;
 r:=public.ariel_os_connector(k2,'call',jsonb_build_object('fn','foundation.present_learning','args',p));
 if r->>'status' is distinct from 'error' then raise exception 'EDL2 wrong agent presented'; end if;
 r:=public.ariel_os_connector(k1,'call',jsonb_build_object('fn','foundation.present_learning','args',p));
 if r#>>'{result,status}' is distinct from 'PROPOSED' then raise exception 'EDL2 present: %',r; end if;
 r:=public.ariel_os_connector(k2,'call',jsonb_build_object('fn','foundation.present_learning','args',p));
 if r#>>'{result,status}' is distinct from 'ALREADY_PRESENTED' then raise exception 'EDL2 presentation replay: %',r; end if;
 -- A normal Work confirmation cannot authorize EDL; wrong hash is not accepted.
 select event_id into bad from foundation.capture_event_internal('owner_confirmation','fictional:edl2:other','SYNTHETIC yes','{"synthetic":true}',null,a2);
 r:=public.ariel_os_connector(k2,'call',jsonb_build_object('fn','foundation.decide_learning','args',jsonb_build_object('owner_confirmation_event_id',bad)));
 if r->>'status' is distinct from 'error' then raise exception 'EDL2 unrelated yes accepted'; end if;
 select event_id into bad from foundation.capture_event_internal('owner_confirmation','fictional:edl2:wrong-hash','SYNTHETIC yes',
 jsonb_build_object('synthetic',true,'learning_decision',p||jsonb_build_object('definition_hash',repeat('0',64),'answer','YES')),null,a2);
 r:=public.ariel_os_connector(k2,'call',jsonb_build_object('fn','foundation.decide_learning','args',jsonb_build_object('owner_confirmation_event_id',bad)));
 if r->>'status' is distinct from 'error' then raise exception 'EDL2 stale hash accepted'; end if;
 select event_id into bad from foundation.capture_event_internal('owner_confirmation','fictional:edl2:unsure','SYNTHETIC unsure',
 jsonb_build_object('synthetic',true,'learning_decision',p||'{"answer":"UNSURE"}'),null,a2);
 r:=public.ariel_os_connector(k2,'call',jsonb_build_object('fn','foundation.decide_learning','args',jsonb_build_object('owner_confirmation_event_id',bad)));
 if r#>>'{result,status}' is distinct from 'PENDING' or (select technical_state from foundation.event_processing where event_id=bad) is distinct from 'DONE' then raise exception 'EDL2 unsure: %',r; end if;
 select event_id into e2 from foundation.capture_event_internal('owner_confirmation','fictional:edl2:yes','SYNTHETIC yes, try grouping pending questions',
 jsonb_build_object('synthetic',true,'learning_decision',p||'{"answer":"YES"}'),null,a2);
 r:=public.ariel_os_connector(k2,'call',jsonb_build_object('fn','foundation.decide_learning','args',jsonb_build_object('owner_confirmation_event_id',e2,'p_verified_agent_id',a1)));
 if r#>>'{result,status}' is distinct from 'TEMPORARY' or r#>>'{result,execution_enabled}' is distinct from 'false' then raise exception 'EDL2 decision: %',r; end if;
 if not exists(select 1 from foundation.learned_rule_transition where rule_id=rid and to_state='TEMPORARY' and agent_id=a2 and origin_event_id=e2)
   or (select technical_state from foundation.event_processing where event_id=e2)<>'DONE' then raise exception 'EDL2 authorization provenance'; end if;
 r:=public.ariel_os_connector(k1,'call',jsonb_build_object('fn','foundation.decide_learning','args',jsonb_build_object('owner_confirmation_event_id',e2)));
 if r#>>'{result,replay}' is distinct from 'true' or (select count(*) from foundation.learned_rule_transition where rule_id=rid and to_state='TEMPORARY')<>1 then raise exception 'EDL2 authorization replay: %',r; end if;
 if (foundation.inspect_learning(rid,true)#>>'{rule,state}') is distinct from 'TEMPORARY' or exists(select 1 from foundation.learned_application)
    or exists(select 1 from foundation.learned_application_review) then raise exception 'EDL2 readback or unwanted application'; end if;
 if exists(select 1 from foundation.connector_callable() where fn in ('foundation.edl_lane','foundation.apply_learning','foundation.review_learning'))
    or has_table_privilege('service_role','foundation.learned_rule','SELECT')
    or has_function_privilege('authenticated','foundation.observe_learning(uuid,text,uuid)','EXECUTE') then raise exception 'EDL2 unauthorized surface'; end if;
 begin update foundation.learned_rule set family='PROCEDURE' where id=rid; raise exception 'EDL2 mutable rule'; exception when sqlstate '55000' then null; end;
 raise notice 'EDL2 PASS: durable discovery, two-agent dedup, reservation, exact owner decision, identity injection, no execution, isolation and immutable journal';
end $edl$;
