-- Canonical migration 057 / Ariel OS Beta 4 — F4.1: the connector takes the
-- names the contracts use.
--
-- Real use, 2026-12-05 (first day of the connector, Claude + ChatGPT): 20 of
-- 124 calls failed. Two causes (DECISIONS F4-02):
--   1. Contracts write arguments in shorthand («invoice, line, event») while
--      the functions take p_invoice_id, p_line_no, p_source_event_id: 42883.
--      Rewriting every contract would break their R2 budget (2,500 chars), and
--      would drift again. The connector now resolves the shorthand, and the
--      `contract` action returns the exact signatures, generated live.
--   2. Functions in daily use that no contract names (set_invoice_recipients,
--      close_many_as_context, pending_board…): 42501. They go in a short,
--      explicit list (foundation.connector_extra), each with its reason.
-- Nothing else changes: still no free SQL, still the key's agent id.

-- 1. Functions no contract names but agents need --------------------------------
create table foundation.connector_extra (
  fn text primary key check (fn ~ '^[a-z]+\.[a-z][a-z_0-9]*$'),
  note text not null check (btrim(note)<>'')
);
alter table foundation.connector_extra enable row level security;
revoke all on foundation.connector_extra from public, anon, authenticated, service_role;

insert into foundation.connector_extra(fn, note) values
 ('foundation.close_many_as_context','AJ-01: close several context events at once'),
 ('foundation.event_list','List events by technical state'),
 ('foundation.event_source','R4: exact source of one event'),
 ('foundation.set_owner_rule','Owner says «from now on…»: store the rule with his event'),
 ('foundation.retire_owner_rule','Owner retires a rule'),
 ('identity.similar_entities','What register_clear checks against (AJ-01)'),
 ('identity.add_alias','Another name for a known entity'),
 ('office.set_invoice_recipients','To/cc of an invoice email (owner instruction)'),
 ('work.pending_board','Open pendings by type, site, unit'),
 ('work.pending_list','Open pendings by site, unit, equipment'),
 ('work.job_list','Jobs by state, site, unit'),
 ('work.visit_list','Visits by state and dates'),
 ('work.find_job','Job by (system, ref)'),
 ('work.claim_review_history','Corrections of one claim');

create or replace function foundation.connector_callable()
returns table(fn text)
language sql stable set search_path='' as $f$
  with schemas as (
    select d.domain as s from foundation.domain d
  ), texts as (
    select c.domain, c.contract::text as t from foundation.capability c
    union all
    select null, foundation.rules()::text
    union all
    select null, foundation.bootstrap()::text
  ), named as (
    select coalesce(m[1], x.domain) as s, m[2] as f
      from texts x,
           regexp_matches(x.t, '(?:\m([a-z]+)\.)?\m([a-z][a-z_0-9]*)\s*\(', 'g') m
    union
    select n.nspname, p.proname
      from foundation.capability c
      cross join lateral unnest(c.list_fns || c.detail_fns || array[c.about_fn]) r(fn)
      join pg_proc p on p.oid=r.fn::oid
      join pg_namespace n on n.oid=p.pronamespace
    union
    select 'foundation', v.f from unnest(array['index','rules','contract','browse','about','bootstrap']) v(f)
    union
    select split_part(e.fn,'.',1), split_part(e.fn,'.',2) from foundation.connector_extra e
  )
  select distinct nm.s||'.'||nm.f
    from named nm
    join schemas sc on sc.s=nm.s
   where exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
                 where n.nspname=nm.s and p.proname=nm.f and p.prokind='f'
                   and p.prorettype<>'trigger'::regtype)
$f$;

-- 2. Shorthand → parameter -------------------------------------------------------
-- In order: exact; p_<k>; p_<k>_id; p_<k>_label; p_<k>_no; the few words
-- contracts use for events, agents and people; finally the one parameter that
-- ends in _<k> (key → p_item_key, unit → p_default_unit), only if it is unique.
-- Returns null when nothing fits.
create or replace function foundation.connector_arg(p_key text, p_names text[])
returns text
language plpgsql immutable set search_path='' as $f$
declare v_try text[]; v_n text; v_suffix text[];
begin
  if p_key is null or p_key !~ '^[a-z][a-z_0-9]*$' then return null; end if;
  v_try := array[p_key, 'p_'||p_key, 'p_'||p_key||'_id', 'p_'||p_key||'_label', 'p_'||p_key||'_no']
    || case
         when p_key in ('owner_event','confirmation','confirmation_event','owner_confirmation',
                        'owner_confirmation_event','owner_confirmation_event_id')
           then array['p_confirmation_event_id','p_source_event_id']
         when p_key in ('event','event_id','source_event')
           then array['p_source_event_id','p_confirmation_event_id']
         when p_key in ('agent','by','noted_by','reported_agent','proposed_by','extracted_by')
           then array['p_noted_by','p_reported_agent','p_agent','p_proposed_by','p_extracted_by']
         when p_key in ('person','identity_person') then array['p_entity_id']
         when p_key = 'retelling_event' then array['p_event_id']
         when p_key = 'id' then array['p_target_id']
         when p_key = 'from_day' then array['p_from']
         when p_key = 'to_day' then array['p_to']
         else array[]::text[]
       end;
  foreach v_n in array v_try loop
    if v_n = any(p_names) then return v_n; end if;
  end loop;
  select array_agg(n) into v_suffix from unnest(p_names) n where n like '%\_'||p_key;
  if array_length(v_suffix,1) = 1 then return v_suffix[1]; end if;
  return null;
end $f$;

-- Exact signatures of the functions an area's contract names (live, never stale).
create or replace function foundation.connector_signatures(p_area text)
returns jsonb
language sql stable set search_path='' as $f$
  select coalesce(jsonb_object_agg(x.fn, x.args), '{}'::jsonb)
    from (
      select distinct cf.fn,
             (select string_agg(pg_get_function_arguments(p.oid), ' | ')
                from pg_proc p join pg_namespace n on n.oid=p.pronamespace
               where n.nspname=split_part(cf.fn,'.',1) and p.proname=split_part(cf.fn,'.',2)) as args
        from foundation.capability c
        cross join lateral regexp_matches(c.contract::text, '(?:\m([a-z]+)\.)?\m([a-z][a-z_0-9]*)\s*\(', 'g') m
        join foundation.connector_callable() cf on cf.fn = coalesce(m[1], c.domain)||'.'||m[2]
       where c.area = p_area
    ) x
$f$;

-- 3. Invoke with resolved names ----------------------------------------------------
create or replace function foundation.connector_invoke(p_fn text, p_args jsonb, p_agent uuid)
returns jsonb
language plpgsql set search_path='' as $f$
declare
  v_schema text; v_name text; v_oid oid; v_args jsonb; v_k text; v_v jsonb; v_map jsonb;
  v_sql text; v_parts text[] := '{}'; v_res jsonb; v_names text[]; v_types oid[]; v_nreq int;
  v_ret oid; v_retset boolean; v_i int; v_t text; v_expr text; v_arg text; v_ok boolean; r record;
begin
  if p_fn is null or p_fn !~ '^[a-z]+\.[a-z][a-z_0-9]*$' then
    raise exception 'fn must be schema.function' using errcode='22023';
  end if;
  if not exists(select 1 from foundation.connector_callable() c where c.fn=p_fn) then
    raise exception 'Function % is not named by any contract', p_fn using errcode='42501',
      hint='Read foundation.contract(area) for the functions you may call.';
  end if;
  if p_args is not null and jsonb_typeof(p_args)<>'object' then
    raise exception 'args must be an object of named arguments' using errcode='22023';
  end if;
  v_schema := split_part(p_fn,'.',1); v_name := split_part(p_fn,'.',2);
  v_args := coalesce(p_args,'{}'::jsonb);

  -- Pick the overload where every key resolves to a distinct input parameter
  -- and every required parameter is given (the capture agent id is filled in).
  for r in
    select p.oid, p.proargnames, array(select unnest(p.proargtypes::oid[])) as types,  -- oidvector is 0-based
           p.pronargs, p.pronargdefaults, p.prorettype, p.proretset, p.proargmodes
      from pg_proc p join pg_namespace n on n.oid=p.pronamespace
     where n.nspname=v_schema and p.proname=v_name and p.prokind='f'
  loop
    v_names := r.proargnames[1:r.pronargs];
    if r.proargmodes is not null then
      select array_agg(nm order by ord) into v_names
        from unnest(r.proargnames, r.proargmodes) with ordinality u(nm, md, ord)
       where md in ('i','b','v');
    end if;
    v_names := coalesce(v_names, '{}');
    v_map := '{}'::jsonb; v_ok := true;
    for v_k, v_v in select * from jsonb_each(v_args) loop
      v_arg := foundation.connector_arg(v_k, v_names);
      if v_arg is null or v_map ? v_arg then v_ok := false; exit; end if;
      v_map := v_map || jsonb_build_object(v_arg, v_v);
    end loop;
    continue when not v_ok;
    v_nreq := r.pronargs - r.pronargdefaults;
    if exists(select 1 from generate_subscripts(v_names,1) i
               where i <= v_nreq and not (v_map ? v_names[i])
                 and not (v_names[i]='p_verified_agent_id' and p_fn='foundation.capture_event_internal')) then
      continue;
    end if;
    v_oid := r.oid; v_types := r.types; v_ret := r.prorettype; v_retset := r.proretset;
    exit;
  end loop;
  if v_oid is null then
    raise exception 'No form of % takes these arguments: %', p_fn,
      (select string_agg(k, ', ') from jsonb_object_keys(v_args) k)
      using errcode='42883',
      hint='Arguments: '||coalesce((select string_agg(pg_get_function_arguments(p.oid), ' | ')
               from pg_proc p join pg_namespace n on n.oid=p.pronamespace
              where n.nspname=v_schema and p.proname=v_name),'none');
  end if;

  for v_i in 1..coalesce(array_length(v_names,1),0) loop
    v_k := v_names[v_i];
    v_t := format_type(v_types[v_i], null);
    if v_k = 'p_verified_agent_id' and p_fn='foundation.capture_event_internal' then
      v_parts := v_parts || format('%I => %L::uuid', v_k, p_agent);
      continue;
    end if;
    continue when not (v_map ? v_k);
    v_v := v_map->v_k;
    if v_t in ('jsonb','json') then
      v_expr := format('(%L::jsonb)::%s', v_v::text, v_t);
    elsif v_t like '%[]' then
      if jsonb_typeof(v_v) = 'null' then v_expr := format('null::%s', v_t);
      elsif jsonb_typeof(v_v) <> 'array' then
        raise exception 'Argument % must be a JSON array', v_k using errcode='22023';
      else
        v_expr := format('(select array_agg(x) from jsonb_array_elements_text(%L::jsonb) x)::%s', v_v::text, v_t);
      end if;
    elsif jsonb_typeof(v_v) = 'null' then
      v_expr := format('null::%s', v_t);
    else
      v_expr := format('%L::%s', v_v #>> '{}', v_t);
    end if;
    v_parts := v_parts || format('%I => %s', v_k, v_expr);
  end loop;

  if v_ret = 'void'::regtype then
    execute format('select %I.%I(%s)', v_schema, v_name, array_to_string(v_parts, ', '));
    return jsonb_build_object('status','ok');
  end if;
  v_sql := format('select coalesce(jsonb_agg(to_jsonb(t)), ''[]''::jsonb) from %I.%I(%s) t',
                  v_schema, v_name, array_to_string(v_parts, ', '));
  execute v_sql into v_res;
  if not v_retset then
    v_res := v_res->0;
    if jsonb_typeof(v_res)='object' and (select count(*) from jsonb_object_keys(v_res))=1 and v_res ? v_name then
      v_res := v_res->v_name;
    end if;
  end if;
  return jsonb_build_object('status','ok','result',v_res);
end $f$;

-- 4. `contract` returns the exact signatures; bootstrap says functions go
--    through call (GPT tried `read` on a function).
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

revoke all on function foundation.connector_callable() from public, anon, authenticated, service_role;
revoke all on function foundation.connector_arg(text,text[]) from public, anon, authenticated, service_role;
revoke all on function foundation.connector_signatures(text) from public, anon, authenticated, service_role;
revoke all on function foundation.connector_invoke(text,jsonb,uuid) from public, anon, authenticated, service_role;
revoke all on function public.ariel_os_connector(text,text,jsonb) from public, anon, authenticated;
grant execute on function public.ariel_os_connector(text,text,jsonb) to service_role;
