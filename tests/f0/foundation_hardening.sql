-- F0 hardening assertions for fresh PostgreSQL 17.
-- Run ONLY in a disposable database, after experiments/f0/foundation.sql and
-- tests/f0/foundation_smoke.sql. Synthetic data only. Throws on any failure.
--
-- Covers three review findings of 2026-11-19:
--   H1 TRUNCATE must not wipe canonical history or its journal.
--   H2 A source reference is scoped per agent: no cross-agent existence oracle.
--   H3 Supabase-like roles (anon, authenticated, service_role BYPASSRLS) are
--      denied on every object in schema foundation, including PUBLIC defaults;
--      and a BYPASSRLS role reads as soon as it is granted, proving that GRANTs,
--      not RLS, are the barrier against it.

do $roles$
begin
    if not exists (select 1 from pg_roles where rolname = 'anon') then
        create role anon nologin;
    end if;
    if not exists (select 1 from pg_roles where rolname = 'authenticated') then
        create role authenticated nologin;
    end if;
    if not exists (select 1 from pg_roles where rolname = 'service_role') then
        create role service_role nologin bypassrls;
    end if;
end;
$roles$;

do $h1$
declare
    v_tables text[] := array['event', 'event_processing', 'event_transition'];
    v_t text;
    v_before bigint;
    v_after bigint;
begin
    -- Make sure there is history to protect even if run in isolation.
    perform foundation.capture_event_internal(
        'synthetic-voice', 'h1:seed', 'semilla H1', '{}'::jsonb, null,
        '00000000-0000-4000-8000-0000000000f1'::uuid);

    select (select count(*) from foundation.event)
         + (select count(*) from foundation.event_processing)
         + (select count(*) from foundation.event_transition)
    into v_before;

    if v_before < 3 then
        raise exception 'H1 FAIL: no history to protect (%)', v_before;
    end if;

    foreach v_t in array v_tables loop
        begin
            execute format('truncate foundation.%I', v_t);
            raise exception 'H1 FAIL: TRUNCATE foundation.% succeeded', v_t;
        exception
            -- 55000: our statement trigger. 0A000: PostgreSQL itself refuses to
            -- truncate a table referenced by a foreign key (event, event_processing).
            when sqlstate '55000' or sqlstate '0A000' then
                null;
        end;
        begin
            execute format('truncate foundation.%I cascade', v_t);
            raise exception 'H1 FAIL: TRUNCATE foundation.% CASCADE succeeded', v_t;
        exception when sqlstate '55000' then
            null;
        end;
    end loop;

    begin
        truncate foundation.event, foundation.event_processing, foundation.event_transition;
        raise exception 'H1 FAIL: multi-table TRUNCATE succeeded';
    exception when sqlstate '55000' then
        null;
    end;

    select (select count(*) from foundation.event)
         + (select count(*) from foundation.event_processing)
         + (select count(*) from foundation.event_transition)
    into v_after;

    if v_after <> v_before then
        raise exception 'H1 FAIL: rows changed by blocked TRUNCATE (% -> %)', v_before, v_after;
    end if;
end;
$h1$;

do $h2$
declare
    agent_a constant uuid := '00000000-0000-4000-8000-0000000000a1';
    agent_b constant uuid := '00000000-0000-4000-8000-0000000000b1';
    a1 uuid; a1_retry uuid; b1 uuid; a2 uuid; b2 uuid;
    st text;
    n integer;
begin
    -- A registers two references.
    select event_id, receipt_status into a1, st
    from foundation.capture_event_internal(
        'synthetic-voice', 'h2:ref-1', 'texto de A', '{}'::jsonb, null, agent_a);
    if st <> 'RECEIVED' then raise exception 'H2 FAIL: A first receipt (%)', st; end if;

    select event_id into a2
    from foundation.capture_event_internal(
        'synthetic-voice', 'h2:ref-2', 'otro texto de A', '{}'::jsonb, null, agent_a);

    -- B uses the same reference with the SAME content as A: it must get its own
    -- event and must not learn A's event id or that A used the reference.
    select event_id, receipt_status into b1, st
    from foundation.capture_event_internal(
        'synthetic-voice', 'h2:ref-1', 'texto de A', '{}'::jsonb, null, agent_b);
    if st <> 'RECEIVED' then
        raise exception 'H2 FAIL: B learned existence of A reference (%)', st;
    end if;
    if b1 = a1 then
        raise exception 'H2 FAIL: B received A''s event id';
    end if;

    -- B uses A's reference with DIFFERENT content: no conflict error may leak.
    begin
        select event_id, receipt_status into b2, st
        from foundation.capture_event_internal(
            'synthetic-voice', 'h2:ref-2', 'contenido distinto de B', '{}'::jsonb, null, agent_b);
    exception when unique_violation then
        raise exception 'H2 FAIL: conflict error leaked A reference to B';
    end;
    if st <> 'RECEIVED' or b2 = a2 then
        raise exception 'H2 FAIL: B was not isolated on ref-2 (%)', st;
    end if;

    -- Per-agent semantics are unchanged for the same agent.
    select event_id, receipt_status into a1_retry, st
    from foundation.capture_event_internal(
        'synthetic-voice', 'h2:ref-1', 'texto de A', '{}'::jsonb, null, agent_a);
    if a1_retry <> a1 or st <> 'DUPLICATE' then
        raise exception 'H2 FAIL: A exact replay is no longer idempotent';
    end if;

    begin
        perform foundation.capture_event_internal(
            'synthetic-voice', 'h2:ref-1', 'texto editado', '{}'::jsonb, null, agent_a);
        raise exception 'H2 FAIL: A edited source accepted';
    exception when unique_violation then
        null;
    end;

    select count(*) into n from foundation.event where source_ref in ('h2:ref-1', 'h2:ref-2');
    if n <> 4 then
        raise exception 'H2 FAIL: expected 4 events (2 per agent), found %', n;
    end if;
end;
$h2$;

do $h3$
declare
    v_role text;
    v_obj record;
begin
    foreach v_role in array array['anon', 'authenticated', 'service_role'] loop
        if has_schema_privilege(v_role, 'foundation', 'USAGE')
           or has_schema_privilege(v_role, 'foundation', 'CREATE') then
            raise exception 'H3 FAIL: % has schema privileges on foundation', v_role;
        end if;

        -- Every relation and sequence, including any added in the future.
        for v_obj in
            select c.oid, c.relname, c.relkind
            from pg_class c
            join pg_namespace n on n.oid = c.relnamespace
            where n.nspname = 'foundation'
              and c.relkind in ('r', 'p', 'v', 'm', 'f', 'S')
        loop
            if v_obj.relkind = 'S' then
                if has_sequence_privilege(v_role, v_obj.oid, 'USAGE')
                   or has_sequence_privilege(v_role, v_obj.oid, 'SELECT')
                   or has_sequence_privilege(v_role, v_obj.oid, 'UPDATE') then
                    raise exception 'H3 FAIL: % has sequence privileges on foundation.%',
                        v_role, v_obj.relname;
                end if;
            elsif has_table_privilege(v_role, v_obj.oid,
                    'SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER') then
                raise exception 'H3 FAIL: % has table privileges on foundation.%',
                    v_role, v_obj.relname;
            end if;
        end loop;

        -- Every function, including any added in the future (PUBLIC default
        -- EXECUTE would show up here, because roles inherit PUBLIC).
        for v_obj in
            select p.oid, p.proname
            from pg_proc p
            join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'foundation'
        loop
            if has_function_privilege(v_role, v_obj.oid, 'EXECUTE') then
                raise exception 'H3 FAIL: % can EXECUTE foundation.%', v_role, v_obj.proname;
            end if;
        end loop;
    end loop;

    -- No ACL entry may name PUBLIC (grantee 0) on anything in the schema.
    if exists (
        select 1
        from pg_namespace n, lateral aclexplode(n.nspacl) a
        where n.nspname = 'foundation' and a.grantee = 0
    ) or exists (
        select 1
        from pg_class c
        join pg_namespace n on n.oid = c.relnamespace,
        lateral aclexplode(c.relacl) a
        where n.nspname = 'foundation' and a.grantee = 0
    ) or exists (
        select 1
        from pg_proc p
        join pg_namespace n on n.oid = p.pronamespace,
        lateral aclexplode(p.proacl) a
        where n.nspname = 'foundation' and a.grantee = 0
    ) then
        raise exception 'H3 FAIL: an ACL entry grants privileges to PUBLIC';
    end if;

    -- Documented limit, asserted on purpose: a BYPASSRLS role (Supabase
    -- service_role) ignores FORCE RLS the moment it is granted access. The
    -- barrier against it is the absence of GRANTs, never RLS.
    grant usage on schema foundation to service_role;
    grant select on foundation.event to service_role;
    set local role service_role;
    perform 1 from foundation.event limit 1;
    if not found then
        reset role;
        raise exception 'H3 FAIL: expected BYPASSRLS role to read once granted';
    end if;
    reset role;
    revoke select on foundation.event from service_role;
    revoke usage on schema foundation from service_role;

    if has_table_privilege('service_role', 'foundation.event', 'SELECT')
       or has_schema_privilege('service_role', 'foundation', 'USAGE') then
        raise exception 'H3 FAIL: test grants were not revoked';
    end if;
end;
$h3$;

do $done$
begin
    raise notice 'F0 HARDENING PASS: TRUNCATE blocked on 3 tables (plain, CASCADE, multi-table), per-agent source scope without cross-agent oracle, anon/authenticated/service_role denied incl. PUBLIC ACLs, BYPASSRLS needs GRANTs';
end;
$done$;

