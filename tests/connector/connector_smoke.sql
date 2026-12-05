-- Gate F4 (connector) acceptance (sql/056): Beta 4's own connector entry point.
-- Markers say F4C so they do not clash with the historical F4 stage (tests/f4).
-- Synthetic data only. Run after sql/056.
do $f4$
declare
  v_key text; v_key_id uuid; v_agent uuid; v_r jsonb; v_ev uuid; v_n int; v_fake uuid := '00000000-0000-4000-8000-0000000000f4';
begin
  -- 1. A key is returned once; only its hash is stored.
  select k.access_key, k.key_id, k.agent_id into v_key, v_key_id, v_agent
    from foundation.connector_issue_key('f4-synthetic') k;
  if v_key !~ '^[a-f0-9]{64}$' then raise exception 'F4C FAIL: key is not 64 hex'; end if;
  if exists(select 1 from foundation.connector_key where key_sha256::text like '%'||v_key||'%') then
    raise exception 'F4C FAIL: plaintext key stored';
  end if;

  -- 2. No key, a wrong key: denied, nothing runs.
  if public.ariel_os_connector('nope','bootstrap')->>'status' <> 'denied' then
    raise exception 'F4C FAIL: malformed key not denied';
  end if;
  if public.ariel_os_connector(repeat('a',64),'bootstrap')->>'status' <> 'denied' then
    raise exception 'F4C FAIL: unknown key not denied';
  end if;

  if public.ariel_os_connector(v_key,'ping')->>'status'<>'ok' then raise exception 'F4C FAIL: ping'; end if;

  -- 3. Bootstrap: probe + bootstrap + this key's agent id.
  v_r := public.ariel_os_connector(v_key,'bootstrap');
  if v_r->>'status'<>'ok' or v_r#>>'{probe,system}'<>'Ariel OS Beta 4'
     or v_r#>>'{connector,agent_id}'<>v_agent::text or v_r->'bootstrap' is null then
    raise exception 'F4C FAIL: bootstrap %', left(v_r::text,300);
  end if;

  -- 4. Progressive retrieval actions.
  if public.ariel_os_connector(v_key,'index',jsonb_build_object('domain','work'))->>'status'<>'ok'
     or public.ariel_os_connector(v_key,'rules')->>'status'<>'ok'
     or public.ariel_os_connector(v_key,'contract',jsonb_build_object('area','work.jobs'))->>'status'<>'ok'
     or public.ariel_os_connector(v_key,'browse',jsonb_build_object('area','work.jobs'))->>'status'<>'ok' then
    raise exception 'F4C FAIL: index/rules/contract/browse';
  end if;
  raise notice 'F4C READ PASS: bootstrap, index, rules, contract, browse';

  -- 5. Only functions a contract names can be called.
  v_r := public.ariel_os_connector(v_key,'call',jsonb_build_object('fn','identity.register',
           'args',jsonb_build_object('kind','site','label','Fictional F4 Lane')));
  if v_r->>'status'<>'error' or v_r->>'sqlstate'<>'42501' then
    raise exception 'F4C FAIL: uncontracted function ran: %', v_r;
  end if;
  if exists(select 1 from identity.entity where label='Fictional F4 Lane') then
    raise exception 'F4C FAIL: refused call wrote';
  end if;
  v_r := public.ariel_os_connector(v_key,'call',jsonb_build_object('fn','pg_catalog.pg_sleep','args','{}'::jsonb));
  if v_r->>'status'<>'error' then raise exception 'F4C FAIL: system function callable'; end if;
  raise notice 'F4C GATE PASS: functions no contract names are refused (42501)';

  -- 6. Capture: the server sets the agent id, whatever the agent sends.
  v_r := public.ariel_os_connector(v_key,'call',jsonb_build_object('fn','foundation.capture_event_internal',
           'args',jsonb_build_object('source_kind','f4-chat','source_ref','fictional:f4:1',
             'raw_text','SYNTHETIC FICTION: F4 capture','raw_payload',jsonb_build_object('synthetic',true),
             'occurred_at',null,'verified_agent_id',v_fake)));
  if v_r->>'status'<>'ok' then raise exception 'F4C FAIL: capture %', v_r; end if;
  v_ev := (v_r#>>'{result,0,event_id}')::uuid;
  if v_ev is null or (select verified_agent_id from foundation.event where id=v_ev)<>v_agent then
    raise exception 'F4C FAIL: capture agent id not server-derived (%)', v_r;
  end if;
  -- p_ prefixed names work too; a replay is DUPLICATE, not a second event.
  v_r := public.ariel_os_connector(v_key,'call',jsonb_build_object('fn','foundation.capture_event_internal',
           'args',jsonb_build_object('p_source_kind','f4-chat','p_source_ref','fictional:f4:1',
             'p_raw_text','SYNTHETIC FICTION: F4 capture','p_raw_payload',jsonb_build_object('synthetic',true),
             'p_occurred_at',null)));
  if v_r->>'status'<>'ok' or (select count(*) from foundation.event where source_ref='fictional:f4:1')<>1 then
    raise exception 'F4C FAIL: replay %', v_r;
  end if;
  raise notice 'F4C CAPTURE PASS: agent id from the key; p_ and plain names; replay is idempotent';

  -- 7. Errors come back as data with sqlstate and hint, and roll back.
  v_r := public.ariel_os_connector(v_key,'call',jsonb_build_object('fn','foundation.capture_event_internal',
           'args',jsonb_build_object('source_kind','f4-chat','source_ref','fictional:f4:1',
             'raw_text','SYNTHETIC FICTION: different content','raw_payload',jsonb_build_object('synthetic',true),
             'occurred_at',null)));
  if v_r->>'status'<>'error' or v_r->>'sqlstate' is null or v_r->>'message' is null then
    raise exception 'F4C FAIL: conflicting capture not reported as error: %', v_r;
  end if;
  v_r := public.ariel_os_connector(v_key,'call',jsonb_build_object('fn','foundation.capture_event_internal',
           'args',jsonb_build_object('source_kind','f4-chat')));
  if v_r->>'sqlstate'<>'42883' or v_r->>'hint' is null then
    raise exception 'F4C FAIL: missing arguments not explained: %', v_r;
  end if;
  v_r := public.ariel_os_connector(v_key,'fly');
  if v_r->>'status'<>'error' or v_r->>'hint' is null then raise exception 'F4C FAIL: unknown action'; end if;
  raise notice 'F4C ERROR PASS: errors return status/sqlstate/message/hint';

  -- 8. read: only views and tables a contract names.
  v_r := public.ariel_os_connector(v_key,'read',jsonb_build_object('rel','health.sleep_current','limit',5));
  if v_r->>'status'<>'ok' or jsonb_typeof(v_r->'result')<>'array' then
    raise exception 'F4C FAIL: read named view %', v_r;
  end if;
  v_r := public.ariel_os_connector(v_key,'read',jsonb_build_object('rel','foundation.connector_key'));
  if v_r->>'status'<>'error' then raise exception 'F4C FAIL: key table readable'; end if;
  v_r := public.ariel_os_connector(v_key,'read',jsonb_build_object('rel','foundation.event',
           'where',jsonb_build_object('source_ref','fictional:f4:1')));
  if jsonb_array_length(v_r->'result')<>1 then raise exception 'F4C FAIL: read with where %', left(v_r::text,200); end if;
  v_r := public.ariel_os_connector(v_key,'read',jsonb_build_object('rel','foundation.event',
           'where',jsonb_build_object('nope; drop table x','1')));
  if v_r->>'sqlstate'<>'42703' then raise exception 'F4C FAIL: unknown column accepted'; end if;
  raise notice 'F4C VIEW PASS: contract-named views readable, others refused';

  -- 9. Every call is logged without its arguments; last_used_at is set.
  select count(*) into v_n from foundation.connector_call where key_id=v_key_id;
  if v_n < 12 or exists(select 1 from information_schema.columns
                         where table_schema='foundation' and table_name='connector_call'
                           and column_name ilike '%arg%') then
    raise exception 'F4C FAIL: call log (% rows)', v_n;
  end if;
  if (select last_used_at from foundation.connector_key where id=v_key_id) is null then
    raise exception 'F4C FAIL: last_used_at not set';
  end if;

  -- 10. Grants: only service_role reaches the entry point; nobody reaches the rest.
  if not has_function_privilege('service_role','public.ariel_os_connector(text,text,jsonb)','execute')
     or has_function_privilege('anon','public.ariel_os_connector(text,text,jsonb)','execute')
     or has_function_privilege('authenticated','public.ariel_os_connector(text,text,jsonb)','execute')
     or has_function_privilege('service_role','foundation.connector_invoke(text,jsonb,uuid)','execute')
     or has_function_privilege('service_role','foundation.connector_issue_key(text)','execute')
     or has_table_privilege('service_role','foundation.connector_key','select') then
    raise exception 'F4C FAIL: grants';
  end if;

  -- 11. A revoked key is denied.
  perform foundation.connector_revoke_key(v_key_id,'F4C synthetic test');
  if public.ariel_os_connector(v_key,'bootstrap')->>'status'<>'denied' then
    raise exception 'F4C FAIL: revoked key still works';
  end if;
  raise notice 'F4C KEY PASS: logged, granted to service_role only, revocable';

  raise notice 'F4 CONNECTOR PASS: one entry point, contract-gated, server-derived agent';
end;
$f4$;
