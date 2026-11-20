-- Beta 4 bounded recovery tests; dispose of PG17 instance after run.
-- Models the original failure as immutable, and records recovery as a
-- separate append-only attempt. All original report text is fictitious.
do $recovery_foundation_setup$
declare v_site uuid;v_event uuid;v_interp uuid;v_status text;
begin
 v_site:=identity.pilot_register('site','Recover Pilot Demo');
 select f.event_id into v_event from foundation.capture_event_internal(
  'b4-recovery-fixture','synthetic-recovery-foundation-01',
  'SYNTHETIC: WORK: fictional fan inspection, must identify the missing unit.',
  '{"synthetic":true}'::jsonb,null,
  '00000000-0000-4000-8000-00000000fa01'::uuid
 ) f;
 select s.interpretation_id into v_interp from foundation.pilot_submit_interpretation(
  v_event,'recovery-foundation-v1','Provider neutral synthetic pilot',
  '{"domain":"work","summary":"Synthetic fan inspected","facts":{"site":"Recover Pilot Demo","unit":"RECOVER-1","action":"inspect_fan"}}'::jsonb
 ) s;
 select technical_state into v_status from foundation.event_processing
 where event_id=v_event;
 if v_status<>'WAITING_IDENTITY' or exists(
     select 1 from work.pilot_claim where source_event_id=v_event
 ) then raise exception 'RECOVERY FAIL: missing-identity fixture incorrect (%)',v_status;end if;
 perform intake.pilot_recovery_discover(100);
 if not exists(
   select 1 from intake.pilot_recovery_status(v_event) x
   where x.recovery_kind='FOUNDATION'
     and x.recovery_status='WAITING_DEPENDENCY'
     and x.attempts=0
 ) then raise exception 'RECOVERY FAIL: missing identity must wait, not retry hot';end if;
 raise notice 'RECOVERY WAIT PASS: unresolved Identity preserved as WAITING_DEPENDENCY without replay';
end;
$recovery_foundation_setup$;

-- In disposable CI ONLY disable the existing Identity automatic trigger so
-- we can prove the NEW bounded recovery runner, not the old Identity trigger.
alter table identity.pilot_entity disable trigger pilot_retry_waiting_identity;
do $recovery_foundation_run$
declare v_site uuid;v_event uuid;v_result text;
begin
 select id into v_site from identity.pilot_entity
 where kind='site' and normalized_label='recover pilot demo';
 perform identity.pilot_register('unit','RECOVER-1',v_site);
 select e.id into v_event from foundation.event e
 where source_ref='synthetic-recovery-foundation-01';
 perform intake.pilot_recovery_discover(100);
 if not exists(select 1 from intake.pilot_recovery_status(v_event) x
       where x.recovery_status='RETRYABLE') then
   raise exception 'RECOVERY FAIL: registered Identity did not wake case';
 end if;
 perform intake.pilot_recovery_run(25,v_event);
 select technical_state into v_result from foundation.event_processing
 where event_id=v_event;
 if v_result<>'DONE'
    or (select count(*) from work.pilot_claim where source_event_id=v_event)<>1
    or not exists(select 1 from intake.pilot_recovery_status(v_event) x
         where x.recovery_status='RECOVERED' and x.attempts=1)
    or not exists(select 1 from intake.pilot_recovery_attempt a
      join intake.pilot_recovery_ticket t on t.id=a.ticket_id
      where t.source_event_id=v_event and a.operation_result='RECOVERED'
        and a.attempt_number=1)
 then raise exception 'RECOVERY FAIL: bounded Foundation retry failed (%)',v_result;end if;
 raise notice 'RECOVERY FOUNDATION PASS: after Identity dependency, one bounded attempt reaches DONE and one Work claim, preserving original history';
end;
$recovery_foundation_run$;
alter table identity.pilot_entity enable trigger pilot_retry_waiting_identity;

-- Test that an original F4 failure is immutable but a transient 40001 can
-- be retried with exactly-once output and an explicit post-recovery receipt.
alter table foundation.pilot_interpretation disable trigger pilot_followups_after_interpretation;
do $recovery_work_setup$
declare v_site uuid;v_unit uuid;v_event uuid;v_interp uuid;
begin
 v_site:=identity.pilot_register('site','Recover F4 Demo');
 v_unit:=identity.pilot_register('unit','RETRY-2',v_site);
 select f.event_id into v_event from foundation.capture_event_internal(
  'b4-recovery-fixture','synthetic-recovery-pending-01',
  'SYNTHETIC: WORK: check a fictional pump, need pressure reading.',
  '{"synthetic":true}'::jsonb,null,
  '00000000-0000-4000-8000-00000000fa01'::uuid
 ) f;
 select s.interpretation_id into v_interp from foundation.pilot_submit_interpretation(
  v_event,'recovery-pending-v1','Synthetic provider',
  '{"domain":"work","summary":"Synthetic pump test, needs pressure followup","facts":{"site":"Recover F4 Demo","unit":"RETRY-2","action":"check_pump"},"pending":["verify_pressure"]}'::jsonb
 ) s;
 if (select count(*) from work.pilot_pending where source_event_id=v_event)<>0
  or (select count(*) from work.pilot_claim where source_event_id=v_event)<>1 then
  raise exception 'RECOVERY FAIL: F4 trigger-disabled fixture wrong';
 end if;
 insert into work.pilot_pending_failure(source_interpretation_id,sqlstate,error_message)
 values(v_interp,'40001','Synthetic forced transient failure for disposable CI only');
 perform intake.pilot_recovery_discover(100);
 if not exists(select 1 from intake.pilot_recovery_status(v_event) x
     where x.recovery_kind='WORK_PENDING'
       and x.recovery_status='RETRYABLE' and x.attempts=0)
 then raise exception 'RECOVERY FAIL: 40001 not classified transient';end if;
 raise notice 'RECOVERY TRANSIENT READY PASS: synthetic 40001 failure queued, immutable old failure retained';
end;
$recovery_work_setup$;
alter table foundation.pilot_interpretation enable trigger pilot_followups_after_interpretation;

do $recovery_work_apply$
declare v_event uuid;v_interp uuid;v_retry_count int;
begin
 select e.id into v_event from foundation.event e
 where e.source_ref='synthetic-recovery-pending-01';
 select i.id into v_interp from foundation.pilot_interpretation i
 where i.event_id=v_event;
 perform intake.pilot_recovery_run(25,v_event);
 if (select count(*) from work.pilot_pending
      where source_event_id=v_event and pending_key='verify_pressure')<>1
   or not exists(select 1 from intake.pilot_recovery_status(v_event) x
     where x.recovery_kind='WORK_PENDING'
     and x.recovery_status='RECOVERED' and x.attempts=1)
   or not exists(select 1 from work.pilot_pending_failure
      where source_interpretation_id=v_interp and sqlstate='40001')
   or not exists(select 1 from intake.pilot_effective_receipt(v_event) x
      where x.interpretation_id=v_interp
        and x.original_domain_status='REJECTED'
        and x.effective_domain_status='APPLIED_AFTER_RECOVERY'
        and x.historical_error_sqlstate='40001')
 then raise exception 'RECOVERY FAIL: F4 transient did not recover or receipt lies';end if;
 select count(*) into v_retry_count from intake.pilot_recovery_run(25,v_event);
 if (select count(*) from work.pilot_pending where source_event_id=v_event)<>1
 then raise exception 'RECOVERY FAIL: duplicate pending after retry';end if;
 raise notice 'RECOVERY F4 PASS: transient 40001 recovered, original failure retained, effective APPLIED_AFTER_RECOVERY, one pending, no duplicate';
end;
$recovery_work_apply$;

do $recovery_terminal$
declare v_stale uuid;v_negative uuid;v_count integer;
begin
 select id into v_stale from foundation.event
 where source_ref='f5-stale-correction';
 select e.id into v_negative from foundation.event e
 where e.source_ref='f4h-closure-wrong_site';
 perform intake.pilot_recovery_discover(100);
 if not exists(select 1 from intake.pilot_recovery_status(v_stale) x
   where x.recovery_kind='WORK_REVIEW'
     and x.recovery_status='REVIEW_REQUIRED' and x.attempts=0
     and x.source_sqlstate='23505')
   or not exists(select 1 from intake.pilot_recovery_status(v_negative) x
   where x.recovery_kind='WORK_PENDING'
     and x.recovery_status='REVIEW_REQUIRED' and x.attempts=0
     and x.source_sqlstate='22023')
 then raise exception 'RECOVERY FAIL: terminal semantic rejection incorrectly classified';end if;
 if (select count(*) from intake.pilot_recovery_attempt a
      join intake.pilot_recovery_ticket t on t.id=a.ticket_id
      where t.source_event_id in (v_stale,v_negative))<>0
 then raise exception 'RECOVERY FAIL: permanent errors retried';end if;
 if has_function_privilege('anon','intake.pilot_recovery_run(integer,uuid)','EXECUTE')
   or has_function_privilege('authenticated',
       'intake.pilot_recovery_discover(integer)','EXECUTE') then
   raise exception 'RECOVERY FAIL: recovery functions exposed';
 end if;
 raise notice 'RECOVERY TERMINAL PASS: stale correction 23505 and scope rejection 22023 require review, never blind retries; private access';
end;
$recovery_terminal$;


-- Existing F3 Identity trigger can independently solve the event before
-- this manual recovery runner is called. Its completed work must still
-- be acknowledged once in our ledger, without attempting a second repair.
do $recovery_external_resolution$
declare v_site uuid;v_event uuid;v_status text;v_ticket uuid;
begin
 v_site:=identity.pilot_register('site','Externally Resolved Demo');
 select e.event_id into v_event from foundation.capture_event_internal(
   'b4-recovery-fixture','synthetic-recovery-external-001',
   'SYNTHETIC: WORK: inspect mock motor in a unit awaiting registration.',
   '{"synthetic":true}'::jsonb,null,
   '00000000-0000-4000-8000-00000000fa01'::uuid
 ) e;
 perform foundation.pilot_submit_interpretation(
    v_event,'external-recovery-v1','Synthetic provider',
    '{"domain":"work","summary":"Mock motor inspection","facts":{"site":"Externally Resolved Demo","unit":"EX-55","action":"inspect_motor"}}'::jsonb
 );
 if (select technical_state from foundation.event_processing
     where event_id=v_event)<>'WAITING_IDENTITY' then
    raise exception 'RECOVERY EXTERNAL FAIL: fixture not WAITING_IDENTITY';
 end if;
 perform intake.pilot_recovery_discover(100);
 select t.ticket_id into v_ticket from intake.pilot_recovery_status(v_event) t
  where t.recovery_kind='FOUNDATION'
   and t.recovery_status='WAITING_DEPENDENCY';
 if v_ticket is null then raise exception 'RECOVERY EXTERNAL FAIL: missing case';end if;
 -- Trigger is enabled in this fixture. F3 resolves immediately here.
 perform identity.pilot_register('unit','EX-55',v_site);
 if (select technical_state from foundation.event_processing
     where event_id=v_event)<>'DONE' then
   raise exception 'RECOVERY EXTERNAL FAIL: original F3 Identity trigger did not resolve';
 end if;
 perform intake.pilot_recovery_discover(100);
 if not exists(
   select 1 from intake.pilot_recovery_status(v_event) r
   where r.ticket_id=v_ticket and r.recovery_status='RECOVERED' and r.attempts=0
 ) or not exists(
   select 1 from intake.pilot_recovery_attempt a
   where a.ticket_id=v_ticket and a.attempt_number=0
       and a.operation_result='EXTERNALLY_RESOLVED'
 ) or (select count(*) from work.pilot_claim c where c.source_event_id=v_event)<>1
 then
    raise exception 'RECOVERY EXTERNAL FAIL: externally resolved event not reconciled once';
 end if;
 perform intake.pilot_recovery_discover(100);
 if (select count(*) from intake.pilot_recovery_attempt a
      where a.ticket_id=v_ticket)<>1 then
    raise exception 'RECOVERY EXTERNAL FAIL: duplicate zero-attempt ledger';
 end if;
 raise notice 'RECOVERY EXTERNAL PASS: F3-triggered resolution acknowledged exactly once without manual replay';
end;
$recovery_external_resolution$;
