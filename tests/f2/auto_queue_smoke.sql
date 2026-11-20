-- F2 automatic pilot dispatch test on disposable PostgreSQL 17.
-- Foundation and F1 synthetic fixtures are installed before F2.
do $f2_test$
declare
 v_event uuid; v_event_retry uuid; v_status text;
 v_n bigint; v_new_unit uuid; v_site uuid;
 v_ambiguous uuid; v_pending uuid; v_failed uuid; v_plain uuid;
begin
 -- Existing F1 tests created two real source+claim pairs and one captured
 -- synthetic event with no Work claim. Process queued historical events.
 select count(*) into v_n from foundation.pilot_process_batch(25);
 if v_n < 3 then
   raise exception 'F2 FAIL: expected at least 3 queued synthetic F1 records (%)',v_n;
 end if;
 if exists (
   select 1 from foundation.event_processing p
   join work.pilot_claim c on c.source_event_id=p.event_id
   where p.technical_state<>'DONE'
 ) then raise exception 'F2 FAIL: previously claimed event not marked DONE'; end if;

 -- A future incoming event is already in the same schema, and the F0
 -- event trigger must automatically materialize a claim (no manual worker).
 select f.event_id,f.receipt_status into v_event,v_status
 from foundation.capture_event_internal(
  'f2-pg17-synthetic','f2:auto:valid',
  'At Synthetic Yard North DEMO-706A I replaced a demo water heater valve.',
  '{"synthetic":true,"pilot_work":{"category":"plumbing","action":"replace_valve","summary":"Demo water heater inlet valve replaced","site":"Synthetic Yard North","unit":"DEMO-706A","equipment":"Water heater demo"}}'::jsonb,
  null,'00000000-0000-4000-8000-00000000f201'::uuid
 ) f;
 if v_event is null or v_status<>'RECEIVED' then
   raise exception 'F2 FAIL: raw event was not received';
 end if;

 if not exists(select 1 from foundation.event_processing p
     where p.event_id=v_event and p.technical_state='DONE' and p.attempts=1) then
   raise exception 'F2 FAIL: no automatic DONE on insert';
 end if;
 if not exists(select 1 from work.pilot_claim c where c.source_event_id=v_event
    and c.equipment_id=(select e.id from identity.pilot_entity e
      where e.kind='equipment' and e.label='Water heater demo')) then
   raise exception 'F2 FAIL: automatic Work linkage missing';
 end if;
 select count(*) into v_n from foundation.event_transition where event_id=v_event;
 if v_n<>3 then
   raise exception 'F2 FAIL: initial QUEUED, PROCESSING, DONE transitions expected (%)',v_n;
 end if;
 select f.event_id,f.receipt_status into v_event_retry,v_status
 from foundation.capture_event_internal(
  'f2-pg17-synthetic','f2:auto:valid',
  'At Synthetic Yard North DEMO-706A I replaced a demo water heater valve.',
  '{"synthetic":true,"pilot_work":{"category":"plumbing","action":"replace_valve","summary":"Demo water heater inlet valve replaced","site":"Synthetic Yard North","unit":"DEMO-706A","equipment":"Water heater demo"}}'::jsonb,
  null,'00000000-0000-4000-8000-00000000f201'::uuid
 ) f;
 if v_status<>'DUPLICATE' or v_event_retry<>v_event
    or (select count(*) from work.pilot_claim where source_event_id=v_event)<>1
 then raise exception 'F2 FAIL: duplicate replay made extra event/claim'; end if;

 -- Missing identity: do not invent a new unit, and do not attribute to
 -- similarly named unit under a different site.
 select f.event_id into v_ambiguous from foundation.capture_event_internal(
  'f2-pg17-synthetic','f2:auto:unknown',
  'Synthetic Yard North DEMO-NEW-Z: repair happened but unit unregistered.',
  '{"synthetic":true,"pilot_work":{"category":"plumbing","action":"valve_check","summary":"New unit has an observed valve issue","site":"Synthetic Yard North","unit":"DEMO-NEW-Z"}}'::jsonb,
  null,'00000000-0000-4000-8000-00000000f201'::uuid
 ) f;
 if not exists(select 1 from foundation.event_processing
   where event_id=v_ambiguous and technical_state='WAITING_IDENTITY')
    or exists(select 1 from work.pilot_claim where source_event_id=v_ambiguous) then
   raise exception 'F2 FAIL: unknown unit incorrectly applied'; end if;

 -- After explicit synthetic identity registration, retry only this event.
 select id into v_site from identity.pilot_entity
  where kind='site' and label='Synthetic Yard North';
 v_new_unit:=identity.pilot_register('unit','DEMO-NEW-Z',v_site);
 v_status:=foundation.pilot_process_event(v_ambiguous);
 raise notice 'F2 DEBUG retry: status=% v_site=% newunit=% claim_rows=% unit_lookup=%',
    v_status,v_site,v_new_unit,
    (select count(*) from work.pilot_claim where source_event_id=v_ambiguous),
    (select count(*) from identity.pilot_entity
     where kind='unit' and parent_id=v_site and normalized_label='demo-new-z');
 if v_status<>'DONE'
    or not exists(select 1 from work.pilot_claim
                  where source_event_id=v_ambiguous and unit_id=v_new_unit) then
   raise exception 'F2 FAIL: identity retry not completed'; end if;

 select f.event_id into v_pending from foundation.capture_event_internal(
  'f2-pg17-synthetic','f2:auto:text-only',
  'Valve checked but no location known, unstructured text stays pending.',
  '{"synthetic":true}'::jsonb,null,
  '00000000-0000-4000-8000-00000000f201'::uuid
 ) f;
 if not exists(select 1 from foundation.event_processing
     where event_id=v_pending and technical_state='WAITING_INTERPRETATION')
    or exists(select 1 from work.pilot_claim where source_event_id=v_pending) then
   raise exception 'F2 FAIL: free text was falsely interpreted'; end if;

 -- A malformed structured interpretation must not erase the captured raw
 -- event; the technical error becomes a visible incident, never APPLIED.
 select f.event_id into v_failed from foundation.capture_event_internal(
  'f2-pg17-synthetic','f2:auto:invalid-category',
  'Synthetic invalid category diagnostic.',
  jsonb_build_object('synthetic',true,'pilot_work',jsonb_build_object(
     'category',repeat('x',81),'action','repair',
     'summary','Too long category for Work',
     'site','Synthetic Yard North','unit','DEMO-706A')),
  null,'00000000-0000-4000-8000-00000000f201'::uuid
 ) f;
 if not exists(select 1 from foundation.event_processing
     where event_id=v_failed and technical_state='INCIDENT')
    or not exists(select 1 from foundation.event where id=v_failed) then
   raise exception 'F2 FAIL: malformed event lost or incident not marked'; end if;

 select f.event_id into v_plain from foundation.capture_event_internal(
  'f2-pg17-synthetic','f2:auto:not-synthetic',
  'Non-synthetic marker is excluded from this experimental worker.',
  '{"synthetic":false}'::jsonb,null,
  '00000000-0000-4000-8000-00000000f201'::uuid
 ) f;
 if not exists(select 1 from foundation.event_processing
     where event_id=v_plain and technical_state='QUEUED' and attempts=0) then
   raise exception 'F2 FAIL: non-synthetic event processed by pilot'; end if;

 if has_function_privilege('anon',
    'foundation.pilot_process_event(uuid)','EXECUTE') then
   raise exception 'F2 FAIL: public role can execute internal worker'; end if;
 raise notice 'F2 AUTO PASS: insert trigger creates Work claim; duplicate safe; F0 audit; unknown identity waits and retries; free text waits; malformed incident keeps source; non-pilot excluded';
end;
$f2_test$;