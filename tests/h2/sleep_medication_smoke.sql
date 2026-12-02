-- Gate H2 acceptance (053): sleep nights and medication regimens.
-- Synthetic data only; everything rolls back. Run after sql/053.
do $h2$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-0000000072a1';
 v_e1 uuid; v_e2 uuid; v_n1 uuid; v_n2 uuid; v_doc uuid; v_r1 uuid; v_r2 uuid; v_s jsonb; v_o jsonb;
begin
 begin
 select event_id into v_e1 from foundation.capture_event_internal('h2-bridge','fictional:h2:1',
   'SYNTHETIC FICTION: two nights from a fictional bridge; a fictional medication started','{"synthetic":true}'::jsonb,null,v_agent);
 select event_id into v_e2 from foundation.capture_event_internal('h2-chat','fictional:h2:2',
   'SYNTHETIC FICTION: the dose changed; one dose taken','{"synthetic":true}'::jsonb,null,v_agent);

 -- 1. Nights: replay-safe by external id or start; stages optional; night belongs to the day it ends.
 v_n1:=health.log_sleep('2033-03-01T23:30:00-06:00','2033-03-02T06:30:00-06:00','HEALTH_CONNECT',v_e1,
        90::smallint,220::smallint,80::smallint,30::smallint,3::smallint,74::smallint,'fx-night-1');
 if health.log_sleep('2033-03-01T23:30:00-06:00','2033-03-02T06:30:00-06:00','HEALTH_CONNECT',v_e2,p_external_id=>'fx-night-1')<>v_n1
    or health.log_sleep('2033-03-01T23:30:00-06:00','2033-03-02T06:00:00-06:00','HEALTH_CONNECT',v_e2)<>v_n1 then
   raise exception 'H2 FAIL: night replay';
 end if;
 v_n2:=health.log_sleep('2033-03-02T22:45:00-06:00','2033-03-03T05:15:00-06:00','EXPORT',v_e1);
 if (select local_day from health.sleep_current where id=v_n1)<>'2033-03-02'
    or (select duration_min from health.sleep_current where id=v_n1)<>420 then
   raise exception 'H2 FAIL: night day or duration';
 end if;
 begin perform health.log_sleep('2033-03-05T23:00:00-06:00','2033-03-05T22:00:00-06:00','OWNER',v_e1); raise exception 'H2 FAIL: end before start';
 exception when sqlstate '23514' then null; end;
 begin perform health.log_sleep('2033-03-05T23:00:00-06:00','2033-03-06T06:00:00-06:00','OWNER',v_e1,p_score=>101::smallint); raise exception 'H2 FAIL: score over 100';
 exception when sqlstate '23514' then null; end;
 perform health.log_sleep('2033-03-02T22:45:00-06:00','2033-03-03T05:15:00-06:00','EXPORT',v_e2,p_supersedes=>v_n2,p_void=>true);
 v_s:=health.sleep_summary('2033-03-01','2033-03-07');
 if (v_s->>'nights')::int<>1 or (v_s->>'avg_duration_min')::int<>420 or (v_s->>'avg_score')::int<>74 then
   raise exception 'H2 FAIL: sleep summary %',v_s;
 end if;
 raise notice 'H2 SLEEP PASS: nights replay-safe, stages optional, day of waking, void, summary';

 -- 2. Medication: regimen versions, prescriber from Identity, stop, doses.
 select entity_id into v_doc from identity.register_party('person','Fictional Doctor H2',
   '[{"kind":"email","value":"doctor-h2@fictional.test"}]','owner_stated',v_e1);
 perform health.add_item('fictional-med','Fictional medication','MEDICATION','mg',v_e1);
 begin perform health.set_regimen('fictional-med',v_e1); raise exception 'H2 FAIL: empty regimen';
 exception when sqlstate '23514' then null; end;
 v_r1:=health.set_regimen('fictional-med',v_e1,10,'mg','1 at night',v_doc,'2033-03-01','Fictional start');
 if health.set_regimen('fictional-med',v_e1,10,'mg','1 at night')<>v_r1 then raise exception 'H2 FAIL: regimen replay'; end if;
 v_r2:=health.set_regimen('fictional-med',v_e2,20,'mg','1 at night',p_since=>'2033-03-10',p_reason=>'Fictional adjustment');
 if (select id from health.regimen_current where item_key='fictional-med')<>v_r2
    or (select prescribed_by_label from health.regimen_current where item_key='fictional-med')<>'Fictional Doctor H2'
    or (select count(*) from health.med_regimen r join health.item i on i.id=r.item_id where i.item_key='fictional-med')<>2 then
   raise exception 'H2 FAIL: regimen change';
 end if;
 begin perform health.set_regimen('methamphetamine-fx',v_e1,1,'u','x'); raise exception 'H2 FAIL: unknown item';
 exception when sqlstate '22023' then null; end;
 perform health.add_item('fictional-substance-h2','Fictional substance','SUBSTANCE','unit',v_e1);
 begin perform health.set_regimen('fictional-substance-h2',v_e1,1,'u','x'); raise exception 'H2 FAIL: regimen for a substance';
 exception when sqlstate '22023' then null; end;
 perform health.log_dose('fictional-med','2033-03-10T21:00:00-06:00',v_e2,20);
 if health.log_dose('fictional-med','2033-03-10T21:00:00-06:00',v_e2,20) is null then raise exception 'H2 FAIL: dose'; end if;
 v_o:=health.medication_overview();
 if jsonb_array_length(v_o->'active')<>1 or (v_o#>>'{active,0,dose}')::numeric<>20 then raise exception 'H2 FAIL: overview %',v_o; end if;
 perform health.stop_regimen('fictional-med',v_e2,'Fictional stop','2033-04-01');
 if jsonb_array_length(health.medication_overview()->'active')<>0
    or (select count(*) from health.med_regimen r join health.item i on i.id=r.item_id where i.item_key='fictional-med')<>3 then
   raise exception 'H2 FAIL: stop';
 end if;
 begin update health.med_regimen set dose=99 where id=v_r1; raise exception 'H2 FAIL: regimen edited';
 exception when sqlstate '55000' then null; end;
 raise notice 'H2 MEDICATION PASS: regimen versions with prescriber, change keeps history, stop, optional doses';

 -- 3. Registration.
 if not exists(select 1 from jsonb_array_elements(foundation.index('health')->'areas') a where a.value->>'area'='health.sleep')
    or not exists(select 1 from jsonb_array_elements(foundation.index('health')->'areas') a where a.value->>'area'='health.medication')
    or foundation.contract('health.medication')#>>'{contract,rules}' not like '%never suggest a dose%' then
   raise exception 'H2 FAIL: registration';
 end if;
 raise notice 'H2 PASS: Health sleep and medication (053)';
 raise exception 'H2_ROLLBACK';
 exception when others then
   if sqlerrm<>'H2_ROLLBACK' then raise; end if;
 end;
 if exists(select 1 from health.item where item_key like 'fictional-%h2' or item_key='fictional-med') then
   raise exception 'H2 FAIL: fixtures left behind';
 end if;
end;
$h2$;
