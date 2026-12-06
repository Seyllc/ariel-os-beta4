-- Canonical migration 058 / Ariel OS Beta 4 — F4.2: a capture says what is left.
--
-- Real use, 2026-12-05: ChatGPT captured 7 events through the connector. The 2
-- work ones were interpreted and APPLIED; the 5 personal ones were captured and
-- left in WAITING_INTERPRETATION: the agent got «ok» and stopped. The owner
-- rules already ask to capture; the gap is the moment right after (DECISIONS
-- F4-03). The CORE rules are at their budget (6 rules, 650 chars), so the fix
-- goes where the agent stops: the capture result now carries `next`, the step
-- left for the same turn. No rule text changes, no new lock.

create or replace function foundation.connector_capture_next()
returns text
language sql immutable set search_path='' as $f$
  select 'Captured, not used yet. In this same turn, finish it with this event_id: '
      || 'work → foundation.submit_interpretation; therapy, health or personal → index(domain), contract(area), then write there; '
      || 'nothing to record → foundation.close_as_context. Otherwise it waits in foundation.event_attention.'
$f$;

create or replace function public.ariel_os_connector(p_key text, p_action text, p_args jsonb default '{}'::jsonb)
returns jsonb
language plpgsql security definer set search_path='' as $f$
declare
  v_key foundation.connector_key; v_out jsonb; v_fn text; v_state text; v_msg text; v_hint text; v_detail text;
  v_args jsonb := coalesce(p_args,'{}'::jsonb); v_limit int; v_rel text; v_where text := '';
begin
  if p_key is null or p_key !~ '^[a-f0-9]{64}$' then
    return jsonb_build_object('status','denied','reason','private connector URL required');
  end if;
  select * into v_key from foundation.connector_key
   where key_sha256=sha256(convert_to(p_key,'UTF8')) and revoked_at is null;
  if not found then
    return jsonb_build_object('status','denied','reason','invalid or revoked connector URL');
  end if;
  update foundation.connector_key set last_used_at=clock_timestamp() where id=v_key.id;

  begin
    case p_action
    when 'ping' then
      return jsonb_build_object('status','ok');
    when 'bootstrap' then
      v_out := jsonb_build_object('status','ok',
        'probe', public.ariel_os_probe(),
        'bootstrap', foundation.bootstrap(),
        'connector', jsonb_build_object(
          'agent_id', v_key.agent_id,
          'label', v_key.label,
          'how', 'index(domain) for the domain the conversation touches; contract(area) before writing: it lists the exact signatures. call(fn,args) runs any function a contract names (reads too), with the contract''s names or the exact ones. read(rel) is only for views and tables. capture_event_internal gets this agent_id automatically.'));
    when 'index' then
      v_out := jsonb_build_object('status','ok','result',
        case when nullif(v_args->>'domain','') is null then foundation.index()
             else foundation.index(v_args->>'domain') end);
    when 'rules' then
      v_out := jsonb_build_object('status','ok','result',foundation.rules());
    when 'contract' then
      v_fn := 'foundation.contract';
      v_out := foundation.connector_invoke('foundation.contract', jsonb_build_object('p_area',v_args->>'area'), v_key.agent_id);
      if v_out->>'status'='ok' then
        v_out := v_out || jsonb_build_object('signatures', foundation.connector_signatures(v_args->>'area'));
      end if;
    when 'browse' then
      v_fn := 'foundation.browse';
      v_out := foundation.connector_invoke('foundation.browse',
        jsonb_strip_nulls(jsonb_build_object('p_area',v_args->>'area','p_filters',v_args->'filters',
          'p_cursor',v_args->>'cursor','p_limit',v_args->'limit')), v_key.agent_id);
    when 'about' then
      v_fn := 'foundation.about';
      v_out := foundation.connector_invoke('foundation.about', jsonb_build_object('p_entity_id',v_args->>'entity_id'), v_key.agent_id);
    when 'read' then
      v_rel := v_args->>'rel'; v_fn := v_rel;
      if v_rel is null or not exists(select 1 from foundation.connector_readable() x where x.rel=v_rel) then
        raise exception '% is not a view or table named by any contract', coalesce(v_rel,'(none)')
          using errcode='42501',
          hint=case when exists(select 1 from foundation.connector_callable() c where c.fn=v_rel)
                    then v_rel||' is a function: use call {fn, args}.'
                    else 'read is for views and tables a contract names; functions go through call.' end;
      end if;
      v_limit := least(greatest(coalesce((v_args->>'limit')::int,50),1),200);
      if jsonb_typeof(v_args->'where')='object' then
        if exists(select 1 from jsonb_object_keys(v_args->'where') k
                   where not exists(select 1 from pg_attribute a
                                     where a.attrelid=(v_rel)::regclass and a.attname=k
                                       and a.attnum>0 and not a.attisdropped)) then
          raise exception 'Unknown column in where for %', v_rel using errcode='42703';
        end if;
        select coalesce(' where '||string_agg(format('%I::text = %L', k, v #>> '{}'), ' and '),'')
          into v_where from jsonb_each(v_args->'where') e(k,v);
      end if;
      execute format('select coalesce(jsonb_agg(to_jsonb(t)),''[]''::jsonb) from (select * from %s%s limit %s) t',
                     (v_rel)::regclass, v_where, v_limit) into v_out;
      v_out := jsonb_build_object('status','ok','result',v_out);
    when 'call' then
      v_fn := v_args->>'fn';
      v_out := foundation.connector_invoke(v_fn, coalesce(v_args->'args','{}'::jsonb), v_key.agent_id);
      -- F4.2: a capture is not the end of the job. Say what is left, now.
      --       Only while the event is still unused (a replay of a used one says nothing).
      if v_fn='foundation.capture_event_internal' and v_out->>'status'='ok'
         and exists(select 1 from foundation.event_processing p
                     where p.event_id=(v_out#>>'{result,0,event_id}')::uuid
                       and p.technical_state='WAITING_INTERPRETATION')
         and not exists(select 1 from foundation.event_uses() u
                         where u.event_id=(v_out#>>'{result,0,event_id}')::uuid) then
        v_out := v_out || jsonb_build_object('next', foundation.connector_capture_next());
      end if;
    else
      raise exception 'Unknown action %', coalesce(p_action,'(null)') using errcode='22023',
        hint='ping, bootstrap, index, rules, contract, browse, about, read, call';
    end case;
  exception when others then
    get stacked diagnostics v_state=returned_sqlstate, v_msg=message_text, v_hint=pg_exception_hint, v_detail=pg_exception_detail;
    insert into foundation.connector_call(key_id, action, fn, ok, sqlstate)
    values (v_key.id, coalesce(p_action,'?'), v_fn, false, v_state);
    return jsonb_strip_nulls(jsonb_build_object('status','error','sqlstate',v_state,'message',v_msg,
      'hint',nullif(v_hint,''),'detail',nullif(v_detail,'')));
  end;
  insert into foundation.connector_call(key_id, action, fn, ok, sqlstate)
  values (v_key.id, p_action, v_fn, true, null);
  return v_out;
end $f$;

revoke all on function foundation.connector_capture_next() from public, anon, authenticated, service_role;
revoke all on function public.ariel_os_connector(text,text,jsonb) from public, anon, authenticated;
grant execute on function public.ariel_os_connector(text,text,jsonb) to service_role;
