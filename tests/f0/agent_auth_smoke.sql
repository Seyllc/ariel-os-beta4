-- F0 auth tests. Execute after foundation.sql and agent_authorization.sql.
-- Only synthetic principals and tokens. Not Supabase Auth integration.
-- NEVER use fixture tokens outside disposable test databases.

insert into foundation.agent (id,agent_name) values
 ('00000000-0000-4000-8000-0000000000a1','F0 voice agent'),
 ('00000000-0000-4000-8000-0000000000b1','F0 expired agent'),
 ('00000000-0000-4000-8000-0000000000c1','F0 ungranted agent');

insert into foundation.agent_credential
  (id,agent_id,token_sha256,valid_from,expires_at,owner_decision_id) values
 ('10000000-0000-4000-8000-0000000000a1',
  '00000000-0000-4000-8000-0000000000a1',
  encode(sha256(convert_to(repeat('A',64),'UTF8')),'hex'),
  clock_timestamp()-interval '1 day', clock_timestamp()+interval '1 day',
  '20000000-0000-4000-8000-0000000000a1'),
 ('10000000-0000-4000-8000-0000000000b1',
  '00000000-0000-4000-8000-0000000000b1',
  encode(sha256(convert_to(repeat('B',64),'UTF8')),'hex'),
  clock_timestamp()-interval '2 days', clock_timestamp()-interval '1 day',
  '20000000-0000-4000-8000-0000000000b1'),
 ('10000000-0000-4000-8000-0000000000c1',
  '00000000-0000-4000-8000-0000000000c1',
  encode(sha256(convert_to(repeat('C',64),'UTF8')),'hex'),
  clock_timestamp()-interval '1 day', clock_timestamp()+interval '1 day',
  '20000000-0000-4000-8000-0000000000c1');

insert into foundation.agent_grant
 (id,agent_id,domain,operation,purpose,source_scope,valid_from,expires_at,owner_decision_id)
values
 ('30000000-0000-4000-8000-0000000000a1',
  '00000000-0000-4000-8000-0000000000a1',
  'foundation','event_capture','context_continuity','synthetic-voice',
  clock_timestamp()-interval '1 day',clock_timestamp()+interval '1 day',
  '20000000-0000-4000-8000-0000000000a1'),
 ('30000000-0000-4000-8000-0000000000b1',
  '00000000-0000-4000-8000-0000000000b1',
  'foundation','event_capture','context_continuity','synthetic-voice',
  clock_timestamp()-interval '1 day',clock_timestamp()+interval '1 day',
  '20000000-0000-4000-8000-0000000000b1');

-- A synthetic gateway caller (without table permissions) tests the ONLY
-- authorized entrypoint. If a stored payload forges an actor it must not
-- modify the derived agent identity.
set role f0_gateway;

do $gateway$
declare
  r record;
  first_event uuid;
begin
  select * into r
    from foundation.capture_event_authorized(
      repeat('A',64),'synthetic-voice','auth:event:1',
      'He reparado una llave, no recuerdo dónde',
      '{"claimed_agent_id":"00000000-0000-4000-8000-00000000beef"}'::jsonb,null
    );
  if r.receipt_status <> 'RECEIVED' or r.event_id is null then
    raise exception 'AUTH FAIL: valid scoped token could not capture: %',r.receipt_status;
  end if;
  first_event:=r.event_id;

  select * into r
    from foundation.capture_event_authorized(
      repeat('A',64),'synthetic-voice','auth:event:1',
      'He reparado una llave, no recuerdo dónde',
      '{"claimed_agent_id":"00000000-0000-4000-8000-00000000beef"}'::jsonb,null
    );
  if r.receipt_status <> 'DUPLICATE' or r.event_id <> first_event then
    raise exception 'AUTH FAIL: authorized replay not idempotent';
  end if;

  select * into r from foundation.capture_event_authorized(
    repeat('A',64),'synthetic-photo','auth:event:2',
    'Different source kind', '{"sample":true}'::jsonb,null
  );
  if r.receipt_status <> 'DENIED' or r.event_id is not null or r.content_hash is not null then
    raise exception 'AUTH FAIL: channel/scope escalation';
  end if;

  select * into r from foundation.capture_event_authorized(
    repeat('B',64),'synthetic-voice','auth:event:3',
    'Expired credential', '{"sample":true}'::jsonb,null
  );
  if r.receipt_status <> 'DENIED' or r.event_id is not null then
    raise exception 'AUTH FAIL: expired credential accepted';
  end if;

  select * into r from foundation.capture_event_authorized(
    repeat('C',64),'synthetic-voice','auth:event:4',
    'Agent without grant', '{"sample":true}'::jsonb,null
  );
  if r.receipt_status <> 'DENIED' or r.event_id is not null then
    raise exception 'AUTH FAIL: valid identity without grant accepted';
  end if;

  select * into r from foundation.capture_event_authorized(
    'not-a-real-token','synthetic-voice','auth:event:5',
    'Unknown token', '{"sample":true}'::jsonb,null
  );
  if r.receipt_status <> 'DENIED' or r.event_id is not null then
    raise exception 'AUTH FAIL: invalid token accepted';
  end if;

  -- The gateway must not directly read raw event tables.
  begin
    perform 1 from foundation.event limit 1;
    raise exception 'AUTH FAIL: gateway bypassed table permissions';
  exception when insufficient_privilege then null;
  end;

  -- The gateway must not be able to create its own grants.
  begin
    insert into foundation.agent_grant
      (agent_id,domain,operation,purpose,source_scope,expires_at,owner_decision_id)
    values
      ('00000000-0000-4000-8000-0000000000c1',
       'foundation','event_capture','context_continuity',
       'synthetic-voice',clock_timestamp()+interval '1 day',
       '20000000-0000-4000-8000-0000000000c1');
    raise exception 'AUTH FAIL: gateway self-issued a grant';
  exception when insufficient_privilege then null;
  end;
end;
$gateway$;

reset role;

do $owner_check$
declare n integer;
begin
  if has_function_privilege(
    'f0_gateway','foundation.capture_event_internal(text,text,text,jsonb,timestamp with time zone,uuid)',
    'EXECUTE'
  ) then
    raise exception 'AUTH FAIL: gateway can call unguarded capture primitive';
  end if;
  if has_function_privilege(
    'f0_untrusted','foundation.capture_event_authorized(text,text,text,text,jsonb,timestamp with time zone)',
    'EXECUTE'
  ) then
    raise exception 'AUTH FAIL: untrusted role can call token gate directly';
  end if;

  if not exists(
    select 1 from foundation.event
    where source_kind='synthetic-voice' and source_ref='auth:event:1'
      and verified_agent_id='00000000-0000-4000-8000-0000000000a1'
  ) then
    raise exception 'AUTH FAIL: caller-forged payload overrode actual agent';
  end if;

  select count(*) into n from foundation.access_audit where decision='DENY';
  if n <> 4 then
    raise exception 'AUTH FAIL: expected 4 durable denial audits, got %',n;
  end if;
  select count(*) into n from foundation.access_audit where decision='ALLOW';
  if n <> 2 then
    raise exception 'AUTH FAIL: expected 2 allowed audits, got %',n;
  end if;
  if exists (
    select 1 from foundation.access_audit
    where agent_id='00000000-0000-4000-8000-0000000000b1'
      and decision='ALLOW'
  ) then
    raise exception 'AUTH FAIL: expired agent had allowed audit';
  end if;
end;
$owner_check$;

-- Fresh revocation must affect new calls, without mutating a historical grant.
insert into foundation.grant_revocation
 (grant_id,owner_decision_id) values
 ('30000000-0000-4000-8000-0000000000a1',
  '20000000-0000-4000-8000-0000000000a1');

set role f0_gateway;
do $revoked$
declare r record;
begin
  select * into r from foundation.capture_event_authorized(
    repeat('A',64),'synthetic-voice','auth:event:after-grant-revoke',
    'Must be denied', '{"sample":true}'::jsonb,null
  );
  if r.receipt_status <> 'DENIED' or r.event_id is not null then
    raise exception 'AUTH FAIL: revoked grant still active';
  end if;
end;
$revoked$;
reset role;

-- A new explicit synthetic owner-grant revives precisely that permission.
insert into foundation.agent_grant
 (id,agent_id,domain,operation,purpose,source_scope,valid_from,expires_at,owner_decision_id)
values
 ('30000000-0000-4000-8000-0000000000a2',
  '00000000-0000-4000-8000-0000000000a1',
  'foundation','event_capture','context_continuity','synthetic-voice',
  clock_timestamp()-interval '1 minute',clock_timestamp()+interval '1 day',
  '20000000-0000-4000-8000-0000000000a2');

set role f0_gateway;
do $regrant$
declare r record;
begin
  select * into r from foundation.capture_event_authorized(
    repeat('A',64),'synthetic-voice','auth:event:regranted',
    'New owner-authorized grant', '{"sample":true}'::jsonb,null
  );
  if r.receipt_status <> 'RECEIVED' or r.event_id is null then
    raise exception 'AUTH FAIL: explicit new grant was not honored';
  end if;
end;
$regrant$;
reset role;

insert into foundation.credential_revocation
 (credential_id,owner_decision_id) values
 ('10000000-0000-4000-8000-0000000000a1',
  '20000000-0000-4000-8000-0000000000a3');

set role f0_gateway;
do $cred_revoke$
declare r record;
begin
  select * into r from foundation.capture_event_authorized(
    repeat('A',64),'synthetic-voice','auth:event:after-cred-revoke',
    'Credential revoked', '{"sample":true}'::jsonb,null
  );
  if r.receipt_status <> 'DENIED' then
    raise exception 'AUTH FAIL: revoked credential still active';
  end if;
end;
$cred_revoke$;
reset role;

-- Rotate by inserting a new credential; then revoke the entire agent.
insert into foundation.agent_credential
 (id,agent_id,token_sha256,valid_from,expires_at,owner_decision_id)
values
 ('10000000-0000-4000-8000-0000000000a2',
  '00000000-0000-4000-8000-0000000000a1',
  encode(sha256(convert_to(repeat('D',64),'UTF8')),'hex'),
  clock_timestamp()-interval '1 minute',clock_timestamp()+interval '1 day',
  '20000000-0000-4000-8000-0000000000a4');

insert into foundation.agent_revocation
  (agent_id,owner_decision_id)
values
 ('00000000-0000-4000-8000-0000000000a1',
  '20000000-0000-4000-8000-0000000000a5');

set role f0_gateway;
do $agent_revoke$
declare r record;
begin
  select * into r from foundation.capture_event_authorized(
    repeat('D',64),'synthetic-voice','auth:event:after-agent-revoke',
    'Agent revoked', '{"sample":true}'::jsonb,null
  );
  if r.receipt_status <> 'DENIED' then
    raise exception 'AUTH FAIL: revoked agent still active with new credential';
  end if;
end;
$agent_revoke$;
reset role;

do $final_check$
declare n integer; j integer;
begin
  select count(*) into n from foundation.access_audit;
  if n <> 10 then
    raise exception 'AUTH FAIL: audited calls expected 10, got %',n;
  end if;
  select count(*) into n from foundation.event
    where source_ref like 'auth:event:%';
  if n <> 2 then
    raise exception 'AUTH FAIL: expected 2 authorized events, got %',n;
  end if;
  if exists(select 1 from foundation.agent_credential where length(token_sha256)<>64) then
    raise exception 'AUTH FAIL: stored credential must be hash only';
  end if;
  if exists(select 1 from foundation.access_audit where decision='DENY'
            and agent_id is not null and agent_id='00000000-0000-4000-8000-0000000000b1') then
    raise exception 'AUTH FAIL: expired credential exposed identity in access audit';
  end if;
  begin
    delete from foundation.access_audit;
    raise exception 'AUTH FAIL: immutable audit deletable';
  exception when sqlstate '55000' then null;
  end;
  select count(*) into j
  from pg_catalog.pg_class c
  join pg_catalog.pg_namespace ns on ns.oid=c.relnamespace
  where ns.nspname='foundation'
    and c.relname in ('agent','agent_credential','agent_grant','agent_revocation',
                      'credential_revocation','grant_revocation','access_audit')
    and c.relrowsecurity and c.relforcerowsecurity;
  if j<>7 then raise exception 'AUTH FAIL: all 7 auth tables must force RLS (%).',j; end if;
  raise notice 'F0 AUTH PASS: verified scoped agent, no impersonation, denied 4 invalid pathways, grant/credential/agent revocation, immutable audit, RLS, privilege boundary';
end;
$final_check$;


-- Final whole-schema guard. Run AFTER agent_authorization.sql, unlike the
-- earlier H3 guard, so no new auth function/table can accidentally regain
-- PUBLIC / anon / authenticated / BYPASSRLS service_role privileges.
-- Also proves the seven new canonical tables cannot be TRUNCATEd, including
-- CASCADE; immutable row triggers alone do not cover this operation.
do $post_auth_security$
declare
  v_t text;
  v_role text;
  v_before bigint;
  v_after bigint;
  v_obj record;
  v_gateway_endpoint oid :=
    'foundation.capture_event_authorized(text,text,text,text,jsonb,timestamp with time zone)'::regprocedure::oid;
begin
  foreach v_t in array array[
    'agent','agent_credential','agent_grant','agent_revocation',
    'credential_revocation','grant_revocation','access_audit'
  ] loop
    execute format('select count(*) from foundation.%I',v_t) into v_before;
    if v_before < 1 then
      raise exception 'F0 POST-AUTH FAIL: no synthetic history to protect in %',v_t;
    end if;
    begin
      execute format('truncate foundation.%I cascade',v_t);
      raise exception 'F0 POST-AUTH FAIL: TRUNCATE CASCADE succeeded on %',v_t;
    exception when sqlstate '55000' then
      null; -- canonical mutation guard fired
    end;
    execute format('select count(*) from foundation.%I',v_t) into v_after;
    if v_after <> v_before then
      raise exception 'F0 POST-AUTH FAIL: % history changed (% to %)',v_t,v_before,v_after;
    end if;
  end loop;

  foreach v_role in array array['anon','authenticated','service_role','f0_untrusted'] loop
    if has_schema_privilege(v_role,'foundation','USAGE')
       or has_schema_privilege(v_role,'foundation','CREATE') then
      raise exception 'F0 POST-AUTH FAIL: % has schema access',v_role;
    end if;
  end loop;

  for v_obj in
    select p.oid,p.proname from pg_catalog.pg_proc p
    join pg_catalog.pg_namespace n on n.oid=p.pronamespace
    where n.nspname='foundation'
  loop
    foreach v_role in array array['anon','authenticated','service_role','f0_untrusted'] loop
      if has_function_privilege(v_role,v_obj.oid,'EXECUTE') then
        raise exception 'F0 POST-AUTH FAIL: % can execute foundation.%',v_role,v_obj.proname;
      end if;
    end loop;
    if has_function_privilege('f0_gateway',v_obj.oid,'EXECUTE')
       <> (v_obj.oid = v_gateway_endpoint) then
      raise exception 'F0 POST-AUTH FAIL: gateway EXECUTE grant incorrect for foundation.%',v_obj.proname;
    end if;
  end loop;

  for v_obj in
    select c.oid,c.relname,c.relkind from pg_catalog.pg_class c
    join pg_catalog.pg_namespace n on n.oid=c.relnamespace
    where n.nspname='foundation' and c.relkind in ('r','p','v','m','f','S')
  loop
    foreach v_role in array array['anon','authenticated','service_role','f0_untrusted','f0_gateway'] loop
      if v_obj.relkind='S' then
        if has_sequence_privilege(v_role,v_obj.oid,'USAGE, SELECT, UPDATE') then
          raise exception 'F0 POST-AUTH FAIL: % can access sequence %',v_role,v_obj.relname;
        end if;
      elsif has_table_privilege(v_role,v_obj.oid,
               'SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER') then
        raise exception 'F0 POST-AUTH FAIL: % can access relation %',v_role,v_obj.relname;
      end if;
    end loop;
  end loop;

  raise notice 'F0 POST-AUTH PASS: 7 canonical auth tables reject TRUNCATE CASCADE; effective ACLs restricted after all functions/tables';
end;
$post_auth_security$;
