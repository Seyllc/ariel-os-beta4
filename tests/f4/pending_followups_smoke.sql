-- F4 synthetic pending follow-up regression on disposable PostgreSQL 17.
-- Run F0/F1/F2/F2R/F3/F3 bridge before installing F4.
do $f4_open$
declare
 v_source uuid; v_site uuid; v_unit uuid; v_interp uuid; v_pending uuid;
 v_status text; v_count integer; v_role text;
begin
 -- Capture without known Identity, so pending work must not be lost.
 select f.event_id into v_source from foundation.capture_event_internal(
   'f4-synthetic','f4-open-before-identity',
   'SYNTHETIC: changed test filter, must check airflow and temperature',
   '{"synthetic":true}'::jsonb,null,
   '00000000-0000-4000-8000-00000000f601'::uuid
 ) f;
 select s.interpretation_id into v_interp from
 foundation.pilot_submit_interpretation(
   v_source,'f4-v1','Agent 1',
   '{"domain":"work","summary":"Replaced synthetic test filter; follow-up needed","facts":{"site":"F4 Blue Roof","unit":"F4-17","action":"replace_filter"},"pending":["verify_airflow","verify_temperature"]}'::jsonb
 ) s;
 select count(*) into v_count from work.pilot_pending
  where source_event_id=v_source;
 if v_count<>2 then
   raise exception 'F4 FAIL: expected two independent pending items before Identity, got %',v_count;
 end if;
 if (select technical_state from foundation.event_processing where event_id=v_source)
  <>'WAITING_IDENTITY' then
   raise exception 'F4 FAIL: Work identity resolution not pending';
 end if;
 select id into v_pending from work.pilot_pending
  where source_event_id=v_source and pending_key='verify_airflow';
 if v_pending is null then raise exception 'F4 FAIL: pending missing'; end if;

 -- Agent 2 repeats the same pending on a new, immutable version:
 -- dedup by source_event_id + normalized key, not by agent name.
 perform foundation.pilot_submit_interpretation(
   v_source,'f4-v2','Agent 2',
   '{"domain":"work","summary":"Review: airflow still needs testing","facts":{"site":"F4 Blue Roof","unit":"F4-17","action":"replace_filter"},"pending":[" VERIFY_AIRFLOW ","verify_temperature"]}'::jsonb
 );
 if (select count(*) from work.pilot_pending where source_event_id=v_source)<>2
  or (select source_interpretation_id from work.pilot_pending
      where id=v_pending)<>v_interp then
  raise exception 'F4 FAIL: duplicate pending created by alternate agent';
 end if;
 if (select count(*) from work.pilot_pending_list('OPEN','F4 Blue Roof','F4-17',null)
      where pending_id=v_pending)<>1 then
  raise exception 'F4 FAIL: scoped OPEN query did not find unresolved pending';
 end if;
 if (select count(*) from work.pilot_pending_list('OPEN','F4 Blue Roof','OTHER',null))
     <>0 then
  raise exception 'F4 FAIL: unit filter leaked unrelated pending';
 end if;

 -- Registered Identity later triggers existing F3->Work flow, while
 -- F4 follow-ups persist as independent items.
 v_site:=identity.pilot_register('site','F4 Blue Roof');
 v_unit:=identity.pilot_register('unit','F4-17',v_site);
 if (select technical_state from foundation.event_processing where event_id=v_source)
      <>'DONE'
    or (select count(*) from work.pilot_claim where source_event_id=v_source)<>1
    or (select count(*) from work.pilot_pending where source_event_id=v_source)<>2 then
  raise exception 'F4 FAIL: Identity retry broke pending or Work projection';
 end if;
 raise notice 'F4 OPEN PASS: 2 pending before Identity, versioned cross-agent de-dup, scoped query, Work later DONE';
end;
$f4_open$;

do $f4_close$
declare
 v_pending uuid; v_source uuid; v_closure_event uuid; v_close_interp uuid;
 v_resolution uuid; v_status text; v_count integer;
begin
 select q.id,q.source_event_id into v_pending,v_source
 from work.pilot_pending q join foundation.event e on e.id=q.source_event_id
 where e.source_kind='f4-synthetic' and e.source_ref='f4-open-before-identity'
  and q.pending_key='verify_airflow';

 -- Separate immutable confirmation event, not a mutation to the original.
 select f.event_id into v_closure_event from foundation.capture_event_internal(
   'f4-synthetic','f4-close-evidence-airflow',
   'SYNTHETIC: verified airflow at F4 Blue Roof F4-17. Test passed.',
   '{"synthetic":true}'::jsonb,null,
   '00000000-0000-4000-8000-00000000f601'::uuid
 ) f;
 select s.interpretation_id into v_close_interp
 from foundation.pilot_submit_interpretation(
   v_closure_event,'f4-close-1','Agent 2',
   jsonb_build_object(
     'domain','work',
     'summary','Synthetic airflow verification completed, test passed',
     'facts',jsonb_build_object(
       'site','F4 Blue Roof','unit','F4-17',
       'action','verify_airflow'
     ),
     'resolved_pending_ids',jsonb_build_array(v_pending::text)
   )
 ) s;

 select c.id into v_resolution from work.pilot_pending_closure c
 where c.pending_id=v_pending and c.resolution_event_id=v_closure_event
   and c.resolution_interpretation_id=v_close_interp;
 if v_resolution is null then
  raise exception 'F4 FAIL: interpretation did not auto-resolve explicit pending id';
 end if;
 if (select count(*) from work.pilot_pending_list('RESOLVED','F4 Blue Roof','F4-17',null)
     where pending_id=v_pending)<>1
    or (select count(*) from work.pilot_pending_list('OPEN','F4 Blue Roof','F4-17',null))
      <>1 then
   raise exception 'F4 FAIL: OPEN/RESOLVED query mismatched';
 end if;
 select r.resolution_id,r.receipt_status into v_resolution,v_status
 from work.pilot_resolve_pending(v_pending,v_close_interp) r;
 if v_status<>'DUPLICATE' then
  raise exception 'F4 FAIL: repeated closure not idempotent';
 end if;
 if (select count(*) from work.pilot_pending_closure where pending_id=v_pending)<>1
    or (select raw_text from foundation.event where id=v_source)
       <> 'SYNTHETIC: changed test filter, must check airflow and temperature' then
  raise exception 'F4 FAIL: duplicate closure or original event mutated';
 end if;
 raise notice 'F4 CLOSE PASS: second synthetic event auto-resolved by explicit id, one immutable closure, replay DUPLICATE, one other pending OPEN';
end;
$f4_close$;

do $f4_invalid$
declare
 v_pending uuid; v_other uuid; v_interpretation uuid; v_failure text;
 v_new_event uuid;
begin
 select q.id into v_pending from work.pilot_pending q
 join foundation.event e on e.id=q.source_event_id
 where e.source_ref='f4-open-before-identity' and q.pending_key='verify_airflow';

 -- A forged second completion cannot change first closure.
 select f.event_id into v_new_event from foundation.capture_event_internal(
   'f4-synthetic','f4-second-closure-conflict','SYNTHETIC: conflicting closure',
   '{"synthetic":true}'::jsonb,null,
   '00000000-0000-4000-8000-00000000f601'::uuid
 ) f;
 select s.interpretation_id into v_interpretation
 from foundation.pilot_submit_interpretation(
   v_new_event,'f4-conflict','Agent 3',
   jsonb_build_object(
     'domain','work','summary','Second incompatible closure',
     'facts',jsonb_build_object('action','verify_airflow'),
     'resolved_pending_ids',jsonb_build_array(v_pending::text)
   )
 ) s;
 select sqlstate into v_failure from work.pilot_pending_failure
 where source_interpretation_id=v_interpretation;
 if v_failure<>'23505' then
  raise exception 'F4 FAIL: conflict not logged, got SQLSTATE %',v_failure;
 end if;
 if (select count(*) from work.pilot_pending_closure where pending_id=v_pending)<>1
    or not exists(select 1 from foundation.pilot_interpretation where id=v_interpretation)
    or not exists(select 1 from foundation.event where id=v_new_event) then
  raise exception 'F4 FAIL: conflict overwrote history or rolled back source';
 end if;

 -- Another unrelated agent may append a note without being granted
 -- the ability to close something based on free-text resemblance.
 select f.event_id into v_other from foundation.capture_event_internal(
   'f4-synthetic','f4-unrelated-note',
   'SYNTHETIC: looks like airflow was tested, unconfirmed',
   '{"synthetic":true}'::jsonb,null,
   '00000000-0000-4000-8000-00000000f601'::uuid
 ) f;
 perform foundation.pilot_submit_interpretation(
   v_other,'f4-unconfirmed','Agent 4',
   '{"domain":"work","summary":"Airflow status ambiguous, no explicit resolution","facts":{},"pending":[]}'::jsonb
 );
 if (select count(*) from work.pilot_pending_closure where pending_id=v_pending)<>1 then
  raise exception 'F4 FAIL: free text unexpectedly resolved pending';
 end if;

 if has_function_privilege('anon','work.pilot_pending_list(text,text,text,text)','EXECUTE') then
  raise exception 'F4 FAIL: public API access exposed';
 end if;
 raise notice 'F4 ISOLATION PASS: second closure conflicts but new interpretation persists, unconfirmed text does not close pending, private functions';
end;
$f4_invalid$;

-- Reconcile pre-F4 interpretations once; repeated batch call must add 0.
-- Build a separate old-version fixture with F4 auto trigger disabled in test.
alter table foundation.pilot_interpretation disable trigger pilot_followups_after_interpretation;
do $f4_reconcile_fixture$
declare v_event uuid;
begin
 select f.event_id into v_event from foundation.capture_event_internal(
   'f4-synthetic','f4-preexisting-interpretation',
   'SYNTHETIC: equipment checked, need safety check',
   '{"synthetic":true}'::jsonb,null,
   '00000000-0000-4000-8000-00000000f601'::uuid
 ) f;
 perform foundation.pilot_submit_interpretation(
   v_event,'f4-historic','Synthetic Agent A',
   '{"domain":"work","summary":"Follow up needed","facts":{"site":"F4 Old Place","unit":"OLD-1"},"pending":["verify_safety"]}'::jsonb
 );
 if exists(select 1 from work.pilot_pending where source_event_id=v_event) then
  raise exception 'F4 FAIL: historical fixture auto-processed despite disabled trigger';
 end if;
end;
$f4_reconcile_fixture$;
alter table foundation.pilot_interpretation enable trigger pilot_followups_after_interpretation;

do $f4_reconcile_assert$
declare v_event uuid; v_interp uuid; v_added integer;
begin
 select e.id into v_event from foundation.event e
 where e.source_ref='f4-preexisting-interpretation';
 select i.id into v_interp from foundation.pilot_interpretation i
 where i.event_id=v_event;
 select r.added into v_added from work.pilot_reconcile_pending(25) r
 where r.source_interpretation_id=v_interp;
 if v_added<>1
   or (select count(*) from work.pilot_pending where source_event_id=v_event)<>1 then
  raise exception 'F4 FAIL: previous interpretation not reconciled';
 end if;
 if exists(select 1 from work.pilot_reconcile_pending(25) r
             where r.source_interpretation_id=v_interp) then
  raise exception 'F4 FAIL: reconcile returns already-present pending';
 end if;
 raise notice 'F4 RECONCILIATION PASS: older pending interpretation processed once without duplication';
end;
$f4_reconcile_assert$;
