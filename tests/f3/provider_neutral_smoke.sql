-- F3 provider-neutral synthetic interpretation contract, PostgreSQL 17.
-- Requires F0+F1+F2+F2R migrations. No real model identities are asserted.
do $f3_test$
declare
 v_event_id uuid;
 v_raw text := 'F3 synthetic source marker: the filter was replaced; airflow check is still pending';
 v_payload jsonb := '{"synthetic":true,"source":"f3-test"}'::jsonb;
 v_interp jsonb := '{"domain":"work","summary":"Filter replaced; airflow check pending","facts":{"site":"Test Site","unit":"DEMO-F3","action":"replace_filter"},"pending":["airflow_check"]}'::jsonb;
 v_first uuid;
 v_second uuid;
 v_returned uuid;
 v_status text;
 v_actor_status text;
 v_version integer;
 v_n integer;
 v_role text;
begin
  select f.event_id into v_event_id
  from foundation.capture_event_internal(
    'f3-pg17-synthetic','f3:cross-agent:source',v_raw,v_payload,
    null,'00000000-0000-4000-8000-00000000f401'::uuid
  ) f;
  if not exists(select 1 from foundation.event_processing
      where event_id=v_event_id and technical_state='WAITING_INTERPRETATION')
  then raise exception 'F3 FAIL: source not waiting interpretation'; end if;

  select s.interpretation_id,s.version,s.receipt_status,s.actor_verification
    into v_first,v_version,v_status,v_actor_status
  from foundation.pilot_submit_interpretation(
    v_event_id,'submission-alpha-1','Test Agent Alpha',v_interp
  ) s;
  if v_first is null or v_version<>1 or v_status<>'RECORDED'
     or v_actor_status<>'UNVERIFIED' then
    raise exception 'F3 FAIL: first interpretation receipt incorrect';
  end if;

  select s.interpretation_id,s.version,s.receipt_status
    into v_returned,v_version,v_status
  from foundation.pilot_submit_interpretation(
    v_event_id,'submission-alpha-1','Test Agent Alpha',v_interp
  ) s;
  if v_returned<>v_first or v_version<>1 or v_status<>'DUPLICATE' then
    raise exception 'F3 FAIL: same submission ref not idempotent';
  end if;

  begin
    perform foundation.pilot_submit_interpretation(
      v_event_id,'submission-alpha-1','Test Agent Alpha',
      '{"domain":"work","summary":"Conflicting interpretation"}'::jsonb
    );
    raise exception 'F3 FAIL: changed submission ref payload accepted';
  exception when unique_violation then null;
  end;

  begin
    perform foundation.pilot_submit_interpretation(
      v_event_id,'submission-alpha-1','Test Agent Beta',v_interp
    );
    raise exception 'F3 FAIL: reported agent spoof silently accepted on replay';
  exception when unique_violation then null;
  end;

  select s.interpretation_id,s.version,s.receipt_status
    into v_second,v_version,v_status
  from foundation.pilot_submit_interpretation(
    v_event_id,'submission-beta-1','Test Agent Beta',
    '{"domain":"work","summary":"Reviewed previous interpretation and confirmed the airflow check is pending","facts":{"pending":["airflow_check"]}}'::jsonb
  ) s;
  if v_second is null or v_second=v_first or v_version<>2
     or v_status<>'RECORDED' then
    raise exception 'F3 FAIL: new agent did not append revision 2';
  end if;

  select count(*), min(server_role_observed)
  into v_n,v_role
  from foundation.pilot_interpretation_history(v_event_id);
  if v_n<>2 or v_role<>current_user then
    raise exception 'F3 FAIL: history not queryable from another agent';
  end if;
  if exists(select 1 from foundation.pilot_interpretation_history(v_event_id)
            where agent_identity_verified is true) then
    raise exception 'F3 FAIL: unverified agent misrepresented as verified';
  end if;

  if (select raw_text from foundation.event where id=v_event_id)<>v_raw
     or (select raw_payload from foundation.event where id=v_event_id)<>v_payload
     or (select technical_state from foundation.event_processing where event_id=v_event_id)
        <>'WAITING_INTERPRETATION'
     or (select attempts from foundation.event_processing where event_id=v_event_id)<>1
     or exists(select 1 from work.pilot_claim where source_event_id=v_event_id)
  then
    raise exception 'F3 FAIL: source or technical queue mutated, or Work effect fabricated';
  end if;

  begin
    update foundation.pilot_interpretation
       set reported_agent='corrupted' where id=v_first;
    raise exception 'F3 FAIL: interpretation UPDATE permitted';
  exception when sqlstate '55000' then null;
  end;
  begin
    truncate foundation.pilot_interpretation cascade;
    raise exception 'F3 FAIL: interpretation TRUNCATE permitted';
  exception when sqlstate '55000' then null;
  end;
  begin
    perform foundation.pilot_submit_interpretation(
      v_event_id,'bad-invalid','Test Agent',
      '{"domain":"work","summary":""}'::jsonb
    );
    raise exception 'F3 FAIL: empty summary accepted';
  exception when sqlstate '22023' then null;
  end;

  begin
    perform foundation.pilot_submit_interpretation(
      (select f.event_id from foundation.capture_event_internal(
        'f3-pg17-synthetic','f3:non-synthetic','Not synthetic',
        '{"synthetic":false}'::jsonb,null,
        '00000000-0000-4000-8000-00000000f401'::uuid
      ) f),
      'no-real-data','Test Agent Alpha',v_interp
    );
    raise exception 'F3 FAIL: non-synthetic input accepted';
  exception when sqlstate '22023' then null;
  end;

  if has_function_privilege('anon',
     'foundation.pilot_submit_interpretation(uuid,text,text,jsonb)',
     'EXECUTE') then
    raise exception 'F3 FAIL: public role can write interpretations';
  end if;
  raise notice 'F3 CONTRACT PASS: append-only v1/v2 across agents, retry DEDUP, conflict rejected, original unchanged, queue still pending, actor unverified, history readable, private API';
end;
$f3_test$;
