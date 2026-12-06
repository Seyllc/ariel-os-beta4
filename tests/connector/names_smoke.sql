-- Gate F4.1 acceptance (sql/057): the connector takes the names contracts use.
-- Synthetic data only. Run after sql/057. Markers F41.
do $f41$
declare
  v_key text; v_key_id uuid; v_r jsonb; v_ev uuid; v_bad text;
begin
  -- 1. Drift guard: every argument name a contract writes resolves to a real
  --    parameter of that function. Descriptions with «/» (phone/email) are prose.
  with t as (select area, domain, contract::text s from foundation.capability),
  m as (select area, coalesce(r[1],domain)||'.'||r[2] fn, r[3] args
          from t, regexp_matches(s, '(?:\m([a-z]+)\.)?\m([a-z][a-z_0-9]*)\(([^()]*)\)', 'g') r),
  c as (select m.* from m join foundation.connector_callable() cf on cf.fn=m.fn where m.args<>''),
  tok as (select c.area, c.fn, btrim(regexp_replace(x,'\[\]|\[|\]','','g')) tk
            from c, regexp_split_to_table(regexp_replace(c.args,'\{[^}]*\}','','g'), ',') x),
  names as (select n.nspname||'.'||p.proname fn, array(select unnest(p.proargnames)) nm
              from pg_proc p join pg_namespace n on n.oid=p.pronamespace)
  select string_agg(tok.fn||'('||tok.tk||')', ', ') into v_bad
    from tok join names using (fn)
   where tok.tk ~ '^[a-z]' and tok.tk not like '%/%'
     and foundation.connector_arg(replace(split_part(tok.tk,'|',1),' ','_'), names.nm) is null
     and foundation.connector_arg(split_part(tok.tk,' ',1), names.nm) is null
     and foundation.connector_arg(regexp_replace(tok.tk,'^.* ',''), names.nm) is null;
  if v_bad is not null then
    raise exception 'F41 FAIL: contract names that resolve to no parameter: %', v_bad;
  end if;
  raise notice 'F41 DRIFT PASS: every contract argument name resolves';

  -- 2. Resolution rules, one by one.
  if foundation.connector_arg('invoice', array['p_invoice_id','p_source_event_id'])<>'p_invoice_id'
     or foundation.connector_arg('event', array['p_invoice_id','p_source_event_id'])<>'p_source_event_id'
     or foundation.connector_arg('event', array['p_event_id','p_note','p_noted_by'])<>'p_event_id'
     or foundation.connector_arg('event_id', array['p_time_mark_id','p_confirmation_event_id'])<>'p_confirmation_event_id'
     or foundation.connector_arg('owner event'::text, array['p_x'])is not null
     or foundation.connector_arg('owner_event', array['p_proposal_id','p_confirmation_event_id'])<>'p_confirmation_event_id'
     or foundation.connector_arg('agent', array['p_event_id','p_noted_by'])<>'p_noted_by'
     or foundation.connector_arg('line', array['p_invoice_id','p_line_no'])<>'p_line_no'
     or foundation.connector_arg('key', array['p_item_key','p_label'])<>'p_item_key'
     or foundation.connector_arg('key', array['p_a_key','p_b_key']) is not null
     or foundation.connector_arg('site', array['p_site_label'])<>'p_site_label'
     or foundation.connector_arg('p_note', array['p_note'])<>'p_note' then
    raise exception 'F41 FAIL: resolution rules';
  end if;
  raise notice 'F41 RULES PASS: exact, p_, _id, _label, _no, event/agent words, unique suffix';

  -- 3. Today's real failures, replayed synthetically through the entry point.
  select k.access_key, k.key_id into v_key, v_key_id from foundation.connector_issue_key('f41-synthetic') k;
  v_r := public.ariel_os_connector(v_key,'call',jsonb_build_object('fn','foundation.capture_event_internal',
           'args',jsonb_build_object('source_kind','f41-chat','source_ref','fictional:f41:1',
             'raw_text','SYNTHETIC FICTION: context only','raw_payload',jsonb_build_object('synthetic',true),
             'occurred_at',null)));
  v_ev := (v_r#>>'{result,0,event_id}')::uuid;
  -- contract form «close_as_context(event, note, agent)»
  v_r := public.ariel_os_connector(v_key,'call',jsonb_build_object('fn','foundation.close_as_context',
           'args',jsonb_build_object('event',v_ev,'note','SYNTHETIC: context','agent','f41')));
  if v_r->>'status'<>'ok' then raise exception 'F41 FAIL: close_as_context with contract names: %', v_r; end if;
  if (select technical_state from foundation.event_processing where event_id=v_ev)<>'DONE' then
    raise exception 'F41 FAIL: close_as_context did not close';
  end if;
  -- the same key twice (event and p_event_id) is refused, not guessed
  v_r := public.ariel_os_connector(v_key,'call',jsonb_build_object('fn','foundation.close_as_context',
           'args',jsonb_build_object('event',v_ev,'p_event_id',v_ev,'note','x','agent','f41')));
  if v_r->>'sqlstate'<>'42883' then raise exception 'F41 FAIL: duplicate argument accepted: %', v_r; end if;
  raise notice 'F41 REPLAY PASS: contract shorthand runs; duplicates refused';

  -- 4. Functions in daily use that no contract names are callable now.
  if not exists(select 1 from foundation.connector_callable() where fn='office.set_invoice_recipients')
     or not exists(select 1 from foundation.connector_callable() where fn='foundation.close_many_as_context') then
    raise exception 'F41 FAIL: extras not callable';
  end if;
  v_r := public.ariel_os_connector(v_key,'call',jsonb_build_object('fn','work.pending_board','args','{}'::jsonb));
  if v_r->>'status'<>'ok' then raise exception 'F41 FAIL: pending_board %', v_r; end if;
  -- and the gate still holds for everything else
  v_r := public.ariel_os_connector(v_key,'call',jsonb_build_object('fn','identity.register',
           'args',jsonb_build_object('kind','site','label','Fictional F41 Lane')));
  if v_r->>'sqlstate'<>'42501' then raise exception 'F41 FAIL: gate opened: %', v_r; end if;
  raise notice 'F41 EXTRA PASS: listed functions callable, the rest still refused';

  -- 5. contract returns exact signatures; read on a function points to call.
  v_r := public.ariel_os_connector(v_key,'contract',jsonb_build_object('area','office.invoices'));
  if v_r->>'status'<>'ok' or v_r#>>'{signatures,office.draft_invoice}' not like '%p_job_id uuid%' then
    raise exception 'F41 FAIL: contract signatures %', left(v_r->>'signatures',300);
  end if;
  v_r := public.ariel_os_connector(v_key,'read',jsonb_build_object('rel','foundation.event_source'));
  if v_r->>'hint' not like '%use call%' then raise exception 'F41 FAIL: read-on-function hint %', v_r; end if;
  raise notice 'F41 HELP PASS: contract lists signatures; read on a function says use call';

  perform foundation.connector_revoke_key(v_key_id,'F41 synthetic test');
  raise notice 'F4.1 CONNECTOR NAMES PASS: shorthand resolves, drift guarded, extras listed';
end;
$f41$;
