-- Beta 4 controlled synthetic conversational capture + Identity assessment.
-- Run after F0-F5 + P0 hardening, in disposable PostgreSQL 17.
do $test_capture$
declare
 v_site uuid; v_other_site uuid; v_unit uuid; v_other_unit uuid; v_eq uuid;
 v_event uuid; v_retry_event uuid;
 v_receipt text; v_revision integer; v_scope_id uuid;
 v_status text; v_candidate jsonb; v_prev_status text; v_count int;
 v_error text; v_claim uuid;
begin
 v_site:=identity.pilot_register('site','Cielo Gris Demo');
 v_other_site:=identity.pilot_register('site','Rosa Nube Demo');
 v_unit:=identity.pilot_register('unit','DEMO-T1',v_site);
 v_other_unit:=identity.pilot_register('unit','DEMO-T1',v_other_site);
 v_eq:=identity.pilot_register('equipment','Ventilator Test Rig',v_unit);

 -- Capture conversation first, before knowing whether Identity can resolve.
 select c.event_id,c.receipt_status into v_event,v_receipt
 from foundation.pilot_capture_conversation(
   'sim-capture_001',
   'SYNTHETIC voice note: cleaned a demo test fan; verify airflow later.',
   'voice_transcript',
   '[{"kind":"image_ref","ref":"synthetic://fixtures/mockvent01"}]'::jsonb
 ) c;
 if v_event is null or v_receipt<>'RECEIVED'
   or (select technical_state from foundation.event_processing
      where event_id=v_event)<>'WAITING_INTERPRETATION'
   or (select count(*) from work.pilot_claim where source_event_id=v_event)<>0
   or (select raw_payload #>> '{input_mode}' from foundation.event
        where id=v_event)<>'voice_transcript'
   or (select raw_payload #>> '{attachment_refs,0,ref}'
        from foundation.event where id=v_event)<>'synthetic://fixtures/mockvent01'
 then raise exception 'INTAKE FAIL: capture-first lost source, attached bytes or inferred Work prematurely'; end if;
 select c.event_id,c.receipt_status into v_retry_event,v_receipt
 from foundation.pilot_capture_conversation(
   'sim-capture_001',
   'SYNTHETIC voice note: cleaned a demo test fan; verify airflow later.',
   'voice_transcript',
   '[{"kind":"image_ref","ref":"synthetic://fixtures/mockvent01"}]'::jsonb
 ) c;
 if v_retry_event<>v_event or v_receipt<>'DUPLICATE'
  or (select count(*) from foundation.event where source_ref='sim-capture_001')<>1
 then raise exception 'INTAKE FAIL: repeated same source not idempotent'; end if;

 -- The same unit label across two sites is ambiguous without context.
 select r.review_id,r.review_revision,r.resolution_status,r.candidate_ids
 into v_scope_id,v_revision,v_status,v_candidate
 from identity.pilot_scope_assess(v_event,null,'DEMO-T1',null) r;
 if v_status<>'AMBIGUOUS_UNIT' or v_revision<>1
   or jsonb_array_length(v_candidate)<>2 then
   raise exception 'INTAKE FAIL: missing site guessed identity, status %',v_status;
 end if;

 -- Explicit property/unit/equipment resolves unique canonical synthetic IDs.
 select r.review_revision,r.resolution_status,r.receipt_status
 into v_revision,v_status,v_receipt
 from identity.pilot_scope_assess(
   v_event,'Cielo Gris Demo','DEMO-T1','Ventilator Test Rig'
 ) r;
 if v_status<>'RESOLVED' or v_revision<>2 or v_receipt<>'RECORDED'
   or (select equipment_id from identity.pilot_scope_latest(v_event,200))<>v_eq
 then raise exception 'INTAKE FAIL: full scoped resolution not recorded'; end if;
 select r.review_revision,r.resolution_status,r.receipt_status
 into v_revision,v_status,v_receipt
 from identity.pilot_scope_assess(
   v_event,'Cielo Gris Demo','DEMO-T1','Ventilator Test Rig'
 ) r;
 if v_receipt<>'DUPLICATE' or v_revision<>2 then
  raise exception 'INTAKE FAIL: Identity rerun duplicated same evidence';end if;

 -- The text remains immutable; no Work effect until separate interpretation.
 if (select count(*) from work.pilot_claim where source_event_id=v_event)<>0 then
   raise exception 'INTAKE FAIL: Identity assessment implicitly applied Work';
 end if;

 -- Agent supplies explicitly structured interpretation later.
 perform foundation.pilot_submit_interpretation(
   v_event,'sim-structured-work-v1','Synthetic provider label',
   '{"domain":"work","summary":"Cleaned synthetic ventilator fixture; verify airflow next","facts":{"site":"Cielo Gris Demo","unit":"DEMO-T1","equipment":"Ventilator Test Rig","category":"maintenance","action":"clean_filter"},"pending":["verify_airflow"]}'::jsonb
 );
 select id into v_claim from work.pilot_claim where source_event_id=v_event;
 if v_claim is null
   or (select technical_state from foundation.event_processing
      where event_id=v_event)<>'DONE'
   or (select count(*) from work.pilot_pending where source_event_id=v_event)<>1
   or (select raw_text from foundation.event where id=v_event)
      <> 'SYNTHETIC voice note: cleaned a demo test fan; verify airflow later.'
 then
   raise exception 'INTAKE FAIL: deferred interpretation/Work/pending or raw evidence broken';
 end if;
 raise notice 'INTAKE FLOW PASS: synthetic voice transcript and opaque image ref captured once; ambiguous unit preserved, explicit Identity resolved, Work/pending applied only after versioned interpretation';
end;
$test_capture$;

do $test_unknown_scope$
declare
 v_event uuid;v_site uuid;v_unit uuid;v_eq uuid;
 v_status text;v_review_ver int;v_receipt text;
begin
 select c.event_id into v_event from foundation.pilot_capture_conversation(
  'sim-capture_002',
  'SYNTHETIC note: tested an unknown fan fixture; must not invent unit.',
  'text','[]'::jsonb
 ) c;
 select r.resolution_status into v_status from identity.pilot_scope_assess(
  v_event,'Unregistered Demo Site','NOT-THERE','MISSING-FAN'
 ) r;
 if v_status<>'UNKNOWN_SITE' then
   raise exception 'INTAKE FAIL: unknown site status %',v_status;
 end if;
 v_site:=identity.pilot_register('site','Unregistered Demo Site');
 select r.resolution_status into v_status from identity.pilot_scope_assess(
  v_event,'Unregistered Demo Site','NOT-THERE','MISSING-FAN'
 ) r;
 if v_status<>'UNKNOWN_UNIT' then
   raise exception 'INTAKE FAIL: unknown unit status %',v_status;
 end if;
 v_unit:=identity.pilot_register('unit','NOT-THERE',v_site);
 select r.resolution_status into v_status from identity.pilot_scope_assess(
  v_event,'Unregistered Demo Site','NOT-THERE','MISSING-FAN'
 ) r;
 if v_status<>'UNKNOWN_EQUIPMENT' then
   raise exception 'INTAKE FAIL: unknown equipment status %',v_status;
 end if;
 v_eq:=identity.pilot_register('equipment','MISSING-FAN',v_unit);
 select r.resolution_status,r.review_revision,r.receipt_status
 into v_status,v_review_ver,v_receipt
 from identity.pilot_scope_assess(
  v_event,'Unregistered Demo Site','NOT-THERE','MISSING-FAN'
 ) r;
 if v_status<>'RESOLVED' or v_review_ver<>4 or v_receipt<>'RECORDED'
   or (select count(*) from identity.pilot_scope_review
       where event_id=v_event)<>4 then
   raise exception 'INTAKE FAIL: re-evaluation did not preserve each version';
 end if;
 if (select count(*) from work.pilot_claim where source_event_id=v_event)<>0 then
   raise exception 'INTAKE FAIL: registering Identity applied unrequested Work';
 end if;
 raise notice 'INTAKE RE-EVALUATION PASS: UNKNOWN_SITE -> UNKNOWN_UNIT -> UNKNOWN_EQUIPMENT -> RESOLVED, append-only and no automatic Work';
end;
$test_unknown_scope$;

do $test_negative$
declare
 v_error text;v_oldcount int;
begin
 begin
   perform foundation.pilot_capture_conversation(
      'sim-capture_001','SYNTHETIC altered content must conflict',
      'voice_transcript',
      '[{"kind":"image_ref","ref":"synthetic://fixtures/mockvent01"}]'::jsonb
   );
   raise exception 'INTAKE FAIL: altered idempotency key accepted';
 exception when unique_violation then null;
 end;
 begin
   perform foundation.pilot_capture_conversation(
      'sim-capture_003','SYNTHETIC photo URL must not be stored',
      'text','[{"kind":"image_ref","ref":"https://example.org/secret.jpg"}]'::jsonb
   );
   raise exception 'INTAKE FAIL: external URL accepted';
 exception when invalid_parameter_value then null;
 end;
 begin
   perform foundation.pilot_capture_conversation(
      'real-capture-0001','This must not be accepted in synthetic-only pilot',
      'text','[]'::jsonb
   );
   raise exception 'INTAKE FAIL: non-synthetic source ref allowed';
 exception when invalid_parameter_value then null;
 end;
 if exists(select 1 from foundation.event where source_ref='sim-capture_003')
   or exists(select 1 from foundation.event where source_ref='real-capture-0001') then
   raise exception 'INTAKE FAIL: rejected payload saved';
 end if;
 if has_function_privilege('anon',
      'foundation.pilot_capture_conversation(text,text,text,jsonb)','EXECUTE')
   or has_function_privilege('authenticated',
      'identity.pilot_scope_assess(uuid,text,text,text)','EXECUTE')
 then
   raise exception 'INTAKE FAIL: internal functions publicly callable';
 end if;
 raise notice 'INTAKE NEGATIVE PASS: conflicting replay, external photo ref and non-synthetic envelope rejected; no public function access';
end;
$test_negative$;
