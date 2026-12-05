-- Canonical migration 056 / Ariel OS Beta 4 — F4: Beta 4's own connector.
--
-- Owner decision 2026-12-04 12:22–12:25 CST: one connector. The claude.ai «SPM»
-- connector moves from Beta 3 to Beta 4; Beta 3 stays superseded, query only.
-- Until now agents reached Beta 4 through the Supabase connector and free SQL,
-- skipping probe → bootstrap and the contracts.
--
-- Shape (DECISIONS F4-01):
--   * A thin Edge Function (supabase/functions/ariel-os-beta4-mcp) speaks MCP
--     streamable HTTP and forwards every call to ONE database entry point:
--     public.ariel_os_connector(key, action, args). It holds no logic.
--   * The private URL carries a 64-hex key; only its sha256 is stored here
--     (foundation.connector_key), revocable, never in Git.
--   * Actions: ping, bootstrap, index, rules, contract, browse, about, read, call.
--   * `call` runs a domain function by name, but only one the contracts name:
--     the capability rows (contract text, list_fns, detail_fns, about_fn) and
--     foundation.rules(). Whatever a contract tells agents to call is callable;
--     nothing else is. Never free SQL.
--   * `read` selects rows from a view or table the contracts name (read only).
--   * capture_event_internal always receives the key's own agent id
--     (server-derived identity, AGENTS.md); whatever the agent sends is ignored.
--   * Errors come back as data ({status:error, sqlstate, message, hint}) so the
--     agent sees the hint (e.g. E1's 22023 way out); the failed call is rolled
--     back by its own subtransaction.
--   * Every call is logged (action, function, ok, sqlstate), never its args.
-- No per-agent permissions (owner, 2026-12-04): one key per agent platform only
-- so each can be revoked and its captures traced.

-- 1. Keys ---------------------------------------------------------------------
create table foundation.connector_key (
  id uuid primary key default gen_random_uuid(),
  label text not null check (btrim(label)<>''),
  key_sha256 bytea not null unique,
  agent_id uuid not null unique default gen_random_uuid(),
  created_at timestamptz not null default clock_timestamp(),
  last_used_at timestamptz,
  revoked_at timestamptz,
  revoked_reason text,
  constraint connector_key_revoked_reason check ((revoked_at is null) = (revoked_reason is null))
);
create unique index connector_key_live_label on foundation.connector_key(lower(label)) where revoked_at is null;

create table foundation.connector_call (
  id bigint generated always as identity primary key,
  key_id uuid not null references foundation.connector_key(id),
  action text not null,
  fn text,
  ok boolean not null,
  sqlstate text,
  called_at timestamptz not null default clock_timestamp()
);
create index connector_call_key_at on foundation.connector_call(key_id, called_at desc);

alter table foundation.connector_key enable row level security;
alter table foundation.connector_call enable row level security;
revoke all on foundation.connector_key, foundation.connector_call from public, anon, authenticated, service_role;

-- Issue a key: returned once, only its hash stays. Run by the owner's agent
-- with the owner's go-ahead; the owner pastes the URL into the connector.
create or replace function foundation.connector_issue_key(p_label text)
returns table(key_id uuid, agent_id uuid, access_key text)
language plpgsql set search_path='' as $f$
declare v_key text; v_id uuid; v_agent uuid;
begin
  if p_label is null or btrim(p_label)='' then
    raise exception 'Label required (e.g. claude, chatgpt)' using errcode='22023';
  end if;
  -- 64 hex = two random v4 UUIDs without dashes (244 random bits).
  v_key := replace(gen_random_uuid()::text,'-','')||replace(gen_random_uuid()::text,'-','');
  insert into foundation.connector_key(label, key_sha256)
  values (btrim(p_label), sha256(convert_to(v_key,'UTF8')))
  returning id, connector_key.agent_id into v_id, v_agent;
  return query select v_id, v_agent, v_key;
end $f$;

create or replace function foundation.connector_revoke_key(p_key_id uuid, p_reason text)
returns void
language plpgsql set search_path='' as $f$
begin
  if p_reason is null or btrim(p_reason)='' then
    raise exception 'Reason required' using errcode='22023';
  end if;
  update foundation.connector_key set revoked_at=clock_timestamp(), revoked_reason=btrim(p_reason)
   where id=p_key_id and revoked_at is null;
  if not found then
    raise exception 'No live key %', p_key_id using errcode='P0002';
  end if;
end $f$;

-- 2. What the contracts name ----------------------------------------------------
-- Functions: schema.fn( anywhere, or a bare fn( inside a capability of that
-- domain; plus list_fns, detail_fns, about_fn. Only names that exist count.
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
  )
  select distinct nm.s||'.'||nm.f
    from named nm
    join schemas sc on sc.s=nm.s
   where exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
                 where n.nspname=nm.s and p.proname=nm.f and p.prokind='f'
                   and p.prorettype<>'trigger'::regtype)
$f$;

-- Views and tables the contracts name (read action).
create or replace function foundation.connector_readable()
returns table(rel text)
language sql stable set search_path='' as $f$
  with texts as (
    select c.contract::text as t from foundation.capability c
    union all select foundation.rules()::text
  ), named as (
    select m[1] as s, m[2] as r
      from texts x, regexp_matches(x.t, '\m([a-z]+)\.([a-z][a-z_0-9]*)\M', 'g') m
  )
  select distinct nm.s||'.'||nm.r
    from named nm
    join foundation.domain d on d.domain=nm.s
    join pg_namespace n on n.nspname=nm.s
    join pg_class c on c.relnamespace=n.oid and c.relname=nm.r and c.relkind in ('v','r','m','p')
$f$;

-- 3. Calling a named function with named arguments ----------------------------
-- Argument keys may be given with or without the p_ prefix. jsonb/json args
-- take the JSON value; arrays take a JSON array; anything else is cast from text.
create or replace function foundation.connector_invoke(p_fn text, p_args jsonb, p_agent uuid)
returns jsonb
language plpgsql set search_path='' as $f$
declare
  v_schema text; v_name text; v_oid oid; v_args jsonb := '{}'::jsonb; v_k text; v_v jsonb;
  v_sql text; v_parts text[] := '{}'; v_res jsonb; v_names text[]; v_types oid[]; v_nreq int;
  v_ret oid; v_retset boolean; v_i int; v_t text; v_expr text; v_matches int := 0; r record;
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

  -- Pick the overload whose argument names cover the keys and whose required
  -- arguments are all present.
  for r in
    select p.oid, p.proargnames, array(select unnest(p.proargtypes::oid[])) as types,  -- oidvector is 0-based
           p.pronargs, p.pronargdefaults,
           p.prorettype, p.proretset, p.proargmodes
      from pg_proc p join pg_namespace n on n.oid=p.pronamespace
     where n.nspname=v_schema and p.proname=v_name and p.prokind='f'
  loop
    v_names := r.proargnames[1:r.pronargs];  -- input args come first when modes are i/o
    if r.proargmodes is not null then
      select array_agg(nm order by ord) into v_names
        from unnest(r.proargnames, r.proargmodes) with ordinality u(nm, md, ord)
       where md in ('i','b','v');
    end if;
    v_names := coalesce(v_names, '{}');
    -- every key must map to an input arg
    if exists(select 1 from jsonb_object_keys(v_args) k
               where not (k = any(v_names)) and not ('p_'||k = any(v_names))) then
      continue;
    end if;
    -- every required arg (no default) must be given; the agent id is filled in
    v_nreq := r.pronargs - r.pronargdefaults;
    if exists(select 1 from generate_subscripts(v_names,1) i
               where i <= v_nreq
                 and not (v_args ? v_names[i]) and not (v_args ? regexp_replace(v_names[i],'^p_',''))
                 and v_names[i] <> 'p_verified_agent_id') then
      continue;
    end if;
    v_matches := v_matches + 1;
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

  -- Re-key the args to the exact parameter names.
  for v_i in 1..coalesce(array_length(v_names,1),0) loop
    v_k := v_names[v_i];
    v_t := format_type(v_types[v_i], null);
    if v_k = 'p_verified_agent_id' and v_schema='foundation' and v_name='capture_event_internal' then
      v_parts := v_parts || format('%I => %L::uuid', v_k, p_agent);
      continue;
    end if;
    if v_args ? v_k then v_v := v_args->v_k;
    elsif v_args ? regexp_replace(v_k,'^p_','') then v_v := v_args->regexp_replace(v_k,'^p_','');
    else continue;
    end if;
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
  -- Scalar functions come back as [{"<name>": value}]: unwrap.
  if not v_retset then
    v_res := v_res->0;
    if jsonb_typeof(v_res)='object' and (select count(*) from jsonb_object_keys(v_res))=1 and v_res ? v_name then
      v_res := v_res->v_name;
    end if;
  end if;
  return jsonb_build_object('status','ok','result',v_res);
end $f$;

-- 4. The single entry point -----------------------------------------------------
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
      -- The Edge Function checks the key on initialize and tools/list; not logged.
      return jsonb_build_object('status','ok');
    when 'bootstrap' then
      v_out := jsonb_build_object('status','ok',
        'probe', public.ariel_os_probe(),
        'bootstrap', foundation.bootstrap(),
        'connector', jsonb_build_object(
          'agent_id', v_key.agent_id,
          'label', v_key.label,
          'how', 'index(domain) for the domain the conversation touches; contract(area) before writing; call(fn,args) runs only functions a contract names; read(rel) for views a contract names. capture_event_internal gets this agent_id automatically.'));
    when 'index' then
      v_out := jsonb_build_object('status','ok','result',
        case when nullif(v_args->>'domain','') is null then foundation.index()
             else foundation.index(v_args->>'domain') end);
    when 'rules' then
      v_out := jsonb_build_object('status','ok','result',foundation.rules());
    when 'contract' then
      v_fn := 'foundation.contract';
      v_out := foundation.connector_invoke('foundation.contract', jsonb_build_object('p_area',v_args->>'area'), v_key.agent_id);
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
          using errcode='42501';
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

revoke all on function foundation.connector_issue_key(text) from public, anon, authenticated, service_role;
revoke all on function foundation.connector_revoke_key(uuid,text) from public, anon, authenticated, service_role;
revoke all on function foundation.connector_callable() from public, anon, authenticated, service_role;
revoke all on function foundation.connector_readable() from public, anon, authenticated, service_role;
revoke all on function foundation.connector_invoke(text,jsonb,uuid) from public, anon, authenticated, service_role;
revoke all on function public.ariel_os_connector(text,text,jsonb) from public, anon, authenticated;
grant execute on function public.ariel_os_connector(text,text,jsonb) to service_role;

-- 5. Contracts name what 054 added, so the connector can call it (R2 budget
--    2,500 chars per contract, PR test) ---------------------------------------
update foundation.capability
   set contract=jsonb_set(contract,'{write}',
     (contract->'write') || to_jsonb('identity.register_clear(kind, label, parent, identifiers, event, agent): CREATED, or AMBIGUOUS then ask'::text))
 where area='identity' and not (contract::text like '%register_clear%');

-- foundation.events is at its R2 budget (2,500 chars, PR): close_as_context is
-- already named there; close_many_as_context stays reachable through the SQL path.
