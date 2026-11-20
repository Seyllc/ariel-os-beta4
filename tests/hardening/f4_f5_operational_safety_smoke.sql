-- F4/F5 P0 hardening smoke, disposable PG17 only. Synthetic-only.
-- Run AFTER complete F0–F5 migrations and regressions, then hardening SQL.
-- Negative cases must persist source and interpretation while preventing
-- cross-site/unit/equipment closure and exposing a semantic rejection receipt.
do $test_f4scope$
declare
 v_pending uuid;
 v_origin_event uuid;
 v_resolution_event uuid;
 v_interp uuid;
 v_receipt_status text;
 v_failure_state text;
 v_domain_status text;
 v_effect text;
 v_site text;
 v_unit text;
 v_eq text;
 v_old_claims integer;
 v_idx integer;
 v_case text;
 v_source_ref text;
begin
 select q.id,q.source_event_id into v_pending,v_origin_event
 from work.pilot_pending q
 join foundation.event e on e.id=q.source_event_id
 where e.source_ref='f4-open-before-identity' and q.pending_key='verify_temperature';
 if v_pending is null then
  raise exception 'HARDEN FAIL: base F4 pending fixture missing';
 end if;
 select count(*) into v_old_claims from work.pilot_pending_closure
 where pending_id=v_pending;
 if v_old_claims<>0 then
  raise exception 'HARDEN FAIL: negative test target already resolved';
 end if;

 for v_idx in 1..3 loop
  v_case:=case v_idx when 1 then 'wrong_site'
          when 2 then 'wrong_unit'
          else 'wrong_equipment' end;
  v_site:=case when v_idx=1 then 'F4 Other Campus'
               else 'F4 Blue Roof' end;
  v_unit:=case when v_idx=2 then 'F4-NOT-17'
               else 'F4-17' end;
  v_eq:=case when v_idx=3 then 'Other Fan'
             else null end;
  v_source_ref:='f4h-closure-'||v_case;

  select f.event_id into v_resolution_event
  from foundation.capture_event_internal(
     'f4-hardening','f4h-closure-'||v_case,
     'SYNTHETIC invalid closure attempt: '||v_case,
     '{"synthetic":true}'::jsonb,null,
     '00000000-0000-4000-8000-00000000f801'::uuid
  ) f;

  select s.interpretation_id into v_interp
  from foundation.pilot_submit_interpretation(
     v_resolution_event,'f4h-'||v_case,'Synthetic Agent (declared)',
     jsonb_build_object(
       'domain','work','summary','Unsafe synthetic closure must be blocked',
       'facts',jsonb_strip_nulls(jsonb_build_object(
          'site',v_site,'unit',v_unit,'equipment',v_eq,
          'action','verify_temperature'
       )),
       'resolved_pending_ids',jsonb_build_array(v_pending::text)
     )
  ) s;
  select f.sqlstate into v_failure_state from work.pilot_pending_failure f
  where f.source_interpretation_id=v_interp;
  select r.domain_status,r.domain_effect into v_domain_status,v_effect
  from work.pilot_operational_receipts(v_resolution_event,200) r
  where r.interpretation_id=v_interp;
  if v_failure_state<>'22023'
     or v_domain_status<>'REJECTED'
     or v_effect<>'PENDING_OPERATION_REJECTED'
     or exists(select 1 from work.pilot_pending_closure where pending_id=v_pending)
     or not exists(select 1 from foundation.event where id=v_resolution_event)
     or not exists(select 1 from foundation.pilot_interpretation where id=v_interp)
  then
    raise exception 'HARDEN FAIL: unsafe % closure accepted, lost source or hid rejection (%/%/%)',
        v_case,v_failure_state,v_domain_status,v_effect;
  end if;
 end loop;
 raise notice 'HARDEN F4 NEGATIVE PASS: cross-site, cross-unit, cross-equipment closures rejected, evidence survives, receipt status=REJECTED';
end;
$test_f4scope$;

do $test_f4_missing_scope$
declare v_src uuid;v_pend uuid;v_close_ev uuid;v_close_i uuid;
begin
 select f.event_id into v_src from foundation.capture_event_internal(
   'f4-hardening','f4h-missing-unit','SYNTHETIC pending from site-only report',
   '{"synthetic":true}'::jsonb,null,
   '00000000-0000-4000-8000-00000000f801'::uuid
 ) f;
 perform foundation.pilot_submit_interpretation(
   v_src,'f4h-missing-origin','Synthetic Agent',
   '{"domain":"work","summary":"Site-only source cannot prove unit","facts":{"site":"F4 Blue Roof","action":"inspect"},"pending":["verify_context"]}'::jsonb
 );
 select id into v_pend from work.pilot_pending
 where source_event_id=v_src and pending_key='verify_context';
 if v_pend is null then raise exception 'HARDEN FAIL: missing-scope pending was not captured'; end if;
 select f.event_id into v_close_ev from foundation.capture_event_internal(
   'f4-hardening','f4h-missing-unit-closure',
   'SYNTHETIC claim of closure for unknown unit',
   '{"synthetic":true}'::jsonb,null,
   '00000000-0000-4000-8000-00000000f801'::uuid
 ) f;
 select interpretation_id into v_close_i
 from foundation.pilot_submit_interpretation(
   v_close_ev,'f4h-missing-unit-close','Synthetic Agent',
   jsonb_build_object(
     'domain','work','summary','Attempt closure without original unit',
     'facts',jsonb_build_object(
       'site','F4 Blue Roof','unit','F4-17','action','verify_context'
     ),
     'resolved_pending_ids',jsonb_build_array(v_pend::text)
   )
 );
 if not exists(select 1 from work.pilot_pending_failure
     where source_interpretation_id=v_close_i and sqlstate='22023')
    or exists(select 1 from work.pilot_pending_closure where pending_id=v_pend)
 then
   raise exception 'HARDEN FAIL: incomplete original scope wrongly allowed closure';
 end if;
 raise notice 'HARDEN F4 INCOMPLETE PASS: unresolved original unit refuses automatic closure and keeps pending OPEN';
end;
$test_f4_missing_scope$;

do $test_f4_positive$
declare v_pending uuid;v_close_ev uuid;v_interp uuid;v_closure uuid;
 v_receipt text;v_status text;v_effect text;
begin
 select q.id into v_pending from work.pilot_pending q
 join foundation.event e on e.id=q.source_event_id
 where e.source_ref='f4-open-before-identity'
 and q.pending_key='verify_temperature';
 select f.event_id into v_close_ev from foundation.capture_event_internal(
   'f4-hardening','f4h-valid-closure',
   'SYNTHETIC: temperature tested in exact matching site and unit',
   '{"synthetic":true}'::jsonb,null,
   '00000000-0000-4000-8000-00000000f801'::uuid
 ) f;
 select s.interpretation_id into v_interp
 from foundation.pilot_submit_interpretation(
   v_close_ev,'f4h-valid-closure','Synthetic Agent',
   jsonb_build_object(
      'domain','work','summary','Synthetic temperature follow-up complete',
      'facts',jsonb_build_object(
         'site',' f4 blue roof ','unit',' f4-17 ','action','verify_temperature'
      ),
      'resolved_pending_ids',jsonb_build_array(v_pending::text)
   )
 ) s;
 select c.id into v_closure from work.pilot_pending_closure c
 where c.pending_id=v_pending and c.resolution_interpretation_id=v_interp;
 select r.domain_status,r.domain_effect into v_status,v_effect
 from work.pilot_operational_receipts(v_close_ev,200) r
 where r.interpretation_id=v_interp;
 if v_closure is null or v_status<>'APPLIED'
    or v_effect<>'PENDING_RESOLUTION_RECORDED' then
  raise exception 'HARDEN FAIL: matching casefolded scope not resolved (%) (%)',v_status,v_effect;
 end if;
 select r.receipt_status into v_receipt from work.pilot_resolve_pending(v_pending,v_interp) r;
 if v_receipt<>'DUPLICATE'
   or (select count(*) from work.pilot_pending_closure where pending_id=v_pending)<>1 then
  raise exception 'HARDEN FAIL: closure exact replay not idempotent';
 end if;
 raise notice 'HARDEN F4 POSITIVE PASS: correct normalized scope closes once; retry DUPLICATE; receipt APPLIED';
end;
$test_f4_positive$;

do $test_f5_semantic$
declare v_event uuid;v_review uuid;v_status text;v_effect text;
 v_tech text;v_claim uuid;v_bad_state text;
begin
 select e.id into v_event from foundation.event e
 where e.source_ref='f5-stale-correction';
 if v_event is null then raise exception 'HARDEN FAIL: F5 stale fixture missing';end if;
 select i.id into v_review from foundation.pilot_interpretation i
 where i.event_id=v_event;
 select r.technical_state,r.domain_status,r.domain_effect,r.work_claim_id
 into v_tech,v_status,v_effect,v_claim
 from work.pilot_operational_receipts(v_event,200) r
 where r.interpretation_id=v_review;
 if v_tech<>'DONE' or v_status<>'REJECTED'
  or v_effect<>'REVIEW_REJECTED'
  or v_claim is null
  or not exists(select 1 from work.pilot_claim_review_failure f
                where f.review_interpretation_id=v_review and f.sqlstate='23505')
 then
  raise exception 'HARDEN FAIL: DONE masked invalid correction (% / % / % / %)',
      v_tech,v_status,v_effect,v_claim;
 end if;

 -- Existing valid correction and contradiction must report separate
 -- successful domain writes while the original claim stays immutable.
 select e.id into v_event from foundation.event e
 where e.source_ref='f5-correction-cleaned';
 if v_event is null then raise exception 'HARDEN FAIL: F5 correction fixture absent';end if;
 if not exists(select 1 from work.pilot_operational_receipts(v_event,200) r
   where r.domain_status='APPLIED' and r.domain_effect='CORRECTION_RECORDED') then
  raise exception 'HARDEN FAIL: valid correction receipt not APPLIED';
 end if;
 select e.id into v_event from foundation.event e
 where e.source_ref='f5-dispute-cleaned';
 if not exists(select 1 from work.pilot_operational_receipts(v_event,200) r
   where r.domain_status='APPLIED'
   and r.domain_effect='CONTRADICTION_RECORDED') then
  raise exception 'HARDEN FAIL: evidence-based contradiction not marked recorded';
 end if;
 if has_function_privilege('anon','work.pilot_operational_receipts(uuid,integer)','EXECUTE')
    or has_function_privilege('authenticated','work.pilot_operational_receipts(uuid,integer)','EXECUTE')
 then
  raise exception 'HARDEN FAIL: receipt function exposed to public roles';
 end if;
 raise notice 'HARDEN F5 PASS: technical DONE + semantic REJECTED on stale review; applied correction and contradiction distinct; public EXECUTE denied';
end;
$test_f5_semantic$;
