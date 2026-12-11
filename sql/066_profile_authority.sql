-- PRF-P3a. Historical principals do not authenticate anyone.
begin;
create table profile.owner_principal (
 id uuid primary key default gen_random_uuid(),
 owner_id uuid not null references identity.entity(id),
 registered_at timestamptz not null default clock_timestamp(),
 unique(id,owner_id)
);

-- Operational state outside B1's enumerated schemas. An empty row set is closed.
create schema profile_runtime;
create table profile_runtime.binding (
 singleton boolean primary key check(singleton),
 principal_id uuid not null,
 owner_id uuid not null,
 auth_subject uuid not null,
 reconciled boolean not null default false,
 foreign key(principal_id,owner_id) references profile.owner_principal(id,owner_id)
);

create table profile.source_policy (
 id uuid primary key default gen_random_uuid(), principal_id uuid not null, owner_id uuid not null,
 lane text not null check(lane='synthetic'),
 domain text not null references foundation.domain(domain) check(domain='profile'),
 source_class text not null check(source_class in ('NATURAL_OBSERVATION','OWNER_DECLARATION','CANONICAL_REFERENCE')),
 sensitivity text not null check(sensitivity in ('NORMAL','RESTRICTED')),
 purpose text not null check(purpose in ('DISCOVERY','CONTEXT','COMMUNICATION','REFLECTION')),
 operation text not null check(operation in ('RECOGNIZE','ACCESS','LEARN','USE')),
 version bigint not null check(version>0), allowed boolean not null,
 submission_ref text not null check(length(submission_ref) between 1 and 120 and btrim(submission_ref)<>''),
 request_hash bytea not null, recorded_at timestamptz not null default clock_timestamp(),
 foreign key(principal_id,owner_id) references profile.owner_principal(id,owner_id),
 unique(principal_id,submission_ref),
 unique(owner_id,lane,domain,source_class,sensitivity,purpose,operation,version)
);
create table profile.owner_control (
 id uuid primary key default gen_random_uuid(), principal_id uuid not null, owner_id uuid not null,
 lane text not null check(lane='synthetic'), claim_id uuid not null, contribution_id uuid,
 purpose text not null check(purpose in ('ALL','DISCOVERY','CONTEXT','COMMUNICATION','REFLECTION')),
 action text not null check(action in ('CORRECT','DISPUTE','CONFIRM_SELF_DESCRIPTION','EXCLUDE_USE','RESTORE_USE','REQUEST_ERASURE')),
 reason text not null check(length(reason) between 1 and 1000 and btrim(reason)<>''),
 referenced_exclusion uuid unique references profile.owner_control(id),
 check((action='RESTORE_USE')=(referenced_exclusion is not null)),
 submission_ref text not null check(length(submission_ref) between 1 and 120 and btrim(submission_ref)<>''),
 request_hash bytea not null, recorded_at timestamptz not null default clock_timestamp(),
 unique(principal_id,submission_ref),
 foreign key(principal_id,owner_id) references profile.owner_principal(id,owner_id),
 foreign key(claim_id,owner_id,lane) references profile.claim(id,owner_id,lane),
 foreign key(contribution_id,claim_id,owner_id,lane) references profile.contribution(id,claim_id,owner_id,lane)
);
create index on profile.owner_control(owner_id,lane,claim_id,contribution_id);
create function profile.policy_allowed(p_owner uuid,p_lane text,p_domain text,p_class text,p_sensitivity text,p_purpose text,p_operation text)
returns boolean language sql stable set search_path='' as $$
 select coalesce((select s.allowed from profile.source_policy s where s.owner_id=p_owner and s.lane=p_lane
 and s.domain=p_domain and s.source_class=p_class and s.sensitivity=p_sensitivity and s.purpose=p_purpose and s.operation=p_operation
 and exists(select from profile_runtime.binding b where b.owner_id=p_owner and b.reconciled)
 order by s.version desc limit 1),false)
$$;

-- Parent refinements and declared dependencies both carry restrictions forward.
create function profile.excluded(p_owner uuid,p_claim uuid,p_ids uuid[],p_purpose text)
returns boolean language sql stable set search_path='' as $$
 with recursive ancestry(id) as (
   select unnest(p_ids)
   union
   select edge.id from ancestry a join profile.contribution c on c.id=a.id and c.owner_id=p_owner
   cross join lateral (select c.parent_id as id where c.parent_id is not null
       union all select d.prior_id from profile.contribution_dependency d where d.contribution_id=c.id) edge
 )
 select exists(select from profile.owner_control x where x.owner_id=p_owner and x.lane='synthetic'
   and x.action in ('EXCLUDE_USE','REQUEST_ERASURE') and x.purpose in ('ALL',p_purpose)
   and ((x.claim_id=p_claim and x.contribution_id is null) or exists(
       select from ancestry a join profile.contribution c on c.id=a.id where c.claim_id=x.claim_id
       and (x.contribution_id is null or x.contribution_id=c.id)))
   and not exists(select from profile.owner_control r where r.referenced_exclusion=x.id and r.action='RESTORE_USE'
     and x.action='EXCLUDE_USE' and r.owner_id=x.owner_id and r.claim_id=x.claim_id
     and r.contribution_id is not distinct from x.contribution_id and r.purpose=x.purpose))
$$;

do $$
declare t regclass;
begin
 foreach t in array array['profile.owner_principal'::regclass,'profile.source_policy'::regclass,'profile.owner_control'::regclass] loop
 execute format('alter table %s enable row level security',t);
 execute format('create trigger immutable before update or delete or truncate on %s for each statement execute function foundation.deny_canonical_mutation()',t);
 end loop;
end $$;
alter table profile_runtime.binding enable row level security;
revoke all on schema profile_runtime from public,anon,authenticated,service_role;
revoke all on profile_runtime.binding,profile.owner_principal,profile.source_policy,profile.owner_control from public,anon,authenticated,service_role;
revoke all on function profile.policy_allowed(uuid,text,text,text,text,text,text),profile.excluded(uuid,uuid,uuid[],text) from public,anon,authenticated,service_role;
commit;
