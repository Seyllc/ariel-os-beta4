-- F2 targeted regression tests: synthetic PG17, disposable DB only.
-- Loaded after F0/F1/F2 baseline, tests, and pilot_retry_identity_incident.sql.

-- A: WAITING_INTERPRETATION is immutable/pending; registering entities
-- cannot resolve text without a structured interpretation.
do $f2r_entity_flow$
declare
 v_wait uuid; v_event uuid; v_site uuid; v_unit uuid; v_eq uuid;
 v_before integer; v_after integer; v_claim uuid; v_retry text; v_unit_direct uuid;
begin
 select f.event_id into v_wait from foundation.capture_event_internal(
   'f2r-lab','waiting-text','Unstructured synthetic valve mention',
   '{"synthetic":true}'::jsonb,null,
   '00000000-0000-4000-8000-00000000f301'::uuid
 ) f;
 select attempts into v_before from foundation.event_processing where event_id=v_wait;
 if (select technical_state from foundation.event_processing where event_id=v_wait)
    <> 'WAITING_INTERPRETATION' then
  raise exception 'F2R FAIL: text-only event not waiting interpretation';
 end if;

 select f.event_id into v_event from foundation.capture_event_internal(
   'f2r-lab','waiting-scope',
   'Synthetic: repaired a valve on F2R Heater in F2R-12, F2R Site A',
   '{"synthetic":true,"pilot_work":{"category":"plumbing","action":"repair_valve","summary":"Synthetic valve repair","site":"F2R Site A","unit":"F2R-12","equipment":"F2R Heater"}}'::jsonb,
   null,'00000000-0000-4000-8000-00000000f301'::uuid
 ) f;
 if (select technical_state from foundation.event_processing where event_id=v_event)
   <> 'WAITING_IDENTITY' then
  raise exception 'F2R FAIL: missing scope not waiting identity';
 end if;
 -- Unrelated insertion should not retry the waiting source.
 perform identity.pilot_register('site','F2R Irrelevant Site');
 if (select attempts from foundation.event_processing where event_id=v_event)<>1 then
  raise exception 'F2R FAIL: unrelated identity caused retry';
 end if;

 v_site:=identity.pilot_register('site','F2R Site A');
 if (select technical_state from foundation.event_processing where event_id=v_event)
    <> 'WAITING_IDENTITY'
    or (select attempts from foundation.event_processing where event_id=v_event)<>2 then
  raise exception 'F2R FAIL: site insert did not trigger retry';
 end if;

 -- Direct INSERT is also covered, not only identity.pilot_register.
 insert into identity.pilot_entity(kind,label,parent_id)
 values('unit','F2R-12',v_site)
 returning id into v_unit_direct;
 v_unit:=v_unit_direct;
 if (select technical_state from foundation.event_processing where event_id=v_event)
    <> 'WAITING_IDENTITY'
    or (select attempts from foundation.event_processing where event_id=v_event)<>3 then
  raise exception 'F2R FAIL: direct unit INSERT did not trigger retry';
 end if;

 v_eq:=identity.pilot_register('equipment','F2R Heater',v_unit);
 if (select technical_state from foundation.event_processing where event_id=v_event)
    <> 'DONE'
    or (select attempts from foundation.event_processing where event_id=v_event)<>4 then
  raise exception 'F2R FAIL: equipment insert did not auto-complete identity retry';
 end if;
 select id into v_claim from work.pilot_claim
 where source_event_id=v_event and equipment_id=v_eq;
 if v_claim is null then raise exception 'F2R FAIL: Work effect missing'; end if;

 -- DONE never reprocesses, even when invoked directly; no extra claim.
 v_before:=(select attempts from foundation.event_processing where event_id=v_event);
 v_retry:=foundation.pilot_process_event(v_event);
 v_after:=(select attempts from foundation.event_processing where event_id=v_event);
 if v_retry<>'DONE' or v_after<>v_before
    or (select count(*) from work.pilot_claim where source_event_id=v_event)<>1 then
  raise exception 'F2R FAIL: DONE replay changed technical state or claim';
 end if;
 if (select attempts from foundation.event_processing where event_id=v_wait)<>1
    or (select technical_state from foundation.event_processing where event_id=v_wait)
      <> 'WAITING_INTERPRETATION'
    or exists(select 1 from work.pilot_claim where source_event_id=v_wait) then
  raise exception 'F2R FAIL: identity registration retried WAITING_INTERPRETATION';
 end if;
 raise notice 'F2R FLOW PASS: site + direct unit + equipment auto retry; DONE idempotent; WAITING_INTERPRETATION untouched';
end;
$f2r_entity_flow$;

-- B: One identity INSERT may process AT MOST 25 matching waiting events.
do $f2r_cap$
declare
 v_site uuid; v_unit uuid; v_idx integer; v_id uuid;
 v_done integer; v_waiting integer; v_remaining uuid; v_total integer;
begin
 v_site:=identity.pilot_register('site','F2R Cap Site');
 for v_idx in 1..26 loop
   select f.event_id into v_id from foundation.capture_event_internal(
     'f2r-cap','cap:'||v_idx::text,
     'Synthetic cap test #'||v_idx,
     '{"synthetic":true,"pilot_work":{"category":"plumbing","action":"inspect","summary":"Synthetic bounded retry","site":"F2R Cap Site","unit":"CAP-77"}}'::jsonb,
     null,'00000000-0000-4000-8000-00000000f301'::uuid
   ) f;
 end loop;
 select count(*) into v_total from foundation.event_processing p
 join foundation.event e on e.id=p.event_id where e.source_kind='f2r-cap';
 if v_total<>26 then raise exception 'F2R FAIL: cap setup missing events'; end if;

 v_unit:=identity.pilot_register('unit','CAP-77',v_site);

 select count(*) filter(where p.technical_state='DONE'),
        count(*) filter(where p.technical_state='WAITING_IDENTITY')
 into v_done,v_waiting
 from foundation.event_processing p join foundation.event e on e.id=p.event_id
 where e.source_kind='f2r-cap';
 if v_done<>25 or v_waiting<>1 then
  raise exception 'F2R FAIL: INSERT batch exceeded/undershot 25 (% DONE, % WAITING)',
    v_done,v_waiting;
 end if;

 select p.event_id into v_remaining
 from foundation.event_processing p join foundation.event e on e.id=p.event_id
 where e.source_kind='f2r-cap' and p.technical_state='WAITING_IDENTITY';
 if foundation.pilot_process_event(v_remaining)<>'DONE' then
  raise exception 'F2R FAIL: residual capped event not manually retryable';
 end if;
 if (select count(*) from work.pilot_claim c
     join foundation.event e on e.id=c.source_event_id where e.source_kind='f2r-cap')<>26 then
  raise exception 'F2R FAIL: capped batch produced incorrect Work claim count';
 end if;
 raise notice 'F2R CAP PASS: one entity INSERT auto-retried exactly 25 of 26; residual event remains durable and retryable';
end;
$f2r_cap$;

-- C: Persist actual SQLSTATE + truncated MESSAGE, no copy of raw payload.
do $f2r_incident$
declare v_id uuid; v_diag jsonb;
begin
 select f.event_id into v_id from foundation.capture_event_internal(
   'f2r-lab','bad-interpretation',
   'SOURCE_MARKER_MUST_NOT_LEAK_INTO_REASON',
   jsonb_build_object('synthetic',true,'pilot_work',jsonb_build_object(
     'category',repeat('x',81),'action','repair','summary','Bad category',
     'site','F2R Site A','unit','F2R-12')),
   null,'00000000-0000-4000-8000-00000000f301'::uuid
 ) f;
 select incident_reason into v_diag from foundation.event_processing where event_id=v_id;
 if (select technical_state from foundation.event_processing where event_id=v_id)
    <> 'INCIDENT'
    or v_diag->>'sqlstate'<>'22023'
    or v_diag->>'message'<>'Invalid interpretation'
    or length(v_diag->>'message')>500
    or v_diag::text like '%SOURCE_MARKER_MUST_NOT_LEAK_INTO_REASON%'
    or v_diag::text like '%"pilot_work"%' then
  raise exception 'F2R FAIL: incident reason missing, unsafe or malformed: %',v_diag;
 end if;
 raise notice 'F2R INCIDENT PASS: SQLSTATE 22023 and message persisted, no raw text/payload copied';
end;
$f2r_incident$;

-- D: Intentionally make a *retry* throw before pilot_process_event's own
-- inner exception handler. Entity registration and prior capture MUST survive.
create function foundation.f2r_throw_on_projection_update()
returns trigger language plpgsql security invoker set search_path=''
as $body$
begin
  if old.technical_state='WAITING_IDENTITY'
     and new.technical_state='PROCESSING'
     and exists(select 1 from foundation.event e
          where e.id=old.event_id and e.source_ref='f2r:forced-retry') then
    raise exception '%', repeat('Q',720) using errcode='P0001';
  end if;
  return new;
end;
$body$;
create trigger f2r_force_retry_error
before update on foundation.event_processing
for each row execute function foundation.f2r_throw_on_projection_update();

do $f2r_fault_isolation$
declare
 v_event uuid; v_site uuid; v_unit uuid; v_diag jsonb; v_status text;
begin
 select f.event_id into v_event from foundation.capture_event_internal(
   'f2r-lab','f2r:forced-retry',
   'RAW_CAPTURE_MUST_NOT_LEAK__FORCED_FAILURE',
   '{"synthetic":true,"pilot_work":{"category":"plumbing","action":"inspect","summary":"Recovery test","site":"F2R Forced Site","unit":"F2R Forced Unit"}}'::jsonb,
   null,'00000000-0000-4000-8000-00000000f301'::uuid
 ) f;
 if (select technical_state from foundation.event_processing where event_id=v_event)
    <> 'WAITING_IDENTITY' then
  raise exception 'F2R FAIL: forced retry setup incorrect';
 end if;

 -- This INSERT invokes the failing retry but must still commit.
 v_site:=identity.pilot_register('site','F2R Forced Site');
 if not exists(select 1 from identity.pilot_entity where id=v_site)
    or not exists(select 1 from foundation.event where id=v_event) then
  raise exception 'F2R FAIL: retry exception rolled back entity/event';
 end if;
 select incident_reason into v_diag from foundation.event_processing where event_id=v_event;
 if (select technical_state from foundation.event_processing where event_id=v_event)
    <> 'INCIDENT'
    or v_diag->>'sqlstate'<>'P0001'
    or length(v_diag->>'message')<>500
    or v_diag::text like '%RAW_CAPTURE_MUST_NOT_LEAK%'
    or v_diag::text like '%"pilot_work"%' then
  raise exception 'F2R FAIL: retry error not isolated or bounded: %',v_diag;
 end if;
 raise notice 'F2R ISOLATION PASS: identity & source survive forced retry failure, SQLSTATE P0001, message exactly 500 chars';
end;
$f2r_fault_isolation$;

drop trigger f2r_force_retry_error on foundation.event_processing;
drop function foundation.f2r_throw_on_projection_update();

-- E: After the diagnostic has persisted, a successful recovery clears it.
do $f2r_clear$
declare v_id uuid; v_site uuid; v_unit uuid; v_status text;
begin
 select e.id into v_id from foundation.event e
 where e.source_kind='f2r-lab' and e.source_ref='f2r:forced-retry';
 select id into v_site from identity.pilot_entity
 where kind='site' and normalized_label='f2r forced site';

 -- INCIDENT does not auto-retry; explicitly reset technical state for
 -- controlled recovery, retaining the diagnostic until a real DONE.
 v_unit:=identity.pilot_register('unit','F2R Forced Unit',v_site);
 if (select technical_state from foundation.event_processing where event_id=v_id)
    <> 'INCIDENT' then
  raise exception 'F2R FAIL: INCIDENT was auto-retried';
 end if;
 update foundation.event_processing
    set technical_state='WAITING_IDENTITY' where event_id=v_id;
 v_status:=foundation.pilot_process_event(v_id);
 if v_status<>'DONE'
    or (select incident_reason from foundation.event_processing where event_id=v_id)
      is not null
    or (select count(*) from work.pilot_claim where source_event_id=v_id)<>1 then
  raise exception 'F2R FAIL: recovery did not clear reason on DONE';
 end if;
 raise notice 'F2R CLEAR PASS: recovered to DONE and removed persisted incident_reason';
end;
$f2r_clear$;
