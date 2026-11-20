-- PG17 disposable F3 bridge regression (synthetic only).
-- Run after F0/F1/F2/F2R/F3 baseline migration and tests.
do $f3_bridge_flow$
declare
 v_id uuid; v_site uuid; v_unit uuid; v_eq uuid; v_interp uuid;
 v_claim uuid; v_ref uuid; v_status text; v_version integer; v_actor text;
 v_raw text:='SYNTHETIC F3 BRIDGE: replaced demo filter; airflow verification pending';
 v_attempts integer; v_source jsonb;
begin
 select f.event_id into v_id from foundation.capture_event_internal(
  'f3-bridge-pg17','bridge:identity-late',v_raw,
  '{"synthetic":true,"purpose":"late_identity"}'::jsonb,
  null,'00000000-0000-4000-8000-00000000f501'::uuid
 ) f;
 if (select technical_state from foundation.event_processing
     where event_id=v_id)<>'WAITING_INTERPRETATION' then
  raise exception 'F3B FAIL: source was not waiting interpretation';
 end if;
 select s.interpretation_id,s.version,s.receipt_status,s.actor_verification
 into v_interp,v_version,v_status,v_actor
 from foundation.pilot_submit_interpretation(
  v_id,'f3b:provider-a-v1','Provider A (self-reported)',
  '{"domain":"work","summary":"Replaced demo filter; airflow verification pending","facts":{"site":"F3B East Yard","unit":"F3B-44","equipment":"Vent Fan Demo","action":"replace_filter"},"pending":["verify_airflow"]}'::jsonb
 ) s;
 if v_status<>'RECORDED' or v_version<>1 or v_actor<>'UNVERIFIED' then
  raise exception 'F3B FAIL: versioned interpretation not recorded';
 end if;
 if (select technical_state from foundation.event_processing where event_id=v_id)
    <>'WAITING_IDENTITY'
    or exists(select 1 from work.pilot_claim where source_event_id=v_id) then
  raise exception 'F3B FAIL: event not waiting scoped identity after v1';
 end if;

 v_site:=identity.pilot_register('site','F3B East Yard');
 if (select technical_state from foundation.event_processing where event_id=v_id)
  <>'WAITING_IDENTITY' then
  raise exception 'F3B FAIL: site registration did not preserve waiting identity';
 end if;
 v_unit:=identity.pilot_register('unit','F3B-44',v_site);
 if (select technical_state from foundation.event_processing where event_id=v_id)
  <>'WAITING_IDENTITY' then
  raise exception 'F3B FAIL: unit registration incorrectly applied missing equipment';
 end if;
 v_eq:=identity.pilot_register('equipment','Vent Fan Demo',v_unit);
 if (select technical_state from foundation.event_processing where event_id=v_id)
    <>'DONE' then
  raise exception 'F3B FAIL: equipment insert did not auto-consume versioned interpretation';
 end if;
 select id,source_interpretation_id into v_claim,v_ref
 from work.pilot_claim where source_event_id=v_id;
 if v_claim is null or v_ref<>v_interp
    or (select repair_category from work.pilot_claim where id=v_claim)
       <>'uncategorized'
    or (select action_code from work.pilot_claim where id=v_claim)
       <>'replace_filter' then
   raise exception 'F3B FAIL: Work lacks precise version provenance or fabricated category';
 end if;

 select attempts into v_attempts from foundation.event_processing where event_id=v_id;
 select s.interpretation_id,s.receipt_status into v_ref,v_status
 from foundation.pilot_submit_interpretation(
  v_id,'f3b:provider-a-v1','Provider A (self-reported)',
  '{"domain":"work","summary":"Replaced demo filter; airflow verification pending","facts":{"site":"F3B East Yard","unit":"F3B-44","equipment":"Vent Fan Demo","action":"replace_filter"},"pending":["verify_airflow"]}'::jsonb
 ) s;
 if v_status<>'DUPLICATE' or v_ref<>v_interp then
  raise exception 'F3B FAIL: same submission ref not idempotent';
 end if;
 perform foundation.pilot_submit_interpretation(
  v_id,'f3b:provider-b-v2','Provider B (self-reported)',
  '{"domain":"work","summary":"Added a follow-up note; original Work claim remains immutable","facts":{"site":"F3B East Yard","unit":"F3B-44","equipment":"Vent Fan Demo","action":"replace_filter"},"pending":["verify_airflow"]}'::jsonb
 );
 if (select attempts from foundation.event_processing where event_id=v_id)<>v_attempts
    or (select count(*) from work.pilot_claim where source_event_id=v_id)<>1
    or (select source_interpretation_id from work.pilot_claim
        where source_event_id=v_id)<>v_interp
    or (select count(*) from foundation.pilot_interpretation
        where event_id=v_id)<>2 then
  raise exception 'F3B FAIL: DONE event reprocessed or source interpretation overwritten';
 end if;

 if (select raw_text from foundation.event where id=v_id)<>v_raw
    or (select raw_payload from foundation.event where id=v_id)
     <> '{"synthetic":true,"purpose":"late_identity"}'::jsonb then
  raise exception 'F3B FAIL: raw event mutated during processing';
 end if;
 if has_function_privilege('anon',
     'work.pilot_apply_versioned(uuid,uuid,uuid,uuid,uuid)','EXECUTE') then
  raise exception 'F3B FAIL: private Work version applier exposed to anon';
 end if;
 raise notice 'F3B FLOW PASS: interpretation INSERT -> WAITING_IDENTITY -> site/unit/equipment INSERT -> DONE; Work provenance exact version; DONE not replayed, category uncategorized, immutable event';
end;
$f3_bridge_flow$;

do $f3_bridge_direct$
declare
 v_id uuid; v_site uuid; v_unit uuid; v_interp uuid; v_status text;
begin
 v_site:=identity.pilot_register('site','F3B Ready Site');
 v_unit:=identity.pilot_register('unit','F3B-READY',v_site);
 select f.event_id into v_id from foundation.capture_event_internal(
  'f3-bridge-pg17','bridge:ready','SYNTHETIC: checked drain trap',
  '{"synthetic":true}'::jsonb,null,
  '00000000-0000-4000-8000-00000000f501'::uuid
 ) f;
 select interpretation_id,receipt_status into v_interp,v_status
 from foundation.pilot_submit_interpretation(
  v_id,'f3b:ready-v1','Other provider (self-reported)',
  '{"domain":"work","summary":"Inspected trap","facts":{"site":"F3B Ready Site","unit":"F3B-READY","category":"plumbing","action":"inspect_trap"}}'::jsonb
 );
 if v_status<>'RECORDED'
    or not exists(select 1 from foundation.event_processing where event_id=v_id and technical_state='DONE')
    or not exists(select 1 from work.pilot_claim where source_event_id=v_id
          and source_interpretation_id=v_interp and repair_category='plumbing') then
  raise exception 'F3B FAIL: available identities did not apply immediately';
 end if;
 raise notice 'F3B READY PASS: interpretation insert alone auto-applies Work, preserves category and source interpretation ID';
end;
$f3_bridge_direct$;

do $f3_bridge_revisions$
declare
 v_id uuid; v_site uuid; v_unit uuid; v_v1 uuid; v_v2 uuid; v_status text; v_attempts integer;
 v_other uuid;
begin
 v_site:=identity.pilot_register('site','F3B Revisions Site');
 v_unit:=identity.pilot_register('unit','F3B-REV',v_site);
 select f.event_id into v_id from foundation.capture_event_internal(
  'f3-bridge-pg17','bridge:incomplete','SYNTHETIC: unit reported, no action',
  '{"synthetic":true}'::jsonb,null,
  '00000000-0000-4000-8000-00000000f501'::uuid
 ) f;

 select interpretation_id into v_v1 from foundation.pilot_submit_interpretation(
  v_id,'f3b:missing-action','Provider A',
  '{"domain":"work","summary":"Inspected asset, no known action","facts":{"site":"F3B Revisions Site","unit":"F3B-REV"}}'::jsonb
 );
 if (select technical_state from foundation.event_processing where event_id=v_id)
    <>'WAITING_INTERPRETATION' then
  raise exception 'F3B FAIL: incomplete interpretation should remain pending interpretation';
 end if;

 select interpretation_id into v_v2 from foundation.pilot_submit_interpretation(
  v_id,'f3b:complete-action','Provider B',
  '{"domain":"work","summary":"Inspected test asset","facts":{"site":"F3B Revisions Site","unit":"F3B-REV","action":"inspect_asset"}}'::jsonb
 );
 if (select technical_state from foundation.event_processing where event_id=v_id)<>'DONE'
  or (select source_interpretation_id from work.pilot_claim where source_event_id=v_id)<>v_v2
  or (select count(*) from foundation.pilot_interpretation where event_id=v_id)<>2 then
  raise exception 'F3B FAIL: valid revised interpretation not applied or wrong version';
 end if;

 -- Different domain interpretations never manufacture Work effects.
 select f.event_id into v_other from foundation.capture_event_internal(
  'f3-bridge-pg17','bridge:personal','SYNTHETIC: unrelated domain note',
  '{"synthetic":true}'::jsonb,null,
  '00000000-0000-4000-8000-00000000f501'::uuid
 ) f;
 perform foundation.pilot_submit_interpretation(
  v_other,'f3b:personal-note','Provider C',
  '{"domain":"personal","summary":"Synthetic unrelated domain","facts":{"site":"F3B Ready Site","unit":"F3B-READY","action":"inspect_trap"}}'::jsonb
 );
 if (select technical_state from foundation.event_processing where event_id=v_other)
     <>'WAITING_INTERPRETATION'
    or exists(select 1 from work.pilot_claim where source_event_id=v_other) then
  raise exception 'F3B FAIL: non-Work interpretation caused Work effect';
 end if;
 raise notice 'F3B REVISION PASS: incomplete v1 waits, complete v2 applies, other domains excluded';
end;
$f3_bridge_revisions$;

-- Deliberately inject an application-level Work validation failure.
-- The AFTER INSERT handler must retain the immutable interpretation
-- and source event even if Work refuses the 501-character summary.
do $f3_bridge_fail$
declare
 v_id uuid; v_int uuid; v_site uuid; v_unit uuid; v_reason jsonb;
begin
 v_site:=identity.pilot_register('site','F3B Error Site');
 v_unit:=identity.pilot_register('unit','F3B-ERROR',v_site);
 select f.event_id into v_id from foundation.capture_event_internal(
  'f3-bridge-pg17','bridge:failed-work',
  'SYNTHETIC source must survive a failing Work application',
  '{"synthetic":true}'::jsonb,null,
  '00000000-0000-4000-8000-00000000f501'::uuid
 ) f;
 select s.interpretation_id into v_int
 from foundation.pilot_submit_interpretation(
  v_id,'f3b:invalid-work','Provider A',
  jsonb_build_object(
    'domain','work','summary',repeat('Z',501),
    'facts',jsonb_build_object(
      'site','F3B Error Site','unit','F3B-ERROR','action','inspect'
    )
  )
 ) s;
 select incident_reason into v_reason from foundation.event_processing where event_id=v_id;
 if v_int is null
   or (select technical_state from foundation.event_processing where event_id=v_id)<>'INCIDENT'
   or v_reason->>'sqlstate'<>'22023'
   or (select count(*) from foundation.pilot_interpretation where event_id=v_id)<>1
   or exists(select 1 from work.pilot_claim where source_event_id=v_id)
   or not exists(select 1 from foundation.event where id=v_id) then
  raise exception 'F3B FAIL: failed Work application rolled back source/interpretation or lacked diagnostic';
 end if;
 raise notice 'F3B FAIL-ISOLATION PASS: invalid Work effect leaves interpretation and original source durable, INCIDENT reason persists';
end;
$f3_bridge_fail$;

-- Reconciliation scenario: a versioned interpretation existed before the
-- auto-processing trigger was installed. Simulate by temporarily disabling
-- only that trigger inside disposable CI, then run one-shot reconciliation.
alter table foundation.pilot_interpretation disable trigger pilot_auto_apply_interpretation;
do $f3_bridge_backfill_setup$
declare v_id uuid; v_site uuid; v_unit uuid;
begin
 v_site:=identity.pilot_register('site','F3B Backfill Site');
 v_unit:=identity.pilot_register('unit','F3B-BACK',v_site);
 select f.event_id into v_id from foundation.capture_event_internal(
  'f3-bridge-backfill','bridge:backfill','SYNTHETIC backfill source',
  '{"synthetic":true}'::jsonb,null,
  '00000000-0000-4000-8000-00000000f501'::uuid
 ) f;
 perform foundation.pilot_submit_interpretation(
  v_id,'f3b:pre-bridge','Provider A',
  '{"domain":"work","summary":"Backfilled test","facts":{"site":"F3B Backfill Site","unit":"F3B-BACK","action":"inspect"}}'::jsonb
 );
 if (select technical_state from foundation.event_processing where event_id=v_id)
    <>'WAITING_INTERPRETATION' then
  raise exception 'F3B FAIL: backfill fixture unexpectedly auto-applied';
 end if;
end;
$f3_bridge_backfill_setup$;
alter table foundation.pilot_interpretation enable trigger pilot_auto_apply_interpretation;
do $f3_bridge_backfill_assert$
declare v_id uuid; v_state text;
begin
 select id into v_id from foundation.event
 where source_kind='f3-bridge-backfill' and source_ref='bridge:backfill';
 select t.technical_result into v_state from foundation.pilot_reconcile_versioned(25) t
 where t.event_id=v_id;
 if v_state<>'DONE'
   or not exists(select 1 from work.pilot_claim where source_event_id=v_id
       and source_interpretation_id is not null) then
  raise exception 'F3B FAIL: backfilled interpretation was not applied';
 end if;
 raise notice 'F3B RECONCILIATION PASS: pre-bridge interpretation applied without source mutation';
end;
$f3_bridge_backfill_assert$;
