-- F0 authorization v0.1 — synthetic-only; stack on experiments/f0/foundation.sql
-- This is a NEW implementation; NOT a Supabase migration or deployed endpoint.
-- Do not place client tokens, grants or real data in fixtures.
-- Owner grant issuance below is synthetic SQL fixture only.
-- Production owner flow must verify Supabase Auth/session and owner decision.

begin;

create role f0_gateway nologin noinherit;

create table foundation.agent (
  id uuid primary key default gen_random_uuid(),
  agent_name text not null unique check(length(btrim(agent_name)) between 1 and 100),
  created_at timestamptz not null default clock_timestamp()
);

create table foundation.agent_credential (
  id uuid primary key default gen_random_uuid(),
  agent_id uuid not null references foundation.agent(id),
  token_sha256 text not null unique check(token_sha256 ~ '^[0-9a-f]{64}$'),
  valid_from timestamptz not null default clock_timestamp(),
  expires_at timestamptz not null,
  owner_decision_id uuid not null,
  created_at timestamptz not null default clock_timestamp(),
  constraint credential_valid_range check(expires_at > valid_from)
);

create table foundation.agent_grant (
  id uuid primary key default gen_random_uuid(),
  agent_id uuid not null references foundation.agent(id),
  domain text not null check(length(btrim(domain)) between 1 and 64),
  operation text not null check(length(btrim(operation)) between 1 and 64),
  purpose text not null check(length(btrim(purpose)) between 1 and 64),
  -- Scope is intentionally exact and bound to source_kind for F0 capture.
  source_scope text not null check(length(btrim(source_scope)) between 1 and 80),
  valid_from timestamptz not null default clock_timestamp(),
  expires_at timestamptz not null,
  owner_decision_id uuid not null,
  created_at timestamptz not null default clock_timestamp(),
  constraint grant_valid_range check(expires_at > valid_from)
);

create table foundation.agent_revocation (
  agent_id uuid primary key references foundation.agent(id),
  revoked_at timestamptz not null default clock_timestamp(),
  owner_decision_id uuid not null
);

create table foundation.credential_revocation (
  credential_id uuid primary key references foundation.agent_credential(id),
  revoked_at timestamptz not null default clock_timestamp(),
  owner_decision_id uuid not null
);

create table foundation.grant_revocation (
  grant_id uuid primary key references foundation.agent_grant(id),
  revoked_at timestamptz not null default clock_timestamp(),
  owner_decision_id uuid not null
);

create table foundation.access_audit (
  id bigint generated always as identity primary key,
  -- No token hash, raw payload, email or source_ref in this table.
  agent_id uuid,
  domain text not null,
  operation text not null,
  purpose text not null,
  source_scope text,
  decision text not null check(decision in ('ALLOW','DENY')),
  recorded_at timestamptz not null default clock_timestamp()
);

create index credential_agent_idx on foundation.agent_credential(agent_id);
create index grant_agent_scope_idx
  on foundation.agent_grant(agent_id,domain,operation,purpose,source_scope);
create index audit_decision_time_idx
  on foundation.access_audit(decision,recorded_at,id);

-- Owner decisions are canonical append-only. SQL administrators are trusted
-- only in this synthetic fixture; they are not a substitute for Supabase Auth.
do $block$
declare
  t text;
begin
  foreach t in array array[
    'agent','agent_credential','agent_grant','agent_revocation',
    'credential_revocation','grant_revocation','access_audit'
  ]
  loop
    execute format(
      'create trigger %I before update or delete on foundation.%I
       for each row execute function foundation.deny_canonical_mutation()',
       'immutable_'||t,t
    );
    -- Authentication records, grants, revocations and denial audits are
    -- canonical history. Row-level immutability does NOT protect TRUNCATE.
    -- Install statement triggers for direct and CASCADE TRUNCATE as well.
    execute format(
      'create trigger %I before truncate on foundation.%I
       for each statement execute function foundation.deny_canonical_mutation()',
       'no_truncate_'||t,t
    );
    execute format(
      'alter table foundation.%I enable row level security', t
    );
    execute format(
      'alter table foundation.%I force row level security', t
    );
  end loop;
end;
$block$;

-- SECURITY DEFINER is used narrowly because no agent is allowed direct table
-- access. It MUST NOT be made public: only a technical gateway role receives
-- EXECUTE. No SECURITY DEFINER in public schema. Fully qualified SQL names.
create function foundation.capture_event_authorized(
  p_agent_token text,
  p_source_kind text,
  p_source_ref text,
  p_raw_text text,
  p_raw_payload jsonb,
  p_occurred_at timestamptz
)
returns table(event_id uuid, receipt_status text, content_hash text)
language plpgsql
security definer
set search_path = ''
as $body$
declare
  v_agent_id uuid;
  v_credential_id uuid;
  v_granted boolean;
  v_now timestamptz := clock_timestamp();
  v_token_hash text;
begin
  -- External gateways must bind a verified ingress channel to source_kind.
  -- A caller-provided source_kind alone is not a cryptographic provenance.
  if p_agent_token is not null and length(p_agent_token) between 43 and 512
    and p_source_kind is not null and length(btrim(p_source_kind)) between 1 and 80
  then
    v_token_hash := encode(sha256(convert_to(p_agent_token,'UTF8')),'hex');
    select c.agent_id, c.id
      into v_agent_id, v_credential_id
      from foundation.agent_credential c
      join foundation.agent a on a.id=c.agent_id
      where c.token_sha256=v_token_hash
        and c.valid_from <= v_now and c.expires_at > v_now
        and not exists (
          select 1 from foundation.agent_revocation ar
           where ar.agent_id=c.agent_id and ar.revoked_at <= v_now
        )
        and not exists (
          select 1 from foundation.credential_revocation cr
           where cr.credential_id=c.id and cr.revoked_at <= v_now
        );
  end if;

  if v_agent_id is not null then
    select exists(
      select 1 from foundation.agent_grant g
      where g.agent_id=v_agent_id
        and g.domain='foundation' and g.operation='event_capture'
        and g.purpose='context_continuity'
        and g.source_scope=p_source_kind
        and g.valid_from <= v_now and g.expires_at > v_now
        and not exists (
          select 1 from foundation.grant_revocation gr
          where gr.grant_id=g.id and gr.revoked_at <= v_now
        )
    ) into v_granted;
  end if;

  insert into foundation.access_audit
    (agent_id,domain,operation,purpose,source_scope,decision)
  values
    (v_agent_id,'foundation','event_capture','context_continuity',
     case when p_source_kind is null then null else left(p_source_kind,80) end,
     case when coalesce(v_granted,false) then 'ALLOW' else 'DENY' end);

  if not coalesce(v_granted,false) then
    -- Denied attempts commit an audit row; throwing would roll it back.
    -- All denials are indistinguishable and reveal no agent details.
    return query select null::uuid,'DENIED'::text,null::text;
    return;
  end if;

  -- Actor is DERIVED from credential, never from payload or client role.
  -- The F0 internal ingestion function is SECURITY INVOKER and inherits the
  -- authorized definer's privileges in this narrow wrapper.
  return query
    select i.event_id,i.receipt_status,i.content_hash
    from foundation.capture_event_internal(
      p_source_kind,p_source_ref,p_raw_text,p_raw_payload,p_occurred_at,
      v_agent_id
    ) as i;
end;
$body$;

-- Revoke PUBLIC grants after all objects have been created.
revoke all on all tables in schema foundation from public;
revoke all on all sequences in schema foundation from public;
revoke all on all functions in schema foundation from public;
revoke all on schema foundation from public;

-- Lab gateway has NO LOGIN and cannot read, write, alter grants, or invoke
-- capture_event_internal directly. Connecting through this role at runtime
-- requires a separately validated Supabase-compatible transport (not in F0).
grant usage on schema foundation to f0_gateway;
grant execute on function foundation.capture_event_authorized(
  text,text,text,text,jsonb,timestamptz
) to f0_gateway;

commit;
