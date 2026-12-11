-- PRF-P3b. Keep the key-based F4 signature and grants intact.
begin;
create function profile.require_learning(p_owner uuid,p_claim uuid,p_ids uuid[],p_sensitivity text)
returns void language plpgsql set search_path='' as $$
begin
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
    select from ancestry a join profile.contribution c on c.id=a.id where c.owner_id<>p_owner or
      not profile.policy_allowed(p_owner,c.lane,'profile','NATURAL_OBSERVATION',c.sensitivity,'DISCOVERY','ACCESS') or
      not profile.policy_allowed(p_owner,c.lane,'profile','NATURAL_OBSERVATION',c.sensitivity,'DISCOVERY','LEARN'))
 then raise exception 'Profile unavailable' using errcode='42501'; end if;
end $$;

alter function profile.contribute(text,uuid,text,jsonb,jsonb,jsonb,uuid) set schema profile_runtime;
alter function profile.attach_evidence(uuid,text,jsonb,uuid) set schema profile_runtime;
create function profile.contribute(p_submission_ref text,p_claim_id uuid,p_topic_key text,p_item jsonb,p_sources jsonb,p_dependencies jsonb,p_verified_agent_id uuid)
returns jsonb language plpgsql set search_path='' as $$
declare owner uuid; ids uuid[]; r jsonb; sensitivity text:=coalesce(p_item->>'sensitivity','NORMAL');
begin
 lock table foundation.owner_identity in share mode;
 owner:=profile.current_owner();
 select array_agg(id) into ids from (select (p_item->>'parent_id')::uuid as id union all
  select (d->>'prior_id')::uuid from jsonb_array_elements(p_dependencies) d) refs where id is not null;
 perform profile.require_learning(owner,p_claim_id,ids,sensitivity);
 r:=profile_runtime.contribute(p_submission_ref,p_claim_id,p_topic_key,p_item,p_sources,p_dependencies,p_verified_agent_id);
 perform profile.require_learning(owner,(r->>'claim_id')::uuid,array[(r->>'contribution_id')::uuid],sensitivity);
 return r;
end $$;
create function profile.attach_evidence(p_contribution_id uuid,p_submission_ref text,p_source jsonb,p_verified_agent_id uuid)
returns jsonb language plpgsql set search_path='' as $$
declare c profile.contribution;
begin
 lock table foundation.owner_identity in share mode;
 select * into c from profile.contribution where id=p_contribution_id and owner_id=profile.current_owner();
 perform profile.require_learning(c.owner_id,c.claim_id,array[p_contribution_id],c.sensitivity);
 return profile_runtime.attach_evidence(p_contribution_id,p_submission_ref,p_source,p_verified_agent_id);
end $$;

-- PostgREST verifies the bearer signature and switches role. Check the live Auth
-- rows as well: a signed, unexpired access token can outlive logout.
create function profile.direct_principal() returns profile.owner_principal language plpgsql set search_path='' as $$
declare j jsonb; p profile.owner_principal; subject uuid; sid uuid; live boolean;
begin
 if current_setting('role',true) is distinct from 'authenticated' then raise insufficient_privilege; end if;
 j:=current_setting('request.jwt.claims',true)::jsonb;
 if j->>'role' is distinct from 'authenticated' or j->>'aud' is distinct from 'authenticated'
 or coalesce((j->>'exp')::bigint,0)<=extract(epoch from clock_timestamp()) or j->>'is_anonymous' is distinct from 'false'
 then raise insufficient_privilege; end if;
 subject:=(j->>'sub')::uuid; sid:=(j->>'session_id')::uuid;
 lock table foundation.owner_identity,profile_runtime.binding in share mode;
 select h.* into strict p from profile_runtime.binding b join profile.owner_principal h on h.id=b.principal_id and h.owner_id=b.owner_id
 where b.auth_subject=subject and b.reconciled and b.owner_id=profile.current_owner();
 execute 'select true from auth.sessions s join auth.users u on u.id=s.user_id
   where s.id=$1 and s.user_id=$2 and u.deleted_at is null and not u.is_anonymous
   and (u.banned_until is null or u.banned_until<=clock_timestamp())
   and (s.not_after is null or s.not_after>clock_timestamp()) for share of s,u' into live using sid,subject;
 if live is distinct from true then raise insufficient_privilege; end if;
 return p;
exception when others then raise exception 'Owner channel unavailable' using errcode='42501';
end $$;

create function profile.decide_policy(p profile.owner_principal,a jsonb,h bytea)
returns jsonb language plpgsql set search_path='' as $$
declare previous profile.source_policy; v bigint;
begin
 if a-array['op','submission_ref','domain','source_class','sensitivity','purpose','operation','allowed','expected_version']<>'{}'
 or jsonb_typeof(a->'allowed') is distinct from 'boolean' or jsonb_typeof(a->'expected_version') is distinct from 'number'
 then raise invalid_parameter_value; end if;
 select * into previous from profile.source_policy where principal_id=p.id and submission_ref=a->>'submission_ref';
 if found then
 if previous.request_hash<>h then raise unique_violation; end if;
 return jsonb_build_object('id',previous.id,'version',previous.version,'status','DUPLICATE'); end if;
 select coalesce(max(version),0) into v from profile.source_policy where owner_id=p.owner_id and lane='synthetic'
 and domain=a->>'domain' and source_class=a->>'source_class' and sensitivity=a->>'sensitivity'
 and purpose=a->>'purpose' and operation=a->>'operation';
 if v is distinct from (a->>'expected_version')::bigint then raise serialization_failure; end if;
 insert into profile.source_policy(principal_id,owner_id,lane,domain,source_class,sensitivity,purpose,operation,version,allowed,submission_ref,request_hash)
 values(p.id,p.owner_id,'synthetic',a->>'domain',a->>'source_class',a->>'sensitivity',a->>'purpose',a->>'operation',v+1,(a->>'allowed')::boolean,a->>'submission_ref',h)
 returning * into previous;
 return jsonb_build_object('id',previous.id,'version',previous.version,'status','RECORDED');
end $$;
create function profile.record_control(p profile.owner_principal,a jsonb,h bytea)
returns jsonb language plpgsql set search_path='' as $$
declare c profile.owner_control; claim uuid:=(a->>'claim_id')::uuid; item uuid:=(a->>'contribution_id')::uuid; ref uuid:=(a->>'referenced_exclusion')::uuid;
begin
 if a-array['op','submission_ref','claim_id','contribution_id','purpose','action','reason','referenced_exclusion']<>'{}' then raise invalid_parameter_value; end if;
 select * into c from profile.owner_control where principal_id=p.id and submission_ref=a->>'submission_ref';
 if found then
 if c.request_hash<>h then raise unique_violation; end if;
 return jsonb_build_object('id',c.id,'status','DUPLICATE'); end if;
 if a->>'action'='RESTORE_USE' and not exists(select from profile.owner_control x where x.id=ref and x.action='EXCLUDE_USE'
 and x.owner_id=p.owner_id and x.lane='synthetic' and x.claim_id=claim and x.contribution_id is not distinct from item and x.purpose=a->>'purpose')
 then raise invalid_parameter_value; end if;
 if a->>'action'='CONFIRM_SELF_DESCRIPTION' and not exists(select from profile.contribution where id=item and claim_id=claim and owner_id=p.owner_id and kind='SELF_DESCRIPTION')
 then raise invalid_parameter_value; end if;
 insert into profile.owner_control(principal_id,owner_id,lane,claim_id,contribution_id,purpose,action,reason,referenced_exclusion,submission_ref,request_hash)
 values(p.id,p.owner_id,'synthetic',claim,item,a->>'purpose',a->>'action',a->>'reason',ref,a->>'submission_ref',h) returning * into c;
 return jsonb_build_object('id',c.id,'status','RECORDED');
end $$;

-- Disjoint named argument from the three-argument service_role signature.
create function public.ariel_os_connector(p_owner_request jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare p profile.owner_principal; a alias for p_owner_request; h bytea; r jsonb;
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
 else raise invalid_parameter_value; end case;
 perform profile.direct_principal();
 return r;
exception when insufficient_privilege then raise exception 'Owner channel unavailable' using errcode='42501';
 when serialization_failure then raise exception 'Version conflict' using errcode='40001';
 when unique_violation then raise exception 'Submission conflict' using errcode='23505';
 when others then raise exception 'Invalid owner request' using errcode='22023';
end $$;
revoke all on all functions in schema profile,profile_runtime from public,anon,authenticated,service_role;
revoke all on function public.ariel_os_connector(jsonb) from public,anon,authenticated,service_role;
grant execute on function public.ariel_os_connector(jsonb) to authenticated;
commit;
