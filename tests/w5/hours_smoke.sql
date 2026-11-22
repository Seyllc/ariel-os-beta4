-- W5 acceptance (docs/beta4/WORK_V1.md): arrival/departure marks with their
-- origin, owner confirmation of estimates, hours per visit, job and company
-- (time on site, no travel, no rounding). Synthetic data only. Run after sql/019.
-- Area entries of every domain (PR3 groups the R1 index by domain).
create or replace function pg_temp.areas_index() returns jsonb language sql stable as $f$
  select jsonb_build_object('areas',coalesce(jsonb_agg(a.value order by d.ordinality,a.ordinality),'[]'::jsonb))
    from jsonb_array_elements(foundation.index()->'domains') with ordinality d,
         jsonb_array_elements(foundation.index(d.value->>'domain')->'areas') with ordinality a
$f$;
do $w5$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-00000000c008';
 v_oak uuid; v_pine uuid; v_org_oak uuid; v_org_pine uuid;
 v_ja uuid; v_jb uuid; v_jc uuid; v_a1 uuid; v_a2 uuid; v_b1 uuid;
 v_e uuid; v_c uuid; v_i uuid; v_m_arr uuid; v_m_dep uuid; v_m_inf uuid;
 v_bad jsonb; v_boot jsonb; v_r text; v_n bigint; v_manual bigint;
 ja constant jsonb:='{"system":"buildium","ref":"900400","title":"Bathroom ceiling","site":"Fictional Oak Row","unit":"1"}';
 jb constant jsonb:='{"system":"internal","ref":"oak-2-paint","title":"Paint touch-up","site":"Fictional Oak Row","unit":"2"}';
 jc constant jsonb:='{"system":"internal","ref":"pine-1-door","title":"Door closer","site":"Fictional Pine Court","unit":"1"}';
begin
 v_oak:=identity.register('site','Fictional Oak Row');
 perform identity.register('unit','1',v_oak);
 perform identity.register('unit','2',v_oak);
 v_pine:=identity.register('site','Fictional Pine Court');
 perform identity.register('unit','1',v_pine);
 select event_id into v_e from foundation.capture_event_internal('w5-setup','fictional:w5:setup',
   'SYNTHETIC FICTION: Oak Row is managed by Oak PM; Pine Court by Pine Mgmt','{"synthetic":true}'::jsonb,null,v_agent);
 select entity_id into v_org_oak from identity.register_party('organization','Fictional Oak PM',
   '[{"kind":"email","value":"ops@oak-pm.test"}]','source_document',v_e);
 select entity_id into v_org_pine from identity.register_party('organization','Fictional Pine Mgmt',
   '[{"kind":"email","value":"ops@pine-mgmt.test"}]','source_document',v_e);
 perform identity.assert_relation(v_org_oak,'manages',v_oak,'source_document',v_e);
 perform identity.assert_relation(v_org_pine,'manages',v_pine,'source_document',v_e);

 -- Malformed marks are rejected at submission; nothing is stored.
 select event_id into v_e from foundation.capture_event_internal('w5-chat','fictional:w5:day1',
   'SYNTHETIC FICTION: got there at 8, left 11:30','{"synthetic":true}'::jsonb,'2026-12-07T11:35:00-06:00',v_agent);
 foreach v_bad in array array[
   '{"domain":"work","summary":"x","time_marks":[{"visit_key":"v1","kind":"ARRIVAL","at":"2026-12-07T08:00:00-06:00","origin":"STATED"}]}'::jsonb,
   jsonb_build_object('domain','work','summary','x','job',ja,'time_marks',jsonb_build_array(
     jsonb_build_object('visit_key','v1','kind','LUNCH','at','2026-12-07T08:00:00-06:00','origin','STATED'))),
   jsonb_build_object('domain','work','summary','x','job',ja,'time_marks',jsonb_build_array(
     jsonb_build_object('visit_key','v1','kind','ARRIVAL','at','2026-12-07T08:00:00-06:00','origin','GPS'))),
   jsonb_build_object('domain','work','summary','x','job',ja,'time_marks',jsonb_build_array(
     jsonb_build_object('visit_key','v1','kind','ARRIVAL','at','around eight','origin','STATED'))),
   jsonb_build_object('domain','work','summary','x','job',ja,'time_marks',jsonb_build_array(
     jsonb_build_object('visit_key','ghost','kind','ARRIVAL','at','2026-12-07T08:00:00-06:00','origin','STATED'))),
   jsonb_build_object('domain','work','summary','x','job',ja,'time_marks',jsonb_build_array(
     jsonb_build_object('visit_key','v1','kind','ARRIVAL','at','2026-12-07T08:00:00-06:00','origin','INFERRED'))),
   jsonb_build_object('domain','work','summary','x','job',ja,
     'visit',jsonb_build_object('key','v1','state','DONE','start','2026-12-07T08:00:00-06:00','end','2026-12-07T12:00:00-06:00'),
     'time_marks',jsonb_build_array(
       jsonb_build_object('visit_key','v1','kind','ARRIVAL','at','2026-12-07T11:00:00-06:00','origin','STATED'),
       jsonb_build_object('visit_key','v1','kind','DEPARTURE','at','2026-12-07T10:00:00-06:00','origin','STATED'))),
   jsonb_build_object('domain','work','summary','x','job',ja,
     'visit',jsonb_build_object('key','v1','state','DONE','start','2026-12-07T08:00:00-06:00','end','2026-12-07T12:00:00-06:00'),
     'time_marks',jsonb_build_array(
       jsonb_build_object('visit_key','v1','kind','ARRIVAL','at','2026-12-07T08:00:00-06:00','origin','STATED'),
       jsonb_build_object('visit_key','v1','kind','ARRIVAL','at','2026-12-07T08:10:00-06:00','origin','STATED')))
 ] loop
   begin
     perform foundation.submit_interpretation(v_e,'fictional:w5:bad','Agent P (unverified)',v_bad);
     raise exception 'W5 FAIL: malformed time marks accepted: %',left(v_bad::text,160);
   exception when sqlstate '22023' then null;
   end;
 end loop;
 if exists(select 1 from foundation.interpretation where event_id=v_e) then
   raise exception 'W5 FAIL: rejected time marks stored';
 end if;
 raise notice 'W5 ENVELOPE PASS: 8 malformed time-mark envelopes rejected, nothing stored';

 -- What the owner says counts directly.
 perform foundation.submit_interpretation(v_e,'fictional:w5:day1:1','Agent P (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: day 1 on site','job',ja,
     'visit',jsonb_build_object('key','v1','state','DONE','start','2026-12-07T08:00:00-06:00','end','2026-12-07T12:00:00-06:00'),
     'time_marks',jsonb_build_array(
       jsonb_build_object('visit_key','v1','kind','ARRIVAL','at','2026-12-07T08:00:00-06:00','origin','STATED'),
       jsonb_build_object('visit_key','v1','kind','DEPARTURE','at','2026-12-07T11:30:00-06:00','origin','STATED'))));
 select job_id into v_ja from work.find_job('buildium','900400');
 select visit_id into v_a1 from work.visit_current where job_id=v_ja and visit_key='v1';
 if (select technical_state from foundation.event_processing where event_id=v_e)<>'DONE'
    or (select hours_status||'/'||minutes from work.visit_hours where visit_id=v_a1)<>'COMPLETE/210'
    or (select organization from work.visit_hours where visit_id=v_a1)<>'Fictional Oak PM' then
   raise exception 'W5 FAIL: stated marks';
 end if;
 raise notice 'W5 STATED PASS: owner-stated 08:00-11:30 counts directly: 210 min, company inherited';

 -- Message times are estimates: they wait for the owner.
 select event_id into v_e from foundation.capture_event_internal('w5-sms','fictional:w5:day2',
   'SYNTHETIC FICTION: [1:05 PM] here | [4:20 PM] I''m all done for today','{"synthetic":true}'::jsonb,
   '2026-12-08T16:20:00-06:00',v_agent);
 perform foundation.submit_interpretation(v_e,'fictional:w5:day2:1','Agent P (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: day 2 from message times','job',ja,
     'visit',jsonb_build_object('key','v2','state','DONE','start','2026-12-08T13:00:00-06:00','end','2026-12-08T17:00:00-06:00'),
     'time_marks',jsonb_build_array(
       jsonb_build_object('visit_key','v2','kind','ARRIVAL','at','2026-12-08T13:05:00-06:00','origin','MESSAGE_TIME',
         'basis','"here" sent to the tenant at 1:05 PM'),
       jsonb_build_object('visit_key','v2','kind','DEPARTURE','at','2026-12-08T16:20:00-06:00','origin','MESSAGE_TIME',
         'basis','"I''m all done for today" at 4:20 PM'))));
 select visit_id into v_a2 from work.visit_current where job_id=v_ja and visit_key='v2';
 select time_mark_id into v_m_arr from work.time_mark_inbox() where visit_id=v_a2 and kind='ARRIVAL';
 select time_mark_id into v_m_dep from work.time_mark_inbox() where visit_id=v_a2 and kind='DEPARTURE';
 v_boot:=pg_temp.areas_index();
 if (select hours_status from work.visit_hours where visit_id=v_a2)<>'PENDING_CONFIRMATION'
    or (select minutes from work.visit_hours where visit_id=v_a2) is not null
    or v_m_arr is null or v_m_dep is null
    or (select question from work.time_mark_inbox() where time_mark_id=v_m_dep) not like '¿Te fuiste en Fictional Oak Row 1 a las 2026-12-08 16:20? (hora del mensaje:%'
    or ((select x.value->'n' from jsonb_array_elements(v_boot->'areas') x where x.value->>'area'='work.hours')->>'pending_time_marks')::int<>2
    or (select count(*) from work.time_mark_inbox())<>2
    or (select counted_minutes||'/'||complete_visits||'/'||incomplete_visits||'/'||pending_marks
          from work.job_hours(v_ja))<>'210/1/1/2' then
   raise exception 'W5 FAIL: message times not held as estimates';
 end if;
 raise notice 'W5 MESSAGE_TIME PASS: message times do not count until confirmed; inbox question, bootstrap and job totals say so';

 -- The owner: arrival yes; departure unsure, then no (left at 16:00).
 select event_id into v_c from foundation.capture_event_internal('owner_confirmation','fictional:w5:conf-arr',
   'sí, llegué a la 1:05',jsonb_build_object('synthetic',true,'owner_confirmation',
     jsonb_build_object('time_mark_id',v_m_arr,'answer','YES')),null,v_agent);
 v_r:=work.decide_time_mark(v_m_arr,v_c);
 if v_r<>'CONFIRMED' then raise exception 'W5 FAIL: arrival confirmation'; end if;
 v_r:=work.decide_time_mark(v_m_arr,v_c);
 if v_r<>'DUPLICATE' then raise exception 'W5 FAIL: replayed confirmation'; end if;
 select event_id into v_c from foundation.capture_event_internal('owner_confirmation','fictional:w5:conf-dep-unsure',
   'no me acuerdo',jsonb_build_object('synthetic',true,'owner_confirmation',
     jsonb_build_object('time_mark_id',v_m_dep,'answer','UNSURE')),null,v_agent);
 begin
   perform work.decide_time_mark(v_m_dep,v_c);
   raise exception 'W5 FAIL: UNSURE decided a time mark';
 exception when sqlstate '22023' then null; end;
 begin
   perform work.decide_time_mark(v_m_arr,v_c);
   raise exception 'W5 FAIL: confirmation for another mark accepted';
 exception when sqlstate '22023' then null; end;
 select event_id into v_c from foundation.capture_event_internal('owner_confirmation','fictional:w5:conf-dep-no',
   'no, me fui a las 4',jsonb_build_object('synthetic',true,'owner_confirmation',
     jsonb_build_object('time_mark_id',v_m_dep,'answer','NO')),null,v_agent);
 v_r:=work.decide_time_mark(v_m_dep,v_c);
 if v_r<>'REJECTED'
    or (select hours_status from work.visit_hours where visit_id=v_a2)<>'MISSING'
    or exists(select 1 from work.time_mark_inbox() where visit_id=v_a2) then
   raise exception 'W5 FAIL: rejected departure';
 end if;
 begin
   perform work.decide_time_mark(v_m_dep,(select id from foundation.event where source_ref='fictional:w5:conf-arr'));
   raise exception 'W5 FAIL: decided mark decided again';
 exception when sqlstate '22023' or sqlstate '23505' then null; end;
 -- The owner's own time is a new STATED mark (marks-only revision).
 select event_id into v_e from foundation.capture_event_internal('w5-chat','fictional:w5:day2-left',
   'SYNTHETIC FICTION: me fui a las 4','{"synthetic":true}'::jsonb,null,v_agent);
 select interpretation_id into v_i from foundation.submit_interpretation(v_e,'fictional:w5:day2-left:1','Agent P (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: owner says he left at 16:00','job',ja,
     'time_marks',jsonb_build_array(
       jsonb_build_object('visit_key','v2','kind','DEPARTURE','at','2026-12-08T16:00:00-06:00','origin','STATED'))));
 if (select hours_status||'/'||minutes||'/'||arrival_origin||'/'||departure_origin
       from work.visit_hours where visit_id=v_a2)<>'COMPLETE/175/MESSAGE_TIME/STATED'
    or not exists(select 1 from work.operational_receipts(v_e,10) r where r.interpretation_id=v_i
                   and r.domain_status='APPLIED' and r.domain_effect='TIME_MARK_RECORDED') then
   raise exception 'W5 FAIL: owner-stated departure';
 end if;
 begin
   perform work.decide_time_mark((select id from work.time_mark where source_interpretation_id=v_i),v_c);
   raise exception 'W5 FAIL: stated mark sent to confirmation';
 exception when sqlstate '22023' then null; end;
 raise notice 'W5 CONFIRM PASS: YES counts, UNSURE keeps waiting, NO excludes, the owner''s own time replaces it: 13:05-16:00 = 175 min';

 -- Inferred arrival on another job, confirmed.
 select event_id into v_e from foundation.capture_event_internal('w5-sms','fictional:w5:inferred',
   'SYNTHETIC FICTION: tenant of 2 yesterday: see you at 9 | owner: left 10:30','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e,'fictional:w5:inferred:1','Agent P (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: paint touch-up','job',jb,
     'visit',jsonb_build_object('key','v1','state','DONE','start','2026-12-09T09:00:00-06:00','end','2026-12-09T11:00:00-06:00'),
     'time_marks',jsonb_build_array(
       jsonb_build_object('visit_key','v1','kind','ARRIVAL','at','2026-12-09T09:00:00-06:00','origin','INFERRED',
         'basis','tenant said "see you at 9"'),
       jsonb_build_object('visit_key','v1','kind','DEPARTURE','at','2026-12-09T10:30:00-06:00','origin','STATED'))));
 select job_id into v_jb from work.find_job('internal','oak-2-paint');
 select visit_id into v_b1 from work.visit_current where job_id=v_jb and visit_key='v1';
 select time_mark_id into v_m_inf from work.time_mark_inbox() where visit_id=v_b1;
 if (select hours_status from work.visit_hours where visit_id=v_b1)<>'PENDING_CONFIRMATION'
    or (select question from work.time_mark_inbox() where time_mark_id=v_m_inf) not like '%(deducido:%' then
   raise exception 'W5 FAIL: inferred mark not held';
 end if;
 select event_id into v_c from foundation.capture_event_internal('owner_confirmation','fictional:w5:conf-inf',
   'sí, a las 9',jsonb_build_object('synthetic',true,'owner_confirmation',
     jsonb_build_object('time_mark_id',v_m_inf,'answer','YES')),null,v_agent);
 perform work.decide_time_mark(v_m_inf,v_c);
 if (select hours_status||'/'||minutes from work.visit_hours where visit_id=v_b1)<>'COMPLETE/90' then
   raise exception 'W5 FAIL: confirmed inferred arrival';
 end if;
 raise notice 'W5 INFERRED PASS: deduced arrival waits; confirmed -> 90 min';

 -- A later stated time corrects an earlier one without overwriting it.
 select event_id into v_e from foundation.capture_event_internal('w5-chat','fictional:w5:fix',
   'SYNTHETIC FICTION: actually I got to unit 1 at 8:15 on Monday','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e,'fictional:w5:fix:1','Agent P (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: arrival corrected','job',ja,
     'time_marks',jsonb_build_array(
       jsonb_build_object('visit_key','v1','kind','ARRIVAL','at','2026-12-07T08:15:00-06:00','origin','STATED'))));
 if (select minutes from work.visit_hours where visit_id=v_a1)<>195
    or (select count(*) from work.time_mark where visit_id=v_a1 and kind='ARRIVAL')<>2 then
   raise exception 'W5 FAIL: correction';
 end if;
 raise notice 'W5 CORRECTION PASS: newer stated arrival 08:15 replaces 08:00 (both kept): 195 min';

 -- Another company; totals by job and by company match a manual sum.
 select event_id into v_e from foundation.capture_event_internal('w5-chat','fictional:w5:pine',
   'SYNTHETIC FICTION: Pine Court door closer 2 to 3','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e,'fictional:w5:pine:1','Agent P (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: door closer','job',jc,
     'visit',jsonb_build_object('key','v1','state','DONE','start','2026-12-09T14:00:00-06:00','end','2026-12-09T15:00:00-06:00'),
     'time_marks',jsonb_build_array(
       jsonb_build_object('visit_key','v1','kind','ARRIVAL','at','2026-12-09T14:00:00-06:00','origin','STATED'),
       jsonb_build_object('visit_key','v1','kind','DEPARTURE','at','2026-12-09T15:00:00-06:00','origin','STATED'))));
 select job_id into v_jc from work.find_job('internal','pine-1-door');
 -- Manual: (11:30-08:15) + (16:00-13:05) + (10:30-09:00) for Oak; 15:00-14:00 for Pine.
 v_manual:=(extract(epoch from ('2026-12-07T11:30:00-06:00'::timestamptz-'2026-12-07T08:15:00-06:00'::timestamptz))
          + extract(epoch from ('2026-12-08T16:00:00-06:00'::timestamptz-'2026-12-08T13:05:00-06:00'::timestamptz))
          + extract(epoch from ('2026-12-09T10:30:00-06:00'::timestamptz-'2026-12-09T09:00:00-06:00'::timestamptz)))/60;
 if (select counted_minutes||'/'||counted_hours||'/'||complete_visits||'/'||incomplete_visits
       from work.job_hours(v_ja))<>'370/6.17/2/0'
    or (select counted_minutes from work.job_hours(v_jb))<>90
    or (select counted_minutes from work.job_hours(v_jc))<>60
    or (select counted_minutes from work.company_hours() where organization='Fictional Oak PM')<>v_manual
    or v_manual<>460
    or (select counted_hours||'/'||jobs from work.company_hours() where organization='Fictional Oak PM')<>'7.67/2'
    or (select counted_minutes from work.company_hours() where organization='Fictional Pine Mgmt')<>60
    or (select counted_minutes from work.company_hours('2026-12-08T00:00:00-06:00','2026-12-10T00:00:00-06:00')
         where organization='Fictional Oak PM')<>265 then
   raise exception 'W5 FAIL: totals by job/company';
 end if;
 raise notice 'W5 TOTALS PASS: job A 370 min (6.17 h, two visits), Oak PM 460 min = manual sum, Pine 60, date filter 265';

 -- A cancelled visit has no time on site; timeline, bootstrap, immutability.
 select event_id into v_e from foundation.capture_event_internal('w5-chat','fictional:w5:cancel',
   'SYNTHETIC FICTION: second paint visit cancelled','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e,'fictional:w5:cancel:1','Agent P (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: cancelled','job',jb,
     'visit',jsonb_build_object('key','v2','state','CANCELLED','reason','Tenant did it')));
 begin
   perform foundation.submit_interpretation(v_e,'fictional:w5:cancel:2','Agent P (unverified)',
     jsonb_build_object('domain','work','summary','x','job',jb,'time_marks',jsonb_build_array(
       jsonb_build_object('visit_key','v2','kind','ARRIVAL','at','2026-12-10T09:00:00-06:00','origin','STATED'))));
   raise exception 'W5 FAIL: time on a cancelled visit';
 exception when sqlstate '22023' then null; end;
 v_boot:=pg_temp.areas_index();
 if (select count(*) from work.job_timeline(v_ja) where entry_kind='time_mark')<>6
    or not (foundation.contract('work.hours')->'contract' ? 'envelope')
    or ((select x.value->'n' from jsonb_array_elements(v_boot->'areas') x where x.value->>'area'='work.hours')->>'pending_time_marks')::int<>0
    or (select incomplete_visits from work.job_hours(v_jb))<>0 then
   raise exception 'W5 FAIL: cancelled / timeline / bootstrap';
 end if;
 begin
   update work.time_mark set at=at+interval '1 hour' where visit_id=v_a1;
   raise exception 'W5 FAIL: time mark editable';
 exception when sqlstate '55000' then null; end;
 begin
   delete from work.time_mark_decision where time_mark_id=v_m_arr;
   raise exception 'W5 FAIL: decision deletable';
 exception when sqlstate '55000' then null; end;
 raise notice 'W5 PASS: time marks with origin, owner confirmation, hours on site by visit, job and company';
end;
$w5$;
