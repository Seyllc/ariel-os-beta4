-- Gate W6-exit acceptance (sql/036). Synthetic data only. Run after sql/036.
-- Replays, with fictional sites, the three real collisions of pilot W6 on
-- 2026-11-24/25, then the event-attention and incident-reopen paths.
do $w7$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-00000000c036';
 v_site uuid; v_e uuid; v_e2 uuid; v_e3 uuid; v_r text; v_case uuid; v_n integer;
 ja constant jsonb:='{"system":"internal","ref":"w7-a","title":"Furnace check","site":"Fictional Birch Lane","unit":"A"}';
 jb constant jsonb:='{"system":"internal","ref":"w7-b","title":"Flooring","site":"Fictional Birch Lane","unit":"B"}';
 jc constant jsonb:='{"system":"internal","ref":"w7-c","title":"Shower leak","site":"Fictional Birch Lane","unit":"C"}';
 jd constant jsonb:='{"system":"internal","ref":"w7-d","title":"Door","site":"Fictional Birch Lane","unit":"D"}';
begin
 v_site:=identity.register('site','Fictional Birch Lane');
 perform identity.register('unit','A',v_site);
 perform identity.register('unit','B',v_site);
 perform identity.register('unit','C',v_site);
 perform identity.register('unit','D',v_site);

 -- 1. Back-to-back real visits: A done 10:04-10:09 (default 45 min buffer),
 --    B done 10:19-12:09. Before 036 B hit visit_booking_no_overlap.
 select event_id into v_e from foundation.capture_event_internal('w7-chat','fictional:w7:a',
   'SYNTHETIC FICTION: done at A','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e,'fictional:w7:a:1','Agent W7 (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: A done','job',ja,
     'visit',jsonb_build_object('key','v1','state','DONE','start','2026-01-05T10:04:00-06:00','end','2026-01-05T10:09:00-06:00')));
 select event_id into v_e2 from foundation.capture_event_internal('w7-chat','fictional:w7:b',
   'SYNTHETIC FICTION: leaving B for lunch','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e2,'fictional:w7:b:1','Agent W7 (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: B morning done','job',jb,
     'visit',jsonb_build_object('key','v1','state','DONE','start','2026-01-05T10:19:00-06:00','end','2026-01-05T12:09:00-06:00')));
 if (select technical_state from foundation.event_processing where event_id=v_e2)<>'DONE' then
   raise exception 'W7 FAIL: a real visit after another real visit went to %',
     (select technical_state from foundation.event_processing where event_id=v_e2);
 end if;
 if exists(select 1 from work.visit_booking b join work.visit_current c on c.visit_id=b.visit_id
            where c.job_ref in ('w7-a','w7-b')
              and (b.firm or b.slot<>tstzrange(c.window_start,c.window_end))) then
   raise exception 'W7 FAIL: a DONE visit is firm or keeps a buffer';
 end if;
 raise notice 'W7 DONE PASS: back-to-back real visits are both DONE; DONE windows are exact and not firm';

 -- 2. Reservations still protected: CONFIRMED 13:00-14:00 is firm with its
 --    buffer; a CONFIRMED 14:10 is a CONFLICT question, not an incident.
 select event_id into v_e from foundation.capture_event_internal('w7-chat','fictional:w7:d1',
   'SYNTHETIC FICTION: D at 1 PM','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e,'fictional:w7:d1:1','Agent W7 (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: D confirmed','job',jd,
     'visit',jsonb_build_object('key','v1','state','CONFIRMED','start','2026-01-05T13:00:00-06:00','end','2026-01-05T14:00:00-06:00')));
 if not exists(select 1 from work.visit_booking b join work.visit_current c on c.visit_id=b.visit_id
                where c.job_ref='w7-d' and b.firm and upper(b.slot)='2026-01-05T14:45:00-06:00'::timestamptz) then
   raise exception 'W7 FAIL: CONFIRMED visit lost its firm booking + buffer';
 end if;
 select event_id into v_e from foundation.capture_event_internal('w7-chat','fictional:w7:d2',
   'SYNTHETIC FICTION: A again at 2:10','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e,'fictional:w7:d2:1','Agent W7 (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: A second visit','job',ja,
     'visit',jsonb_build_object('key','v2','state','CONFIRMED','start','2026-01-05T14:10:00-06:00','end','2026-01-05T15:00:00-06:00')));
 if (select technical_state from foundation.event_processing where event_id=v_e)<>'AWAITING_CONFIRMATION'
    or not exists(select 1 from work.visit_admission where event_id=v_e and outcome='CONFLICT') then
   raise exception 'W7 FAIL: confirmed overlap is not a CONFLICT question';
 end if;
 -- A CONFIRMED visit over a DONE window is also a conflict (real occupied time).
 select event_id into v_e from foundation.capture_event_internal('w7-chat','fictional:w7:d3',
   'SYNTHETIC FICTION: D at 11','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e,'fictional:w7:d3:1','Agent W7 (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: D over B','job',jd,
     'visit',jsonb_build_object('key','v2','state','CONFIRMED','start','2026-01-05T11:00:00-06:00','end','2026-01-05T11:30:00-06:00')));
 if not exists(select 1 from work.visit_admission where event_id=v_e and outcome='CONFLICT') then
   raise exception 'W7 FAIL: CONFIRMED over a DONE window was admitted';
 end if;
 raise notice 'W7 FIRM PASS: CONFIRMED keeps buffer and exclusion; overlaps with confirmed or done time are questions';

 -- 3. A stale CONFIRMED window (17:00-19:00) and the real later visit
 --    (19:30-23:10) on the same job: the real one is DONE, the stale one is
 --    reported by work.overdue_visits.
 select event_id into v_e from foundation.capture_event_internal('w7-chat','fictional:w7:c1',
   'SYNTHETIC FICTION: C at 5','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e,'fictional:w7:c1:1','Agent W7 (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: C diagnostic','job',jc,
     'visit',jsonb_build_object('key','diag','state','CONFIRMED','start','2026-01-06T17:00:00-06:00','end','2026-01-06T19:00:00-06:00')));
 select event_id into v_e from foundation.capture_event_internal('w7-chat','fictional:w7:c2',
   'SYNTHETIC FICTION: just left C','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e,'fictional:w7:c2:1','Agent W7 (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: C repair','job',jc,
     'visit',jsonb_build_object('key','repair','state','DONE','start','2026-01-06T19:30:00-06:00','end','2026-01-06T23:10:00-06:00','travel_buffer_minutes',0)));
 if (select technical_state from foundation.event_processing where event_id=v_e)<>'DONE' then
   raise exception 'W7 FAIL: real visit after a stale CONFIRMED window went to INCIDENT';
 end if;
 if not exists(select 1 from work.overdue_visits(12) where job_ref='w7-c' and visit_key='diag') then
   raise exception 'W7 FAIL: stale CONFIRMED visit not reported';
 end if;
 raise notice 'W7 OVERDUE PASS: the real visit is DONE; the stale window is a question in work.overdue_visits';

 -- 4. Attention: an unused waiting event shows; used or closed ones do not.
 select event_id into v_e from foundation.capture_event_internal('w7-note','fictional:w7:unused',
   'SYNTHETIC FICTION: random remark','{"synthetic":true}'::jsonb,null,v_agent);
 select event_id into v_e2 from foundation.capture_event_internal('w7-note','fictional:w7:used',
   'SYNTHETIC FICTION: open a case','{"synthetic":true}'::jsonb,null,v_agent);
 select event_id into v_e3 from foundation.capture_event_internal('w7-note','fictional:w7:context',
   'SYNTHETIC FICTION: just context','{"synthetic":true}'::jsonb,null,v_agent);
 v_case:=office.open_case('w7-case','OTHER','W7 synthetic case',v_e2);
 if (select count(*) from foundation.event_uses(v_e2) where used_in='office.cases')=0 then
   raise exception 'W7 FAIL: event_uses misses office.cases';
 end if;
 if foundation.close_as_context(v_e3,'Covered by a later event','Agent W7')<>'CLOSED'
    or foundation.close_as_context(v_e3,'Covered by a later event','Agent W7')<>'DUPLICATE' then
   raise exception 'W7 FAIL: close_as_context';
 end if;
 -- A DONE event is never reopened as context: refused (22023) before 054,
 -- a no-op DUPLICATE from 054 (AJ-01). Both stages must hold.
 begin
   if foundation.close_as_context(
       (select event_id from foundation.event_processing p join foundation.event e on e.id=p.event_id
         where e.source_ref='fictional:w7:a'),'not waiting','Agent W7')<>'DUPLICATE' then
     raise exception 'W7 FAIL: closed a DONE event as context';
   end if;
 exception when sqlstate '22023' then null; end;
 if not exists(select 1 from foundation.event_attention(0,true) where event_id=v_e)
    or exists(select 1 from foundation.event_attention(0,true) where event_id in (v_e2,v_e3))
    or exists(select 1 from foundation.event_attention(0,false) where event_id=v_e) then
   raise exception 'W7 FAIL: event_attention';
 end if;
 -- A use by Office leaves the state untouched before 060, and from 060 (EU1-01)
 -- that use finishes the event. Both stages must hold.
 if (to_regprocedure('foundation.settle_used_event(uuid,text,boolean)') is null
     and (select technical_state from foundation.event_processing where event_id=v_e2)<>'WAITING_INTERPRETATION')
    or (to_regprocedure('foundation.settle_used_event(uuid,text,boolean)') is not null
     and (select technical_state from foundation.event_processing where event_id=v_e2)<>'DONE') then
   raise exception 'W7 FAIL: technical state rewritten';
 end if;
 raise notice 'W7 ATTENTION PASS: unused waiting events show; used and closed ones do not; states untouched';

 -- 5. Reopen an incident: the latest revision is applied.
 select event_id into v_e from foundation.capture_event_internal('w7-chat','fictional:w7:inc',
   'SYNTHETIC FICTION: done at D','{"synthetic":true}'::jsonb,null,v_agent);
 update foundation.event_processing set technical_state='INCIDENT',
        incident_reason='{"sqlstate":"23P01","message":"synthetic"}' where event_id=v_e;
 perform foundation.submit_interpretation(v_e,'fictional:w7:inc:1','Agent W7 (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: D done','job',jd,
     'visit',jsonb_build_object('key','v3','state','DONE','start','2026-01-07T09:00:00-06:00','end','2026-01-07T10:00:00-06:00')));
 if (select technical_state from foundation.event_processing where event_id=v_e)<>'INCIDENT'
    or not exists(select 1 from foundation.event_attention(0,true) where event_id=v_e) then
   raise exception 'W7 FAIL: incident not held / not in attention';
 end if;
 v_r:=foundation.reopen_incident(v_e,'Cause fixed by 036','Agent W7');
 if v_r<>'DONE'
    or not exists(select 1 from work.visit_current where job_ref='w7-d' and visit_key='v3' and state='DONE')
    or (select detail->'previous_incident'->>'sqlstate' from foundation.event_note
         where event_id=v_e and kind='REOPENED')<>'23P01' then
   raise exception 'W7 FAIL: reopen_incident returned %',v_r;
 end if;
 begin
   perform foundation.reopen_incident(v_e,'again','Agent W7');
   raise exception 'W7 FAIL: reopened a DONE event';
 exception when sqlstate '22023' then null; end;
 begin
   update foundation.event_note set note='edited' where event_id=v_e;
   raise exception 'W7 FAIL: event_note editable';
 exception when sqlstate '55000' then null; end;
 if (select contract->>'attention' from foundation.capability where area='foundation.events') is null then
   raise exception 'W7 FAIL: contract does not point to event_attention';
 end if;
 raise notice 'W7 PASS: DONE visits are history, reservations stay firm, attention list, incident reopen';
end;
$w7$;
