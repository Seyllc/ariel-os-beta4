-- Gate W6a acceptance: the controlled real-data gate. The content here is
-- fictional; it only carries the pilot marker, to prove the real path.
-- Run after sql/023.
do $w6$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-00000000c012';
 v_s uuid; v_u uuid; v_e uuid; v_e2 uuid; v_c uuid; v_job uuid; v_visit uuid; v_m uuid;
 v_bad jsonb; v_r jsonb; v_st text;
begin
 -- 1. The gate is visible where agents read.
 if not exists(select 1 from foundation.pilot where pilot='W6' and closed_at is null and domains @> array['work','identity'])
    or foundation.index()->>'data_policy' not like '%pilot W6 (work, identity%) open%'
    or foundation.contract('foundation.events')#>>'{contract,data_policy}' not like '%{"pilot":"W6"}%' then
   raise exception 'W6 FAIL: gate not visible';
 end if;
 raise notice 'W6 VISIBLE PASS: pilot W6 open for work + identity; R1 and R2 say how to mark a real capture';

 -- 2. Capture refuses mixed, unknown and malformed pilot markers.
 foreach v_bad in array array['{"pilot":"W6","synthetic":true}','{"pilot":"W9"}','{"pilot":6}']::jsonb[] loop
   begin
     perform foundation.capture_event_internal('w6-bad','w6test:bad:'||md5(v_bad::text),'x',v_bad,null,v_agent);
     raise exception 'W6 FAIL: capture accepted %',v_bad;
   exception when sqlstate '22023' then null; end;
 end loop;
 if exists(select 1 from foundation.event where source_kind='w6-bad') then
   raise exception 'W6 FAIL: refused capture stored';
 end if;
 raise notice 'W6 CAPTURE PASS: pilot + synthetic, an unknown pilot and a non-text pilot are refused, nothing stored';

 -- 3. The real path end to end: screenshot text + hash, job, facts, visit.
 v_s:=identity.register('site','W6 Test Row');
 v_u:=identity.register('unit','1',v_s);
 if (select synthetic from identity.entity where id=v_s) is not null then
   raise exception 'W6 FAIL: new entity still asserts synthetic';
 end if;
 select event_id into v_e from foundation.capture_event_internal('screenshot','w6test:ticket-1',
   'Ticket 9001 | W6 Test Row 1 | Kitchen sink leaking under cabinet',
   '{"pilot":"W6","image_sha256":"0000000000000000000000000000000000000000000000000000000000000001"}'::jsonb,
   '2026-12-01T09:00:00-06:00',v_agent);
 perform foundation.submit_interpretation(v_e,'w6test:ticket-1:1','Agent P (unverified)',
   jsonb_build_object('domain','work','summary','Ticket 9001: sink leak',
     'job',jsonb_build_object('system','portal','ref','9001','title','Kitchen sink leak','site','W6 Test Row','unit','1'),
     'items',jsonb_build_array(jsonb_build_object('key','leak','kind','OBSERVATION','category','plumbing',
       'action','observe','summary','Leak under the kitchen sink','site','W6 Test Row','unit','1')),
     'visit',jsonb_build_object('key','v1','state','CONFIRMED',
       'start','2027-03-15T09:00:00-05:00','end','2027-03-15T10:00:00-05:00'),
     'time_marks',jsonb_build_array(jsonb_build_object('visit_key','v1','kind','ARRIVAL',
       'at','2027-03-15T09:05:00-05:00','origin','MESSAGE_TIME','basis','"here" at 9:05'))));
 select technical_state into v_st from foundation.event_processing where event_id=v_e;
 select job_id into v_job from work.job_current where system='portal' and ref='9001';
 if v_st<>'DONE' or v_job is null
    or (select count(*) from work.claim where source_event_id=v_e and synthetic=false
          and assertion_basis='agent_interpretation_of_pilot_source')<>1
    or exists(select 1 from work.claim where source_event_id=v_e and synthetic)
    or (select x.raw_text from foundation.event_source(v_e) x)<>'Ticket 9001 | W6 Test Row 1 | Kitchen sink leaking under cabinet'
    or (select count(*) from work.visit_current where job_id=v_job and state='CONFIRMED')<>1 then
   raise exception 'W6 FAIL: real path (state %, job %)',v_st,v_job;
 end if;
 v_r:=foundation.browse('work.history','{"site":"W6 Test Row"}');
 if v_r::text not like '%screenshot%' or v_r::text not like '%observed%' then
   raise exception 'W6 FAIL: provenance of a real fact %',left(v_r::text,300);
 end if;
 raise notice 'W6 REAL PASS: a pilot screenshot (text + hash, no image) -> DONE, job, fact marked pilot source, visit; provenance shows the channel';

 -- 4. The owner confirms a real time mark with a pilot confirmation.
 select visit_id into v_visit from work.visit_current where job_id=v_job and visit_key='v1';
 select time_mark_id into v_m from work.time_mark_inbox() where visit_id=v_visit and kind='ARRIVAL';
 select event_id into v_c from foundation.capture_event_internal('owner_confirmation','w6test:conf-1',
   'sí',jsonb_build_object('pilot','W6','owner_confirmation',
     jsonb_build_object('time_mark_id',v_m,'answer','YES')),null,v_agent);
 if v_m is null or work.decide_time_mark(v_m,v_c)<>'CONFIRMED' then
   raise exception 'W6 FAIL: owner confirmation on a pilot event';
 end if;
 raise notice 'W6 CONFIRM PASS: the owner''s answer, captured as a pilot event, confirms the real time mark';

 -- 5. Only the pilot's domains.
 select event_id into v_e2 from foundation.capture_event_internal('note','w6test:note-1',
   'personal note','{"pilot":"W6"}'::jsonb,null,v_agent);
 begin
   -- Directly, past the envelope validator: the pilot trigger is the last line.
   insert into foundation.interpretation(event_id,submission_ref,revision,reported_agent,interpretation,server_role_observed)
   values (v_e2,'w6test:note-1:1',1,'Agent P (unverified)','{"domain":"travelfx","summary":"x"}',current_user);
   raise exception 'W6 FAIL: pilot event interpreted outside its domains';
 exception when sqlstate '22023' then null; end;
 raise notice 'W6 DOMAIN PASS: a pilot event cannot be interpreted outside work/identity';

 -- 6. Kill switch: closing the pilot stops new captures and processing; no reopening.
 begin
   update foundation.pilot set closed_at=clock_timestamp(),close_reason='test' where pilot='W6';
   begin
     perform foundation.capture_event_internal('screenshot','w6test:after-close','x','{"pilot":"W6"}',null,v_agent);
     raise exception 'W6 FAIL: capture after close';
   exception when sqlstate '22023' then null; end;
   begin
     perform foundation.submit_interpretation(v_e2,'w6test:note-1:2','Agent P (unverified)',
       '{"domain":"work","summary":"x"}'::jsonb);
     raise exception 'W6 FAIL: interpretation after close';
   exception when sqlstate '22023' then null; end;
   if foundation.index()->>'data_policy' not like 'SYNTHETIC ONLY%' then
     raise exception 'W6 FAIL: index still says the pilot is open';
   end if;
   begin
     update foundation.pilot set closed_at=null,close_reason=null where pilot='W6';
     raise exception 'W6 FAIL: pilot reopened';
   exception when sqlstate '55000' then null; end;
   begin
     delete from foundation.pilot where pilot='W6';
     raise exception 'W6 FAIL: pilot deleted';
   exception when sqlstate '55000' then null; end;
   raise exception 'W6_ROLLBACK_CLOSE';
 exception when others then
   if sqlerrm<>'W6_ROLLBACK_CLOSE' then raise; end if;
 end;
 if (select closed_at from foundation.pilot where pilot='W6') is not null then
   raise exception 'W6 FAIL: close probe left behind';
 end if;
 raise notice 'W6 KILL PASS: closed pilot -> captures and interpretations refused, index back to synthetic only; no reopen, no delete';

 -- 7. No synthetic-only predicate is left; synthetic claims keep their basis.
 if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
            where n.nspname in ('foundation','identity','work')
              and p.proname not in ('event_admitted','claim_mark_origin')
              and (p.prosrc like '%"synthetic":true}''::jsonb%' or p.prosrc like '%->>''synthetic''%'))
    or exists(select 1 from work.claim c join foundation.event e on e.id=c.source_event_id
               where c.synthetic is distinct from (e.raw_payload @> '{"synthetic":true}'::jsonb)) then
   raise exception 'W6 FAIL: a synthetic-only predicate or a mislabeled claim';
 end if;
 raise notice 'W6 PASS: controlled real-data gate - pilot marker, refusals, real path, owner confirmation, domain limit, kill switch';
end;
$w6$;
