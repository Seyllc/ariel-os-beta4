-- Block 2 contract: durable confirmation inbox (sql/012_confirmation_inbox.sql).
-- All names are FICTIONAL. Mirrors the 2026-11-20 hosted case: a text-only
-- capture names "the heater" in a building with two heaters.
-- Run after a fresh database executes sql/001...012 in order.
do $confirmation_inbox$
declare
 v_site uuid; v_unit uuid; v_north uuid; v_south uuid;
 v_event uuid; v_event2 uuid; v_receipt text; v_state text; v_attempts int;
 r1 uuid; r2 uuid; r3 uuid; v_dup uuid; v_status text; v_n bigint;
 v_ambiguous jsonb:='{"domain":"work","summary":"SYNTHETIC: heater filter changed, scope unclear","facts":{"category":"plumbing","action":"replace_filter","scope_status":"AMBIGUOUS","scope_candidates":["Fictional Cedar Hall / LAB-Q / Heater North","Fictional Cedar Hall / LAB-Q / Heater South"],"confirmation_question":"Which heater had its filter changed?"}}';
 v_bad jsonb;
begin
 v_site:=identity.register('site','Fictional Cedar Hall');
 v_unit:=identity.register('unit','LAB-Q',v_site);
 v_north:=identity.register('equipment','Heater North',v_unit);
 v_south:=identity.register('equipment','Heater South',v_unit);

 select event_id,receipt_status into v_event,v_receipt
 from foundation.capture_event_internal(
   'b2-confirmation','fictional:b2:heater-filter',
   'SYNTHETIC FICTION: changed the heater filter, flow still to verify.',
   '{"synthetic":true}'::jsonb,null,
   '00000000-0000-4000-8000-00000000c002'::uuid);
 if (select technical_state from foundation.event_processing where event_id=v_event)
    <>'WAITING_INTERPRETATION' then
   raise exception 'CONFIRMATION FAIL: capture did not wait for interpretation';
 end if;

 -- 1. Malformed ambiguity envelopes are rejected before anything is stored.
 foreach v_bad in array array[
   jsonb_set(v_ambiguous,'{facts,scope_candidates}','["only one"]'),
   jsonb_set(v_ambiguous,'{facts,scope_candidates}','["Same","same"]'),
   jsonb_set(v_ambiguous,'{facts,scope_candidates}','"not an array"'),
   jsonb_set(v_ambiguous,'{facts,site}','"Fictional Cedar Hall"'),
   v_ambiguous||'{"pending":["verify_flow"]}',
   v_ambiguous||'{"resolved_pending_ids":[]}',
   jsonb_set(v_ambiguous,'{facts,confirmation_question}','42')
 ] loop
   begin
     perform foundation.submit_interpretation(v_event,'fictional:b2:bad','Agent B (unverified)',v_bad);
     raise exception 'CONFIRMATION FAIL: malformed ambiguity accepted: %',v_bad;
   exception when sqlstate '22023' then null;
   end;
 end loop;
 if exists(select 1 from foundation.interpretation where event_id=v_event)
    or exists(select 1 from work.pending where source_event_id=v_event)
    or exists(select 1 from foundation.confirmation where event_id=v_event) then
   raise exception 'CONFIRMATION FAIL: rejected envelope left state behind';
 end if;
 raise notice 'CONFIRMATION ENVELOPE PASS: 7 malformed ambiguity declarations rejected, nothing stored';

 -- 2. Ambiguous revision: stable wait + one OPEN question in the shared inbox.
 select interpretation_id into r1 from foundation.submit_interpretation(
   v_event,'fictional:b2:r1','Agent B (unverified)',v_ambiguous);
 select technical_state,attempts into v_state,v_attempts
   from foundation.event_processing where event_id=v_event;
 if v_state<>'AWAITING_CONFIRMATION' then
   raise exception 'CONFIRMATION FAIL: ambiguous revision left state %',v_state;
 end if;
 select count(*) into v_n from foundation.confirmation_inbox('OPEN') i
  where i.event_id=v_event and i.opened_revision=1
    and jsonb_array_length(i.candidates)=2
    and i.question='Which heater had its filter changed?'
    and i.technical_state='AWAITING_CONFIRMATION' and i.detected_by='AGENT';
 if v_n<>1 then raise exception 'CONFIRMATION FAIL: inbox does not expose the open question'; end if;
 if exists(select 1 from work.claim where source_event_id=v_event)
    or exists(select 1 from work.pending where source_event_id=v_event) then
   raise exception 'CONFIRMATION FAIL: ambiguous revision produced a Work effect';
 end if;
 if not exists(select 1 from work.operational_receipts(v_event,10) x
               where x.interpretation_id=r1
                 and x.domain_status='AWAITING_CONFIRMATION'
                 and x.domain_effect='AWAITING_CONFIRMATION') then
   raise exception 'CONFIRMATION FAIL: receipt does not report AWAITING_CONFIRMATION';
 end if;
 if not exists(select 1 from foundation.event_transition
               where event_id=v_event and previous_state='PROCESSING'
                 and next_state='AWAITING_CONFIRMATION') then
   raise exception 'CONFIRMATION FAIL: transition journal missing the wait';
 end if;
 raise notice 'CONFIRMATION WAIT PASS: AWAITING_CONFIRMATION, one OPEN inbox entry, receipt reports the wait, no Work effect';

 -- 3. Replay is idempotent; reconciliation does not churn a human wait.
 select interpretation_id,receipt_status into v_dup,v_receipt
 from foundation.submit_interpretation(v_event,'fictional:b2:r1','Agent B (unverified)',v_ambiguous);
 if v_dup<>r1 or v_receipt<>'DUPLICATE'
    or (select count(*) from foundation.confirmation where event_id=v_event)<>1 then
   raise exception 'CONFIRMATION FAIL: replay was not a pure duplicate';
 end if;
 perform foundation.reconcile_versioned(25);
 if (select attempts from foundation.event_processing where event_id=v_event)<>v_attempts then
   raise exception 'CONFIRMATION FAIL: reconciliation retried a stable wait';
 end if;
 raise notice 'CONFIRMATION IDEMPOTENCE PASS: replay DUPLICATE, reconcile leaves the wait untouched';

 -- 4. A newer ambiguous revision supersedes the old question; still one open.
 select interpretation_id into r2 from foundation.submit_interpretation(
   v_event,'fictional:b2:r2','Agent C (unverified)',
   jsonb_set(v_ambiguous,'{facts,confirmation_question}','"North or South heater?"'));
 if (select status from foundation.confirmation where opened_by_interpretation_id=r1)<>'SUPERSEDED'
    or (select count(*) from foundation.confirmation where event_id=v_event and status='OPEN')<>1
    or (select question from foundation.confirmation_inbox('OPEN') i where i.event_id=v_event)
       <>'North or South heater?'
    or (select technical_state from foundation.event_processing where event_id=v_event)
       <>'AWAITING_CONFIRMATION' then
   raise exception 'CONFIRMATION FAIL: supersede did not keep exactly one current question';
 end if;
 raise notice 'CONFIRMATION SUPERSEDE PASS: older question closed as SUPERSEDED, newest stays OPEN';

 -- 5. The owner answers through a scoped revision from another agent.
 select interpretation_id into r3 from foundation.submit_interpretation(
   v_event,'fictional:b2:r3','Agent D (unverified)',
   '{"domain":"work","summary":"SYNTHETIC: Heater North filter changed; flow unverified","facts":{"site":"Fictional Cedar Hall","unit":"LAB-Q","equipment":"Heater North","category":"plumbing","action":"replace_filter","scope_status":"OWNER_CONFIRMED"},"pending":["verify_flow"]}');
 if (select technical_state from foundation.event_processing where event_id=v_event)<>'DONE' then
   raise exception 'CONFIRMATION FAIL: answered event not DONE';
 end if;
 select status into v_status from foundation.confirmation where opened_by_interpretation_id=r2;
 if v_status<>'ANSWERED'
    or (select closed_by_interpretation_id from foundation.confirmation
         where opened_by_interpretation_id=r2)<>r3
    or exists(select 1 from foundation.confirmation_inbox('OPEN') i where i.event_id=v_event) then
   raise exception 'CONFIRMATION FAIL: answer did not close the open question';
 end if;
 if (select count(*) from work.claim where source_event_id=v_event
       and equipment_id=v_north and source_interpretation_id=r3)<>1
    or exists(select 1 from work.claim where source_event_id=v_event and equipment_id=v_south) then
   raise exception 'CONFIRMATION FAIL: Work claim not attached to the confirmed heater only';
 end if;
 if (select count(*) from work.pending where source_event_id=v_event
       and pending_key='verify_flow' and site_label='Fictional Cedar Hall'
       and unit_label='LAB-Q' and equipment_label='Heater North')<>1 then
   raise exception 'CONFIRMATION FAIL: follow-up not created with full scope';
 end if;
 raise notice 'CONFIRMATION ANSWER PASS: ANSWERED by r3, DONE, one claim on Heater North, verify_flow scoped';

 -- 6. Answering with a scope not yet registered closes the question but
 --    keeps the normal identity wait (question and identity are separate).
 select event_id into v_event2 from foundation.capture_event_internal(
   'b2-confirmation','fictional:b2:unknown-answer',
   'SYNTHETIC FICTION: changed a heater filter somewhere in Cedar Hall.',
   '{"synthetic":true}'::jsonb,null,
   '00000000-0000-4000-8000-00000000c002'::uuid);
 perform foundation.submit_interpretation(v_event2,'fictional:b2:u1','Agent B (unverified)',v_ambiguous);
 perform foundation.submit_interpretation(v_event2,'fictional:b2:u2','Agent B (unverified)',
   '{"domain":"work","summary":"SYNTHETIC: Heater West in LAB-Q","facts":{"site":"Fictional Cedar Hall","unit":"LAB-Q","equipment":"Heater West","category":"plumbing","action":"replace_filter"}}');
 if (select technical_state from foundation.event_processing where event_id=v_event2)<>'WAITING_IDENTITY'
    or (select status from foundation.confirmation where event_id=v_event2)<>'ANSWERED' then
   raise exception 'CONFIRMATION FAIL: unknown-identity answer mishandled';
 end if;
 raise notice 'CONFIRMATION IDENTITY PASS: answer recorded, unregistered equipment waits as WAITING_IDENTITY, nothing invented';

 -- 7. SERVER detection: no agent declaration, the alias itself is ambiguous.
 perform identity.add_alias(v_north,'Water heater');
 perform identity.add_alias(v_south,'Water heater');
 perform identity.add_alias(v_north,'Boiler');          -- unique alias
 select event_id into v_event2 from foundation.capture_event_internal(
   'b2-confirmation','fictional:b2:server-alias',
   'SYNTHETIC FICTION: replaced the water heater valve in LAB-Q.',
   '{"synthetic":true}'::jsonb,null,
   '00000000-0000-4000-8000-00000000c002'::uuid);
 select interpretation_id into r1 from foundation.submit_interpretation(
   v_event2,'fictional:b2:s1','Agent B (unverified)',
   '{"domain":"work","summary":"SYNTHETIC: water heater valve","facts":{"site":"Fictional Cedar Hall","unit":"LAB-Q","equipment":"Water heater","category":"plumbing","action":"replace_valve"}}');
 if (select technical_state from foundation.event_processing where event_id=v_event2)<>'AWAITING_CONFIRMATION'
    or (select count(*) from foundation.confirmation_inbox('OPEN') i
         where i.event_id=v_event2 and i.detected_by='SERVER'
           and i.candidates='["Fictional Cedar Hall / LAB-Q / Heater North","Fictional Cedar Hall / LAB-Q / Heater South"]'::jsonb
           and i.question like '«Water heater» coincide con 2 equipos%')<>1
    or exists(select 1 from work.claim where source_event_id=v_event2) then
   raise exception 'CONFIRMATION FAIL: server did not surface the shared alias';
 end if;
 select interpretation_id into r2 from foundation.submit_interpretation(
   v_event2,'fictional:b2:s2','Agent C (unverified)',
   '{"domain":"work","summary":"SYNTHETIC: Heater South valve","facts":{"site":"Fictional Cedar Hall","unit":"LAB-Q","equipment":"Heater South","category":"plumbing","action":"replace_valve"}}');
 if (select technical_state from foundation.event_processing where event_id=v_event2)<>'DONE'
    or (select status from foundation.confirmation where opened_by_interpretation_id=r1)<>'ANSWERED'
    or (select count(*) from work.claim where source_event_id=v_event2 and equipment_id=v_south)<>1 then
   raise exception 'CONFIRMATION FAIL: answer to server question not applied';
 end if;
 raise notice 'CONFIRMATION SERVER PASS: shared alias opens a SERVER question with both heaters; explicit answer closes it and applies once';

 -- 8. Not every miss is a question: unique alias and unknown label wait for identity.
 select event_id into v_event2 from foundation.capture_event_internal(
   'b2-confirmation','fictional:b2:unique-alias',
   'SYNTHETIC FICTION: checked the boiler.','{"synthetic":true}'::jsonb,null,
   '00000000-0000-4000-8000-00000000c002'::uuid);
 perform foundation.submit_interpretation(v_event2,'fictional:b2:a1','Agent B (unverified)',
   '{"domain":"work","summary":"SYNTHETIC: boiler check","facts":{"site":"Fictional Cedar Hall","unit":"LAB-Q","equipment":"Boiler","category":"plumbing","action":"inspect"}}');
 if (select technical_state from foundation.event_processing where event_id=v_event2)<>'WAITING_IDENTITY'
    or exists(select 1 from foundation.confirmation where event_id=v_event2) then
   raise exception 'CONFIRMATION FAIL: unique alias raised a question or was applied';
 end if;
 select event_id into v_event2 from foundation.capture_event_internal(
   'b2-confirmation','fictional:b2:unknown-unit',
   'SYNTHETIC FICTION: fixed a sink in a unit nobody registered.','{"synthetic":true}'::jsonb,null,
   '00000000-0000-4000-8000-00000000c002'::uuid);
 perform foundation.submit_interpretation(v_event2,'fictional:b2:k1','Agent B (unverified)',
   '{"domain":"work","summary":"SYNTHETIC: sink fix","facts":{"site":"Fictional Cedar Hall","unit":"LAB-Z","category":"plumbing","action":"fix_sink"}}');
 if (select technical_state from foundation.event_processing where event_id=v_event2)<>'WAITING_IDENTITY'
    or exists(select 1 from foundation.confirmation where event_id=v_event2) then
   raise exception 'CONFIRMATION FAIL: unknown unit raised a question';
 end if;
 raise notice 'CONFIRMATION NO-FALSE-QUESTION PASS: unique alias and unknown unit keep WAITING_IDENTITY, nothing invented';

 -- 9. Unit-level shared alias is also surfaced.
 v_unit:=identity.register('unit','LAB-R',v_site);
 perform identity.add_alias((select id from identity.entity where kind='unit' and label='LAB-Q'),'Back unit');
 perform identity.add_alias(v_unit,'Back unit');
 select event_id into v_event2 from foundation.capture_event_internal(
   'b2-confirmation','fictional:b2:unit-alias',
   'SYNTHETIC FICTION: painted the back unit.','{"synthetic":true}'::jsonb,null,
   '00000000-0000-4000-8000-00000000c002'::uuid);
 perform foundation.submit_interpretation(v_event2,'fictional:b2:v1','Agent B (unverified)',
   '{"domain":"work","summary":"SYNTHETIC: painting","facts":{"site":"Fictional Cedar Hall","unit":"Back unit","category":"paint","action":"paint"}}');
 if (select technical_state from foundation.event_processing where event_id=v_event2)<>'AWAITING_CONFIRMATION'
    or (select candidates from foundation.confirmation where event_id=v_event2 and status='OPEN')
       <>'["Fictional Cedar Hall / LAB-Q","Fictional Cedar Hall / LAB-R"]'::jsonb then
   raise exception 'CONFIRMATION FAIL: shared unit alias not surfaced';
 end if;
 raise notice 'CONFIRMATION UNIT PASS: shared unit alias opens a SERVER question';

 -- 10. The inbox is append-and-close only.
 begin
   delete from foundation.confirmation where event_id=v_event;
   raise exception 'CONFIRMATION FAIL: confirmation row deletable';
 exception when sqlstate '55000' then null;
 end;
 raise notice 'CONFIRMATION INBOX PASS: durable shared inbox, hybrid confirmation contract holds';
end;
$confirmation_inbox$;
