-- F5 full synthetic claim correction and contradiction regression. PostgreSQL 17.
-- Run AFTER F0-F4 synthetic suites. No real property, individual or Work data.
do $f5_0$
declare
 v_site uuid; v_unit uuid; v_eq uuid;
 v_origin uuid; v_interp uuid; v_root uuid;
 v_correction_event uuid; v_correction_interp uuid; v_corr_claim uuid;
 v_correction uuid; v_dispute_event uuid; v_dispute_interp uuid;
 v_dispute_id uuid; v_stale_event uuid; v_stale_interp uuid;
 v_valid_event uuid; v_valid_interp uuid; v_valid_corr uuid;
 v_status text; v_fail text;
begin
 v_site:=identity.pilot_register('site','F5 Mock Workshop');
 v_unit:=identity.pilot_register('unit','F5-101',v_site);
 v_eq:=identity.pilot_register('equipment','F5 Demo Fan',v_unit);
 select f.event_id into v_origin from foundation.capture_event_internal(
  'f5-synthetic','f5-original-replacement',
  'Synthetic initial report: REPLACED the fan filter (later discovered inaccurate).',
  '{"synthetic":true}'::jsonb,null,
  '00000000-0000-4000-8000-00000000f701'::uuid
 ) f;
 select s.interpretation_id into v_interp
 from foundation.pilot_submit_interpretation(
  v_origin,'f5:original','Provider A',
  '{"domain":"work","summary":"Synthetic fan filter replaced","facts":{"site":"F5 Mock Workshop","unit":"F5-101","equipment":"F5 Demo Fan","category":"maintenance","action":"replace_filter"}}'::jsonb
 ) s;
 select id into v_root from work.pilot_claim
 where source_event_id=v_origin;
 if v_root is null
 or (select count(*) from work.pilot_current_claims('F5 Mock Workshop','F5-101','F5 Demo Fan'))<>1
 or (select current_state from work.pilot_current_claims('F5 Mock Workshop','F5-101','F5 Demo Fan'))<>'ORIGINAL'
 then raise exception 'F5 FAIL: original root not projected'; end if;

 -- Separate source event explicitly CORRECTS the earlier report.
 select f.event_id into v_correction_event
 from foundation.capture_event_internal(
  'f5-synthetic','f5-correction-cleaned',
  'Correction: I did not replace the filter. I CLEANED it.',
  '{"synthetic":true}'::jsonb,null,
  '00000000-0000-4000-8000-00000000f701'::uuid
 ) f;
 select s.interpretation_id into v_correction_interp
 from foundation.pilot_submit_interpretation(
  v_correction_event,'f5:corrected','Provider B',
  jsonb_build_object(
   'domain','work','summary','Correction: synthetic fan filter cleaned, NOT replaced',
   'facts',jsonb_build_object(
    'site','F5 Mock Workshop','unit','F5-101',
    'equipment','F5 Demo Fan','category','maintenance','action','clean_filter'
   ),
   'claim_review',jsonb_build_object(
    'target_claim_id',v_root::text,'kind','CORRECTION',
    'reason','Explicit source correction: the earlier replace report was mistaken'
   )
  )
 ) s;
 select id into v_correction from work.pilot_claim_review
 where review_interpretation_id=v_correction_interp;
 select id into v_corr_claim from work.pilot_claim
 where source_interpretation_id=v_correction_interp;
 if v_correction is null or v_corr_claim is null
   or (select current_claim_id from work.pilot_current_claims(
        'F5 Mock Workshop','F5-101','F5 Demo Fan'))<>v_corr_claim
   or (select current_action from work.pilot_current_claims(
        'F5 Mock Workshop','F5-101','F5 Demo Fan'))<>'clean_filter'
   or (select current_state from work.pilot_current_claims(
        'F5 Mock Workshop','F5-101','F5 Demo Fan'))<>'CORRECTED'
   or (select action_code from work.pilot_claim where id=v_root)
      <>'replace_filter'
   or (select raw_text from foundation.event where id=v_origin)
      <> 'Synthetic initial report: REPLACED the fan filter (later discovered inaccurate).'
   or (select count(*) from work.pilot_current_claims(
        'F5 Mock Workshop','F5-101','F5 Demo Fan'))<>1
 then raise exception 'F5 FAIL: correction not current or original evidence mutated'; end if;

 -- Explicit contradiction concerns the CURRENT corrected version.
 -- It records disagreement but must not promote last writer's claim.
 select f.event_id into v_dispute_event
 from foundation.capture_event_internal(
  'f5-synthetic','f5-dispute-cleaned',
  'Contradiction: witness believes filter was replaced, not cleaned. Disputed.',
  '{"synthetic":true}'::jsonb,null,
  '00000000-0000-4000-8000-00000000f701'::uuid
 ) f;
 select s.interpretation_id into v_dispute_interp
 from foundation.pilot_submit_interpretation(
  v_dispute_event,'f5:dispute','Provider C',
  jsonb_build_object(
    'domain','work','summary','Witness disputes prior cleaned-filter correction',
    'facts',jsonb_build_object(
     'site','F5 Mock Workshop','unit','F5-101',
     'equipment','F5 Demo Fan','category','maintenance','action','replace_filter'
    ),
    'claim_review',jsonb_build_object(
     'target_claim_id',v_root::text,'kind','CONTRADICTION',
     'expected_current_review_id',v_correction::text,
     'reason','Conflicting witness account, insufficient corroboration'
    )
  )
 ) s;
 select id into v_dispute_id from work.pilot_claim_review
 where review_interpretation_id=v_dispute_interp;
 if v_dispute_id is null
   or (select current_state from work.pilot_current_claims(
      'F5 Mock Workshop','F5-101','F5 Demo Fan'))<>'DISPUTED'
   or (select current_action from work.pilot_current_claims(
      'F5 Mock Workshop','F5-101','F5 Demo Fan'))<>'clean_filter'
   or (select active_contradictions from work.pilot_current_claims(
      'F5 Mock Workshop','F5-101','F5 Demo Fan'))<>1
 then raise exception 'F5 FAIL: contradiction promoted to truth or not flagged'; end if;

 -- A stale correction MUST NOT supersede an already corrected version.
 select f.event_id into v_stale_event
 from foundation.capture_event_internal(
  'f5-synthetic','f5-stale-correction',
  'Synthetic: another agent tries to rewrite root without expected version.',
  '{"synthetic":true}'::jsonb,null,
  '00000000-0000-4000-8000-00000000f701'::uuid
 ) f;
 select s.interpretation_id into v_stale_interp
 from foundation.pilot_submit_interpretation(
  v_stale_event,'f5:stale','Provider D',
  jsonb_build_object(
   'domain','work','summary','Stale correction MUST NOT replace current',
   'facts',jsonb_build_object(
     'site','F5 Mock Workshop','unit','F5-101',
     'equipment','F5 Demo Fan','action','repair_filter'
   ),
   'claim_review',jsonb_build_object(
     'target_claim_id',v_root::text,'kind','CORRECTION',
     'reason','Out of date report'
   )
  )
 ) s;
 select sqlstate into v_fail from work.pilot_claim_review_failure
 where review_interpretation_id=v_stale_interp;
 if v_fail<>'23505'
    or not exists(select 1 from foundation.pilot_interpretation where id=v_stale_interp)
    or (select count(*) from work.pilot_claim_review where target_claim_id=v_root)<>2
    or (select current_action from work.pilot_current_claims(
      'F5 Mock Workshop','F5-101','F5 Demo Fan'))<>'clean_filter'
 then raise exception 'F5 FAIL: stale correction overwritten truth or lost evidence'; end if;

 -- A second CORRECTION references the exact current correction and moves
 -- the projection forward, leaving the historical contradiction intact.
 select f.event_id into v_valid_event from foundation.capture_event_internal(
  'f5-synthetic','f5-newer-correction',
  'New synthetic inspection confirms the filter was cleaned, not replaced.',
  '{"synthetic":true}'::jsonb,null,
  '00000000-0000-4000-8000-00000000f701'::uuid
 ) f;
 select s.interpretation_id into v_valid_interp
 from foundation.pilot_submit_interpretation(
  v_valid_event,'f5:newer','Provider E',
  jsonb_build_object(
   'domain','work','summary','Inspection confirms the demo filter was cleaned',
   'facts',jsonb_build_object(
     'site','F5 Mock Workshop','unit','F5-101',
     'equipment','F5 Demo Fan','category','maintenance',
     'action','clean_filter_confirmed'
   ),
   'claim_review',jsonb_build_object(
     'target_claim_id',v_root::text,'kind','CORRECTION',
     'expected_current_review_id',v_correction::text,
     'reason','New synthetic inspection supports cleaned filter'
   )
  )
 ) s;
 select id into v_valid_corr from work.pilot_claim_review
 where review_interpretation_id=v_valid_interp;
 if v_valid_corr is null
  or (select current_correction_id from work.pilot_current_claims(
      'F5 Mock Workshop','F5-101','F5 Demo Fan'))<>v_valid_corr
  or (select current_state from work.pilot_current_claims(
      'F5 Mock Workshop','F5-101','F5 Demo Fan'))<>'CORRECTED'
  or (select current_action from work.pilot_current_claims(
      'F5 Mock Workshop','F5-101','F5 Demo Fan'))<>'clean_filter_confirmed'
  or (select total_review_events from work.pilot_current_claims(
      'F5 Mock Workshop','F5-101','F5 Demo Fan'))<>3
  or (select count(*) from work.pilot_claim_review_history(v_root))<>3
 then raise exception 'F5 FAIL: version chain or historic dispute lost'; end if;

 select q.review_id,q.receipt_status into v_corr_claim,v_status
 from work.pilot_apply_claim_review(v_valid_interp) q;
 if v_status<>'DUPLICATE' or v_corr_claim<>v_valid_corr then
  raise exception 'F5 FAIL: identical review replay not idempotent'; end if;
 if has_function_privilege('anon',
   'work.pilot_apply_claim_review(uuid)','EXECUTE') or has_function_privilege(
   'anon','work.pilot_current_claims(text,text,text)','EXECUTE') then
  raise exception 'F5 FAIL: review public ACL'; end if;
 raise notice 'F5 CHAIN PASS: original retained; explicit correction -> clean, contradiction -> DISPUTED without overwrite, stale correction rejected, newer supported correction -> CORRECTED; full immutable history and idempotency';
end;
$f5_0$;

do $f5_scope$
declare
 v_site uuid; v_unit uuid; v_event uuid; v_interp uuid;
 v_root uuid; v_invalid_event uuid; v_invalid_interp uuid; v_failure text;
begin
 v_site:=identity.pilot_register('site','F5 Separate Site');
 v_unit:=identity.pilot_register('unit','F5-OTHER',v_site);
 select f.event_id into v_event from foundation.capture_event_internal(
  'f5-synthetic','f5-target-other',
  'SYNTHETIC independent site fixture',
  '{"synthetic":true}'::jsonb,null,
  '00000000-0000-4000-8000-00000000f701'::uuid
 ) f;
 select s.interpretation_id into v_interp from foundation.pilot_submit_interpretation(
  v_event,'f5:other-root','Provider A',
  '{"domain":"work","summary":"Independent synthetic inspection","facts":{"site":"F5 Separate Site","unit":"F5-OTHER","action":"inspect"}}'::jsonb
 ) s;
 select id into v_root from work.pilot_claim where source_event_id=v_event;
 select f.event_id into v_invalid_event from foundation.capture_event_internal(
  'f5-synthetic','f5-wrong-scope',
  'SYNTHETIC cross-site correction attempt',
  '{"synthetic":true}'::jsonb,null,
  '00000000-0000-4000-8000-00000000f701'::uuid
 ) f;
 select s.interpretation_id into v_invalid_interp from foundation.pilot_submit_interpretation(
  v_invalid_event,'f5:cross-site','Provider B',
  jsonb_build_object(
   'domain','work','summary','Attempt to correct another site',
   'facts',jsonb_build_object(
     'site','F5 Mock Workshop','unit','F5-101',
     'equipment','F5 Demo Fan','action','inspect'
   ),
   'claim_review',jsonb_build_object(
     'target_claim_id',v_root::text,'kind','CORRECTION',
     'reason','Incompatible property scope'
   )
  )
 ) s;
 select sqlstate into v_failure from work.pilot_claim_review_failure
 where review_interpretation_id=v_invalid_interp;
 if v_failure<>'22023'
   or exists(select 1 from work.pilot_claim_review where target_claim_id=v_root)
   or (select current_state from work.pilot_current_claims('F5 Separate Site','F5-OTHER',null))<>'ORIGINAL'
 then
   raise exception 'F5 FAIL: cross-scope correction accepted or failed without diagnostic';
 end if;
 raise notice 'F5 SCOPE PASS: wrong unit/site/equipment review stays evidence, never overwrites root';
end;
$f5_scope$;

-- Simulate an interpretation written before the F5 dispatcher existed:
-- temporarily disable the two F5 dispatch triggers in this disposable PG17 DB.
alter table foundation.pilot_interpretation disable trigger pilot_review_after_interpretation;
alter table work.pilot_claim disable trigger pilot_review_after_work_claim;
do $f5_reconcile_fixture$
declare
 v_site uuid; v_unit uuid; v_event uuid; v_root_event uuid;
 v_root uuid; v_interp uuid;
begin
 v_site:=identity.pilot_register('site','F5 Backfill Site');
 v_unit:=identity.pilot_register('unit','F5-BACK',v_site);
 select f.event_id into v_root_event from foundation.capture_event_internal(
  'f5-backfill','f5-backfill-root','SYNTHETIC backfill root',
  '{"synthetic":true}'::jsonb,null,
  '00000000-0000-4000-8000-00000000f701'::uuid
 ) f;
 perform foundation.pilot_submit_interpretation(
  v_root_event,'f5:backfill-original','Provider A',
  '{"domain":"work","summary":"Originally replaced","facts":{"site":"F5 Backfill Site","unit":"F5-BACK","action":"replace"}}'::jsonb
 );
 select id into v_root from work.pilot_claim where source_event_id=v_root_event;
 select f.event_id into v_event from foundation.capture_event_internal(
  'f5-backfill','f5-backfill-review','SYNTHETIC correction written before F5',
  '{"synthetic":true}'::jsonb,null,
  '00000000-0000-4000-8000-00000000f701'::uuid
 ) f;
 select s.interpretation_id into v_interp from foundation.pilot_submit_interpretation(
  v_event,'f5:backfill-review','Provider B',
  jsonb_build_object(
    'domain','work','summary','Actually cleaned',
    'facts',jsonb_build_object('site','F5 Backfill Site','unit','F5-BACK','action','clean'),
    'claim_review',jsonb_build_object(
      'target_claim_id',v_root::text,'kind','CORRECTION','reason','Explicit original mistake'
    )
  )
 ) s;
 if exists(select 1 from work.pilot_claim_review where review_interpretation_id=v_interp) then
  raise exception 'F5 FAIL: fixture applied with dispatcher disabled';
 end if;
end;
$f5_reconcile_fixture$;
alter table foundation.pilot_interpretation enable trigger pilot_review_after_interpretation;
alter table work.pilot_claim enable trigger pilot_review_after_work_claim;

do $f5_reconcile_assert$
declare v_id uuid; v_receipt text;
begin
 select i.id into v_id from foundation.pilot_interpretation i
 join foundation.event e on e.id=i.event_id where e.source_ref='f5-backfill-review';
 select r.review_receipt into v_receipt from work.pilot_reconcile_claim_reviews(25) r
 where r.interpretation_id=v_id;
 if v_receipt<>'RECORDED'
  or (select current_action from work.pilot_current_claims('F5 Backfill Site','F5-BACK',null))<>'clean'
  or exists(select 1 from work.pilot_reconcile_claim_reviews(25)
            where interpretation_id=v_id) then
   raise exception 'F5 FAIL: backfill did not apply exactly once';
 end if;
 raise notice 'F5 RECONCILE PASS: past correction claim linked and current state derived without modifying source';
end;
$f5_reconcile_assert$;
