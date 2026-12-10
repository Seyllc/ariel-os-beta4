-- PRF-P1/P2: only an administrator of an isolated database can admit a fixture.
begin;
create schema profile;
insert into foundation.domain(domain,sort_order,purpose,open_when)
values ('profile',59,'Attributed perspectives.','Explicit synthetic Profile contributions only.');

-- Private, empty admission list. Capturing a synthetic-looking event cannot populate it.
create table profile.fixture_source (
 event_id uuid primary key references foundation.event(id),
 owner_id uuid not null references identity.entity(id),
 lane text not null check (lane='synthetic'),
 domain text not null references foundation.domain(domain) check(domain='profile'),
 unique(event_id,owner_id,lane)
);
create table profile.claim (
 id uuid primary key default gen_random_uuid(),
 owner_id uuid not null references identity.entity(id),
 lane text not null check(lane='synthetic'),
 topic_key text not null check(length(topic_key) between 1 and 120 and topic_key=lower(btrim(topic_key))),
 created_by uuid not null references foundation.connector_key(agent_id),
 created_at timestamptz not null default clock_timestamp(),
 unique(id,owner_id,lane)
);
create index on profile.claim(owner_id,lane,topic_key);
create table profile.contribution (
 id uuid primary key default gen_random_uuid(),
 ordinal bigint generated always as identity unique,
 claim_id uuid not null, owner_id uuid not null, lane text not null,
 parent_id uuid, agent_id uuid not null references foundation.connector_key(agent_id),
 submission_ref text not null check(length(submission_ref)<=120 and btrim(submission_ref)<>''),
 request_hash bytea not null, kind text not null check(kind in ('OBSERVATION','SELF_DESCRIPTION','INTERPRETATION','HYPOTHESIS','SYNTHESIS')),
 aspect text not null check(aspect in ('CONDUCT','EXPLANATION','SALIENCE','OTHER')),
 statement text not null check(length(statement)<=1500 and btrim(statement)<>''),
 rationale text check(length(rationale)<=1000), limitations text check(length(limitations)<=1000),
 context jsonb not null check(jsonb_typeof(context)='object' and context-array['context_key','scope_note','target_domain']='{}' and length(context::text)<=2400),
 sensitivity text not null check(sensitivity in ('NORMAL','RESTRICTED')),
 relation text not null check(relation in ('NEW','REFINE','CHALLENGE','CORRECT','CHANGE_REPORTED')),
 perspective_start timestamptz, perspective_end timestamptz,
 precision_code text not null check(precision_code in ('UNKNOWN','INSTANT','INTERVAL','DAY','MONTH','YEAR')),
 check(case precision_code when 'UNKNOWN' then perspective_start is null and perspective_end is null
 when 'INSTANT' then perspective_start is not null and perspective_end is not null and perspective_start=perspective_end
 when 'INTERVAL' then perspective_start is not null or perspective_end is not null
 else perspective_start is not null and perspective_end is not null end),
 check(perspective_start<=perspective_end),
 recorded_at timestamptz not null default clock_timestamp(),
 check((parent_id is null)=(relation='NEW')),
 unique(agent_id,submission_ref),unique(id,claim_id,owner_id,lane),unique(id,owner_id,lane),unique(id,ordinal,owner_id,lane),
 foreign key(claim_id,owner_id,lane) references profile.claim(id,owner_id,lane),
 foreign key(parent_id,claim_id,owner_id,lane) references profile.contribution(id,claim_id,owner_id,lane)
);
create index on profile.contribution(claim_id,recorded_at,id);
create table profile.contribution_dependency (
 contribution_id uuid not null, prior_id uuid not null, owner_id uuid not null,lane text not null,
 ordinal bigint not null, prior_ordinal bigint not null check(prior_ordinal<ordinal),
 relation text not null check(relation in ('DERIVED_FROM','EXPOSED_TO','CONTRASTS')),
 recorded_at timestamptz not null default clock_timestamp(),primary key(contribution_id,prior_id,relation),
 foreign key(contribution_id,ordinal,owner_id,lane) references profile.contribution(id,ordinal,owner_id,lane),
 foreign key(prior_id,prior_ordinal,owner_id,lane) references profile.contribution(id,ordinal,owner_id,lane)
);
create index on profile.contribution_dependency(prior_id);
-- A fixture reference must not enter EU1 event-use discovery or settle a producer event.
create table profile.evidence (
 id uuid primary key default gen_random_uuid(), contribution_id uuid not null,owner_id uuid not null,lane text not null,
 fixture_event_id uuid not null, source_origin_key text not null, source_hash text not null,
 role text not null check(role in ('SUPPORT','CONTRADICT','LIMIT')),
 dependence text not null check(dependence in ('UNKNOWN','EXPOSED','ELICITED')),
 rationale text check(length(rationale)<=1000),occurrence_at timestamptz,
 assessed_by uuid not null references foundation.connector_key(agent_id),recorded_at timestamptz not null default clock_timestamp(),
 submission_ref text check(length(submission_ref)<=120 and btrim(submission_ref)<>''),request_hash bytea,
 unique(assessed_by,submission_ref),unique(contribution_id,fixture_event_id,role),
 foreign key(contribution_id,owner_id,lane) references profile.contribution(id,owner_id,lane),
 foreign key(fixture_event_id,owner_id,lane) references profile.fixture_source(event_id,owner_id,lane)
);
create unique index on profile.evidence(contribution_id,source_hash,role);
create unique index on profile.evidence(contribution_id,source_origin_key,role);
create index on profile.evidence(source_hash);
create index on profile.evidence(source_origin_key);
do $$
declare r regclass;
begin
 for r in select c.oid::regclass from pg_class c where c.relnamespace='profile'::regnamespace and c.relkind='r' loop
 execute format('alter table %s enable row level security',r);
 execute format('create trigger immutable before update or delete or truncate on %s for each statement execute function foundation.deny_canonical_mutation()',r);
 end loop;
end $$;

create function profile.current_owner() returns uuid language sql stable set search_path='' as $$
 select (array_agg(entity_id))[1] from foundation.owner_identity
 where recorded_at=(select max(recorded_at) from foundation.owner_identity)
 group by recorded_at having count(distinct entity_id)=1
$$;


create function profile.record_source(p_contribution profile.contribution,p_source jsonb,p_agent uuid,p_ref text,p_hash bytea)
returns uuid language plpgsql set search_path='' as $$
declare ev foundation.event; eid uuid;
begin
 if jsonb_typeof(p_source) is distinct from 'object' or
 p_source-array['event_id','role','dependence','rationale'] <> '{}' then
 raise exception 'Invalid source fields' using errcode='22023'; end if;
 if exists(select from jsonb_each(p_source) f where jsonb_typeof(f.value)<>'string') then
 raise exception 'Source fields must be strings' using errcode='22023'; end if;
 select e.* into ev from foundation.event e join profile.fixture_source f on f.event_id=e.id
 where f.owner_id=p_contribution.owner_id and f.lane=p_contribution.lane and f.event_id=(p_source->>'event_id')::uuid
 and e.source_kind='profile_fixture' and e.raw_payload='{"synthetic":true,"domain":"profile"}'::jsonb;
 if not found then raise exception 'Source outside admitted fixtures' using errcode='42501'; end if;
 insert into profile.evidence(contribution_id,owner_id,lane,fixture_event_id,source_origin_key,source_hash,
 role,dependence,rationale,occurrence_at,assessed_by,submission_ref,request_hash)
 values(p_contribution.id,p_contribution.owner_id,p_contribution.lane,ev.id,ev.source_ref,ev.content_sha256,
 p_source->>'role',case when p_source->>'dependence'='INDEPENDENT' then 'UNKNOWN' else coalesce(p_source->>'dependence','UNKNOWN') end,
 p_source->>'rationale',ev.occurred_at,p_agent,p_ref,p_hash) returning id into eid;
 return eid;
end $$;

create function profile.contribute(p_submission_ref text,p_claim_id uuid,p_topic_key text,p_item jsonb,
 p_sources jsonb,p_dependencies jsonb,p_verified_agent_id uuid) returns jsonb language plpgsql set search_path='' as $$
declare owner uuid; cid uuid:=p_claim_id; c profile.contribution; h bytea; s jsonb; d jsonb;
begin
 lock table foundation.owner_identity in share mode;
 owner:=profile.current_owner();
 if owner is null then raise exception 'Owner unavailable' using errcode='42501'; end if;
 perform pg_advisory_xact_lock(hashtextextended(p_verified_agent_id::text||':'||p_submission_ref,0));
 h:=sha256(convert_to(jsonb_build_array(owner,p_claim_id,p_topic_key,p_item,p_sources,p_dependencies)::text,'UTF8'));
 select * into c from profile.contribution where agent_id=p_verified_agent_id and submission_ref=p_submission_ref;
 if found then
 if c.request_hash<>h then raise exception 'Submission conflict' using errcode='23505'; end if;
 return jsonb_build_object('status','DUPLICATE','claim_id',c.claim_id,'contribution_id',c.id); end if;
 if jsonb_typeof(p_item) is distinct from 'object' or
 p_item-array['parent_id','kind','aspect','statement','rationale','limitations','context','sensitivity','relation','perspective_start','perspective_end','precision']<>'{}'
 or exists(select from jsonb_each(p_item) f where f.key<>'context' and jsonb_typeof(f.value) not in ('string','null'))
 or jsonb_typeof(p_item->'statement') is distinct from 'string'
 or jsonb_typeof(p_sources) is distinct from 'array' or jsonb_typeof(p_dependencies) is distinct from 'array' then
 raise exception 'Invalid contribution fields' using errcode='22023'; end if;
 if jsonb_typeof(coalesce(p_item->'context','{}'))<>'object' then
 raise exception 'Context must be an object' using errcode='22023'; end if;
 if exists(select from jsonb_each(coalesce(p_item->'context','{}')) f
   where jsonb_typeof(f.value)<>'string' or length(f.value #>> '{}')>case when f.key='scope_note' then 1000 else 120 end)
 then raise exception 'Invalid context values' using errcode='22023'; end if;
 if jsonb_array_length(p_sources) not between 1 and 32 or jsonb_array_length(p_dependencies)>32
 or not exists(select from jsonb_array_elements(p_sources) x where x->>'role'='SUPPORT')
 or (p_item->>'kind'='SYNTHESIS' and jsonb_array_length(p_dependencies)=0) then
 raise exception 'Missing or excessive evidence or dependencies' using errcode='22023'; end if;
 if cid is null then
 insert into profile.claim(owner_id,lane,topic_key,created_by) values(owner,'synthetic',lower(btrim(p_topic_key)),p_verified_agent_id) returning id into cid;
 else
 perform 1 from profile.claim where id=cid and owner_id=owner and lane='synthetic' for update;
 if not found then raise exception 'Claim unavailable' using errcode='42501'; end if;
 if p_topic_key is not null then raise exception 'Topic belongs to original claim' using errcode='22023'; end if;
 end if;
 insert into profile.contribution(claim_id,owner_id,lane,parent_id,agent_id,submission_ref,request_hash,kind,aspect,statement,rationale,
 limitations,context,sensitivity,relation,perspective_start,perspective_end,precision_code)
 values(cid,owner,'synthetic',(p_item->>'parent_id')::uuid,p_verified_agent_id,p_submission_ref,h,p_item->>'kind',p_item->>'aspect',
 p_item->>'statement',p_item->>'rationale',p_item->>'limitations',coalesce(p_item->'context','{}'),coalesce(p_item->>'sensitivity','NORMAL'),
 p_item->>'relation',(p_item->>'perspective_start')::timestamptz,(p_item->>'perspective_end')::timestamptz,coalesce(p_item->>'precision','UNKNOWN'))
 returning * into c;
 for s in select value from jsonb_array_elements(p_sources) loop
 perform profile.record_source(c,s,p_verified_agent_id,null,null); end loop;
 for d in select value from jsonb_array_elements(p_dependencies) loop
 if jsonb_typeof(d)<>'object' or d-array['prior_id','relation']<>'{}' then raise exception 'Invalid dependency' using errcode='22023'; end if;
 insert into profile.contribution_dependency(contribution_id,prior_id,owner_id,lane,ordinal,prior_ordinal,relation)
 select c.id,p.id,owner,c.lane,c.ordinal,p.ordinal,d->>'relation' from profile.contribution p
 where p.id=(d->>'prior_id')::uuid and p.owner_id=owner and p.lane=c.lane and p.ordinal<c.ordinal;
 if not found then raise exception 'Prior unavailable' using errcode='42501'; end if;
 end loop;
 return jsonb_build_object('status','RECORDED','claim_id',cid,'contribution_id',c.id);
end $$;

create function profile.attach_evidence(p_contribution_id uuid,p_submission_ref text,p_source jsonb,p_verified_agent_id uuid)
returns jsonb language plpgsql set search_path='' as $$
declare c profile.contribution; e profile.evidence; h bytea; eid uuid;
begin
 lock table foundation.owner_identity in share mode;
 select * into c from profile.contribution where id=p_contribution_id and owner_id=profile.current_owner() and lane='synthetic' for update;
 if not found then raise exception 'Contribution unavailable' using errcode='42501'; end if;
 if p_submission_ref is null then raise exception 'Submission ref required' using errcode='22023'; end if;
 perform pg_advisory_xact_lock(hashtextextended(p_verified_agent_id::text||':'||p_submission_ref,1));
 h:=sha256(convert_to(jsonb_build_array(p_contribution_id,p_source)::text,'UTF8'));
 select * into e from profile.evidence where assessed_by=p_verified_agent_id and submission_ref=p_submission_ref;
 if found then
 if e.request_hash<>h then raise exception 'Submission conflict' using errcode='23505'; end if;
 return jsonb_build_object('status','DUPLICATE','evidence_id',e.id); end if;
 eid:=profile.record_source(c,p_source,p_verified_agent_id,p_submission_ref,h);
 return jsonb_build_object('status','RECORDED','evidence_id',eid);
end $$;

insert into foundation.capability(area,domain,sort_order,purpose,contract)
values ('profile.learning','profile',1,'Record synthetic perspectives with attributed evidence.',
 jsonb_build_object('write','profile.contribute(submission_ref,claim_id,topic_key,item,sources,dependencies); profile.attach_evidence(contribution_id,submission_ref,source)',
 'item','Required kind, aspect, statement and relation. Optional parent_id, rationale, limitations, context, sensitivity, perspective_start, perspective_end and precision. Null claim_id creates a topic; replies use its claim_id and null topic_key.',
 'sources','One to 32 objects with event_id, role SUPPORT/CONTRADICT/LIMIT, optional dependence and rationale. Include SUPPORT initially. INDEPENDENT is retained conservatively as UNKNOWN.',
 'dependencies','Up to 32 prior_id/relation objects. SYNTHESIS requires a prior. DERIVED_FROM, EXPOSED_TO or CONTRASTS.',
 'receipt','RECORDED or DUPLICATE with original ids. A changed request reusing its submission_ref fails.',
 'scope','Only pre-admitted synthetic sources. No owner controls or retrieval.'));
revoke all on schema profile from public,anon,authenticated,service_role;
revoke all on all tables in schema profile from public,anon,authenticated,service_role;
revoke all on all sequences in schema profile from public,anon,authenticated,service_role;
revoke all on all functions in schema profile from public,anon,authenticated,service_role;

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
                 and not (v_names[i]='p_verified_agent_id' and p_fn in ('foundation.capture_event_internal','foundation.observe_learning','foundation.reserve_learning','foundation.present_learning','foundation.decide_learning','work.reserve_time_group','work.present_time_group','work.decide_time_group','work.review_time_group','foundation.control_learning','profile.contribute','profile.attach_evidence'))) then
      continue;
    end if;
    if p_fn in ('profile.contribute','profile.attach_evidence') and v_map ? 'p_verified_agent_id' then
      raise exception 'Agent is server assigned' using errcode='42501';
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
    if v_k = 'p_verified_agent_id' and p_fn in ('foundation.capture_event_internal','foundation.observe_learning','foundation.reserve_learning','foundation.present_learning','foundation.decide_learning','work.reserve_time_group','work.present_time_group','work.decide_time_group','work.review_time_group','foundation.control_learning','profile.contribute','profile.attach_evidence') then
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
create or replace function foundation.backup_tables()
returns table(rel text)
language sql stable set search_path='' as $f$
  select n.nspname||'.'||c.relname
    from pg_class c join pg_namespace n on n.oid=c.relnamespace
   where c.relkind='r'
     and n.nspname in ('foundation','identity','work','office','finance','health','personal','therapy','profile')
     and not exists(select 1 from pg_depend d where d.objid=c.oid and d.deptype='e')
     and (n.nspname, c.relname)<>('foundation','backup_key')
   order by 1
$f$;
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
    join pg_class c on c.relnamespace=n.oid and c.relname=nm.r and nm.s<>'profile' and c.relkind in ('v','r','m','p')
$f$;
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
   where (nm.s<>'profile' or nm.f in ('contribute','attach_evidence')) and exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
                 where n.nspname=nm.s and p.proname=nm.f and p.prokind='f'
                   and p.prorettype<>'trigger'::regtype)
$f$;
commit;
