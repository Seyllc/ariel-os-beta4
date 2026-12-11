-- PRF-REAL (#129). A real lane per open pilot ('pilot:W6'), beside the synthetic one.
-- Sources are admitted by the server from a verified producer, never from an agent's label.
-- Every real effect needs the enrolled owner (067), an explicit owner policy and an
-- open, unsuspended lane. Synthetic behaviour of 065-069 is unchanged.
begin;

-- 1. Lanes and source domains.
alter table profile.fixture_source drop constraint fixture_source_lane_check,
 add constraint fixture_source_lane_check check(lane='synthetic' or lane ~ '^pilot:W[0-9]+[a-z]?$');
alter table profile.fixture_source drop constraint fixture_source_domain_check,
 add constraint fixture_source_domain_check check(domain in ('profile','identity','work','office','finance','personal','health','therapy'));
alter table profile.fixture_source
 add column source_class text not null default 'NATURAL_OBSERVATION' check(source_class in ('NATURAL_OBSERVATION','CANONICAL_REFERENCE')),
 add column sensitivity text not null default 'NORMAL' check(sensitivity in ('NORMAL','RESTRICTED')),
 add column admitted_by uuid references foundation.connector_key(agent_id),
 add column admitted_at timestamptz not null default clock_timestamp(),
 add constraint fixture_source_real_admission check(lane='synthetic' or admitted_by is not null);
alter table profile.claim drop constraint claim_lane_check,
 add constraint claim_lane_check check(lane='synthetic' or lane ~ '^pilot:W[0-9]+[a-z]?$');
alter table profile.source_policy drop constraint source_policy_lane_check,
 add constraint source_policy_lane_check check(lane='synthetic' or lane ~ '^pilot:W[0-9]+[a-z]?$');
alter table profile.source_policy drop constraint source_policy_domain_check,
 add constraint source_policy_domain_check check(domain in ('profile','identity','work','office','finance','personal','health','therapy'));
alter table profile.owner_control drop constraint owner_control_lane_check,
 add constraint owner_control_lane_check check(lane='synthetic' or lane ~ '^pilot:W[0-9]+[a-z]?$');
alter table profile.material_use drop constraint material_use_lane_check,
 add constraint material_use_lane_check check(lane='synthetic' or lane ~ '^pilot:W[0-9]+[a-z]?$');

-- 2. Suspension: operational, outside B1 like the binding. A row closes the lane.
create table profile_runtime.suspension (
 lane text primary key check(lane ~ '^pilot:W[0-9]+[a-z]?$'),
 reason text not null check(length(reason) between 1 and 500),
 suspended_by text not null, suspended_at timestamptz not null default clock_timestamp()
);
alter table profile_runtime.suspension enable row level security;
revoke all on profile_runtime.suspension from public,anon,authenticated,service_role;
create trigger retire_profile_deliveries after insert or update or delete or truncate on profile_runtime.suspension
 for each statement execute function profile_runtime.retire_deliveries();

create function profile.lane_open(p_lane text) returns boolean language sql stable set search_path='' as $$
 select p_lane='synthetic' or (exists(select from foundation.pilot p where 'pilot:'||p.pilot=p_lane and p.closed_at is null
   and 'profile'=any(p.domains)) and not exists(select from profile_runtime.suspension s where s.lane=p_lane))
$$;

-- 3. Admission of a real source. The producer domain must cite the event.
create function profile.produced_by(p_event_id uuid,p_domain text) returns boolean language plpgsql stable set search_path='' as $$
declare q text; found_it boolean;
begin
 select string_agg(format('select 1 from %I.%I where %I=$1',c.table_schema,c.table_name,c.column_name),' union all ')
 into q from information_schema.columns c join pg_class k on k.relname=c.table_name
 join pg_namespace n on n.oid=k.relnamespace and n.nspname=c.table_schema
 where k.relkind='r' and c.table_schema=p_domain and c.data_type='uuid'
 and c.column_name in ('source_event_id','opened_by_event_id','event_id','input_event_id');
 if q is null then return false; end if;
 execute 'select exists('||q||')' into found_it using p_event_id;
 return found_it;
end $$;

create function profile.admit_source(p_event_id uuid,p_domain text,p_verified_agent_id uuid) returns jsonb
language plpgsql set search_path='' as $$
declare owner uuid; ev foundation.event; lane text; class text; sens text; f profile.fixture_source;
begin
 lock table foundation.owner_identity,profile_runtime.binding,profile.source_policy,profile_runtime.suspension in share mode;
 owner:=profile.current_owner();
 select * into ev from foundation.event where id=p_event_id;
 if owner is null or p_verified_agent_id is null or ev.id is null
 or not exists(select from profile_runtime.binding b where b.owner_id=owner and b.reconciled)
 or jsonb_typeof(ev.raw_payload->'pilot') is distinct from 'string' or ev.raw_payload ? 'synthetic'
 or p_domain not in ('profile','identity','work','office','finance','personal','health','therapy')
 then raise exception 'Source unavailable' using errcode='42501'; end if;
 lane:='pilot:'||(ev.raw_payload->>'pilot');
 if not profile.lane_open(lane) or not exists(select from foundation.pilot p where 'pilot:'||p.pilot=lane and p_domain=any(p.domains))
 then raise exception 'Source unavailable' using errcode='42501'; end if;
 if p_domain='profile' then
  if not coalesce(ev.raw_payload->'domains' ? 'profile',false) then raise exception 'Source unavailable' using errcode='42501'; end if;
  class:='NATURAL_OBSERVATION';
 elsif profile.produced_by(p_event_id,p_domain) then class:='CANONICAL_REFERENCE';
 else raise exception 'Source unavailable' using errcode='42501'; end if;
 sens:=case when p_domain in ('personal','health','therapy') then 'RESTRICTED' else 'NORMAL' end;
 if not profile.policy_allowed(owner,lane,p_domain,class,sens,'DISCOVERY','ACCESS')
 then raise exception 'Source unavailable' using errcode='42501'; end if;
 insert into profile.fixture_source(event_id,owner_id,lane,domain,source_class,sensitivity,admitted_by)
 values(p_event_id,owner,lane,p_domain,class,sens,p_verified_agent_id) on conflict(event_id) do nothing returning * into f;
 if f.event_id is null then
  select * into strict f from profile.fixture_source where event_id=p_event_id;
  if f.owner_id<>owner or f.lane<>lane or f.domain<>p_domain then raise exception 'Source admitted differently' using errcode='23505'; end if;
  return jsonb_build_object('status','DUPLICATE','event_id',f.event_id,'lane',f.lane,'domain',f.domain,'source_class',f.source_class,'sensitivity',f.sensitivity);
 end if;
 return jsonb_build_object('status','ADMITTED','event_id',f.event_id,'lane',f.lane,'domain',f.domain,'source_class',f.source_class,'sensitivity',f.sensitivity);
end $$;

-- 4. Evidence reads the admission row: synthetic fixtures as before, real events by pilot.
create or replace function profile.record_source(p_contribution profile.contribution,p_source jsonb,p_agent uuid,p_ref text,p_hash bytea)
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
 and ((f.lane='synthetic' and e.source_kind='profile_fixture' and e.raw_payload='{"synthetic":true,"domain":"profile"}'::jsonb)
   or (f.lane<>'synthetic' and f.lane='pilot:'||(e.raw_payload->>'pilot') and not e.raw_payload ? 'synthetic'));
 if not found then raise exception 'Source outside admitted fixtures' using errcode='42501'; end if;
 insert into profile.evidence(contribution_id,owner_id,lane,fixture_event_id,source_origin_key,source_hash,
 role,dependence,rationale,occurrence_at,assessed_by,submission_ref,request_hash)
 values(p_contribution.id,p_contribution.owner_id,p_contribution.lane,ev.id,coalesce(ev.source_ref,ev.id::text),coalesce(ev.content_sha256,ev.id::text),
 p_source->>'role',case when p_source->>'dependence'='INDEPENDENT' then 'UNKNOWN' else coalesce(p_source->>'dependence','UNKNOWN') end,
 p_source->>'rationale',ev.occurred_at,p_agent,p_ref,p_hash) returning id into eid;
 return eid;
end $$;

-- 5. Writes take their lane from the admitted sources. Sensitive sources raise the label.
create or replace function profile_runtime.contribute(p_submission_ref text,p_claim_id uuid,p_topic_key text,p_item jsonb,
 p_sources jsonb,p_dependencies jsonb,p_verified_agent_id uuid) returns jsonb language plpgsql set search_path='' as $$
declare owner uuid; cid uuid:=p_claim_id; c profile.contribution; h bytea; s jsonb; d jsonb; v_lane text; v_sens text;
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
 v_lane:=profile.sources_lane(owner,p_sources);
 v_sens:=coalesce(p_item->>'sensitivity','NORMAL');
 if exists(select from jsonb_array_elements(p_sources) x join profile.fixture_source f on f.event_id::text=x->>'event_id'
   where f.owner_id=owner and f.lane=v_lane and f.sensitivity='RESTRICTED') then v_sens:='RESTRICTED'; end if;
 if cid is null then
 insert into profile.claim(owner_id,lane,topic_key,created_by) values(owner,v_lane,lower(btrim(p_topic_key)),p_verified_agent_id) returning id into cid;
 else
 perform 1 from profile.claim where id=cid and owner_id=owner and lane=v_lane for update;
 if not found then raise exception 'Claim unavailable' using errcode='42501'; end if;
 if p_topic_key is not null then raise exception 'Topic belongs to original claim' using errcode='22023'; end if;
 end if;
 insert into profile.contribution(claim_id,owner_id,lane,parent_id,agent_id,submission_ref,request_hash,kind,aspect,statement,rationale,
 limitations,context,sensitivity,relation,perspective_start,perspective_end,precision_code)
 values(cid,owner,v_lane,(p_item->>'parent_id')::uuid,p_verified_agent_id,p_submission_ref,h,p_item->>'kind',p_item->>'aspect',
 p_item->>'statement',p_item->>'rationale',p_item->>'limitations',coalesce(p_item->'context','{}'),v_sens,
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

-- One lane per write; unknown or mixed sources fall back to synthetic and fail at record_source.
create function profile.sources_lane(p_owner uuid,p_sources jsonb) returns text language sql stable set search_path='' as $$
 select case when count(distinct f.lane)=1 then min(f.lane) else 'synthetic' end
 from jsonb_array_elements(case when jsonb_typeof(p_sources)='array' then p_sources else '[]' end) x
 left join profile.fixture_source f on f.event_id::text=x->>'event_id' and f.owner_id=p_owner
$$;

create or replace function profile_runtime.attach_evidence(p_contribution_id uuid,p_submission_ref text,p_source jsonb,p_verified_agent_id uuid)
returns jsonb language plpgsql set search_path='' as $$
declare c profile.contribution; e profile.evidence; h bytea; eid uuid;
begin
 lock table foundation.owner_identity in share mode;
 select * into c from profile.contribution where id=p_contribution_id and owner_id=profile.current_owner() for update;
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

-- 6. The 067 gate keeps its synthetic body and hands real lanes to the gate below.
create or replace function profile.require_learning(p_owner uuid,p_claim uuid,p_ids uuid[],p_sensitivity text)
returns void language plpgsql set search_path='' as $$
declare v_lane text;
begin
 select coalesce((select k.lane from profile.claim k where k.id=p_claim),
   (select min(c.lane) from profile.contribution c where c.id=any(p_ids)),'synthetic') into v_lane;
 if v_lane<>'synthetic' then perform profile.require_learning(p_owner,p_claim,p_ids,p_sensitivity,v_lane); return; end if;
 -- Stable lock order: owner pointer, operational binding, policy, controls, 065 writes.
 lock table foundation.owner_identity, profile_runtime.binding, profile.source_policy, profile.owner_control in share mode;
 if profile.current_owner() is distinct from p_owner or p_owner is null
 -- 065 admits only verified synthetic Profile fixture events of this source class.
 -- A caller's sensitivity label can add a restriction, never bypass the source gate.
 or not profile.policy_allowed(p_owner,'synthetic','profile','NATURAL_OBSERVATION','NORMAL','DISCOVERY','ACCESS')
 or not profile.policy_allowed(p_owner,'synthetic','profile','NATURAL_OBSERVATION','NORMAL','DISCOVERY','LEARN')
 or not profile.policy_allowed(p_owner,'synthetic','profile','NATURAL_OBSERVATION',p_sensitivity,'DISCOVERY','ACCESS')
 or not profile.policy_allowed(p_owner,'synthetic','profile','NATURAL_OBSERVATION',p_sensitivity,'DISCOVERY','LEARN')
 or profile.excluded(p_owner,p_claim,p_ids,'DISCOVERY')
 or exists(with recursive ancestry(id) as (
    select unnest(p_ids) union select edge.id from ancestry a join profile.contribution c on c.id=a.id
    cross join lateral (select c.parent_id where c.parent_id is not null union all
      select d.prior_id from profile.contribution_dependency d where d.contribution_id=c.id) edge(id))
    select from ancestry a join profile.contribution c on c.id=a.id where c.owner_id<>p_owner or c.lane<>'synthetic' or
      not profile.policy_allowed(p_owner,c.lane,'profile','NATURAL_OBSERVATION',c.sensitivity,'DISCOVERY','ACCESS') or
      not profile.policy_allowed(p_owner,c.lane,'profile','NATURAL_OBSERVATION',c.sensitivity,'DISCOVERY','LEARN'))
 then raise exception 'Profile unavailable' using errcode='42501'; end if;
end $$;

-- Learning gate for real lanes: every contributing source needs its own ACCESS and LEARN.
create function profile.require_learning(p_owner uuid,p_claim uuid,p_ids uuid[],p_sensitivity text,p_lane text)
returns void language plpgsql set search_path='' as $$
begin
 if p_lane='synthetic' then perform profile.require_learning(p_owner,p_claim,p_ids,p_sensitivity); return; end if;
 lock table foundation.owner_identity, profile_runtime.binding, profile.source_policy, profile.owner_control, profile_runtime.suspension in share mode;
 if profile.current_owner() is distinct from p_owner or p_owner is null or p_lane is null or not profile.lane_open(p_lane)
 or not exists(select from profile_runtime.binding b where b.owner_id=p_owner and b.reconciled)
 or exists(select from profile.claim k where k.id=p_claim and (k.lane<>p_lane or k.owner_id<>p_owner))
 or profile.excluded(p_owner,p_claim,p_ids,'DISCOVERY')
 or exists(with recursive ancestry(id) as (
    select unnest(p_ids) union select edge.id from ancestry a join profile.contribution c on c.id=a.id
    cross join lateral (select c.parent_id where c.parent_id is not null union all
      select d.prior_id from profile.contribution_dependency d where d.contribution_id=c.id) edge(id))
    select from ancestry a join profile.contribution c on c.id=a.id
    left join profile.evidence e on e.contribution_id=c.id
    left join profile.fixture_source f on f.event_id=e.fixture_event_id and f.owner_id=c.owner_id and f.lane=c.lane
    where c.owner_id<>p_owner or c.lane<>p_lane or f.event_id is null
      or not profile.policy_allowed(p_owner,c.lane,f.domain,f.source_class,f.sensitivity,'DISCOVERY','ACCESS')
      or not profile.policy_allowed(p_owner,c.lane,f.domain,f.source_class,f.sensitivity,'DISCOVERY','LEARN')
      or not profile.policy_allowed(p_owner,c.lane,f.domain,f.source_class,c.sensitivity,'DISCOVERY','ACCESS')
      or not profile.policy_allowed(p_owner,c.lane,f.domain,f.source_class,c.sensitivity,'DISCOVERY','LEARN'))
 then raise exception 'Profile unavailable' using errcode='42501'; end if;
end $$;

create or replace function profile.contribute(p_submission_ref text,p_claim_id uuid,p_topic_key text,p_item jsonb,p_sources jsonb,p_dependencies jsonb,p_verified_agent_id uuid)
returns jsonb language plpgsql set search_path='' as $$
declare owner uuid; ids uuid[]; r jsonb; sensitivity text:=coalesce(p_item->>'sensitivity','NORMAL'); v_lane text;
begin
 lock table foundation.owner_identity in share mode;
 owner:=profile.current_owner();
 v_lane:=profile.sources_lane(owner,p_sources);
 select array_agg(id) into ids from (select (p_item->>'parent_id')::uuid as id union all
  select (d->>'prior_id')::uuid from jsonb_array_elements(p_dependencies) d) refs where id is not null;
 perform profile.require_learning(owner,p_claim_id,ids,sensitivity,v_lane);
 r:=profile_runtime.contribute(p_submission_ref,p_claim_id,p_topic_key,p_item,p_sources,p_dependencies,p_verified_agent_id);
 perform profile.require_learning(owner,(r->>'claim_id')::uuid,array[(r->>'contribution_id')::uuid],sensitivity,v_lane);
 return r;
end $$;
create or replace function profile.attach_evidence(p_contribution_id uuid,p_submission_ref text,p_source jsonb,p_verified_agent_id uuid)
returns jsonb language plpgsql set search_path='' as $$
declare c profile.contribution; r jsonb;
begin
 lock table foundation.owner_identity in share mode;
 select * into c from profile.contribution where id=p_contribution_id and owner_id=profile.current_owner();
 perform profile.require_learning(c.owner_id,c.claim_id,array[p_contribution_id],c.sensitivity,coalesce(c.lane,'synthetic'));
 r:=profile_runtime.attach_evidence(p_contribution_id,p_submission_ref,p_source,p_verified_agent_id);
 perform profile.require_learning(c.owner_id,c.claim_id,array[p_contribution_id],c.sensitivity,coalesce(c.lane,'synthetic'));
 return r;
end $$;

-- 7. Retrieval facets by typed contract (the author agent), not by administrative insert.
create function profile.admit_facet(p_contribution_id uuid,p_route_domain text,p_purpose text,p_guidance_kind text,p_guidance text,p_verified_agent_id uuid)
returns jsonb language plpgsql set search_path='' as $$
declare c profile.contribution; f profile.retrieval_facet;
begin
 select * into c from profile.contribution where id=p_contribution_id and agent_id=p_verified_agent_id and owner_id=profile.current_owner();
 if c.id is null then raise exception 'Contribution unavailable' using errcode='42501'; end if;
 perform profile.require_learning(c.owner_id,c.claim_id,array[c.id],c.sensitivity,c.lane);
 insert into profile.retrieval_facet(contribution_id,route_domain,purpose,linked_by,guidance_kind,guidance)
 values(c.id,p_route_domain,p_purpose,p_verified_agent_id,p_guidance_kind,p_guidance) on conflict(contribution_id) do nothing returning * into f;
 if f.contribution_id is null then
  select * into strict f from profile.retrieval_facet where contribution_id=c.id;
  if f.route_domain<>p_route_domain or f.purpose<>p_purpose or f.guidance_kind is distinct from p_guidance_kind or f.guidance is distinct from p_guidance
  then raise exception 'Facet admitted differently' using errcode='23505'; end if;
  return jsonb_build_object('status','DUPLICATE','contribution_id',c.id);
 end if;
 return jsonb_build_object('status','ADMITTED','contribution_id',c.id);
end $$;

-- 8. Retrieval permission uses each source's admitted class and sensitivity, and the lane state.
create or replace function profile.retrieval_permitted(p_id uuid, p_purpose text, p_operation text)
returns boolean language sql stable set search_path='' as $$
 with recursive ancestry(id) as (
   select p_id
   union
   select edge.id from ancestry a join profile.contribution c on c.id=a.id
   cross join lateral (
     select c.parent_id as id where c.parent_id is not null
     union all
     select d.prior_id from profile.contribution_dependency d where d.contribution_id=c.id
   ) edge
 )
 select exists (
   select from profile.contribution root
   where root.id=p_id and root.owner_id=profile.current_owner() and profile.lane_open(root.lane)
     and p_operation in ('RECOGNIZE','ACCESS','USE')
     and not profile.excluded(root.owner_id,root.claim_id,array[root.id],p_purpose)
     and not exists (
       select from ancestry a join profile.contribution c on c.id=a.id
       where c.owner_id<>root.owner_id or c.lane<>root.lane
         or not exists (select from profile.evidence e where e.contribution_id=c.id)
         or exists (
           select from profile.evidence e
           left join profile.fixture_source f on f.event_id=e.fixture_event_id
             and f.owner_id=c.owner_id and f.lane=c.lane
           where e.contribution_id=c.id and (
             f.event_id is null or
             profile.policy_allowed(c.owner_id,c.lane,f.domain,f.source_class,f.sensitivity,p_purpose,p_operation) is not true or
             profile.policy_allowed(c.owner_id,c.lane,f.domain,f.source_class,c.sensitivity,p_purpose,p_operation) is not true
           )
         )
     )
 )
$$;

-- 9. Owner controls follow the claim's lane.
create or replace function profile.excluded(p_owner uuid,p_claim uuid,p_ids uuid[],p_purpose text)
returns boolean language sql stable set search_path='' as $$
 with recursive ancestry(id) as (
   select unnest(p_ids)
   union
   select edge.id from ancestry a join profile.contribution c on c.id=a.id and c.owner_id=p_owner
   cross join lateral (select c.parent_id as id where c.parent_id is not null
       union all select d.prior_id from profile.contribution_dependency d where d.contribution_id=c.id) edge
 )
 select exists(select from profile.owner_control x where x.owner_id=p_owner
   and x.action in ('EXCLUDE_USE','REQUEST_ERASURE') and x.purpose in ('ALL',p_purpose)
   and ((x.claim_id=p_claim and x.contribution_id is null) or exists(
       select from ancestry a join profile.contribution c on c.id=a.id where c.claim_id=x.claim_id
       and (x.contribution_id is null or x.contribution_id=c.id)))
   and not exists(select from profile.owner_control r where r.referenced_exclusion=x.id and r.action='RESTORE_USE'
     and x.action='EXCLUDE_USE' and r.owner_id=x.owner_id and r.claim_id=x.claim_id
     and r.contribution_id is not distinct from x.contribution_id and r.purpose=x.purpose))
$$;

create or replace function profile.record_control(p profile.owner_principal,a jsonb,h bytea)
returns jsonb language plpgsql set search_path='' as $$
declare c profile.owner_control; claim uuid:=(a->>'claim_id')::uuid; item uuid:=(a->>'contribution_id')::uuid; ref uuid:=(a->>'referenced_exclusion')::uuid; v_lane text;
begin
 if a-array['op','submission_ref','claim_id','contribution_id','purpose','action','reason','referenced_exclusion']<>'{}' then raise invalid_parameter_value; end if;
 select * into c from profile.owner_control where principal_id=p.id and submission_ref=a->>'submission_ref';
 if found then
 if c.request_hash<>h then raise unique_violation; end if;
 return jsonb_build_object('id',c.id,'status','DUPLICATE'); end if;
 select k.lane into v_lane from profile.claim k where k.id=claim and k.owner_id=p.owner_id;
 if v_lane is null then raise invalid_parameter_value; end if;
 if a->>'action'='RESTORE_USE' and not exists(select from profile.owner_control x where x.id=ref and x.action='EXCLUDE_USE'
 and x.owner_id=p.owner_id and x.lane=v_lane and x.claim_id=claim and x.contribution_id is not distinct from item and x.purpose=a->>'purpose')
 then raise invalid_parameter_value; end if;
 if a->>'action'='CONFIRM_SELF_DESCRIPTION' and not exists(select from profile.contribution where id=item and claim_id=claim and owner_id=p.owner_id and kind='SELF_DESCRIPTION')
 then raise invalid_parameter_value; end if;
 insert into profile.owner_control(principal_id,owner_id,lane,claim_id,contribution_id,purpose,action,reason,referenced_exclusion,submission_ref,request_hash)
 values(p.id,p.owner_id,v_lane,claim,item,a->>'purpose',a->>'action',a->>'reason',ref,a->>'submission_ref',h) returning * into c;
 return jsonb_build_object('id',c.id,'status','RECORDED');
end $$;

-- 10. Owner policy decisions name their lane (default synthetic) and any source domain.
create or replace function profile.decide_policy(p profile.owner_principal,a jsonb,h bytea)
returns jsonb language plpgsql set search_path='' as $$
declare previous profile.source_policy; v bigint; v_lane text:=coalesce(a->>'lane','synthetic');
begin
 if a-array['op','submission_ref','lane','domain','source_class','sensitivity','purpose','operation','allowed','expected_version']<>'{}'
 or jsonb_typeof(a->'allowed') is distinct from 'boolean' or jsonb_typeof(a->'expected_version') is distinct from 'number'
 or (v_lane<>'synthetic' and not exists(select from foundation.pilot x where 'pilot:'||x.pilot=v_lane))
 then raise invalid_parameter_value; end if;
 select * into previous from profile.source_policy where principal_id=p.id and submission_ref=a->>'submission_ref';
 if found then
 if previous.request_hash<>h then raise unique_violation; end if;
 return jsonb_build_object('id',previous.id,'version',previous.version,'status','DUPLICATE'); end if;
 select coalesce(max(version),0) into v from profile.source_policy where owner_id=p.owner_id and lane=v_lane
 and domain=a->>'domain' and source_class=a->>'source_class' and sensitivity=a->>'sensitivity'
 and purpose=a->>'purpose' and operation=a->>'operation';
 if v is distinct from (a->>'expected_version')::bigint then raise serialization_failure; end if;
 insert into profile.source_policy(principal_id,owner_id,lane,domain,source_class,sensitivity,purpose,operation,version,allowed,submission_ref,request_hash)
 values(p.id,p.owner_id,v_lane,a->>'domain',a->>'source_class',a->>'sensitivity',a->>'purpose',a->>'operation',v+1,(a->>'allowed')::boolean,a->>'submission_ref',h)
 returning * into previous;
 return jsonb_build_object('id',previous.id,'version',previous.version,'status','RECORDED');
end $$;

-- 11. Suspension. Any verified agent may close the real lanes; only the owner reopens them.
create function profile.suspend_lane(p_reason text,p_verified_agent_id uuid) returns jsonb language plpgsql set search_path='' as $$
declare n integer;
begin
 if p_verified_agent_id is null or p_reason is null or length(btrim(p_reason)) not between 1 and 500 then
 raise exception 'Reason required' using errcode='22023'; end if;
 insert into profile_runtime.suspension(lane,reason,suspended_by)
 select 'pilot:'||p.pilot,btrim(p_reason),'agent:'||p_verified_agent_id from foundation.pilot p
 where p.closed_at is null and 'profile'=any(p.domains) on conflict(lane) do nothing;
 get diagnostics n=row_count;
 return jsonb_build_object('status','SUSPENDED','newly_suspended',n);
end $$;

create or replace function public.ariel_os_connector(p_owner_request jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare p profile.owner_principal; a alias for p_owner_request; h bytea; r jsonb; n integer;
begin
 p:=profile.direct_principal();
 if jsonb_typeof(a) is distinct from 'object' or octet_length(a::text)>8192
 or jsonb_typeof(a->'submission_ref') is distinct from 'string'
 or exists(select from jsonb_each(a) f where f.key not in ('allowed','expected_version') and jsonb_typeof(f.value)<>'string')
 then raise invalid_parameter_value; end if;
 lock table profile.source_policy,profile.owner_control in share row exclusive mode;
 h:=sha256(convert_to(a::text,'UTF8'));
 case a->>'op'
 when 'decide_source_policy' then r:=profile.decide_policy(p,a,h);
 when 'submit_owner_control' then r:=profile.record_control(p,a,h);
 when 'suspend_lane' then
  if a-array['op','submission_ref','lane','reason']<>'{}' then raise invalid_parameter_value; end if;
  insert into profile_runtime.suspension(lane,reason,suspended_by) values(a->>'lane',a->>'reason','owner:'||p.id) on conflict(lane) do nothing;
  get diagnostics n=row_count;
  r:=jsonb_build_object('status',case when n=1 then 'SUSPENDED' else 'ALREADY_SUSPENDED' end,'lane',a->>'lane');
 when 'resume_lane' then
  if a-array['op','submission_ref','lane']<>'{}' then raise invalid_parameter_value; end if;
  delete from profile_runtime.suspension where lane=a->>'lane';
  get diagnostics n=row_count;
  r:=jsonb_build_object('status',case when n=1 then 'RESUMED' else 'NOT_SUSPENDED' end,'lane',a->>'lane');
 else raise invalid_parameter_value; end case;
 perform profile.direct_principal();
 return r;
exception when insufficient_privilege then raise exception 'Owner channel unavailable' using errcode='42501';
 when serialization_failure then raise exception 'Version conflict' using errcode='40001';
 when unique_violation then raise exception 'Submission conflict' using errcode='23505';
 when others then raise exception 'Invalid owner request' using errcode='22023';
end $$;

-- 12. Material use records the lane of what was delivered; one lane per receipt.
create or replace function profile.record_material_use(p_submission_ref text,p_query jsonb,p_query_ref uuid,p_selection uuid[],p_impact text,p_verified_agent_id uuid)
returns jsonb language plpgsql set search_path='' as $$
declare d profile_runtime.delivery; receipt profile.material_use; v_lane text;
begin
 perform profile.lock_delivery();
 select x.* into d from profile_runtime.delivery x join profile_runtime.binding b using(owner_id,principal_id,auth_subject)
 where x.id=p_query_ref and b.reconciled and x.owner_id=profile.current_owner() and x.agent_id=p_verified_agent_id and x.query=p_query;
 select case when count(distinct c.lane)=1 then min(c.lane) end into v_lane from profile.contribution c where c.id=any(d.selection);
 if d.id is null or v_lane is null or not profile.lane_open(v_lane) or d.selection is distinct from p_selection or profile.page_version(d.query,d.layer) is distinct from d.version
 then raise exception 'Delivery unavailable' using errcode='42501'; end if;
 insert into profile.material_use(owner_id,lane,agent_id,submission_ref,delivery_id,selection,version,purpose,audience,impact)
 values(d.owner_id,v_lane,d.agent_id,p_submission_ref,d.id,d.selection,d.version,d.query->>'purpose',d.query->>'audience',p_impact)
 on conflict(agent_id,submission_ref) do nothing returning * into receipt;
 if receipt.id is null then
 select * into strict receipt from profile.material_use where agent_id=d.agent_id and submission_ref=p_submission_ref;
 if receipt.delivery_id<>d.id or receipt.impact is distinct from p_impact then raise exception 'Submission conflict' using errcode='23505'; end if;
 end if;
 return jsonb_build_object('receipt',receipt.id);
end $$;

-- 13. Enrollment: administrative only (no grants). It binds an existing, non-anonymous
-- Supabase Auth user to the current owner. Revocation empties the binding.
create function profile_runtime.enroll_owner(p_auth_subject uuid) returns jsonb language plpgsql set search_path='' as $$
declare owner uuid; pid uuid; ok boolean;
begin
 owner:=profile.current_owner();
 if owner is null or p_auth_subject is null then raise exception 'Owner unavailable' using errcode='42501'; end if;
 if to_regclass('auth.users') is not null then
  execute 'select exists(select from auth.users u where u.id=$1 and u.deleted_at is null and not u.is_anonymous)' into ok using p_auth_subject;
  if not ok then raise exception 'Auth user unavailable' using errcode='42501'; end if;
 end if;
 insert into profile.owner_principal(owner_id) values(owner) returning id into pid;
 delete from profile_runtime.binding;
 insert into profile_runtime.binding(singleton,principal_id,owner_id,auth_subject,reconciled) values(true,pid,owner,p_auth_subject,true);
 return jsonb_build_object('status','ENROLLED','principal_id',pid,'owner_id',owner);
end $$;
create function profile_runtime.revoke_owner() returns jsonb language plpgsql set search_path='' as $$
declare n integer;
begin
 delete from profile_runtime.binding; get diagnostics n=row_count;
 return jsonb_build_object('status',case when n=1 then 'REVOKED' else 'NOT_ENROLLED' end);
end $$;

-- 14. Profile joins pilot W6 by the owner's decision of 2026-12-11 (#129).
select foundation.widen_pilot('W6','profile',
 'owner 2026-12-11 CST: primer piloto de Profile con todos los dominios de origen legitimos (issue #129)');

update foundation.domain set purpose='Attributed perspectives about the owner.',
 open_when='A trait, pattern or correction about the owner worth reusing.'
 where domain='profile';
update foundation.capability set purpose='Record perspectives with attributed evidence.',
 contract=contract||jsonb_build_object(
 'scope','Synthetic fixtures, or real sources admitted in an open pilot lane. Owner policy decides each source domain, class and sensitivity.',
 'admission','profile.admit_source(event_id,domain): the server checks that the domain produced the event (or a direct capture declared domains ["profile"]), the open pilot, the enrolled owner and the owner policy; class and sensitivity are derived, never taken from the agent. Personal, Health and Therapy are RESTRICTED. profile.admit_facet(contribution_id,route_domain,purpose,guidance_kind,guidance): author only. profile.suspend_lane(reason): closes every real lane; only the owner reopens.',
 'outputs','Never in outputs for third parties.')
 where area='profile.learning';
update foundation.capability set purpose='Selective retrieval.' where area='profile.retrieval';

revoke all on all functions in schema profile,profile_runtime from public,anon,authenticated,service_role;
revoke all on function public.ariel_os_connector(jsonb) from public,anon,authenticated,service_role;
grant execute on function public.ariel_os_connector(jsonb) to authenticated;

create or replace function foundation.connector_invoke(p_fn text, p_args jsonb, p_agent uuid)
returns jsonb
language plpgsql set search_path='' as $f$
declare
  v_schema text; v_name text; v_oid oid; v_args jsonb; v_k text; v_v jsonb; v_map jsonb;
  v_sql text; v_parts text[] := '{}'; v_res jsonb; v_names text[]; v_types oid[]; v_nreq int;
  v_ret oid; v_retset boolean; v_i int; v_t text; v_expr text; v_arg text; v_ok boolean; r record;
  v_assigned constant text[] := array['foundation.capture_event_internal','foundation.observe_learning','foundation.reserve_learning','foundation.present_learning','foundation.decide_learning','work.reserve_time_group','work.present_time_group','work.decide_time_group','work.review_time_group','foundation.control_learning','profile.contribute','profile.attach_evidence','profile.recognize','profile.link_entity','profile.inspect_source','profile.retrieve','profile.record_material_use','profile.admit_source','profile.admit_facet','profile.suspend_lane'];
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
                 and not (v_names[i]='p_verified_agent_id' and p_fn = any(v_assigned))) then
      continue;
    end if;
    if v_schema='profile' and v_map ? 'p_verified_agent_id' then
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
    if v_k = 'p_verified_agent_id' and p_fn = any(v_assigned) then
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
   where (nm.s<>'profile' or nm.f in ('contribute','attach_evidence','recognize','link_entity','inspect_source','retrieve','record_material_use','admit_source','admit_facet','suspend_lane')) and exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
                 where n.nspname=nm.s and p.proname=nm.f and p.prokind='f'
                   and p.prorettype<>'trigger'::regtype)
$f$;
commit;
