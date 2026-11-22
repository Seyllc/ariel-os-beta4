-- W3a contract (sql/016_jobs.sql). All data FICTIONAL. Mirrors the real
-- flow: a manager forwards a screenshot of the platform ticket, a second
-- manager forwards the same ticket, the visit is agreed, work starts, the
-- job waits on a decision, the platform marks it Completed while the
-- internal job is still open, and finally the job is done.
-- Run after a fresh database executes sql/001...016 in order.
-- Area entries of every domain (PR3 groups the R1 index by domain).
create or replace function pg_temp.areas_index() returns jsonb language sql stable as $f$
  select jsonb_build_object('areas',coalesce(jsonb_agg(a.value order by d.ordinality,a.ordinality),'[]'::jsonb))
    from jsonb_array_elements(foundation.index()->'domains') with ordinality d,
         jsonb_array_elements(foundation.index(d.value->>'domain')->'areas') with ordinality a
$f$;
do $w3$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-00000000c005';
 v_site uuid; v_unit uuid; v_heater uuid; v_org uuid;
 v_e1 uuid; v_e2 uuid; v_e3 uuid; v_e4 uuid; v_e5 uuid; v_e6 uuid; v_e7 uuid; v_e8 uuid;
 v_i1 uuid; v_i5 uuid; v_job uuid; v_job2 uuid; v_prop uuid; v_conf uuid;
 v_bad jsonb; v_boot jsonb; v_c record;
 v_ticket jsonb:='{"domain":"work","summary":"SYNTHETIC: platform ticket 900200 heater not heating","job":{
     "system":"buildium","ref":"900200","title":"Heater","site":"Fictional Birch Row","unit":"1",
     "external_status":{"status":"New","changed_by":"Tenant Omega","observed_at":"2026-11-17T08:36:00-06:00"}},
   "items":[{"key":"symptom","category":"hvac","action":"report_symptom",
     "summary":"Heater not heating the house","site":"Fictional Birch Row","unit":"1","equipment":"Furnace",
     "pending":["diagnose_furnace"]}]}';
begin
 v_site:=identity.register('site','Fictional Birch Row');
 v_unit:=identity.register('unit','1',v_site);
 v_heater:=identity.register('equipment','Furnace',v_unit);

 -- Company manages the site: the job inherits it by default.
 select event_id into v_e1 from foundation.capture_event_internal('w3-ticket','fictional:w3:ticket-a',
   'SYNTHETIC FICTION: 900200 | Resident request | Fictional Birch Row - 1 | Heater | New, created by Tenant Omega 11/17 8:36 AM',
   '{"synthetic":true}'::jsonb,'2026-11-17T08:36:00-06:00',v_agent);
 select entity_id into v_org from identity.register_party('organization','Fictional Birch PM',
   '[{"kind":"email","value":"ops@birch-pm.test"}]','source_document',v_e1);
 perform identity.assert_relation(v_org,'manages',v_site,'source_document',v_e1);

 -- 1. Malformed job envelopes are rejected before anything is stored.
 foreach v_bad in array array[
   v_ticket||'{"facts":{"category":"x","action":"y"}}',
   jsonb_set(v_ticket,'{job,system}','"Buildium!"'),
   v_ticket #- '{job,unit}',
   jsonb_set(v_ticket,'{job,state}','{"state":"WAITING"}'),
   jsonb_set(v_ticket,'{job,state}','{"state":"PAUSED","reason":"x"}'),
   jsonb_set(v_ticket,'{job,external_status}','{"changed_by":"x"}'),
   jsonb_set(v_ticket,'{job,external_status,observed_at}','"yesterday-ish"'),
   jsonb_set(v_ticket,'{domain}','"office"')
 ] loop
   begin
     perform foundation.submit_interpretation(v_e1,'fictional:w3:bad','Agent J (unverified)',v_bad);
     raise exception 'W3 FAIL: malformed job accepted: %',left(v_bad::text,160);
   exception when sqlstate '22023' then null;
   end;
 end loop;
 if exists(select 1 from foundation.interpretation where event_id=v_e1) then
   raise exception 'W3 FAIL: rejected job envelope stored';
 end if;
 raise notice 'W3 ENVELOPE PASS: 8 malformed job envelopes rejected, nothing stored';

 -- 2. Ticket screenshot -> one job, OPEN, company inherited, platform status kept apart.
 select interpretation_id into v_i1 from foundation.submit_interpretation(v_e1,'fictional:w3:a1','Agent J (unverified)',v_ticket);
 select job_id into v_job from work.find_job('buildium','900200');
 if v_job is null
    or (select technical_state from foundation.event_processing where event_id=v_e1)<>'DONE'
    or (select internal_state from work.job_current where job_id=v_job)<>'OPEN'
    or (select external_status from work.job_current where job_id=v_job)<>'New'
    or (select organization from work.job_current where job_id=v_job)<>'Fictional Birch PM'
    or (select count(*) from work.claim where source_event_id=v_e1 and equipment_id=v_heater)<>1 then
   raise exception 'W3 FAIL: ticket did not open one job with its facts';
 end if;
 if (select count(*) from work.job_timeline(v_job) where entry_kind in
       ('job_opened','internal_state','external_status','work_claim','pending_opened'))<>5 then
   raise exception 'W3 FAIL: timeline of a new job';
 end if;
 if not exists(select 1 from work.operational_receipts(v_e1,10) r
               where r.interpretation_id=v_i1 and r.domain_status='APPLIED') then
   raise exception 'W3 FAIL: receipt of the ticket revision';
 end if;
 raise notice 'W3 TICKET PASS: screenshot -> one OPEN job, company inherited, platform New kept apart, fact + follow-up linked';

 -- 3. A second manager forwards the same ticket: same job, nothing duplicated.
 select event_id into v_e2 from foundation.capture_event_internal('w3-ticket','fictional:w3:ticket-b',
   'SYNTHETIC FICTION: (forwarded again) 900200 | Fictional Birch Row - 1 | Heater | New',
   '{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e2,'fictional:w3:b1','Agent K (unverified)',
   '{"domain":"work","summary":"SYNTHETIC: same ticket again","job":{"system":"buildium","ref":"900200",
     "site":"Fictional Birch Row","unit":"1",
     "external_status":{"status":"New","changed_by":"Tenant Omega","observed_at":"2026-11-17T08:36:00-06:00"}}}');
 if (select count(*) from work.job where system='buildium' and ref='900200')<>1
    or (select count(*) from work.job_external_status where job_id=v_job)<>1
    or (select count(*) from work.job_state where job_id=v_job)<>1
    or (select technical_state from foundation.event_processing where event_id=v_e2)<>'DONE'
    or not exists(select 1 from work.operational_receipts(v_e2,10) r where r.domain_status='NO_DOMAIN_EFFECT') then
   raise exception 'W3 FAIL: duplicate ticket created new effects';
 end if;
 raise notice 'W3 DEDUPE PASS: same ticket from another manager -> same job, same platform status, no new effects';

 -- 4. Same ticket number for another unit is a conflict, never a merge.
 perform identity.register('unit','2',v_site);
 select event_id into v_e3 from foundation.capture_event_internal('w3-ticket','fictional:w3:ticket-conflict',
   'SYNTHETIC FICTION: 900200 but unit 2?','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e3,'fictional:w3:c1','Agent K (unverified)',
   '{"domain":"work","summary":"SYNTHETIC: misread unit","job":{"system":"buildium","ref":"900200","site":"Fictional Birch Row","unit":"2"}}');
 if (select technical_state from foundation.event_processing where event_id=v_e3)<>'INCIDENT'
    or (select incident_reason->>'sqlstate' from foundation.event_processing where event_id=v_e3)<>'23505'
    or (select unit from work.job_current where job_id=v_job)<>'1' then
   raise exception 'W3 FAIL: conflicting ticket scope not surfaced as incident';
 end if;
 raise notice 'W3 CONFLICT PASS: same ticket # for another unit -> INCIDENT 23505, job untouched';

 -- 5. Visit agreed, work started, waiting on a decision.
 select event_id into v_e4 from foundation.capture_event_internal('w3-sms','fictional:w3:visit',
   'SYNTHETIC FICTION: tenant confirms tomorrow 10am','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e4,'fictional:w3:d1','Agent J (unverified)',
   '{"domain":"work","summary":"SYNTHETIC: visit agreed","job":{"system":"buildium","ref":"900200","site":"Fictional Birch Row","unit":"1","state":{"state":"SCHEDULED","reason":"tomorrow 10am with tenant"}}}');
 select event_id into v_e5 from foundation.capture_event_internal('w3-chat','fictional:w3:onsite',
   'SYNTHETIC FICTION: on site, igniter cracked, need a part; waiting on manager approval',
   '{"synthetic":true}'::jsonb,null,v_agent);
 select interpretation_id into v_i5 from foundation.submit_interpretation(v_e5,'fictional:w3:e1','Agent J (unverified)',
   '{"domain":"work","summary":"SYNTHETIC: diagnosis and wait","job":{"system":"buildium","ref":"900200","site":"Fictional Birch Row","unit":"1",
       "state":{"state":"WAITING","reason":"manager approval for igniter part"}},
     "items":[{"key":"diagnosis","category":"hvac","action":"diagnose","summary":"Cracked igniter","site":"Fictional Birch Row","unit":"1","equipment":"Furnace","pending":["igniter_part_approval"]}]}');
 if (select internal_state from work.job_current where job_id=v_job)<>'WAITING'
    or (select internal_reason from work.job_current where job_id=v_job)<>'manager approval for igniter part'
    or (select count(*) from work.job_timeline(v_job) where entry_kind='internal_state')<>3
    or (select count(*) from work.job_timeline(v_job) where entry_kind='work_claim')<>2
    or (select count(*) from work.job_timeline(v_job) where entry_kind='pending_opened')<>2 then
   raise exception 'W3 FAIL: state progression';
 end if;
 raise notice 'W3 STATES PASS: OPEN -> SCHEDULED -> WAITING(reason); diagnosis + follow-up join the job';

 -- 6. Platform says Completed; the internal job stays WAITING.
 select event_id into v_e6 from foundation.capture_event_internal('w3-ticket','fictional:w3:completed',
   'SYNTHETIC FICTION: 900200 | Completed - Assigned to Manager Sigma, updated by Manager Tau 11/18 9:42 AM',
   '{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e6,'fictional:w3:f1','Agent K (unverified)',
   '{"domain":"work","summary":"SYNTHETIC: platform completed","job":{"system":"buildium","ref":"900200","site":"Fictional Birch Row","unit":"1",
     "external_status":{"status":"Completed","changed_by":"Manager Tau","assigned_to":"Manager Sigma","observed_at":"2026-11-18T09:42:00-06:00"}}}');
 select * into v_c from work.job_current where job_id=v_job;
 if v_c.external_status<>'Completed' or v_c.external_assigned_to<>'Manager Sigma'
    or v_c.internal_state<>'WAITING'
    or not exists(select 1 from work.operational_receipts(v_e6,10) r
                   where r.domain_status='APPLIED' and r.domain_effect='JOB_RECORDED')
    or not exists(select 1 from work.job_list() where job_id=v_job) then
   raise exception 'W3 FAIL: external Completed leaked into internal state';
 end if;
 raise notice 'W3 SEPARATION PASS: platform Completed recorded; internal job still WAITING and listed as open';

 -- 7. Internal DONE closes it for the agent's open list.
 select event_id into v_e7 from foundation.capture_event_internal('w3-chat','fictional:w3:done',
   'SYNTHETIC FICTION: igniter replaced, heats fine','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e7,'fictional:w3:g1','Agent J (unverified)',
   '{"domain":"work","summary":"SYNTHETIC: done","job":{"system":"buildium","ref":"900200","site":"Fictional Birch Row","unit":"1","state":{"state":"DONE"}},
     "items":[{"key":"repair","category":"hvac","action":"replace_igniter","summary":"Igniter replaced; heats","site":"Fictional Birch Row","unit":"1","equipment":"Furnace"}]}');
 if (select internal_state from work.job_current where job_id=v_job)<>'DONE'
    or exists(select 1 from work.job_list() where job_id=v_job)
    or not exists(select 1 from work.job_list('ALL') where job_id=v_job)
    or not exists(select 1 from work.job_list('DONE','fictional birch row','1') where job_id=v_job) then
   raise exception 'W3 FAIL: done job listing';
 end if;
 raise notice 'W3 DONE PASS: internal DONE leaves the open list; history kept (ALL / DONE filters)';

 -- 8. A job without ticket, in a unit nobody registered: proposal first.
 select event_id into v_e8 from foundation.capture_event_internal('w3-chat','fictional:w3:internal',
   'SYNTHETIC FICTION: managers asked me to sort out the bathroom vent route in unit 3',
   '{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e8,'fictional:w3:h1','Agent J (unverified)',
   '{"domain":"work","summary":"SYNTHETIC: vent route","job":{"system":"internal","ref":"birch-3-vent-route","title":"Bathroom exhaust vent route","site":"Fictional Birch Row","unit":"3","state":{"state":"WAITING","reason":"managers choose the route"}}}');
 select proposal_id into v_prop from identity.proposal_inbox('OPEN')
  where entity_kind='unit' and label='3' and source_event_id=v_e8;
 if v_prop is null or (select technical_state from foundation.event_processing where event_id=v_e8)<>'WAITING_IDENTITY'
    or exists(select 1 from work.job where ref='birch-3-vent-route') then
   raise exception 'W3 FAIL: job in unknown unit did not wait with a proposal';
 end if;
 select event_id into v_conf from foundation.capture_event_internal('owner_confirmation','fictional:w3:conf-unit-3',
   'sí, la unidad 3 existe',jsonb_build_object('synthetic',true,'owner_confirmation',
     jsonb_build_object('proposal_id',v_prop,'answer','YES')),null,v_agent);
 perform identity.decide_proposal(v_prop,v_conf);
 select job_id into v_job2 from work.find_job('internal','birch-3-vent-route');
 if v_job2 is null or (select internal_state from work.job_current where job_id=v_job2)<>'WAITING'
    or (select title from work.job_current where job_id=v_job2)<>'Bathroom exhaust vent route' then
   raise exception 'W3 FAIL: internal job after unit confirmation';
 end if;
 raise notice 'W3 INTERNAL PASS: job without ticket in unknown unit -> proposal -> owner YES -> job WAITING';

 -- 9. Bootstrap shows open jobs; everything stays append-only.
 v_boot:=pg_temp.areas_index();
 if not (foundation.contract('work.jobs')->'contract' ? 'envelope')
    or ((select x.value->'n' from jsonb_array_elements(v_boot->'areas') x where x.value->>'area'='work.jobs')->>'open_jobs')::bigint<>(select count(*) from work.job_list())
    or not exists(select 1 from work.job_list() where job_id=v_job2)
    or exists(select 1 from work.job_list() where job_id=v_job) then
   raise exception 'W3 FAIL: bootstrap open jobs';
 end if;
 begin
   delete from work.job_state where job_id=v_job;
   raise exception 'W3 FAIL: job history deletable';
 exception when sqlstate '55000' then null; end;
 begin
   update work.job set title='edited' where id=v_job;
   raise exception 'W3 FAIL: job editable';
 exception when sqlstate '55000' then null; end;
 raise notice 'W3 PASS: jobs keyed by ticket, internal vs platform state, linked facts and follow-ups';
end;
$w3$;
