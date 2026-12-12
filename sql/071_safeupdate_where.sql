-- SAFE-01. Hosted PostgREST sessions (role authenticator) preload pg-safeupdate, which
-- rejects any DELETE or UPDATE without a WHERE clause, also inside functions and triggers
-- (21000 "DELETE requires a WHERE clause"). retire_deliveries (069) cleared the delivery
-- table with a bare DELETE, so every owner-channel write through the API failed and the
-- connector's generic handler reported it as 22023 "Invalid owner request".
-- Same behaviour, explicit qualifier. Clean PostgreSQL never loads the extension, which is
-- why CI did not see it; tests/p5/safeupdate_guard.sql now checks every function body.
begin;

create or replace function profile_runtime.retire_deliveries() returns trigger language plpgsql set search_path='' as $$
begin
 delete from profile_runtime.delivery where true;
 return null;
end $$;

create or replace function profile_runtime.enroll_owner(p_auth_subject uuid) returns jsonb language plpgsql set search_path='' as $$
declare owner uuid; pid uuid; ok boolean;
begin
 owner:=profile.current_owner();
 if owner is null or p_auth_subject is null then raise exception 'Owner unavailable' using errcode='42501'; end if;
 if to_regclass('auth.users') is not null then
  execute 'select exists(select from auth.users u where u.id=$1 and u.deleted_at is null and not u.is_anonymous)' into ok using p_auth_subject;
  if not ok then raise exception 'Auth user unavailable' using errcode='42501'; end if;
 end if;
 insert into profile.owner_principal(owner_id) values(owner) returning id into pid;
 delete from profile_runtime.binding where true;
 insert into profile_runtime.binding(singleton,principal_id,owner_id,auth_subject,reconciled) values(true,pid,owner,p_auth_subject,true);
 return jsonb_build_object('status','ENROLLED','principal_id',pid,'owner_id',owner);
end $$;

create or replace function profile_runtime.revoke_owner() returns jsonb language plpgsql set search_path='' as $$
declare n integer;
begin
 delete from profile_runtime.binding where true; get diagnostics n=row_count;
 return jsonb_build_object('status',case when n=1 then 'REVOKED' else 'NOT_ENROLLED' end);
end $$;

revoke all on function profile_runtime.retire_deliveries(),profile_runtime.enroll_owner(uuid),profile_runtime.revoke_owner()
 from public,anon,authenticated,service_role;
commit;
