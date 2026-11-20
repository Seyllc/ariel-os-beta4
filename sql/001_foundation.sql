-- Canonical clean-build migration 001 / Ariel OS Beta 4.
-- Synthetic acceptance only until owner authorizes real data.
-- Rebuilt from verified experimental lineage; no production data copied.
-- Ariel OS Beta 4 — F0: Foundation event baseline (NEW implementation)
-- Versioned migration for a fresh PostgreSQL 17 database.
-- Never apply to SSPM OS / Beta 3. All tests use disposable PostgreSQL 17.
-- Do NOT expose this internal capture primitive to API clients.
--
-- Authorized architecture: P-E2E-02 data B, P-E2E-03 persistence B/auth C,
-- P-E2E-04 implementation B (fresh rewrite), B4-D01–D13 as behavior.
--
-- Scope of F0: durable raw event, replay/conflict handling, technical projection
-- with immutable transition journal. No agent authentication/MCP/Work effect yet.

-- Empty PostgreSQL 17 CI compatibility: Supabase supplies these roles in hosted environments.
do $roles$
begin
  if not exists(select 1 from pg_roles where rolname='anon') then create role anon nologin; end if;
  if not exists(select 1 from pg_roles where rolname='authenticated') then create role authenticated nologin; end if;
  if not exists(select 1 from pg_roles where rolname='service_role') then create role service_role nologin bypassrls; end if;
end;
$roles$;

begin;

create schema foundation;
revoke all on schema foundation from public;

create table foundation.event (
    id uuid primary key default gen_random_uuid(),
    source_kind text not null check (length(btrim(source_kind)) between 1 and 80),
    source_ref text not null check (length(btrim(source_ref)) between 1 and 500),
    raw_text text,
    raw_payload jsonb not null default '{}'::jsonb
        check (jsonb_typeof(raw_payload) = 'object'),
    content_sha256 text not null
        check (content_sha256 ~ '^[0-9a-f]{64}$'),
    occurred_at timestamptz,
    recorded_at timestamptz not null default clock_timestamp(),
    -- Internal backend must inject this from an authenticated principal.
    -- This prototype is not an auth boundary and must remain non-exposed.
    verified_agent_id uuid not null,
    constraint event_has_content check (
        nullif(btrim(raw_text), '') is not null
        or raw_payload <> '{}'::jsonb
    ),
    -- Within ONE authenticated agent, the same source identifier with edited
    -- content is a conflict, never a silent second event. A later source
    -- revision needs a new ref. The scope is per agent on purpose: a global
    -- key would let agent B learn (via DUPLICATE or a conflict error) that
    -- agent A registered a reference, and would let B squat A's references.
    -- Cross-agent duplicates of the same real-world source are a semantic
    -- deduplication problem for the Runtime (B4-D08), not for capture.
    constraint event_source_once unique (verified_agent_id, source_kind, source_ref)
);

create table foundation.event_processing (
    event_id uuid primary key references foundation.event(id),
    technical_state text not null default 'QUEUED'
        check (technical_state in ('QUEUED', 'PROCESSING', 'INCIDENT')),
    attempts integer not null default 0 check (attempts >= 0),
    lease_until timestamptz,
    updated_at timestamptz not null default clock_timestamp()
);

create table foundation.event_transition (
    id bigint generated always as identity primary key,
    event_id uuid not null references foundation.event(id),
    previous_state text,
    next_state text not null,
    previous_attempts integer,
    next_attempts integer not null check (next_attempts >= 0),
    observed_at timestamptz not null default clock_timestamp(),
    -- This is ONLY the PostgreSQL executor, not a claimed agent identity.
    database_role name not null default current_user
);

create index event_transition_event_time
    on foundation.event_transition(event_id, observed_at, id);

create function foundation.deny_canonical_mutation()
returns trigger
language plpgsql
set search_path = ''
as $body$
begin
    raise exception 'Canonical event history is append-only: %.%', tg_table_schema, tg_table_name
        using errcode = '55000';
end;
$body$;

create trigger event_immutable
    before update or delete on foundation.event
    for each row execute function foundation.deny_canonical_mutation();

create trigger transition_immutable
    before update or delete on foundation.event_transition
    for each row execute function foundation.deny_canonical_mutation();

-- Row triggers do not fire on TRUNCATE, which would silently wipe the
-- canonical history. Statement triggers also fire for CASCADE and for
-- multi-table TRUNCATE. Residual limit: a superuser/owner can still disable
-- triggers or set session_replication_role = replica; that is outside this
-- prototype's threat model and must be covered by role design and auditing.
create trigger event_no_truncate
    before truncate on foundation.event
    for each statement execute function foundation.deny_canonical_mutation();

create trigger transition_no_truncate
    before truncate on foundation.event_transition
    for each statement execute function foundation.deny_canonical_mutation();

create trigger processing_no_truncate
    before truncate on foundation.event_processing
    for each statement execute function foundation.deny_canonical_mutation();

create function foundation.stamp_processing_update()
returns trigger
language plpgsql
set search_path = ''
as $body$
begin
    if new.event_id is distinct from old.event_id then
        raise exception 'Cannot change event_id of a technical projection'
            using errcode = '55000';
    end if;
    new.updated_at := clock_timestamp();
    return new;
end;
$body$;

create function foundation.log_processing_change()
returns trigger
language plpgsql
set search_path = ''
as $body$
begin
    insert into foundation.event_transition
        (event_id, previous_state, next_state, previous_attempts, next_attempts)
    values
        (new.event_id,
         case when tg_op = 'INSERT' then null else old.technical_state end,
         new.technical_state,
         case when tg_op = 'INSERT' then null else old.attempts end,
         new.attempts);
    return null; -- AFTER trigger return value is ignored
end;
$body$;

create trigger processing_stamp
    before update on foundation.event_processing
    for each row execute function foundation.stamp_processing_update();

create trigger processing_journal
    after insert or update on foundation.event_processing
    for each row execute function foundation.log_processing_change();

create trigger processing_no_delete
    before delete on foundation.event_processing
    for each row execute function foundation.deny_canonical_mutation();

create function foundation.enqueue_new_event()
returns trigger
language plpgsql
set search_path = ''
as $body$
begin
    insert into foundation.event_processing(event_id)
    values (new.id);
    return null; -- AFTER trigger return value is ignored
end;
$body$;

create trigger event_enqueues
    after insert on foundation.event
    for each row execute function foundation.enqueue_new_event();

-- Private internal primitive: SECURITY INVOKER, no grants to API roles.
-- The future authenticated gateway/owner authorization must be implemented
-- and tested BEFORE giving any real caller access. The database does NOT
-- independently authenticate p_verified_agent_id in this F0 prototype.
create function foundation.capture_event_internal(
    p_source_kind text,
    p_source_ref text,
    p_raw_text text,
    p_raw_payload jsonb,
    p_occurred_at timestamptz,
    p_verified_agent_id uuid
)
returns table (event_id uuid, receipt_status text, content_hash text)
language plpgsql
security invoker
set search_path = ''
as $body$
declare
    v_new_id uuid;
    v_existing_id uuid;
    v_existing_hash text;
    v_hash text;
begin
    if p_source_kind is null or length(btrim(p_source_kind)) not between 1 and 80
       or p_source_ref is null or length(btrim(p_source_ref)) not between 1 and 500
       or p_verified_agent_id is null
       or p_raw_payload is null or jsonb_typeof(p_raw_payload) <> 'object'
       or (nullif(btrim(p_raw_text), '') is null and p_raw_payload = '{}'::jsonb)
    then
        raise exception 'Invalid event envelope' using errcode = '22023';
    end if;

    -- Hash the normalized stored JSONB + literal raw text on the server;
    -- never trust a hash supplied by a client.
    v_hash := encode(
        sha256(
            convert_to(
                jsonb_build_object('raw_text', p_raw_text, 'raw_payload', p_raw_payload)::text,
                'UTF8'
            )
        ),
        'hex'
    );

    insert into foundation.event
        (source_kind, source_ref, raw_text, raw_payload, content_sha256,
         occurred_at, verified_agent_id)
    values
        (p_source_kind, p_source_ref, p_raw_text, p_raw_payload, v_hash,
         p_occurred_at, p_verified_agent_id)
    on conflict (verified_agent_id, source_kind, source_ref) do nothing
    returning id into v_new_id;

    if v_new_id is not null then
        return query select v_new_id, 'RECEIVED'::text, v_hash;
        return;
    end if;

    select e.id, e.content_sha256 into v_existing_id, v_existing_hash
    from foundation.event e
    where e.verified_agent_id = p_verified_agent_id
      and e.source_kind = p_source_kind
      and e.source_ref = p_source_ref;

    if v_existing_id is null then
        raise exception 'Concurrent event capture needs retry'
            using errcode = '40001';
    end if;

    if v_existing_hash <> v_hash then
        raise exception 'Source reference already has different content; use a new versioned reference'
            using errcode = '23505';
    end if;

    return query select v_existing_id, 'DUPLICATE'::text, v_existing_hash;
end;
$body$;

-- Defense in depth: private schema, no policies, no public EXECUTE.
alter table foundation.event enable row level security;
alter table foundation.event force row level security;
alter table foundation.event_processing enable row level security;
alter table foundation.event_processing force row level security;
alter table foundation.event_transition enable row level security;
alter table foundation.event_transition force row level security;

revoke all on all tables in schema foundation from public;
revoke all on all sequences in schema foundation from public;
revoke all on all functions in schema foundation from public;

alter default privileges in schema foundation revoke all on tables from public;
alter default privileges in schema foundation revoke all on sequences from public;
alter default privileges in schema foundation revoke execute on functions from public;

commit;
