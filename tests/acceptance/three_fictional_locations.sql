-- Acceptance contract: docs/beta4/ACCEPTANCE_THREE_LOCATIONS.md
-- All names are FICTIONAL. No real street, tenant, building or property data.
-- Run only AFTER a fresh blank PG17 DB executes sql/001...012 in order.
do $three_locations$
declare
 a_site uuid;b_site uuid;
 a_unit uuid;b_unit uuid;c_unit uuid;
 heater_east uuid;heater_west uuid;wall_id uuid;stove_id uuid;
 source_heater uuid;source_wall uuid;source_stove uuid;source_replace uuid;
 source_correct uuid;source_dispute uuid;source_badclose uuid;source_goodclose uuid;
 root_id uuid;correction_claim uuid;corr_id uuid;heater_pending_id uuid;
 interp_id uuid;replay_id uuid;v_status text;v_receipt text;v_agent text;
 v_num bigint;v_ref uuid;v_before timestamptz;v_corrected timestamptz;
 v_raw text:='SYNTHETIC FICTION: A technician says a heater valve was replaced in a demo unit.';
begin
 -- Two units in the same fictional building, one distinct fictional property.
 a_site:=identity.register('site','Fictional Juniper Court');
 b_site:=identity.register('site','Fictional Mesa House');
 a_unit:=identity.register('unit','LAB-A',a_site);
 b_unit:=identity.register('unit','LAB-B',a_site);
 c_unit:=identity.register('unit','LAB-C',b_site);
 heater_east:=identity.register('equipment','Heater East',a_unit);
 heater_west:=identity.register('equipment','Heater West',a_unit);
 wall_id:=identity.register('equipment','Wall Panel',b_unit);
 stove_id:=identity.register('equipment','Stove Fixture',c_unit);
 if a_site=b_site or a_unit=b_unit or a_unit=c_unit or
    heater_east=heater_west or (select count(*) from identity.entity
       where kind='unit' and parent_id=a_site)<>2 or
       (select count(*) from identity.entity
       where kind='unit' and parent_id=b_site)<>1 then
    raise exception 'THREE PROPERTIES FAIL: hierarchy not 2+1';
 end if;
 raise notice 'THREE PROPERTIES HIERARCHY PASS: exactly two synthetic units under first site and one under second';

 perform identity.add_alias(heater_east,'Water heater');
 perform identity.add_alias(heater_west,'Water heater');
 select status,candidate_count into v_status,v_num
 from identity.resolve_mention('equipment','Water heater','Fictional Juniper Court','LAB-A');
 if v_status<>'AMBIGUOUS' or v_num<>2 then
   raise exception 'THREE PROPERTIES FAIL: alias ambiguity collapsed into one (%)',v_num;
 end if;
 select status,candidate_count into v_status,v_num
 from identity.resolve_mention('equipment','Heater East','Fictional Juniper Court','LAB-A');
 if v_status<>'RESOLVED' or v_num<>1 then
   raise exception 'THREE PROPERTIES FAIL: explicit equipment cannot resolve';
 end if;
 raise notice 'THREE PROPERTIES AMBIGUITY PASS: two distinct heaters share one alias; explicit equipment resolves one';

 -- Captured before any usable asset identity is supplied by the source.
 select event_id,receipt_status into source_heater,v_receipt
 from foundation.capture_event_internal(
   'clean-three-sites','fictional:heater:001',v_raw,
   '{"synthetic":true}'::jsonb,null,
   '00000000-0000-4000-8000-00000000c001'::uuid
 );
 if source_heater is null or v_receipt<>'RECEIVED'
 or (select technical_state from foundation.event_processing
    where event_id=source_heater)<>'WAITING_INTERPRETATION'
 then raise exception 'THREE PROPERTIES FAIL: capture-first source lost';end if;
 select event_id,receipt_status into replay_id,v_receipt
 from foundation.capture_event_internal(
   'clean-three-sites','fictional:heater:001',v_raw,
   '{"synthetic":true}'::jsonb,null,
   '00000000-0000-4000-8000-00000000c001'::uuid
 );
 if replay_id<>source_heater or v_receipt<>'DUPLICATE' then
   raise exception 'THREE PROPERTIES FAIL: duplicate source did not collapse';end if;
 raise notice 'THREE PROPERTIES CAPTURE PASS: missing identity does not block raw persistence, replay DUPLICATE';

 -- Interpretation 1 names only the ambiguous alias: not enough for Work.
 select interpretation_id into interp_id
 from foundation.submit_interpretation(
   source_heater,'fictional:provider-a-alias','Provider A (unverified)',
   '{"domain":"work","summary":"Ambiguous synthetic heater valve report","facts":{"site":"Fictional Juniper Court","unit":"LAB-A","equipment":"Water heater","category":"plumbing","action":"replace_valve"}}'::jsonb
 );
 -- Since 012 the server itself turns the shared alias into a question.
 if (select technical_state from foundation.event_processing
     where event_id=source_heater)<>'AWAITING_CONFIRMATION'
    or exists(select 1 from work.claim where source_event_id=source_heater)
    or (select count(*) from foundation.confirmation_inbox('OPEN') x
        where x.event_id=source_heater and x.detected_by='SERVER'
          and jsonb_array_length(x.candidates)=2)<>1
 then raise exception 'THREE PROPERTIES FAIL: ambiguous alias was applied or not surfaced';end if;

 -- Provider B, without A's private chat, identifies the exact fixture.
 select interpretation_id,actor_verification into interp_id,v_agent
 from foundation.submit_interpretation(
   source_heater,'fictional:provider-b-explicit','Provider B (unverified)',
   '{"domain":"work","summary":"Exact synthetic heater valve report, later corrected","facts":{"site":"Fictional Juniper Court","unit":"LAB-A","equipment":"Heater East","category":"plumbing","action":"replace_valve"},"pending":["verify_water_temperature"]}'::jsonb
 );
 select id into root_id from work.claim where source_event_id=source_heater;
 select id into heater_pending_id from work.pending
 where source_event_id=source_heater and pending_key='verify_water_temperature';
 if root_id is null or heater_pending_id is null
 or (select equipment_id from work.claim where id=root_id)<>heater_east
 or (select source_interpretation_id from work.claim where id=root_id)<>interp_id
 or (select technical_state from foundation.event_processing
    where event_id=source_heater)<>'DONE'
 or v_agent<>'UNVERIFIED'
 or (select status from foundation.confirmation
     where event_id=source_heater)<>'ANSWERED'
 then raise exception 'THREE PROPERTIES FAIL: cross-agent explicit linking/pending';end if;
 if (select count(*) from work.claim where source_event_id=source_heater)<>1
 or (select count(*) from work.pending where source_event_id=source_heater)<>1
 then raise exception 'THREE PROPERTIES FAIL: duplicate claim or pending';end if;
 v_before:=clock_timestamp();
 raise notice 'THREE PROPERTIES CROSS-AGENT PASS: provider B resolved A source; exact heater linked once with pending';

 -- LAB-B: independent moisture/wall repair; LAB-C: independent stove history.
 select event_id into source_wall from foundation.capture_event_internal(
  'clean-three-sites','fictional:wall:001',
  'SYNTHETIC FICTION: patched damp drywall in LAB-B.',
  '{"synthetic":true}'::jsonb,null,
  '00000000-0000-4000-8000-00000000c001'::uuid
 );
 perform foundation.submit_interpretation(
  source_wall,'fictional:wall-interp','Provider B (unverified)',
  '{"domain":"work","summary":"Patched fictional wall in separate demo unit","facts":{"site":"Fictional Juniper Court","unit":"LAB-B","equipment":"Wall Panel","category":"drywall","action":"patch_wall"},"pending":["verify_wall_dryness"]}'::jsonb
 );
 select event_id into source_stove from foundation.capture_event_internal(
  'clean-three-sites','fictional:stove:diagnosis',
  'SYNTHETIC FICTION: diagnosed a stove at Mesa House.',
  '{"synthetic":true}'::jsonb,null,
  '00000000-0000-4000-8000-00000000c001'::uuid
 );
 perform foundation.submit_interpretation(
  source_stove,'fictional:stove-diagnosis','Provider A (unverified)',
  '{"domain":"work","summary":"Fictional stove diagnosis","facts":{"site":"Fictional Mesa House","unit":"LAB-C","equipment":"Stove Fixture","category":"appliance","action":"diagnose_stove"}}'::jsonb
 );
 select event_id into source_replace from foundation.capture_event_internal(
  'clean-three-sites','fictional:stove:replacement',
  'SYNTHETIC FICTION: replaced the demo stove in LAB-C.',
  '{"synthetic":true}'::jsonb,null,
  '00000000-0000-4000-8000-00000000c001'::uuid
 );
 perform foundation.submit_interpretation(
  source_replace,'fictional:stove-replacement','Provider B (unverified)',
  '{"domain":"work","summary":"Replaced fictional demo stove","facts":{"site":"Fictional Mesa House","unit":"LAB-C","equipment":"Stove Fixture","category":"appliance","action":"replace_stove"}}'::jsonb
 );
 if (select count(*) from work.history('Fictional Mesa House','LAB-C','Stove Fixture'))<>2
 or (select count(*) from work.history('Fictional Juniper Court','LAB-B','Wall Panel'))<>1
 or (select count(*) from work.history('Fictional Mesa House','LAB-B'))<>0
 or (select count(*) from work.history('Fictional Juniper Court','LAB-A','Stove Fixture'))<>0 then
   raise exception 'THREE PROPERTIES FAIL: site and equipment history leaked or lost';
 end if;
 raise notice 'THREE PROPERTIES HISTORY PASS: wall and stove actions stay attached to their own units and sites';

 -- A later separate event expressly corrects the early action, without
 -- rewriting the original; as-of before correction must remain ORIGINAL.
 perform pg_sleep(0.006);
 select event_id into source_correct from foundation.capture_event_internal(
  'clean-three-sites','fictional:heater:correction',
  'SYNTHETIC FICTION: explicit correction -- fitting tightened, not replaced.',
  '{"synthetic":true}'::jsonb,null,
  '00000000-0000-4000-8000-00000000c001'::uuid
 );
 perform foundation.submit_interpretation(
  source_correct,'fictional:provider-c-correction','Provider C (unverified)',
  jsonb_build_object('domain','work',
   'summary','Correction: fictional valve tightened, not replaced',
   'facts',jsonb_build_object(
      'site','Fictional Juniper Court','unit','LAB-A',
      'equipment','Heater East','category','plumbing',
      'action','tighten_fitting'),
   'claim_review',jsonb_build_object(
      'target_claim_id',root_id::text,'kind','CORRECTION',
      'reason','Original synthetic report was explicitly corrected'
   ))
 );
 select id,review_claim_id into corr_id,correction_claim
 from work.claim_review
 where target_claim_id=root_id and review_kind='CORRECTION';
 if corr_id is null or correction_claim is null
 or (select action_code from work.claim where id=root_id)<>'replace_valve'
 or (select raw_text from foundation.event where id=source_heater)<>v_raw
 or (select current_action from work.current_claims('Fictional Juniper Court','LAB-A','Heater East'))<>'tighten_fitting'
 or (select current_state from work.current_claims('Fictional Juniper Court','LAB-A','Heater East'))<>'CORRECTED'
 or (select action_code from work.claim_state_at(root_id,v_before))<>'replace_valve'
 or (select current_state from work.claim_state_at(root_id,v_before))<>'ORIGINAL'
 then raise exception 'THREE PROPERTIES FAIL: original overwritten or as_of/history incorrect';end if;
 v_corrected:=clock_timestamp();
 raise notice 'THREE PROPERTIES CORRECTION PASS: original retained and timestamped view before correction remains ORIGINAL';

 -- Contradiction is not another correction; current action must not switch.
 perform pg_sleep(0.006);
 select event_id into source_dispute from foundation.capture_event_internal(
  'clean-three-sites','fictional:heater:dispute',
  'SYNTHETIC FICTION: second witness disputes whether valve was replaced.',
  '{"synthetic":true}'::jsonb,null,
  '00000000-0000-4000-8000-00000000c001'::uuid
 );
 perform foundation.submit_interpretation(
  source_dispute,'fictional:provider-b-dispute','Provider B (unverified)',
  jsonb_build_object('domain','work',
   'summary','Fictional disagreement; correction not undone',
   'facts',jsonb_build_object(
     'site','Fictional Juniper Court','unit','LAB-A',
     'equipment','Heater East','category','plumbing',
     'action','dispute_fitting_report'),
   'claim_review',jsonb_build_object(
     'target_claim_id',root_id::text,'kind','CONTRADICTION',
     'expected_current_review_id',corr_id::text,
     'reason','Separate contradictory synthetic witness account'
   ))
 );
 if (select current_action from work.current_claims('Fictional Juniper Court','LAB-A','Heater East'))<>'tighten_fitting'
 or (select current_state from work.current_claims('Fictional Juniper Court','LAB-A','Heater East'))<>'DISPUTED'
 or (select current_state from work.claim_state_at(root_id,v_corrected))<>'CORRECTED'
 then raise exception 'THREE PROPERTIES FAIL: contradiction silently became correction';end if;
 raise notice 'THREE PROPERTIES CONTRADICTION PASS: disagreement marked, prior correction is still current';

 -- A closing event from an unrelated site/unit must NOT close the wall
 -- pending in LAB-B; correct followup from same scoped asset must close it.
 select id into v_ref from work.pending
 where source_event_id=source_wall and pending_key='verify_wall_dryness';
 if v_ref is null then
   raise exception 'THREE PROPERTIES FAIL: no wall pending to validate';
 end if;
 select event_id into source_badclose from foundation.capture_event_internal(
  'clean-three-sites','fictional:badclosure',
  'SYNTHETIC FICTION: wrong site tries to close a wall follow-up.',
  '{"synthetic":true}'::jsonb,null,
  '00000000-0000-4000-8000-00000000c001'::uuid
 );
 select interpretation_id into interp_id from foundation.submit_interpretation(
  source_badclose,'fictional:badclose-interp','Provider C (unverified)',
  jsonb_build_object('domain','work','summary','Invalid unrelated closure',
    'facts',jsonb_build_object(
       'site','Fictional Mesa House','unit','LAB-C','equipment','Stove Fixture',
       'category','appliance','action','inspect_stove'),
    'resolved_pending_ids',jsonb_build_array(v_ref::text))
 );
 if exists(select 1 from work.pending_closure where pending_id=v_ref)
    or not exists(select 1 from work.pending_failure
           where source_interpretation_id=interp_id and sqlstate='22023')
    or not exists(select 1 from work.operational_receipts(source_badclose,200)
          where domain_status='REJECTED')
 then raise exception 'THREE PROPERTIES FAIL: cross-site pending closure wrongly accepted';end if;

 select event_id into source_goodclose from foundation.capture_event_internal(
  'clean-three-sites','fictional:goodclosure',
  'SYNTHETIC FICTION: wall dryness is now confirmed in LAB-B.',
  '{"synthetic":true}'::jsonb,null,
  '00000000-0000-4000-8000-00000000c001'::uuid
 );
 perform foundation.submit_interpretation(
  source_goodclose,'fictional:goodclose-interp','Provider A (unverified)',
  jsonb_build_object('domain','work','summary','Valid same-unit wall dryness verification',
    'facts',jsonb_build_object(
       'site','Fictional Juniper Court','unit','LAB-B','equipment','Wall Panel',
       'category','drywall','action','verify_wall_dryness'),
    'resolved_pending_ids',jsonb_build_array(v_ref::text))
 );
 if (select count(*) from work.pending_closure where pending_id=v_ref)<>1
    or (select count(*) from work.pending where source_event_id=source_wall)<>1
 then raise exception 'THREE PROPERTIES FAIL: valid followup or exactly-once broken';end if;
 raise notice 'THREE PROPERTIES FOLLOWUP PASS: invalid cross-property closure rejected; valid same-asset closure once';

 -- Third independent reader reconstructs all three scoped source histories.
 if (select count(*) from work.history('Fictional Juniper Court','LAB-A','Heater East'))<>3
    or (select count(*) from work.history('Fictional Juniper Court','LAB-A','Heater West'))<>0
    or (select count(*) from work.history('Fictional Juniper Court','LAB-B','Wall Panel'))<>2
    or (select count(*) from work.history('Fictional Mesa House','LAB-C','Stove Fixture'))<>3
 then raise exception 'THREE PROPERTIES FAIL: multi-agent read sees incorrect scoped chronology';end if;
 if (select count(*) from foundation.event where source_kind='clean-three-sites')<>8
 then raise exception 'THREE PROPERTIES FAIL: wrong distinct source count';end if;
 raise notice 'THREE PROPERTIES ACCEPTANCE PASS: 2+1 sites, genuine alias ambiguity, durable capture, A->B->C continuity, correction/as_of, bounded scope and exactly-once followup';
end;
$three_locations$;
