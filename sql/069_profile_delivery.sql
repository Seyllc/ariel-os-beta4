-- Synthetic admission of retrieval scope is private, like fixture_source in 065.
begin;
create table profile.retrieval_facet (
 contribution_id uuid primary key references profile.contribution(id),
 route_domain text not null references foundation.domain(domain),
 purpose text not null check(purpose in ('DISCOVERY','CONTEXT','COMMUNICATION','REFLECTION')),
 linked_by uuid not null references foundation.connector_key(agent_id),
 guidance_kind text check(guidance_kind in ('GUIDANCE','CORRECTION')),
 guidance text check(length(guidance) between 1 and 450),
 check((guidance is null)=(guidance_kind is null)),
 admitted_at timestamptz not null default clock_timestamp()
);
create table profile.facet_entity (
 contribution_id uuid primary key references profile.retrieval_facet(contribution_id),
 entity_id uuid not null references identity.entity(id),
 agent_id uuid not null references foundation.connector_key(agent_id),
 linked_at timestamptz not null default clock_timestamp()
);
create index on profile.facet_entity(entity_id);
create function profile.link_entity(p_contribution_id uuid,p_entity_id uuid,p_verified_agent_id uuid)
returns jsonb language plpgsql set search_path='' as $$
declare c profile.contribution; link profile.facet_entity;
begin
 select a.* into c from profile.contribution a join profile.retrieval_facet f on f.contribution_id=a.id
 where a.id=p_contribution_id and a.agent_id=p_verified_agent_id and a.owner_id=profile.current_owner();
 if c.id is null then raise insufficient_privilege; end if;
 perform profile.require_learning(c.owner_id,c.claim_id,array[c.id],c.sensitivity);
 if not exists(select from identity.entity where id=p_entity_id) then raise invalid_parameter_value; end if;
 insert into profile.facet_entity(contribution_id,entity_id,agent_id) values(c.id,p_entity_id,p_verified_agent_id)
 on conflict(contribution_id) do nothing;
 select * into strict link from profile.facet_entity where contribution_id=c.id;
 if link.entity_id<>p_entity_id then raise unique_violation; end if;
 return jsonb_build_object('status','LINKED');
end $$;

create table profile_runtime.delivery (
 id uuid primary key default gen_random_uuid(), owner_id uuid not null, agent_id uuid not null,
 principal_id uuid not null, auth_subject uuid not null, query jsonb not null, layer integer not null,
 page_offset integer not null, has_more boolean not null, selection uuid[] not null, version bytea not null,
 created_at timestamptz not null default clock_timestamp()
);
create table profile.material_use (
 id uuid primary key default gen_random_uuid(), owner_id uuid not null references identity.entity(id),
 lane text not null check(lane='synthetic'), agent_id uuid not null references foundation.connector_key(agent_id),
 submission_ref text not null check(length(submission_ref) between 1 and 120),
 delivery_id uuid not null, selection uuid[] not null, version bytea not null,
 purpose text not null, audience text not null, impact text not null check(impact in ('CONCLUSION','RECOMMENDATION','QUESTION','INTERPRETATION')),
 recorded_at timestamptz not null default clock_timestamp(), unique(agent_id,submission_ref)
);
do $$ declare t regclass; begin
 foreach t in array array['profile.facet_entity'::regclass,'profile.retrieval_facet'::regclass,'profile.material_use'::regclass,'profile_runtime.delivery'::regclass] loop
 execute format('alter table %s enable row level security',t);
 execute format('revoke all on %s from public, anon, authenticated, service_role',t);
 if t<>'profile_runtime.delivery'::regclass then
 execute format('create trigger immutable before update or delete or truncate on %s for each statement execute function foundation.deny_canonical_mutation()',t);
 end if;
 end loop;
end $$;

-- Changes of live authority retire delivery handles in the same transaction.
-- Locks in retrieve/record_material_use serialize issuance and replay with these writes.
create function profile_runtime.retire_deliveries() returns trigger language plpgsql set search_path='' as $$
begin
 delete from profile_runtime.delivery;
 return null;
end $$;
revoke all on function profile_runtime.retire_deliveries() from public,anon,authenticated,service_role;
create trigger retire_profile_deliveries after insert or update or delete or truncate on profile_runtime.binding
 for each statement execute function profile_runtime.retire_deliveries();
create trigger retire_profile_deliveries after insert on profile.source_policy
 for each statement execute function profile_runtime.retire_deliveries();
create trigger retire_profile_deliveries after insert on profile.owner_control
 for each statement execute function profile_runtime.retire_deliveries();
create trigger retire_profile_deliveries after insert or update or delete or truncate on foundation.owner_identity
 for each statement execute function profile_runtime.retire_deliveries();

create function profile.check_query(q jsonb) returns void language plpgsql set search_path='' as $$
begin
 if q is null or jsonb_typeof(q)<>'object' or not q ?& array['conversation_ref','route_domain','purpose','audience','selector']
 or q-array['conversation_ref','route_domain','purpose','audience','selector','as_of','known_at','limit']<>'{}'
 or jsonb_typeof(q->'conversation_ref') is distinct from 'string' or length(btrim(q->>'conversation_ref')) not between 1 and 100
 or not coalesce(q->>'purpose' in ('DISCOVERY','CONTEXT','COMMUNICATION','REFLECTION'),false)
 or not coalesce(q->>'audience' in ('OWNER_INTERNAL','EXTERNAL_DRAFT'),false)
 or not exists(select from foundation.domain where domain=q->>'route_domain')
 or (q?'limit' and (jsonb_typeof(q->'limit')<>'number' or (q->>'limit') !~ '^[1-5]$'))
 or exists(select from jsonb_each(q) x where x.key in ('known_at','as_of') and jsonb_typeof(x.value)<>'string')
 or jsonb_typeof(q->'selector') is distinct from 'object'
 then raise exception 'Invalid retrieval query' using errcode='22023'; end if;
 if (select count(*) from jsonb_object_keys(q->'selector'))<>1
 or (q->'selector')-array['domain_topic','entity_id','claim_id']<>'{}'
 or exists(select from jsonb_each(q->'selector') s where jsonb_typeof(s.value)<>'string' or length(btrim(s.value#>>'{}')) not between 1 and 120)
 then raise exception 'Invalid retrieval selector' using errcode='22023'; end if;
 perform (q#>>'{selector,entity_id}')::uuid,(q#>>'{selector,claim_id}')::uuid,(q->>'as_of')::timestamptz,(q->>'known_at')::timestamptz;
end $$;

-- Scope accompanies every contributing perspective, including cross-claim dependencies.
create function profile.scope_matches(p_id uuid,q jsonb,broad boolean) returns boolean language sql stable set search_path='' as $$
 with recursive ancestry(id) as (
 select p_id union select edge.id from ancestry a join profile.contribution c on c.id=a.id
 cross join lateral (select c.parent_id as id where c.parent_id is not null union all
 select d.prior_id from profile.contribution_dependency d where d.contribution_id=c.id) edge
 )
 select not exists(select from ancestry a join profile.contribution c on c.id=a.id
 left join profile.retrieval_facet f on f.contribution_id=a.id
 where f.contribution_id is null or f.admitted_at>coalesce((q->>'known_at')::timestamptz,'infinity')
 or profile.excluded(c.owner_id,c.claim_id,array[c.id],f.purpose)
 or case when broad then not profile.retrieval_permitted(c.id,f.purpose,'RECOGNIZE')
 else f.purpose<>q->>'purpose' or f.route_domain<>q->>'route_domain' end)
$$;

create function profile.review_marks(p_id uuid,p_purpose text,p_known_at timestamptz) returns jsonb language sql stable set search_path='' as $$
 with recursive ancestors(id) as (
 select p_id union select edge.id from ancestors a join profile.contribution c on c.id=a.id
 cross join lateral (select c.parent_id as id where c.parent_id is not null union all
 select d.prior_id from profile.contribution_dependency d where d.contribution_id=c.id) edge
 )
 select coalesce(jsonb_agg(jsonb_build_object('action',m.action,'ref',m.id,'recorded_at',m.recorded_at,'authority','OWNER_CONTROL','at_cut',m.recorded_at<=coalesce(p_known_at,'infinity')) order by m.recorded_at,m.id),'[]')
 from profile.owner_control m where m.action in ('CORRECT','DISPUTE','CONFIRM_SELF_DESCRIPTION')
 and m.purpose in ('ALL',p_purpose) and exists(select from ancestors a join profile.contribution c on c.id=a.id
 where m.claim_id=c.claim_id and (m.contribution_id is null or m.contribution_id=c.id))
$$;

-- Parent/dependency edges are immutable and point to older contributions.
create view profile_runtime.retrieval_edge as
 select id as child,parent_id as prior,relation from profile.contribution where parent_id is not null
 union all select contribution_id,prior_id,relation from profile.contribution_dependency;
revoke all on profile_runtime.retrieval_edge from public,anon,authenticated,service_role;

create function profile.material_version(p_id uuid,q jsonb) returns bytea language sql stable set search_path='' as $$
 with recursive ancestors(id) as (
   select p_id union select e.prior from ancestors a join profile_runtime.retrieval_edge e on e.child=a.id
 ), descendants(id) as (
   select id from ancestors union select e.child from descendants d join profile_runtime.retrieval_edge e on e.prior=d.id
 ), material(id) as (
   select id from ancestors
   union select c.id from descendants d join profile.contribution c on c.id=d.id
   left join profile.retrieval_facet f on f.contribution_id=c.id
   where c.recorded_at<=coalesce((q->>'known_at')::timestamptz,'infinity')
   and (c.relation in ('CORRECT','CHALLENGE') or f.guidance_kind='CORRECTION'
        or exists(select from profile.contribution_dependency dep where dep.contribution_id=c.id and dep.relation='CONTRASTS')
        or exists(select from profile.evidence e where e.contribution_id=c.id and e.role in ('CONTRADICT','LIMIT')
                  and e.recorded_at<=coalesce((q->>'known_at')::timestamptz,'infinity')))
 ), required(id) as (
   select id from material union select e.prior from required r join profile_runtime.retrieval_edge e on e.child=r.id
 )
 select case when bool_and(profile.scope_matches(r.id,q,false)
   and profile.retrieval_permitted(r.id,q->>'purpose','ACCESS') and profile.retrieval_permitted(r.id,q->>'purpose','USE'))
 then sha256(convert_to(jsonb_agg(jsonb_build_array(r.id,
   (select jsonb_agg(e.id order by e.id) from profile.evidence e where e.contribution_id=r.id
    and e.recorded_at<=coalesce((q->>'known_at')::timestamptz,'infinity')),
   (select jsonb_agg(jsonb_build_array(edge.prior,edge.relation) order by edge.prior,edge.relation)
    from profile_runtime.retrieval_edge edge where edge.child=r.id)) order by r.id)::text,'UTF8')) end
 from required r
$$;

create function profile.source_metadata(e profile.evidence) returns jsonb language sql stable set search_path='' as $$
 select jsonb_build_object('ref',e.id,'role',e.role,'dependence',e.dependence,'occurrence_at',e.occurrence_at,
 'recorded_at',e.recorded_at,'source_ref',f.event_id,'origin_domain',f.domain,'source_agent_id',ev.verified_agent_id,'assessed_by',e.assessed_by)
 from profile.fixture_source f join foundation.event ev on ev.id=f.event_id
 where f.event_id=e.fixture_event_id and f.owner_id=e.owner_id and f.lane=e.lane
$$;
create function profile.attribution(c profile.contribution) returns jsonb language sql immutable set search_path='' as $$
 select jsonb_build_object('agent_id',c.agent_id,'model','UNKNOWN','kind',case c.kind
 when 'SELF_DESCRIPTION' then 'ATTRIBUTED_OWNER_WORDS' when 'OBSERVATION' then 'AGENT_OBSERVATION'
 else 'AGENT_INFERENCE' end)
$$;

create function profile.candidates(q jsonb, l integer)
returns table(id uuid, priority integer, item jsonb) language sql stable set search_path='' as $$
 select c.id,case when profile.review_marks(c.id,f.purpose,(q->>'known_at')::timestamptz)<>'[]' or c.relation in ('CORRECT','CHALLENGE') or f.guidance_kind='CORRECTION' then 0 else 1 end,
 case l when 0 then null when 1 then jsonb_build_object('kind',f.guidance_kind,'guidance',f.guidance,'ref',c.id,'guidance_recorded_at',f.admitted_at,'admission_agent_ref',f.linked_by,'attribution',profile.attribution(c),'precision',c.precision_code,'perspective_start',c.perspective_start,'perspective_end',c.perspective_end,'source',(select jsonb_build_object('ref',ev.id,'source_ref',fs.event_id,'origin_domain',fs.domain) from profile.evidence ev join profile.fixture_source fs on fs.event_id=ev.fixture_event_id where ev.contribution_id=c.id and ev.role='SUPPORT' and ev.recorded_at<=coalesce((q->>'known_at')::timestamptz,'infinity') order by ev.recorded_at,ev.id limit 1),'review',profile.review_marks(c.id,f.purpose,(q->>'known_at')::timestamptz))
 else jsonb_build_object('ref',c.id,'kind',c.kind,'relation',c.relation,'statement',c.statement,'attribution',profile.attribution(c),
 'perspective_start',c.perspective_start,'perspective_end',c.perspective_end,'precision',c.precision_code,
 'recorded_at',c.recorded_at,'limitations',c.limitations,'review',profile.review_marks(c.id,f.purpose,(q->>'known_at')::timestamptz),'facet',f.route_domain,'evidence',
 (select jsonb_agg(profile.source_metadata(e) order by e.id)
 from profile.evidence e where e.contribution_id=c.id and e.recorded_at<=coalesce((q->>'known_at')::timestamptz,'infinity')))
 end
 from profile.contribution c join profile.claim k on k.id=c.claim_id join profile.retrieval_facet f on f.contribution_id=c.id
 where (k.topic_key=q#>>'{selector,domain_topic}' or exists(select from profile.facet_entity fe where fe.contribution_id=c.id and fe.entity_id=(q#>>'{selector,entity_id}')::uuid and fe.linked_at<=coalesce((q->>'known_at')::timestamptz,'infinity')) or k.id=(q#>>'{selector,claim_id}')::uuid)
 and c.owner_id=profile.current_owner()
 and f.admitted_at<=coalesce((q->>'known_at')::timestamptz,'infinity')
 and c.recorded_at<=coalesce((q->>'known_at')::timestamptz,'infinity')
 and (not q?'as_of' or (c.precision_code<>'UNKNOWN' and coalesce(c.perspective_start,'-infinity')<=(q->>'as_of')::timestamptz and coalesce(c.perspective_end,'infinity')>=(q->>'as_of')::timestamptz))
 and exists(select from profile.evidence e where e.contribution_id=c.id and e.recorded_at<=coalesce((q->>'known_at')::timestamptz,'infinity'))
 and profile.scope_matches(c.id,q,l=0)
 and case when l=0 then q->>'audience'='OWNER_INTERNAL'
 and profile.retrieval_permitted(c.id,q->>'purpose','RECOGNIZE')
 and profile.retrieval_permitted(c.id,f.purpose,'RECOGNIZE')
 else q->>'audience'='OWNER_INTERNAL' and f.purpose=q->>'purpose' and f.route_domain=q->>'route_domain'
 and (q->>'purpose'<>'COMMUNICATION' or f.route_domain not in ('personal','therapy','health'))
 and profile.retrieval_permitted(c.id,f.purpose,'ACCESS') and profile.retrieval_permitted(c.id,f.purpose,'USE')
 and profile.material_version(c.id,q) is not null and (l=2 or f.guidance is not null) end
$$;

create function profile.recognize(p_query jsonb,p_verified_agent_id uuid) returns jsonb language plpgsql set search_path='' as $$
begin
 perform profile.check_query(p_query);
 return jsonb_build_object('available', p_verified_agent_id is not null and exists(select from profile.candidates(p_query,0)));
end $$;
create function profile.inspect_source(p_query jsonb,p_ref uuid,p_verified_agent_id uuid) returns jsonb language plpgsql set search_path='' as $$
declare result jsonb;
begin
 perform profile.check_query(p_query);
 select profile.source_metadata(e)||jsonb_build_object('attribution',profile.attribution(c),'perspective_precision',c.precision_code)
 into result from profile.evidence e join profile.contribution c on c.id=e.contribution_id
 join profile.claim k on k.id=c.claim_id join profile.retrieval_facet f on f.contribution_id=c.id
 where e.id=p_ref and p_verified_agent_id is not null and p_query->>'audience'='OWNER_INTERNAL'
 and (k.topic_key=p_query#>>'{selector,domain_topic}' or exists(select from profile.facet_entity fe where fe.contribution_id=c.id and fe.entity_id=(p_query#>>'{selector,entity_id}')::uuid and fe.linked_at<=coalesce((p_query->>'known_at')::timestamptz,'infinity')) or k.id=(p_query#>>'{selector,claim_id}')::uuid)
 and profile.scope_matches(c.id,p_query,false) and profile.retrieval_permitted(c.id,f.purpose,'ACCESS')
 and (f.purpose<>'COMMUNICATION' or f.route_domain not in ('therapy','health','personal'))
 and e.recorded_at<=coalesce((p_query->>'known_at')::timestamptz,'infinity')
 and (not p_query?'as_of' or (c.precision_code<>'UNKNOWN' and coalesce(c.perspective_start,'-infinity')<=(p_query->>'as_of')::timestamptz and coalesce(c.perspective_end,'infinity')>=(p_query->>'as_of')::timestamptz));
 return coalesce(result,'{}');
end $$;

create function profile.lock_delivery() returns void language plpgsql set search_path='' as $$
begin
 lock table foundation.owner_identity,profile_runtime.binding,profile.source_policy,profile.owner_control,
 profile.claim,profile.contribution,profile.contribution_dependency,profile.evidence,profile.retrieval_facet,profile.facet_entity in share mode;
end $$;

create function profile.page_version(q jsonb,l integer) returns bytea language sql stable set search_path='' as $$
 select sha256(convert_to(coalesce(jsonb_agg(jsonb_build_array(v.item,profile.material_version(v.id,q)) order by v.priority,v.id),'[]')::text,'UTF8'))
 from profile.candidates(q,l) v
$$;
create function profile.retrieve(p_query jsonb,p_layer integer,p_verified_agent_id uuid,p_cursor uuid default null,p_revalidate uuid default null)
returns jsonb language plpgsql set search_path='' as $$
declare b profile_runtime.binding; d profile_runtime.delivery; digest bytea; n integer:=0;
 items jsonb:='[]'; ids uuid[]:='{}'; row_data record; more boolean:=false; token uuid;
 empty_page constant jsonb:='{"items":[],"status":"EMPTY","has_more":false}';
begin
 perform profile.check_query(p_query);
 if p_layer is null or p_layer not in (1,2) or (p_cursor is not null and p_revalidate is not null) then
 raise exception 'Invalid page' using errcode='22023'; end if;
 perform profile.lock_delivery();
 select * into b from profile_runtime.binding where owner_id=profile.current_owner() and reconciled;
 if b.owner_id is null or p_verified_agent_id is null then return empty_page; end if;
 digest:=profile.page_version(p_query,p_layer);
 if coalesce(p_cursor,p_revalidate) is not null then
 select * into d from profile_runtime.delivery where id=coalesce(p_cursor,p_revalidate) and owner_id=b.owner_id
 and agent_id=p_verified_agent_id and principal_id=b.principal_id and auth_subject=b.auth_subject
 and query=p_query and layer=p_layer and version=digest;
 if d.id is null then return empty_page; end if;
 if p_revalidate is not null then return jsonb_build_object('status','NOT_MODIFIED','query_ref',d.id); end if;
 if not d.has_more then return empty_page; end if;
 n:=d.page_offset+cardinality(d.selection);
 end if;
 for row_data in select * from profile.candidates(p_query,p_layer) order by priority,id offset n loop
 if cardinality(ids)>=least((p_query->>'limit')::integer,case when p_layer=1 then 3 else 5 end)
 or octet_length((items||jsonb_build_array(row_data.item))::text)>(case when p_layer=1 then 2048 else 8192 end) then more:=true; exit; end if;
 items:=items||jsonb_build_array(row_data.item); ids:=array_append(ids,row_data.id);
 end loop;
 if cardinality(ids)=0 then
 if more then return jsonb_build_object('items',items,'status','LIMIT','has_more',true); end if;
 return empty_page; end if;
 insert into profile_runtime.delivery(owner_id,agent_id,principal_id,auth_subject,query,layer,page_offset,has_more,selection,version)
 values(b.owner_id,p_verified_agent_id,b.principal_id,b.auth_subject,p_query,p_layer,n,more,ids,digest) returning id into token;
 return jsonb_strip_nulls(jsonb_build_object('items',items,'status',case when more then 'LIMIT' else 'COMPLETE_PAGE' end,
 'has_more',more,'query_ref',token,'cursor',case when more then token end));
end $$;

create function profile.record_material_use(p_submission_ref text,p_query jsonb,p_query_ref uuid,p_selection uuid[],p_impact text,p_verified_agent_id uuid)
returns jsonb language plpgsql set search_path='' as $$
declare d profile_runtime.delivery; receipt profile.material_use;
begin
 perform profile.lock_delivery();
 select x.* into d from profile_runtime.delivery x join profile_runtime.binding b using(owner_id,principal_id,auth_subject)
 where x.id=p_query_ref and b.reconciled and x.owner_id=profile.current_owner() and x.agent_id=p_verified_agent_id and x.query=p_query;
 if d.id is null or d.selection is distinct from p_selection or profile.page_version(d.query,d.layer) is distinct from d.version
 then raise exception 'Delivery unavailable' using errcode='42501'; end if;
 insert into profile.material_use(owner_id,lane,agent_id,submission_ref,delivery_id,selection,version,purpose,audience,impact)
 values(d.owner_id,'synthetic',d.agent_id,p_submission_ref,d.id,d.selection,d.version,d.query->>'purpose',d.query->>'audience',p_impact)
 on conflict(agent_id,submission_ref) do nothing returning * into receipt;
 if receipt.id is null then
 select * into strict receipt from profile.material_use where agent_id=d.agent_id and submission_ref=p_submission_ref;
 if receipt.delivery_id<>d.id or receipt.impact is distinct from p_impact then raise exception 'Submission conflict' using errcode='23505'; end if;
 end if;
 return jsonb_build_object('receipt',receipt.id);
end $$;
insert into foundation.capability(area,domain,sort_order,purpose,contract) values
 ('profile.retrieval','profile',2,'Selective synthetic retrieval.',
 '{"methods":"profile.link_entity(contribution_id,entity_id), profile.recognize(query), profile.inspect_source(query,ref), profile.retrieve(query,layer,cursor,revalidate)","query":"conversation_ref, route_domain, purpose, audience, selector with one of entity_id/domain_topic/claim_id. Optional as_of, known_at and limit (1..5, capped per layer).","layers":"1 minimal guidance, 2 evidence. Revalidate query_ref before reuse."}'),
 ('profile.consumption','profile',3,'Record a reported material use.',
 '{"methods":"profile.record_material_use(submission_ref,query,query_ref,selection,impact)","selection":"Ordered refs from a delivered page. Revalidate before reporting material use."}');
revoke all on all functions in schema profile from public, anon, authenticated, service_role;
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
                 and not (v_names[i]='p_verified_agent_id' and p_fn in ('foundation.capture_event_internal','foundation.observe_learning','foundation.reserve_learning','foundation.present_learning','foundation.decide_learning','work.reserve_time_group','work.present_time_group','work.decide_time_group','work.review_time_group','foundation.control_learning','profile.contribute','profile.attach_evidence','profile.recognize','profile.link_entity','profile.inspect_source','profile.retrieve','profile.record_material_use'))) then
      continue;
    end if;
    if p_fn in ('profile.contribute','profile.attach_evidence','profile.recognize','profile.link_entity','profile.inspect_source','profile.retrieve','profile.record_material_use') and v_map ? 'p_verified_agent_id' then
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
    if v_k = 'p_verified_agent_id' and p_fn in ('foundation.capture_event_internal','foundation.observe_learning','foundation.reserve_learning','foundation.present_learning','foundation.decide_learning','work.reserve_time_group','work.present_time_group','work.decide_time_group','work.review_time_group','foundation.control_learning','profile.contribute','profile.attach_evidence','profile.recognize','profile.link_entity','profile.inspect_source','profile.retrieve','profile.record_material_use') then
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
   where (nm.s<>'profile' or nm.f in ('contribute','attach_evidence','recognize','link_entity','inspect_source','retrieve','record_material_use')) and exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
                 where n.nspname=nm.s and p.proname=nm.f and p.prokind='f'
                   and p.prorettype<>'trigger'::regtype)
$f$;
commit;
