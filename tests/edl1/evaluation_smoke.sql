-- EDL1.4. Synthetic CI only, follows EDL2/3 fixture chain.
do $edl4$
declare k1 text; k2 text; a1 uuid; a2 uuid; r jsonb; c foundation.learned_rule_current%rowtype;
 e uuid; e2 uuid; bad uuid; first_input uuid; site uuid; j uuid; v uuid; m uuid; m2 uuid;
 g uuid; g1 uuid; h text; h1 text; p jsonb; q jsonb; feedback jsonb; case_map jsonb:='{}';
 groups uuid[]:='{}'; hashes text[]:='{}'; review_count int; idx int; day text; stamp timestamptz;
 job constant jsonb:='{"system":"internal","ref":"fictional-edl4","title":"Fictional EDL4","site":"Fictional EDL4 Site","unit":"1"}';
begin
 select access_key,agent_id into k1,a1 from foundation.connector_issue_key('edl4-fixture-a');
 select access_key,agent_id into k2,a2 from foundation.connector_issue_key('edl4-fixture-b');
 select * into c from foundation.learned_rule_current where lane='synthetic';
 select gg.id,gg.manifest_hash,gg.input_event_id into g1,h1,first_input from work.time_group gg join work.time_group_delivery d on d.group_id=gg.id where gg.rule_id=c.rule_id;
 if g1 is null or (foundation.edl_progress(c.rule_id,c.version)->>'verified_cases')::int<>0 then raise exception 'EDL4 technical receipt must not count'; end if;
 -- A W12 confirmation is not proof that grouping was useful.
 select id into bad from foundation.event where source_ref='fictional:edl3:partial';
 r:=public.ariel_os_connector(k1,'call',jsonb_build_object('fn','work.review_time_group','args',jsonb_build_object('group_id',g1,'evidence_event_ids',jsonb_build_array(bad))));
 if r->>'status' is distinct from 'error' then raise exception 'EDL4 operational confirmation counted'; end if;
 -- Expiry and explicit extension, rolled back synthetic clock fixture.
 begin
  select event_id into e from foundation.capture_event_internal('owner_confirmation','fictional:edl4:expiry-fixture','SYNTHETIC expiry',
   '{"synthetic":true}',null,a1);
  insert into foundation.learned_rule_transition(rule_id,version,seq,from_state,to_state,reason_code,origin_event_id,agent_id,proposal_hash,request_ref,effective_expires_at,recorded_at)
  values(c.rule_id,c.version,c.seq+1,'TEMPORARY','TEMPORARY','SYNTHETIC_CLOCK_FIXTURE',e,a1,c.definition_hash,'fictional:edl4:expire',clock_timestamp()-interval '1 day',clock_timestamp()-interval '31 days');
  if (select state from foundation.learned_rule_current where rule_id=c.rule_id)<>'SUSPENDED' then raise exception 'EDL4 expiry did not block'; end if;
  select event_id into e from foundation.capture_event_internal('owner_confirmation','fictional:edl4:extend','SYNTHETIC extend trial',
   jsonb_build_object('synthetic',true,'learning_control',jsonb_build_object('rule_id',c.rule_id,'version',c.version,'definition_hash',c.definition_hash,'action','EXTEND','days',10)),null,a1);
  r:=public.ariel_os_connector(k2,'call',jsonb_build_object('fn','foundation.control_learning','args',jsonb_build_object('owner_control_event_id',e)));
  if r#>>'{result,status}' is distinct from 'TEMPORARY' then raise exception 'EDL4 explicit extension: %',r; end if;
  raise exception using errcode='ZX001',message='rollback synthetic expiry fixture';
 exception when sqlstate 'ZX001' then null; end;
 -- Explicit uncertainty stays inconclusive and does not contribute.
 feedback:=jsonb_build_object('kind','OWNER_CONFIRMATION','cases',jsonb_build_object(g1::text,jsonb_build_object('manifest_hash',h1,'verdict','UNSURE')));
 select event_id into e from foundation.capture_event_internal('owner_confirmation','fictional:edl4:unsure','SYNTHETIC not sure grouping helped',
  jsonb_build_object('synthetic',true,'learning_feedback',feedback),null,a1);
 r:=public.ariel_os_connector(k2,'call',jsonb_build_object('fn','work.review_time_group','args',jsonb_build_object('group_id',g1,'evidence_event_ids',jsonb_build_array(e))));
 if r#>>'{result,outcome}' is distinct from 'INCONCLUSIVE' or r#>>'{result,progress,verified_cases}' is distinct from '0' then raise exception 'EDL4 unsure: %',r; end if;
 -- Later spontaneous literal owner feedback is contextual evidence.
 feedback:=jsonb_build_object('kind','INCIDENTAL_CONFIRMATION','cases',jsonb_build_object(g1::text,jsonb_build_object('manifest_hash',h1,'verdict','USEFUL')));
 stamp:=clock_timestamp();
 select event_id into e from foundation.capture_event_internal('owner_feedback','fictional:edl4:incidental','SYNTHETIC that exact grouped question was easier',
  jsonb_build_object('synthetic',true,'domains',jsonb_build_array('work'),'learning_feedback',feedback),stamp,a1);
 r:=public.ariel_os_connector(k2,'call',jsonb_build_object('fn','work.review_time_group','args',jsonb_build_object('group_id',g1,'evidence_event_ids',jsonb_build_array(e),'p_verified_agent_id',a1)));
 if r#>>'{result,outcome}' is distinct from 'VERIFIED' or r#>>'{result,progress,verified_cases}' is distinct from '1'
   or not exists(select 1 from foundation.learned_application_review where id=(r#>>'{result,review_id}')::uuid and reviewer_agent_id=a2) then raise exception 'EDL4 contextual: %',r; end if;
 -- Same source captured by a different agent is still the same review.
 select event_id into e2 from foundation.capture_event_internal('owner_feedback','fictional:edl4:incidental','SYNTHETIC that exact grouped question was easier',
  jsonb_build_object('synthetic',true,'domains',jsonb_build_array('work'),'learning_feedback',feedback),stamp,a2);
 r:=public.ariel_os_connector(k1,'call',jsonb_build_object('fn','work.review_time_group','args',jsonb_build_object('group_id',g1,'evidence_event_ids',jsonb_build_array(e2))));
 if r#>>'{result,status}' is distinct from 'EXISTING' or r#>>'{result,progress,verified_cases}' is distinct from '1' then raise exception 'EDL4 cross-agent replay: %',r; end if;
 -- Two distinct later contextual sources still contribute one case, not two.
 feedback:=jsonb_set(feedback,'{kind}','"EVENT_CORROBORATION"');
 stamp:=clock_timestamp();
 select event_id into e2 from foundation.capture_event_internal('owner_feedback','fictional:edl4:corroboration','SYNTHETIC I want the format from that group again',
  jsonb_build_object('synthetic',true,'domains',jsonb_build_array('work'),'learning_feedback',feedback),stamp,a1);
 r:=public.ariel_os_connector(k2,'call',jsonb_build_object('fn','work.review_time_group','args',jsonb_build_object('group_id',g1,'evidence_event_ids',jsonb_build_array(e,e2))));
 if r#>>'{result,outcome}' is distinct from 'VERIFIED' or r#>>'{result,progress,verified_cases}' is distinct from '1'
  or (select count(*) from foundation.learned_evidence where review_id=(r#>>'{result,review_id}')::uuid)<>2 then raise exception 'EDL4 multi-source review: %',r; end if;
 -- New synthetic visits; one group deliberately reuses the first case's input
 -- source and must not count as independent.
 site:=identity.register('site','Fictional EDL4 Site'); perform identity.register('unit','1',site);
 for idx in 1..3 loop
  day:='2026-12-'||(20+idx)::text;
  select event_id into e from foundation.capture_event_internal('fixture','fictional:edl4:visit:'||idx,'SYNTHETIC independent visit '||idx,
    '{"synthetic":true,"domains":["work"]}',null,a1);
  perform foundation.submit_interpretation(e,'fictional:edl4:visit:'||idx,'fixture',
   jsonb_build_object('domain','work','summary','Fictional EDL4 visit','job',job,
    'visit',jsonb_build_object('key','v'||idx,'state','DONE','start',day||'T08:00:00-06:00','end',day||'T09:00:00-06:00'),
    'time_marks',jsonb_build_array(jsonb_build_object('visit_key','v'||idx,'kind','ARRIVAL','at',day||'T08:00:00-06:00','origin','INFERRED','basis','estimate'),
     jsonb_build_object('visit_key','v'||idx,'kind','DEPARTURE','at',day||'T09:00:00-06:00','origin','INFERRED','basis','estimate'))));
  select job_id into j from work.find_job('internal','fictional-edl4');
  select visit_id into v from work.visit_current where job_id=j and visit_key='v'||idx;
  select id into m from work.time_mark_status where visit_id=v and kind='ARRIVAL' and standing='PENDING';
  select id into m2 from work.time_mark_status where visit_id=v and kind='DEPARTURE' and standing='PENDING';
  p:=jsonb_build_object('rule_id',c.rule_id,'version',c.version,'definition_hash',c.definition_hash,'input_event_id',case when idx=1 then first_input else e end,
    'mark_ids',jsonb_build_array(m,m2),'attempt_ref','fictional:edl4:group:'||idx);
  r:=public.ariel_os_connector(k1,'call',jsonb_build_object('fn','work.reserve_time_group','args',p));
  if r#>>'{result,status}' is distinct from 'RESERVED' then raise exception 'EDL4 reserve: %',r; end if;
  g:=(r#>>'{result,group_id}')::uuid; h:=r#>>'{result,manifest_hash}';
  groups:=array_append(groups,g); hashes:=array_append(hashes,h);
  r:=public.ariel_os_connector(k1,'call',jsonb_build_object('fn','work.present_time_group','args',jsonb_build_object('group_id',g,'manifest_hash',h)));
  if r#>>'{result,status}' is distinct from 'APPLIED' then raise exception 'EDL4 presentation: %',r; end if;
  case_map:=case_map||jsonb_build_object(g::text,jsonb_build_object('manifest_hash',h,'verdict','USEFUL'));
 end loop;
 -- Mixed grouped feedback must process the counterexample before positive
 -- cases, never transiently grade. Roll back this synthetic negative branch.
 begin
  feedback:=jsonb_build_object('kind','OWNER_CONFIRMATION','cases',jsonb_set(case_map,array[groups[1]::text,'verdict'],'"NOT_USEFUL"'));
  select event_id into e from foundation.capture_event_internal('owner_confirmation','fictional:edl4:mixed','SYNTHETIC one group failed, two helped',
   jsonb_build_object('synthetic',true,'learning_feedback',feedback),null,a1);
  r:=public.ariel_os_connector(k2,'call',jsonb_build_object('fn','work.review_time_group','args',jsonb_build_object('group_id',groups[3],'evidence_event_ids',jsonb_build_array(e))));
  if r#>>'{result,state}' is distinct from 'SUSPENDED' or r#>>'{result,progress,unresolved_contradictions}' is distinct from '1'
   or exists(select 1 from foundation.learned_rule_transition where rule_id=c.rule_id and to_state='PERMANENT') then raise exception 'EDL4 grouped negative did not prevent graduation: %',r; end if;
  raise exception using errcode='ZX002',message='rollback mixed feedback fixture';
 exception when sqlstate 'ZX002' then null; end;
 -- One grouped explicit response atomically covers exactly three named groups.
 -- Preserve a single source with three case-specific links.
 select event_id into e from foundation.capture_event_internal('owner_confirmation','fictional:edl4:manual-set','SYNTHETIC grouping was useful in all three specified cases',
  jsonb_build_object('synthetic',true,'learning_feedback',jsonb_build_object('kind','OWNER_CONFIRMATION','cases',case_map)),null,a2);
 r:=public.ariel_os_connector(k2,'call',jsonb_build_object('fn','work.review_time_group','args',jsonb_build_object('group_id',groups[1],'evidence_event_ids',jsonb_build_array(e))));
 if r#>>'{result,state}' is distinct from 'PERMANENT' or r#>>'{result,progress,verified_cases}' is distinct from '3'
   or r#>>'{result,progress,overlapping_cases_excluded}' is distinct from '1' or jsonb_array_length(r#>'{result,grouped_reviews}')<>3
   or (select technical_state from foundation.event_processing where event_id=e)<>'DONE'
   or (select count(*) from foundation.learned_rule_transition where rule_id=c.rule_id and to_state='PERMANENT')<>1 then raise exception 'EDL4 graduation: %',r; end if;
 -- A permanent rule still uses exactly the same typed presentation adapter.
 select event_id into e from foundation.capture_event_internal('fixture','fictional:edl4:permanent-visit','SYNTHETIC fourth independent visit',
   '{"synthetic":true,"domains":["work"]}',null,a1);
 perform foundation.submit_interpretation(e,'fictional:edl4:permanent-visit','fixture',
   jsonb_build_object('domain','work','summary','Fictional EDL4 visit','job',job,
    'visit',jsonb_build_object('key','v4','state','DONE','start','2026-12-24T08:00:00-06:00','end','2026-12-24T09:00:00-06:00'),
    'time_marks',jsonb_build_array(jsonb_build_object('visit_key','v4','kind','ARRIVAL','at','2026-12-24T08:00:00-06:00','origin','INFERRED','basis','estimate'),
     jsonb_build_object('visit_key','v4','kind','DEPARTURE','at','2026-12-24T09:00:00-06:00','origin','INFERRED','basis','estimate'))));
 select visit_id into v from work.visit_current where job_id=j and visit_key='v4';
 select id into m from work.time_mark_status where visit_id=v and kind='ARRIVAL' and standing='PENDING';
 select id into m2 from work.time_mark_status where visit_id=v and kind='DEPARTURE' and standing='PENDING';
 p:=p||jsonb_build_object('input_event_id',e,'mark_ids',jsonb_build_array(m,m2),'attempt_ref','fictional:edl4:permanent');
 r:=public.ariel_os_connector(k1,'call',jsonb_build_object('fn','work.reserve_time_group','args',p));
 if r#>>'{result,status}' is distinct from 'RESERVED' then raise exception 'EDL4 permanent reservation: %',r; end if;
 g:=(r#>>'{result,group_id}')::uuid; h:=r#>>'{result,manifest_hash}';
 r:=public.ariel_os_connector(k1,'call',jsonb_build_object('fn','work.present_time_group','args',jsonb_build_object('group_id',g,'manifest_hash',h)));
 if r#>>'{result,status}' is distinct from 'APPLIED' or exists(select 1 from work.time_mark_decision where time_mark_id in (m,m2))
  or not exists(select 1 from foundation.learned_application la join foundation.learned_rule_transition tt on tt.id=la.authorization_transition_id where la.id=(r#>>'{result,application_id}')::uuid and tt.to_state='PERMANENT') then raise exception 'EDL4 permanent authority: %',r; end if;
 -- A material contradiction from a distinct owner source suspends permanent.
 feedback:=jsonb_build_object('kind','OWNER_CONFIRMATION','cases',jsonb_build_object(groups[3]::text,jsonb_build_object('manifest_hash',hashes[3],'verdict','NOT_USEFUL')));
 select event_id into e from foundation.capture_event_internal('owner_confirmation','fictional:edl4:correction','SYNTHETIC that group actually confused me',
  jsonb_build_object('synthetic',true,'learning_feedback',feedback),null,a1);
 r:=public.ariel_os_connector(k2,'call',jsonb_build_object('fn','work.review_time_group','args',jsonb_build_object('group_id',groups[3],'evidence_event_ids',jsonb_build_array(e))));
 if r#>>'{result,state}' is distinct from 'SUSPENDED' or r#>>'{result,progress,unresolved_contradictions}' is distinct from '1'
  or r#>>'{result,progress,verified_cases}' is distinct from '2' then raise exception 'EDL4 contradiction: %',r; end if;
 r:=public.ariel_os_connector(k1,'call',jsonb_build_object('fn','work.reserve_time_group','args',p||'{"attempt_ref":"fictional:edl4:blocked"}'));
 if r#>>'{result,status}' is distinct from 'BLOCKED' then raise exception 'EDL4 suspended rule executes: %',r; end if;
 -- A later positive source cannot erase the contradiction.
 feedback:=jsonb_set(feedback,array['cases',groups[3]::text,'verdict'],'"USEFUL"');
 select event_id into e from foundation.capture_event_internal('owner_confirmation','fictional:edl4:positive-after','SYNTHETIC yes it helped later',
  jsonb_build_object('synthetic',true,'learning_feedback',feedback),null,a1);
 r:=public.ariel_os_connector(k2,'call',jsonb_build_object('fn','work.review_time_group','args',jsonb_build_object('group_id',groups[3],'evidence_event_ids',jsonb_build_array(e))));
 if r#>>'{result,state}' is distinct from 'SUSPENDED' or r#>>'{result,progress,unresolved_contradictions}' is distinct from '1' then raise exception 'EDL4 contradiction erased: %',r; end if;
 select event_id into e from foundation.capture_event_internal('owner_confirmation','fictional:edl4:revoke','SYNTHETIC revoke grouping',
  jsonb_build_object('synthetic',true,'learning_control',jsonb_build_object('rule_id',c.rule_id,'version',c.version,'definition_hash',c.definition_hash,'action','REVOKE')),null,a1);
 r:=public.ariel_os_connector(k2,'call',jsonb_build_object('fn','foundation.control_learning','args',jsonb_build_object('owner_control_event_id',e)));
 if r#>>'{result,status}' is distinct from 'RETIRED' then raise exception 'EDL4 revocation: %',r; end if;
 r:=public.ariel_os_connector(k1,'call',jsonb_build_object('fn','foundation.control_learning','args',jsonb_build_object('owner_control_event_id',e)));
 if r#>>'{result,replay}' is distinct from 'true' or (select state from foundation.learned_rule_current where rule_id=c.rule_id)<>'RETIRED' then raise exception 'EDL4 revoke replay: %',r; end if;
 r:=public.ariel_os_connector(k1,'call',jsonb_build_object('fn','work.reserve_time_group','args',p||'{"attempt_ref":"fictional:edl4:retired-block"}'));
 if r#>>'{result,status}' is distinct from 'BLOCKED' then raise exception 'EDL4 revoked rule executes: %',r; end if;
 if has_function_privilege('authenticated','work.review_time_group(uuid,uuid[],uuid)','EXECUTE') or
  has_function_privilege('service_role','foundation.control_learning(uuid,uuid)','EXECUTE') or
  exists(select 1 from foundation.connector_callable() where fn in ('foundation.edl_progress','foundation.edl_try_graduate','foundation.edl_source_keys')) then raise exception 'EDL4 unauthorized surface'; end if;
 raise notice 'EDL4 PASS: actual utility evidence, independent cases and replay, atomic mixed feedback, graduation, permanent application, expiry extension, contradiction and revocation';
end $edl4$;
