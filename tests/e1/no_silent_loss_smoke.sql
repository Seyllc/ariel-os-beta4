-- Gate E1 acceptance (sql/055): nothing a capture says is lost in silence.
-- Replays, with fictional data, the three real cases of 2026-12-04:
--   1. a second visit sent as another revision of an already DONE event;
--   2. a job held by an unknown equipment, reported as RECORDED;
--   3. the owner rejects that equipment and the event stays held.
-- Synthetic data only. Run after sql/055.
do $e1$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-00000000e054';
 v_site uuid; v_unit uuid; v_e uuid; v_e2 uuid; v_c uuid; v_prop uuid; v_st text; v_r record;
 v_job jsonb:='{"system":"internal","ref":"e1-windows","title":"SYNTHETIC windows","site":"Fictional E1 Lane","unit":"1"}';
begin
 v_site:=identity.register('site','Fictional E1 Lane');
 v_unit:=identity.register('unit','1',v_site);

 -- 1. A revision on a DONE event that carries a visit is refused, not ignored.
 select event_id into v_e from foundation.capture_event_internal('e1-chat','fictional:e1:two-days',
   'SYNTHETIC FICTION: worked Tuesday and Wednesday on the windows','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e,'fictional:e1:tue','Agent E (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC Tuesday','job',v_job,
     'visit','{"key":"v1","state":"DONE","start":"2032-05-04T09:30:00-05:00"}'::jsonb));
 select technical_state into v_st from foundation.event_processing where event_id=v_e;
 if v_st<>'DONE' then raise exception 'E1 FAIL: first revision not applied (%)',v_st; end if;
 begin
   perform foundation.submit_interpretation(v_e,'fictional:e1:wed','Agent E (unverified)',
     jsonb_build_object('domain','work','summary','SYNTHETIC Wednesday','job',v_job,
       'visit','{"key":"v2","state":"DONE","start":"2032-05-05T00:00:00-05:00"}'::jsonb));
   raise exception 'E1 FAIL: revision on a DONE event accepted and ignored';
 exception when sqlstate '22023' then null;
 end;
 if (select count(*) from foundation.interpretation where event_id=v_e)<>1 then
   raise exception 'E1 FAIL: refused revision was stored';
 end if;
 -- The way out works: its own capture applies the second day.
 select event_id into v_e2 from foundation.capture_event_internal('e1-chat','fictional:e1:wed',
   'SYNTHETIC FICTION: worked Wednesday','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e2,'fictional:e1:wed','Agent E (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC Wednesday','job',v_job,
     'visit','{"key":"v2","state":"DONE","start":"2032-05-05T00:00:00-05:00"}'::jsonb));
 if (select count(*) from work.visit_brief where job_ref='e1-windows')<>2 then
   raise exception 'E1 FAIL: second day not recorded from its own capture';
 end if;
 raise notice 'E1 DONE PASS: a second visit on a DONE event is refused (22023) and applies from its own capture';

 -- A claim_review, pending resolution or decision on a DONE event still passes the gate.
 begin
   perform foundation.submit_interpretation(v_e,'fictional:e1:pending-only','Agent E (unverified)',
     jsonb_build_object('domain','work','summary','SYNTHETIC follow-up','pending','[]'::jsonb));
 exception when sqlstate '22023' then
   if sqlerrm like '%would never be applied%' then
     raise exception 'E1 FAIL: pending-only revision refused on a DONE event';
   end if;
 end;
 raise notice 'E1 FOLLOW-UP PASS: revisions without job/visit/items/facts are not blocked on DONE events';

 -- 2. A job held by an unknown equipment is reported as held, not RECORDED.
 select event_id into v_e from foundation.capture_event_internal('e1-chat','fictional:e1:part',
   'SYNTHETIC FICTION: I gave them my used alternator','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e,'fictional:e1:part:r1','Agent E (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC used part sold',
     'job','{"system":"internal","ref":"e1-part","title":"SYNTHETIC part","site":"Fictional E1 Lane","unit":"1","state":{"state":"DONE"}}'::jsonb,
     'items',jsonb_build_array(jsonb_build_object('key','part','kind','OBSERVATION','category','mechanical',
       'action','report','site','Fictional E1 Lane','unit','1','equipment','Fictional used alternator',
       'summary','SYNTHETIC part sold','pending',jsonb_build_array('set_price')))));
 select * into v_r from work.operational_receipts(v_e,5) order by interpretation_revision desc limit 1;
 if v_r.technical_state<>'WAITING_IDENTITY' then
   raise exception 'E1 FAIL: fixture not held (%)',v_r.technical_state;
 end if;
 if v_r.domain_status<>'WAITING' or v_r.domain_effect<>'WAITING_IDENTITY' then
   raise exception 'E1 FAIL: held revision reported as % / %',v_r.domain_status,v_r.domain_effect;
 end if;
 if exists(select 1 from work.job where ref='e1-part') then
   raise exception 'E1 FAIL: held job written';
 end if;
 raise notice 'E1 HELD PASS: a job held by an unknown scope is WAITING / WAITING_IDENTITY, not RECORDED';

 -- 3. The owner rejects the equipment: receipts and attention say so at once.
 select id into v_prop from identity.proposal
  where source_event_id=v_e and status='OPEN' and entity_kind='equipment';
 if v_prop is null then raise exception 'E1 FAIL: no equipment proposal opened'; end if;
 select event_id into v_c from foundation.capture_event_internal('owner_confirmation','fictional:e1:no',
   'SYNTHETIC FICTION: no, it is a sale, not equipment',
   jsonb_build_object('synthetic',true,'owner_confirmation',jsonb_build_object('answer','NO','proposal_id',v_prop::text)),
   null,v_agent);
 perform identity.decide_proposal(v_prop,v_c);
 select * into v_r from work.operational_receipts(v_e,5) order by interpretation_revision desc limit 1;
 if v_r.domain_effect<>'IDENTITY_REJECTED' then
   raise exception 'E1 FAIL: rejected identity reported as %',v_r.domain_effect;
 end if;
 if not exists(select 1 from foundation.event_attention(24,true) a
                where a.event_id=v_e and a.reason like 'IDENTITY_REJECTED:%') then
   raise exception 'E1 FAIL: rejected identity not in event_attention right away';
 end if;
 -- A corrected revision (no equipment) releases it.
 perform foundation.submit_interpretation(v_e,'fictional:e1:part:r2','Agent E (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC used part sold, not equipment',
     'job','{"system":"internal","ref":"e1-part","title":"SYNTHETIC part","site":"Fictional E1 Lane","unit":"1","state":{"state":"DONE"}}'::jsonb,
     'items',jsonb_build_array(jsonb_build_object('key','part','kind','OBSERVATION','category','mechanical',
       'action','report','site','Fictional E1 Lane','unit','1','summary','SYNTHETIC part sold'))));
 select * into v_r from work.operational_receipts(v_e,5) order by interpretation_revision desc limit 1;
 if v_r.technical_state<>'DONE' or v_r.domain_status<>'APPLIED'
    or not exists(select 1 from work.job where ref='e1-part') then
   raise exception 'E1 FAIL: corrected revision did not release the event (% / %)',v_r.technical_state,v_r.domain_status;
 end if;
 if exists(select 1 from foundation.event_attention(24,true) a where a.event_id=v_e) then
   raise exception 'E1 FAIL: released event still in attention';
 end if;
 raise notice 'E1 REJECTED PASS: IDENTITY_REJECTED in receipts and attention at once; a corrected revision releases it';

 raise notice 'E1 PASS: no silent event loss';
end;
$e1$;
