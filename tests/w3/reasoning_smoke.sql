-- W3b acceptance (docs/beta4/WORK_V1.md, gate W3): typed facts, hypotheses
-- with evidence, typed follow-ups and third-party decisions on a fictional
-- multi-day job. Synthetic data only. Run after sql/017.
-- Area entries of every domain (PR3 groups the R1 index by domain).
create or replace function pg_temp.areas_index() returns jsonb language sql stable as $f$
  select jsonb_build_object('areas',coalesce(jsonb_agg(a.value order by d.ordinality,a.ordinality),'[]'::jsonb))
    from jsonb_array_elements(foundation.index()->'domains') with ordinality d,
         jsonb_array_elements(foundation.index(d.value->>'domain')->'areas') with ordinality a
$f$;
do $w3b$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-00000000c006';
 v_site uuid; v_2a uuid; v_3a uuid; v_org uuid; v_other uuid;
 v_e1 uuid; v_e2 uuid; v_e3 uuid; v_e4 uuid; v_e5 uuid; v_e6 uuid; v_e7 uuid; v_ex uuid;
 v_i4 uuid; v_job uuid;
 v_h1 uuid; v_h2 uuid; v_obs1 uuid; v_obs3a uuid; v_far uuid;
 v_p_texture uuid; v_p_ladder uuid; v_p_route uuid; v_p_finish uuid;
 v_bad jsonb; v_boot jsonb; v_r record;
 v_job_env constant jsonb:='{"system":"internal","ref":"cedar-2a-ceiling","title":"Bathroom ceiling and exhaust","site":"Fictional Cedar Court","unit":"2A"}';
begin
 v_site:=identity.register('site','Fictional Cedar Court');
 v_2a:=identity.register('unit','2A',v_site);
 v_3a:=identity.register('unit','3A',v_site);
 v_other:=identity.register('site','Fictional Far Lot');
 perform identity.register('unit','1',v_other);

 -- Day 1: patch and first coat; two hypotheses; typed follow-ups.
 select event_id into v_e1 from foundation.capture_event_internal('w3b-chat','fictional:w3b:day1',
   'SYNTHETIC FICTION: 2A bathroom ceiling stained and soft. Cut out, patched, first coat of compound. Wet insulation: condensation from below or a leak from 3A? Need a tall ladder if the vent goes through the chimney.',
   '{"synthetic":true}'::jsonb,'2026-11-16T09:00:00-06:00',v_agent);
 select entity_id into v_org from identity.register_party('organization','Fictional Cedar PM',
   '[{"kind":"email","value":"ops@cedar-pm.test"}]','source_document',v_e1);
 perform identity.assert_relation(v_org,'manages',v_site,'source_document',v_e1);
 perform identity.assert_relation(v_3a,'above',v_2a,'source_document',v_e1);

 -- Malformed envelopes are rejected at submission; nothing is stored.
 foreach v_bad in array array[
   '{"domain":"work","summary":"x","items":[{"key":"a","category":"c","action":"a","summary":"s","site":"Fictional Cedar Court","unit":"2A","kind":"GUESS"}]}',
   '{"domain":"work","summary":"x","items":[{"key":"a","category":"c","action":"a","summary":"s","site":"Fictional Cedar Court","unit":"2A","pending":[{"key":"r","type":"DECISION","options":["only one"],"decider":"managers","reason":"why"}]}]}',
   '{"domain":"work","summary":"x","items":[{"key":"a","category":"c","action":"a","summary":"s","site":"Fictional Cedar Court","unit":"2A","pending":[{"key":"r","type":"DECISION","options":["A","B"],"reason":"why"}]}]}',
   '{"domain":"work","summary":"x","items":[{"key":"a","category":"c","action":"a","summary":"s","site":"Fictional Cedar Court","unit":"2A","pending":[{"key":"r","type":"DECISION","options":["A","a"],"decider":"managers","reason":"why"}]}]}',
   '{"domain":"work","summary":"x","items":[{"key":"a","category":"c","action":"a","summary":"s","site":"Fictional Cedar Court","unit":"2A","pending":[{"key":"r","type":"RESOURCE","reason":"why"}]}]}',
   '{"domain":"work","summary":"x","items":[{"key":"a","category":"c","action":"a","summary":"s","site":"Fictional Cedar Court","unit":"2A","pending":[{"key":"r","type":"VERIFY","options":["A","B"]}]}]}',
   '{"domain":"work","summary":"x","items":[{"key":"a","category":"c","action":"a","summary":"s","site":"Fictional Cedar Court","unit":"2A","pending":[{"key":"r","type":"LATER"}]}]}',
   '{"domain":"work","summary":"x","hypothesis_updates":[{"hypothesis_claim_id":"not-a-uuid","status":"OPEN","rationale":"r"}]}'
 ] loop
   begin
     perform foundation.submit_interpretation(v_e1,'fictional:w3b:bad','Agent L (unverified)',v_bad);
     raise exception 'W3b FAIL: malformed envelope accepted: %',left(v_bad::text,160);
   exception when sqlstate '22023' then null;
   end;
 end loop;
 if exists(select 1 from foundation.interpretation where event_id=v_e1) then
   raise exception 'W3b FAIL: rejected envelope stored';
 end if;
 raise notice 'W3b ENVELOPE PASS: 8 malformed kinds/typed follow-ups/updates rejected, nothing stored';

 perform foundation.submit_interpretation(v_e1,'fictional:w3b:day1a','Agent L (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: day 1 patch','job',
     v_job_env||'{"state":{"state":"IN_PROGRESS"}}','items',jsonb_build_array(
     jsonb_build_object('key','stain','kind','OBSERVATION','category','drywall','action','observe',
       'summary','Ceiling stained and soft; insulation above is wet','site','Fictional Cedar Court','unit','2A'),
     jsonb_build_object('key','patch','kind','ACTION','category','drywall','action','patch',
       'summary','Cut out and patched the ceiling','site','Fictional Cedar Court','unit','2A',
       'pending',jsonb_build_array('texture_and_paint')),
     jsonb_build_object('key','coat1','kind','ACTION','category','drywall','action','compound_coat',
       'summary','First coat of compound','site','Fictional Cedar Court','unit','2A'),
     jsonb_build_object('key','h-condensation','kind','HYPOTHESIS','category','moisture','action','diagnose',
       'summary','Condensation from below: bathroom has no working exhaust','site','Fictional Cedar Court','unit','2A',
       'pending',jsonb_build_array(jsonb_build_object('key','tall-ladder','type','RESOURCE',
         'resource','Tall ladder','reason','A chimney vent route needs it; none until tomorrow'))),
     jsonb_build_object('key','h-leak-above','kind','HYPOTHESIS','category','moisture','action','diagnose',
       'summary','Leak from unit 3A above','site','Fictional Cedar Court','unit','2A'))));
 select job_id into v_job from work.find_job('internal','cedar-2a-ceiling');
 select id into v_h1 from work.claim where source_event_id=v_e1 and item_key='h-condensation';
 select id into v_h2 from work.claim where source_event_id=v_e1 and item_key='h-leak-above';
 select id into v_obs1 from work.claim where source_event_id=v_e1 and item_key='stain';
 select pending_id into v_p_texture from work.pending_typed where source_event_id=v_e1 and pending_key='texture_and_paint';
 select pending_id into v_p_ladder from work.pending_typed where source_event_id=v_e1 and pending_key='tall-ladder';
 if v_job is null or v_h1 is null or v_h2 is null
    or (select technical_state from foundation.event_processing where event_id=v_e1)<>'DONE'
    or (select fact_kind from work.claim where id=v_h1)<>'HYPOTHESIS'
    or (select fact_kind from work.claim where id=v_obs1)<>'OBSERVATION'
    or (select count(*) from work.current_claims('Fictional Cedar Court','2A'))<>3
    or exists(select 1 from work.current_claims('Fictional Cedar Court','2A') where target_claim_id in (v_h1,v_h2))
    or (select count(*) from work.history('Fictional Cedar Court','2A'))<>3
    or (select count(*) from work.hypothesis_list(null,'Fictional Cedar Court','2A') where status='OPEN')<>2
    or (select pending_type from work.pending_typed where pending_id=v_p_texture)<>'VERIFY'
    or (select pending_type||'/'||resource from work.pending_typed where pending_id=v_p_ladder)<>'RESOURCE/Tall ladder' then
   raise exception 'W3b FAIL: day 1 kinds, hypotheses and typed follow-ups';
 end if;
 raise notice 'W3b KINDS PASS: 1 observation + 2 actions are facts; 2 hypotheses OPEN and absent from current_claims/history';

 -- Day 2: partial visit; the exhaust route waits on the managers' decision.
 select event_id into v_e2 from foundation.capture_event_internal('w3b-chat','fictional:w3b:day2',
   'SYNTHETIC FICTION: ran out of time, back tomorrow early for texture and paint. Exhaust route: joists to the brick wall, siding above the window (3 ft code) or the chimney. Managers decide. Tenant picks the finish.',
   '{"synthetic":true}'::jsonb,'2026-11-17T16:30:00-06:00',v_agent);
 perform foundation.submit_interpretation(v_e2,'fictional:w3b:day2a','Agent L (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: partial visit','job',
     v_job_env||'{"state":{"state":"WAITING","reason":"managers choose the exhaust route"}}','items',jsonb_build_array(
     jsonb_build_object('key','coat2','kind','ACTION','category','drywall','action','compound_coat',
       'summary','Second coat; out of time, back tomorrow','site','Fictional Cedar Court','unit','2A',
       'pending',jsonb_build_array(
         jsonb_build_object('key','exhaust-route','type','DECISION','label','Exhaust vent route',
           'options',jsonb_build_array('Through the joists to the brick wall',
                                       'Through the siding above the window','Through the chimney'),
           'decider','Client managers group','reason','Each route changes cost and code clearance (3 ft from the window)'),
         jsonb_build_object('key','paint-finish','type','DECISION',
           'options',jsonb_build_array('Flat','Eggshell'),'decider','Tenant','reason','Tenant preference'))))));
 select pending_id into v_p_route from work.pending_typed where source_event_id=v_e2 and pending_key='exhaust-route';
 select pending_id into v_p_finish from work.pending_typed where source_event_id=v_e2 and pending_key='paint-finish';
 v_boot:=pg_temp.areas_index();
 if (select internal_state from work.job_current where job_id=v_job)<>'WAITING'
    or (select count(*) from work.pending_board('OPEN','DECISION','Fictional Cedar Court','2A'))<>2
    or (select jsonb_array_length(options) from work.pending_typed where pending_id=v_p_route)<>3
    or (select decider from work.pending_typed where pending_id=v_p_route)<>'Client managers group'
    or (select pending_label from work.pending_typed where pending_id=v_p_route)<>'Exhaust vent route'
    or ((select x.value->'n' from jsonb_array_elements(v_boot->'areas') x where x.value->>'area'='work.facts')->>'open_decisions')::int<>2
    or not exists(select 1 from work.job_timeline(v_job) where entry_kind='pending_opened'
                   and detail->>'pending_type'='DECISION' and (detail->>'pending_id')::uuid=v_p_route) then
   raise exception 'W3b FAIL: decision follow-up with options and decider';
 end if;
 raise notice 'W3b DECISION-OPEN PASS: job WAITING; route decision with 3 options, decider and reason in board, bootstrap and timeline';

 -- Day 3: photos of other cavities and of the unit above move the hypotheses.
 select event_id into v_e3 from foundation.capture_event_internal('w3b-chat','fictional:w3b:photos',
   'SYNTHETIC FICTION: other cavities dry, only the one over the shower is wet. 3A has no plumbing over that spot.',
   '{"synthetic":true}'::jsonb,'2026-11-18T08:10:00-06:00',v_agent);
 -- Evidence on another site, or a hypothesis as evidence, is refused.
 select event_id into v_ex from foundation.capture_event_internal('w3b-chat','fictional:w3b:far',
   'SYNTHETIC FICTION: unrelated dry wall at the far lot','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_ex,'fictional:w3b:far1','Agent L (unverified)',
   '{"domain":"work","summary":"SYNTHETIC: far","items":[{"key":"dry","kind":"OBSERVATION","category":"drywall","action":"observe","summary":"Dry wall","site":"Fictional Far Lot","unit":"1"}]}');
 select id into v_far from work.claim where source_event_id=v_ex;
 foreach v_bad in array array[
   jsonb_build_object('domain','work','summary','x','hypothesis_updates',jsonb_build_array(
     jsonb_build_object('hypothesis_claim_id',v_obs1,'status','OPEN','rationale','not a hypothesis'))),
   jsonb_build_object('domain','work','summary','x','hypothesis_updates',jsonb_build_array(
     jsonb_build_object('hypothesis_claim_id',v_h1,'status','FAVORED','rationale','no evidence'))),
   jsonb_build_object('domain','work','summary','x','hypothesis_updates',jsonb_build_array(
     jsonb_build_object('hypothesis_claim_id',v_h1,'status','FAVORED','rationale','r','evidence_claims',jsonb_build_array(v_h2)))),
   jsonb_build_object('domain','work','summary','x','hypothesis_updates',jsonb_build_array(
     jsonb_build_object('hypothesis_claim_id',v_h1,'status','FAVORED','rationale','r','evidence_claims',jsonb_build_array(v_far)))),
   jsonb_build_object('domain','work','summary','x','hypothesis_updates',jsonb_build_array(
     jsonb_build_object('hypothesis_claim_id',v_h1,'status','FAVORED','rationale','r','evidence_items',jsonb_build_array('ghost'))))
 ] loop
   begin
     perform foundation.submit_interpretation(v_e3,'fictional:w3b:badh','Agent L (unverified)',v_bad);
     raise exception 'W3b FAIL: invalid hypothesis update accepted: %',left(v_bad::text,160);
   exception when sqlstate '22023' then null;
   end;
 end loop;
 perform foundation.submit_interpretation(v_e3,'fictional:w3b:photos1','Agent L (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: cavity photos','job',v_job_env,
     'items',jsonb_build_array(
       jsonb_build_object('key','dry-cavities','kind','OBSERVATION','category','moisture','action','observe',
         'summary','Other cavities dry; only the one over the shower is wet','site','Fictional Cedar Court','unit','2A'),
       jsonb_build_object('key','no-plumbing-above','kind','OBSERVATION','category','moisture','action','observe',
         'summary','No plumbing over the stained spot','site','Fictional Cedar Court','unit','3A')),
     'hypothesis_updates',jsonb_build_array(
       jsonb_build_object('hypothesis_claim_id',v_h1,'status','FAVORED',
         'rationale','Moisture only over the shower points to condensation',
         'evidence_items',jsonb_build_array('dry-cavities'),'evidence_claims',jsonb_build_array(v_obs1)))));
 select id into v_obs3a from work.claim where source_event_id=v_e3 and item_key='no-plumbing-above';
 select * into v_r from work.hypothesis_current where hypothesis_claim_id=v_h1;
 if (select technical_state from foundation.event_processing where event_id=v_e3)<>'DONE'
    or v_r.status<>'FAVORED' or jsonb_array_length(v_r.evidence)<>2
    or not exists(select 1 from jsonb_array_elements(v_r.evidence) x where x.value->>'fact_kind'='OBSERVATION'
                   and x.value->>'summary' like 'Other cavities dry%')
    or (select status from work.hypothesis_current where hypothesis_claim_id=v_h2)<>'OPEN' then
   raise exception 'W3b FAIL: hypothesis favored by evidence';
 end if;
 -- Assessment-only revision, evidence from the unit above (same site).
 select event_id into v_e4 from foundation.capture_event_internal('w3b-chat','fictional:w3b:discard',
   'SYNTHETIC FICTION: so it is not coming from 3A','{"synthetic":true}'::jsonb,null,v_agent);
 select interpretation_id into v_i4 from foundation.submit_interpretation(v_e4,'fictional:w3b:discard1','Agent L (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: leak from above discarded','hypothesis_updates',jsonb_build_array(
     jsonb_build_object('hypothesis_claim_id',v_h2,'status','DISCARDED',
       'rationale','Unit above has no plumbing over the spot','evidence_claims',jsonb_build_array(v_obs3a)))));
 if (select status from work.hypothesis_current where hypothesis_claim_id=v_h2)<>'DISCARDED'
    or (select technical_state from foundation.event_processing where event_id=v_e4)<>'DONE'
    or not exists(select 1 from work.operational_receipts(v_e4,10) r where r.interpretation_id=v_i4
                   and r.domain_status='APPLIED' and r.domain_effect='HYPOTHESIS_ASSESSED')
    or (select count(*) from work.hypothesis_list()) <> 1
    or (select count(*) from work.hypothesis_list('ALL','Fictional Cedar Court')) <> 2
    or exists(select 1 from work.current_claims('Fictional Cedar Court') where target_claim_id in (v_h1,v_h2))
    or (select count(*) from work.job_timeline(v_job) where entry_kind='hypothesis')<>2
    or (select count(*) from work.job_timeline(v_job) where entry_kind='hypothesis_assessed')<>2
    or exists(select 1 from work.job_timeline(v_job) where entry_kind='work_claim'
               and (detail->>'claim_id')::uuid in (v_h1,v_h2)) then
   raise exception 'W3b FAIL: discarded hypothesis / receipts / timeline';
 end if;
 raise notice 'W3b HYPOTHESES PASS: one FAVORED by 2 observations, one DISCARDED by evidence from the unit above; neither became a fact';

 -- Day 3: managers decide; closing a DECISION requires the chosen option.
 select event_id into v_e5 from foundation.capture_event_internal('w3b-sms','fictional:w3b:decided',
   'SYNTHETIC FICTION: managers: go through the chimney. Tenant: satin please.','{"synthetic":true}'::jsonb,null,v_agent);
 foreach v_bad in array array[
   jsonb_build_object('domain','work','summary','x','job',v_job_env,'resolved_pending_ids',jsonb_build_array(v_p_route)),
   jsonb_build_object('domain','work','summary','x','job',v_job_env,'resolved_pending_ids',jsonb_build_array(v_p_route),
     'decision_outcomes',jsonb_build_array(jsonb_build_object('pending_id',v_p_route,'chosen','x'),
                                           jsonb_build_object('pending_id',v_p_finish,'chosen','y'))),
   jsonb_build_object('domain','work','summary','x','job',v_job_env,'resolved_pending_ids',jsonb_build_array(v_p_texture),
     'decision_outcomes',jsonb_build_array(jsonb_build_object('pending_id',v_p_texture,'chosen','x')))
 ] loop
   begin
     perform foundation.submit_interpretation(v_e5,'fictional:w3b:badd','Agent L (unverified)',v_bad);
     raise exception 'W3b FAIL: invalid decision closure accepted: %',left(v_bad::text,160);
   exception when sqlstate '22023' then null;
   end;
 end loop;
 if exists(select 1 from foundation.interpretation where event_id=v_e5) then
   raise exception 'W3b FAIL: rejected decision closure stored';
 end if;
 perform foundation.submit_interpretation(v_e5,'fictional:w3b:decided1','Agent L (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: managers chose the chimney; tenant chose satin',
     'job',v_job_env||'{"state":{"state":"SCHEDULED","reason":"tomorrow with the tall ladder"}}',
     'resolved_pending_ids',jsonb_build_array(v_p_route,v_p_finish),
     'decision_outcomes',jsonb_build_array(
       jsonb_build_object('pending_id',v_p_route,'chosen','through the chimney','decided_by','Manager Sigma'),
       jsonb_build_object('pending_id',v_p_finish,'chosen','Satin','decided_by','Tenant'))));
 if (select status||'/'||chosen||'/'||matched_option::text||'/'||decided_by
       from work.pending_typed where pending_id=v_p_route)<>'RESOLVED/through the chimney/true/Manager Sigma'
    or (select matched_option from work.pending_typed where pending_id=v_p_finish) is not false
    or (select status from work.pending_typed where pending_id=v_p_finish)<>'RESOLVED'
    or exists(select 1 from work.pending_failure f join foundation.interpretation i
               on i.id=f.source_interpretation_id where i.event_id=v_e5)
    or (select internal_state from work.job_current where job_id=v_job)<>'SCHEDULED'
    or not exists(select 1 from work.job_timeline(v_job) where entry_kind='pending_closed'
                   and detail->>'chosen'='through the chimney') then
   raise exception 'W3b FAIL: decision taken';
 end if;
 raise notice 'W3b DECISION-TAKEN PASS: closure without outcome refused; chosen option kept (outside-the-options choice flagged); closed by the job scope';

 -- Day 4: ladder arrives, vent installed, texture and paint; job done.
 select event_id into v_e6 from foundation.capture_event_internal('w3b-chat','fictional:w3b:ladder',
   'SYNTHETIC FICTION: got the tall ladder','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e6,'fictional:w3b:ladder1','Agent L (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: ladder available','job',v_job_env||'{"state":{"state":"IN_PROGRESS"}}',
     'resolved_pending_ids',jsonb_build_array(v_p_ladder),'items',jsonb_build_array(
       jsonb_build_object('key','ladder','kind','ACTION','category','logistics','action','get_resource',
         'summary','Tall ladder on site','site','Fictional Cedar Court','unit','2A'))));
 select event_id into v_e7 from foundation.capture_event_internal('w3b-chat','fictional:w3b:done',
   'SYNTHETIC FICTION: vent through the chimney installed, texture and satin paint done. I''m all done.',
   '{"synthetic":true}'::jsonb,'2026-11-19T15:05:00-06:00',v_agent);
 perform foundation.submit_interpretation(v_e7,'fictional:w3b:done1','Agent L (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: job done','job',v_job_env||'{"state":{"state":"DONE"}}',
     'resolved_pending_ids',jsonb_build_array(v_p_texture),'items',jsonb_build_array(
       jsonb_build_object('key','vent','kind','ACTION','category','hvac','action','install_exhaust',
         'summary','Exhaust vent installed through the chimney','site','Fictional Cedar Court','unit','2A'),
       jsonb_build_object('key','finish','kind','ACTION','category','drywall','action','texture_paint',
         'summary','Texture and satin paint done','site','Fictional Cedar Court','unit','2A'))));
 if (select internal_state from work.job_current where job_id=v_job)<>'DONE'
    or exists(select 1 from work.pending_board('OPEN',null,'Fictional Cedar Court'))
    or (select count(*) from work.pending_board('RESOLVED',null,'Fictional Cedar Court','2A'))<>4
    or (select status from work.hypothesis_current where hypothesis_claim_id=v_h1)<>'FAVORED'
    or exists(select 1 from work.current_claims('Fictional Cedar Court','2A') where target_claim_id in (v_h1,v_h2))
    or (select count(*) from work.job_timeline(v_job) where entry_kind='pending_closed')<>4 then
   raise exception 'W3b FAIL: multi-day close';
 end if;
 raise notice 'W3b MULTIDAY PASS: patch -> coats -> partial visit -> decision wait -> decision -> resource -> done; hypotheses stay hypotheses';

 v_boot:=pg_temp.areas_index();
 if foundation.contract('work.facts')::text not like '%hypothesis_updates%'
    or ((select x.value->'n' from jsonb_array_elements(v_boot->'areas') x where x.value->>'area'='work.facts')->>'live_hypotheses')::bigint<>(select count(*) from work.hypothesis_list())
    or ((select x.value->'n' from jsonb_array_elements(v_boot->'areas') x where x.value->>'area'='work.facts')->>'open_decisions')::int<>0 then
   raise exception 'W3b FAIL: bootstrap reasoning contract/totals';
 end if;
 begin
   delete from work.hypothesis_assessment where hypothesis_claim_id=v_h1;
   raise exception 'W3b FAIL: assessment deletable';
 exception when sqlstate '55000' then null; end;
 begin
   update work.pending_detail set decider='someone else' where pending_id=v_p_route;
   raise exception 'W3b FAIL: decision editable';
 exception when sqlstate '55000' then null; end;
 begin
   update work.pending_decision set chosen='other' where pending_id=v_p_route;
   raise exception 'W3b FAIL: outcome editable';
 exception when sqlstate '55000' then null; end;
 raise notice 'W3b PASS: typed facts, hypotheses with evidence, typed follow-ups and third-party decisions';
end;
$w3b$;
