-- W1 contract (sql/013_multi_fact_items.sql + sql/014_agent_bootstrap.sql),
-- read through the Progressive Retrieval levels of sql/020 (R0 probe -> R1 index).
-- Run after sql/020.
-- All names are FICTIONAL. Mirrors a real pattern: one screenshot carries
-- several facts about one unit (symptoms, what was done, next steps).
-- Run after a fresh database executes sql/001...014 in order.
-- Area entries of every domain (PR3 groups the R1 index by domain).
create or replace function pg_temp.areas_index() returns jsonb language sql stable as $f$
  select jsonb_build_object('areas',coalesce(jsonb_agg(a.value order by d.ordinality,a.ordinality),'[]'::jsonb))
    from jsonb_array_elements(foundation.index()->'domains') with ordinality d,
         jsonb_array_elements(foundation.index(d.value->>'domain')->'areas') with ordinality a
$f$;
do $w1$
declare
 v_site uuid; v_unit uuid; v_north uuid; v_south uuid; v_stat uuid;
 v_event uuid; v_event2 uuid; v_event3 uuid;
 v_interp uuid; v_dup uuid; v_receipt text; v_boot jsonb; v_probe jsonb;
 v_bad jsonb; v_n bigint;
 v_agent constant uuid:='00000000-0000-4000-8000-00000000c003';
 v_items jsonb:='{"domain":"work","summary":"SYNTHETIC: tenant screenshot with five facts","items":[
   {"key":"symptom-not-hot","category":"plumbing","action":"report_symptom","summary":"Water does not get hot enough","site":"Fictional Pine Row","unit":"9Z","equipment":"Heater North","pending":["measure_outlet_temperature"]},
   {"key":"symptom-runs-out","category":"plumbing","action":"report_symptom","summary":"Hot water sometimes runs out","site":"Fictional Pine Row","unit":"9Z","equipment":"Heater North"},
   {"key":"thermostat-raised","category":"plumbing","action":"adjust_thermostat","summary":"Thermostat raised the day before","site":"Fictional Pine Row","unit":"9Z","equipment":"Heater North"},
   {"key":"thermostat-wall","category":"hvac","action":"report_symptom","summary":"Wall thermostat stuck at 71-72","site":"Fictional Pine Row","unit":"9Z","equipment":"Wall Thermostat","pending":["check_thermostat_wiring"]},
   {"key":"bedroom-warm","category":"hvac","action":"report_symptom","summary":"Largest bedroom warmer than the rest","site":"Fictional Pine Row","unit":"9Z"}]}';
begin
 v_probe:=public.ariel_os_probe();
 if v_probe->>'index'<>'select foundation.index();' then
   raise exception 'W1 FAIL: probe does not point to the index';
 end if;

 v_site:=identity.register('site','Fictional Pine Row');
 v_unit:=identity.register('unit','9Z',v_site);
 v_north:=identity.register('equipment','Heater North',v_unit);
 v_south:=identity.register('equipment','Heater South',v_unit);
 v_stat:=identity.register('equipment','Wall Thermostat',v_unit);

 select event_id into v_event from foundation.capture_event_internal(
   'w1-screenshot','fictional:w1:ticket-9z',
   'SYNTHETIC FICTION: tenant says water is not hot enough and sometimes runs out; thermostat raised yesterday; wall thermostat stuck at 71-72; largest bedroom warmer.',
   '{"synthetic":true}'::jsonb,null,v_agent);

 -- 1. A context-free agent finds the event: R1 count -> R3 list -> R4 source.
 v_boot:=pg_temp.areas_index();
 if ((select x.value->'n' from jsonb_array_elements(v_boot->'areas') x where x.value->>'area'='foundation.events')->>'needs_agent')::int<1
    or not (foundation.contract('foundation.events')->'contract' ?& array['capture','interpret'])
    or not exists(select 1 from foundation.event_list() x
                   where x.event_id=v_event and x.technical_state='WAITING_INTERPRETATION')
    or (select raw_text from foundation.event_source(v_event)) not like 'SYNTHETIC FICTION: tenant%' then
   raise exception 'W1 FAIL: index/contract/list/source do not lead to the waiting event';
 end if;
 raise notice 'W1 BOOTSTRAP PASS: probe -> index count -> R2 contract -> R3 event list -> R4 exact source';

 -- 2. Malformed v2 envelopes are rejected before anything is stored.
 foreach v_bad in array array[
   jsonb_set(v_items,'{items}','[]'),
   jsonb_set(v_items,'{items,1,key}','"symptom-not-hot"'),
   jsonb_set(v_items,'{items,0,key}','"Bad Key"'),
   v_items #- '{items,0,unit}',
   jsonb_set(v_items,'{items,0,summary}','""'),
   v_items||'{"facts":{"category":"x","action":"y"}}',
   v_items||'{"pending":["top_level"]}',
   jsonb_set(v_items,'{items,3,pending}','["measure_outlet_temperature"]'),
   jsonb_set(v_items,'{domain}','"office"')
 ] loop
   begin
     perform foundation.submit_interpretation(v_event,'fictional:w1:bad','Agent W (unverified)',v_bad);
     raise exception 'W1 FAIL: malformed items accepted: %',left(v_bad::text,200);
   exception when sqlstate '22023' then null;
   end;
 end loop;
 if exists(select 1 from foundation.interpretation where event_id=v_event) then
   raise exception 'W1 FAIL: rejected envelope stored';
 end if;
 raise notice 'W1 ENVELOPE PASS: 9 malformed v2 envelopes rejected, nothing stored';

 -- 3. Five facts in one capture -> five claims, scoped follow-ups.
 select interpretation_id into v_interp from foundation.submit_interpretation(
   v_event,'fictional:w1:r1','Agent W (unverified)',v_items);
 if (select technical_state from foundation.event_processing where event_id=v_event)<>'DONE'
    or (select count(*) from work.claim where source_event_id=v_event
          and source_interpretation_id=v_interp)<>5
    or (select count(*) from work.claim where source_event_id=v_event
          and item_key='bedroom-warm' and equipment_id is null and unit_id=v_unit)<>1
    or (select count(*) from work.claim where source_event_id=v_event
          and item_key='thermostat-wall' and equipment_id=v_stat)<>1 then
   raise exception 'W1 FAIL: five items did not produce five correctly scoped claims';
 end if;
 if (select count(*) from work.pending where source_event_id=v_event
       and ((pending_key='measure_outlet_temperature' and equipment_label='Heater North')
         or (pending_key='check_thermostat_wiring' and equipment_label='Wall Thermostat'))
       and site_label='Fictional Pine Row' and unit_label='9Z')<>2 then
   raise exception 'W1 FAIL: item follow-ups not scoped to their items';
 end if;
 select count(*) into v_n from work.operational_receipts(v_event,10) r
  where r.interpretation_id=v_interp and r.domain_status='APPLIED'
    and r.work_claim_count=5;
 if v_n<>1 or (select count(*) from work.operational_receipts(v_event,10))<>1 then
   raise exception 'W1 FAIL: receipt is not one row with work_claim_count=5';
 end if;
 raise notice 'W1 MULTIFACT PASS: 5 items -> 5 claims, 2 scoped follow-ups, one receipt row';

 -- 4. Replays add nothing.
 select interpretation_id,receipt_status into v_dup,v_receipt
 from foundation.submit_interpretation(v_event,'fictional:w1:r1','Agent W (unverified)',v_items);
 if v_dup<>v_interp or v_receipt<>'DUPLICATE'
    or foundation.process_event(v_event)<>'DONE'
    or (select count(*) from work.claim where source_event_id=v_event)<>5
    or (select count(*) from work.pending where source_event_id=v_event)<>2 then
   raise exception 'W1 FAIL: replay produced new effects';
 end if;
 raise notice 'W1 IDEMPOTENCE PASS: replay DUPLICATE, reprocess DONE, still 5 claims and 2 follow-ups';

 -- 5. Atomic: one unknown unit holds every item; registering it releases all.
 select event_id into v_event2 from foundation.capture_event_internal(
   'w1-screenshot','fictional:w1:atomic','SYNTHETIC FICTION: three facts, one in a unit not yet registered.',
   '{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_event2,'fictional:w1:a1','Agent W (unverified)',
   '{"domain":"work","summary":"SYNTHETIC: three facts","items":[
     {"key":"a","category":"paint","action":"paint","summary":"Painted hallway","site":"Fictional Pine Row","unit":"9Z"},
     {"key":"b","category":"paint","action":"paint","summary":"Painted door","site":"Fictional Pine Row","unit":"9Z"},
     {"key":"c","category":"drywall","action":"patch","summary":"Patched ceiling","site":"Fictional Pine Row","unit":"9Y","pending":["texture_and_paint"]}]}');
 if (select technical_state from foundation.event_processing where event_id=v_event2)<>'WAITING_IDENTITY'
    or exists(select 1 from work.claim where source_event_id=v_event2)
    or exists(select 1 from foundation.confirmation where event_id=v_event2) then
   raise exception 'W1 FAIL: partial application or false question for an unknown unit';
 end if;
 perform identity.register('unit','9Y',v_site);
 if (select technical_state from foundation.event_processing where event_id=v_event2)<>'DONE'
    or (select count(*) from work.claim where source_event_id=v_event2)<>3
    or (select count(*) from work.pending where source_event_id=v_event2 and unit_label='9Y')<>1 then
   raise exception 'W1 FAIL: registering the unit did not release all items';
 end if;
 raise notice 'W1 ATOMIC PASS: unknown unit holds all items; registration applies all three';

 -- 6. Shared alias inside one item -> SERVER question naming the item.
 perform identity.add_alias(v_north,'Water heater');
 perform identity.add_alias(v_south,'Water heater');
 select event_id into v_event3 from foundation.capture_event_internal(
   'w1-screenshot','fictional:w1:alias','SYNTHETIC FICTION: drained the water heater and checked the thermostat.',
   '{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_event3,'fictional:w1:s1','Agent W (unverified)',
   '{"domain":"work","summary":"SYNTHETIC: two facts","items":[
     {"key":"stat-check","category":"hvac","action":"inspect","summary":"Checked thermostat","site":"Fictional Pine Row","unit":"9Z","equipment":"Wall Thermostat"},
     {"key":"drain","category":"plumbing","action":"drain_tank","summary":"Drained heater","site":"Fictional Pine Row","unit":"9Z","equipment":"Water heater"}]}');
 if (select technical_state from foundation.event_processing where event_id=v_event3)<>'AWAITING_CONFIRMATION'
    or (select count(*) from foundation.confirmation_inbox('OPEN') i
         where i.event_id=v_event3 and i.detected_by='SERVER'
           and i.question like '[drain] «Water heater» coincide con 2 equipos%')<>1
    or exists(select 1 from work.claim where source_event_id=v_event3) then
   raise exception 'W1 FAIL: shared alias in an item not surfaced';
 end if;
 v_boot:=pg_temp.areas_index();
 if ((select x.value->'n' from jsonb_array_elements(v_boot->'areas') x where x.value->>'area'='foundation.events')->>'open_questions')::int<1
    or not exists(select 1 from foundation.confirmation_inbox('OPEN') x where x.event_id=v_event3)
    or not exists(select 1 from work.pending_board('OPEN') x
                   where x.pending_key='measure_outlet_temperature' and x.equipment='Heater North') then
   raise exception 'W1 FAIL: bootstrap misses open question or open follow-up';
 end if;
 perform foundation.submit_interpretation(v_event3,'fictional:w1:s2','Agent X (unverified)',
   '{"domain":"work","summary":"SYNTHETIC: two facts, heater confirmed","items":[
     {"key":"stat-check","category":"hvac","action":"inspect","summary":"Checked thermostat","site":"Fictional Pine Row","unit":"9Z","equipment":"Wall Thermostat"},
     {"key":"drain","category":"plumbing","action":"drain_tank","summary":"Drained heater","site":"Fictional Pine Row","unit":"9Z","equipment":"Heater South"}]}');
 if (select technical_state from foundation.event_processing where event_id=v_event3)<>'DONE'
    or (select status from foundation.confirmation where event_id=v_event3)<>'ANSWERED'
    or (select count(*) from work.claim where source_event_id=v_event3)<>2
    or (select equipment_id from work.claim where source_event_id=v_event3 and item_key='drain')<>v_south then
   raise exception 'W1 FAIL: answered item revision not applied';
 end if;
 raise notice 'W1 ALIAS PASS: [drain] question in inbox and bootstrap; explicit revision ANSWERED and applied';

 -- 7. Index counts agree with the tables.
 v_boot:=pg_temp.areas_index();
 if ((select x.value->'n' from jsonb_array_elements(v_boot->'areas') x where x.value->>'area'='work.facts')->>'open_pending')::bigint<>(select count(*) from work.pending_typed where status='OPEN')
    or ((select x.value->'n' from jsonb_array_elements(v_boot->'areas') x where x.value->>'area'='foundation.events')->>'open_questions')::bigint
       <>(select count(*) from foundation.confirmation where status='OPEN')
    or ((select x.value->'n' from jsonb_array_elements(v_boot->'areas') x where x.value->>'area'='foundation.events')->>'events')::bigint<>(select count(*) from foundation.event) then
   raise exception 'W1 FAIL: bootstrap totals disagree with tables';
 end if;
 raise notice 'W1 PASS: bootstrap continuity + atomic multi-fact interpretation';
end;
$w1$;
