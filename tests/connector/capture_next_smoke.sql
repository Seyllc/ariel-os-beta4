-- Gate F4.2 acceptance (sql/058): a capture says what is left for the same turn.
-- Synthetic data only. Run after sql/058. Markers F42.
do $f42$
declare v_key text; v_key_id uuid; v_r jsonb; v_ev uuid;
begin
  select k.access_key, k.key_id into v_key, v_key_id from foundation.connector_issue_key('f42-synthetic') k;

  -- 1. A fresh capture carries `next`.
  v_r := public.ariel_os_connector(v_key,'call',jsonb_build_object('fn','foundation.capture_event_internal',
           'args',jsonb_build_object('source_kind','f42-chat','source_ref','fictional:f42:1',
             'raw_text','SYNTHETIC FICTION: how I felt today','raw_payload',jsonb_build_object('synthetic',true),
             'occurred_at',null)));
  v_ev := (v_r#>>'{result,0,event_id}')::uuid;
  if v_r->>'status'<>'ok' or v_r->>'next' is null or v_r->>'next' not like '%close_as_context%'
     or v_r->>'next' not like '%submit_interpretation%' then
    raise exception 'F42 FAIL: capture without next: %', v_r;
  end if;
  raise notice 'F42 NEXT PASS: a new capture says what is left';

  -- 2. Once used (closed as context), a replay of the same capture says nothing more.
  perform public.ariel_os_connector(v_key,'call',jsonb_build_object('fn','foundation.close_as_context',
           'args',jsonb_build_object('event',v_ev,'note','SYNTHETIC: context','agent','f42')));
  v_r := public.ariel_os_connector(v_key,'call',jsonb_build_object('fn','foundation.capture_event_internal',
           'args',jsonb_build_object('source_kind','f42-chat','source_ref','fictional:f42:1',
             'raw_text','SYNTHETIC FICTION: how I felt today','raw_payload',jsonb_build_object('synthetic',true),
             'occurred_at',null)));
  if v_r->>'status'<>'ok' or v_r ? 'next' then
    raise exception 'F42 FAIL: replay of a used event still says next: %', v_r;
  end if;

  -- 3. Other calls never carry it.
  v_r := public.ariel_os_connector(v_key,'call',jsonb_build_object('fn','work.pending_board','args','{}'::jsonb));
  if v_r ? 'next' then raise exception 'F42 FAIL: next on a non-capture call'; end if;
  raise notice 'F42 QUIET PASS: no next once used, none on other calls';

  perform foundation.connector_revoke_key(v_key_id,'F42 synthetic test');
  raise notice 'F4.2 CAPTURE NEXT PASS: the capture result names the step left';
end;
$f42$;
