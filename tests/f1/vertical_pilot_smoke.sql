-- F1 synthetic-only integration assertions; PostgreSQL 17 disposable runner.
-- Run after F0 foundation.sql, foundation_smoke, hardening, and F1 SQL.
do $f1_test$
declare
 v_site_a uuid; v_site_b uuid; v_unit_a uuid; v_unit_b uuid; v_eq uuid;
 v_event uuid; v_other_event uuid; v_unlinked_event uuid; v_claim uuid;
 v_status text; v_receipt text; v_link text; v_n bigint; v_history record;
 v_raw text := 'At Synthetic Yard North, DEMO-706A, replaced the demo water heater inlet valve';
begin
 v_site_a:=identity.pilot_register('site','Synthetic Yard North');
 v_site_b:=identity.pilot_register('site','Synthetic Yard South');
 v_unit_a:=identity.pilot_register('unit','DEMO-706A',v_site_a);
 v_unit_b:=identity.pilot_register('unit','DEMO-706A',v_site_b);
 v_eq:=identity.pilot_register('equipment','Water heater demo',v_unit_a);

 if v_site_a=v_site_b or v_unit_a=v_unit_b then
  raise exception 'F1 FAIL: cross-site identities merged';
 end if;
 if identity.pilot_register('unit',' DEMO-706A ',v_site_a)<>v_unit_a then
  raise exception 'F1 FAIL: scoped identity retry not idempotent';
 end if;

 select r.status,r.candidate_count into v_status,v_n
 from identity.pilot_resolve('unit','DEMO-706A') r;
 if v_status<>'AMBIGUOUS' or v_n<>2 then
  raise exception 'F1 FAIL: ambiguous unit was assigned implicitly (% / %)',v_status,v_n;
 end if;
 select r.status,r.candidate_count into v_status,v_n
 from identity.pilot_resolve('unit','DEMO-706A','Synthetic Yard North') r;
 if v_status<>'RESOLVED' or v_n<>1 then
  raise exception 'F1 FAIL: scoped identity not resolved';
 end if;

 select f.event_id into v_event from foundation.capture_event_internal(
  'f1-pg17-synthetic','test:linked-1',v_raw,
  '{"synthetic":true,"domain":"work","asset_label":"water heater demo"}'::jsonb,
  null,'00000000-0000-4000-8000-00000000f101'::uuid
 ) f;
 select c.claim_id,c.receipt_status,c.link_status into v_claim,v_receipt,v_link
 from work.pilot_interpret(v_event,'plumbing','replace_valve',
  'Replaced water heater inlet valve, synthetic fixture',
  v_site_a,v_unit_a,v_eq) c;
 if v_claim is null or v_receipt<>'INTERPRETED' or v_link<>'EQUIPMENT_LINKED' then
  raise exception 'F1 FAIL: linked claim receipt unexpected (% / %)',v_receipt,v_link;
 end if;
 select c.receipt_status into v_receipt
 from work.pilot_interpret(v_event,'plumbing','replace_valve',
  'Replaced water heater inlet valve, synthetic fixture',
  v_site_a,v_unit_a,v_eq) c;
 if v_receipt<>'DUPLICATE' then
  raise exception 'F1 FAIL: claim retry not idempotent';
 end if;

 select * into v_history from work.pilot_history(
   'Synthetic Yard North','DEMO-706A','Water heater demo');
 if v_history.source_event_id is distinct from v_event
    or v_history.action <> 'replace_valve'
    or v_history.original_text <> v_raw then
    raise exception 'F1 FAIL: equipment history did not preserve source';
 end if;
 select count(*) into v_n
 from work.pilot_history('Synthetic Yard South','DEMO-706A');
 if v_n<>0 then raise exception 'F1 FAIL: cross-site attribution leaked'; end if;

 select f.event_id into v_unlinked_event from foundation.capture_event_internal(
  'f1-pg17-synthetic','test:unlinked-1','Repaired a valve but I forgot the site',
  '{"synthetic":true,"domain":"work","site":null}'::jsonb,
  null,'00000000-0000-4000-8000-00000000f101'::uuid
 ) f;
 select c.link_status into v_link from work.pilot_interpret(
  v_unlinked_event,'plumbing','repair_valve','Unknown site; no attribution') c;
 if v_link<>'UNRESOLVED' then
  raise exception 'F1 FAIL: unresolved event incorrectly linked';
 end if;
 if not exists (select 1 from work.pilot_claim
                where source_event_id=v_unlinked_event
                  and site_id is null and unit_id is null and equipment_id is null) then
  raise exception 'F1 FAIL: unresolved event silently lost';
 end if;

 select f.event_id into v_other_event from foundation.capture_event_internal(
  'f1-pg17-synthetic','test:wrong-parent-1','Synthetic wrong parent check',
  '{"synthetic":true}'::jsonb,null,
  '00000000-0000-4000-8000-00000000f101'::uuid
 ) f;
 begin
  perform work.pilot_interpret(v_other_event,'plumbing','replace_valve',
     'Wrong site/child scope',v_site_b,v_unit_a,v_eq);
  raise exception 'F1 FAIL: mismatched site/unit accepted';
 exception when sqlstate '22023' then null;
 end;
 if exists(select 1 from work.pilot_claim where source_event_id=v_other_event) then
  raise exception 'F1 FAIL: invalid interpretation wrote a claim';
 end if;

 begin
  perform work.pilot_interpret(v_event,'plumbing','replace_tank',
    'Edited in place',v_site_a,v_unit_a,v_eq);
  raise exception 'F1 FAIL: interpretation overwrote original';
 exception when unique_violation then null;
 end;

 if not exists (select 1 from foundation.event_processing
                where event_id=v_event and technical_state='QUEUED') then
  raise exception 'F1 FAIL: pilot falsely marked semantic processing complete';
 end if;
 select count(*) into v_n from work.pilot_claim where source_event_id=v_event;
 if v_n<>1 then raise exception 'F1 FAIL: duplicate canonical claim'; end if;

 begin
  truncate identity.pilot_entity cascade;
  raise exception 'F1 FAIL: identity history truncatable';
 exception when sqlstate '55000' then null;
 end;
 begin
  truncate work.pilot_claim cascade;
  raise exception 'F1 FAIL: claim history truncatable';
 exception when sqlstate '55000' then null;
 end;

 if has_schema_privilege('anon','identity','USAGE')
    or has_schema_privilege('authenticated','work','USAGE')
    or has_function_privilege('anon',
       'work.pilot_interpret(uuid,text,text,text,uuid,uuid,uuid)',
       'EXECUTE') then
  raise exception 'F1 FAIL: private pilot exposed to default API roles';
 end if;

 raise notice 'F1 VERTICAL PASS: scoped Identity / ambiguous unit / capture / Work claim / history / retry / unresolved / parent mismatch / immutable source / private schemas';
end;
$f1_test$;