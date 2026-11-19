-- F0 synthetic assertions for fresh PostgreSQL 17.
-- Run ONLY in a disposable database after experiments/f0/foundation.sql.
-- Throws on a failed assertion; no real people, properties, or data.

create role f0_untrusted noinherit nologin;

do $test$
declare
    v_event uuid;
    v_event_retry uuid;
    v_status text;
    v_hash text;
    v_n integer;
    v_at timestamptz;
    v_count integer;
    v_raw text;
    v_failed boolean;
begin
    select event_id, receipt_status, content_hash
    into v_event, v_status, v_hash
    from foundation.capture_event_internal(
        'synthetic-voice',
        'f0:unknown-site:0001',
        'Terminé la reparación del calentador, no recuerdo la unidad',
        '{"hint":"calentador","unit":null,"sample":true}'::jsonb,
        null,
        '00000000-0000-4000-8000-000000000001'::uuid
    );

    if v_event is null or v_status <> 'RECEIVED' or length(v_hash) <> 64 then
        raise exception 'F0 FAIL: durable initial receipt';
    end if;

    select recorded_at, raw_text
    into v_at, v_raw from foundation.event where id = v_event;

    if v_at is null or v_raw <> 'Terminé la reparación del calentador, no recuerdo la unidad' then
        raise exception 'F0 FAIL: source text/time not retained';
    end if;

    -- Context/identity is NOT required for capture.
    if exists(select 1 from information_schema.columns
              where table_schema='foundation' and table_name='event'
                and column_name in ('property_id','unit_id','entity_id')) then
        raise exception 'F0 FAIL: raw event must have no identity FK gate';
    end if;

    select event_id, receipt_status, content_hash
    into v_event_retry, v_status, v_hash
    from foundation.capture_event_internal(
        'synthetic-voice',
        'f0:unknown-site:0001',
        'Terminé la reparación del calentador, no recuerdo la unidad',
        '{"sample":true,"unit":null,"hint":"calentador"}'::jsonb,
        null,
        '00000000-0000-4000-8000-000000000001'::uuid
    );

    if v_event_retry <> v_event or v_status <> 'DUPLICATE' then
        raise exception 'F0 FAIL: exact replay not idempotent';
    end if;

    select count(*) into v_count from foundation.event;
    if v_count <> 1 then
        raise exception 'F0 FAIL: unexpected duplicate event';
    end if;

    select count(*) into v_count from foundation.event_processing
    where event_id=v_event and technical_state='QUEUED' and attempts=0;
    if v_count <> 1 then
        raise exception 'F0 FAIL: enqueuing not atomic with receipt';
    end if;

    select count(*) into v_count from foundation.event_transition
    where event_id=v_event and previous_state is null and next_state='QUEUED';
    if v_count <> 1 then
        raise exception 'F0 FAIL: initial immutable technical transition missing';
    end if;

    -- A changed source payload is a conflict, not a second event.
    begin
        perform foundation.capture_event_internal(
            'synthetic-voice', 'f0:unknown-site:0001',
            'Texto distinto', '{"sample":true}'::jsonb,
            null,'00000000-0000-4000-8000-000000000001'::uuid
        );
        raise exception 'F0 FAIL: edited source accepted';
    exception when unique_violation then
        null;
    end;

    select count(*) into v_count from foundation.event;
    if v_count <> 1 then
        raise exception 'F0 FAIL: source conflict changed rows';
    end if;

    begin
        perform foundation.capture_event_internal(
            'synthetic-voice', '', null, '{}'::jsonb, null,
            '00000000-0000-4000-8000-000000000001'::uuid
        );
        raise exception 'F0 FAIL: invalid source was accepted';
    exception when invalid_parameter_value then
        null;
    end;

    -- Technical projection is mutable but always writes an immutable journal.
    update foundation.event_processing
       set technical_state='PROCESSING', attempts=1,
           lease_until = now() + interval '2 minutes'
     where event_id=v_event;

    update foundation.event_processing
       set technical_state='INCIDENT', lease_until=null
     where event_id=v_event;

    select count(*) into v_count from foundation.event_transition
    where event_id=v_event;
    if v_count <> 3 then
        raise exception 'F0 FAIL: transition log did not capture every state change (%)',v_count;
    end if;

    if not exists(
        select 1 from foundation.event_transition
        where event_id=v_event and previous_state='PROCESSING'
          and next_state='INCIDENT' and previous_attempts=1 and next_attempts=1
    ) then
        raise exception 'F0 FAIL: technical transition lacks historical state';
    end if;

    -- Canonical truth and its journal cannot be modified, even by the table owner.
    begin
        update foundation.event set raw_text='edited' where id=v_event;
        raise exception 'F0 FAIL: canonical event was mutable';
    exception when sqlstate '55000' then null;
    end;
    begin
        delete from foundation.event where id=v_event;
        raise exception 'F0 FAIL: canonical event was deletable';
    exception when sqlstate '55000' then null;
    end;
    begin
        delete from foundation.event_transition where event_id=v_event;
        raise exception 'F0 FAIL: transition journal was deletable';
    exception when sqlstate '55000' then null;
    end;
    begin
        delete from foundation.event_processing where event_id=v_event;
        raise exception 'F0 FAIL: technical state was deletable';
    exception when sqlstate '55000' then null;
    end;

    if has_schema_privilege('f0_untrusted','foundation','USAGE') then
        raise exception 'F0 FAIL: untrusted role has schema access';
    end if;
    if has_table_privilege('f0_untrusted','foundation.event','SELECT') then
        raise exception 'F0 FAIL: untrusted role reads raw events';
    end if;
    if has_function_privilege(
        'f0_untrusted',
        'foundation.capture_event_internal(text,text,text,jsonb,timestamp with time zone,uuid)',
        'EXECUTE'
    ) then
        raise exception 'F0 FAIL: untrusted role can invoke capture';
    end if;

    select count(*) into v_count
    from pg_catalog.pg_class c
    join pg_catalog.pg_namespace n on n.oid=c.relnamespace
    where n.nspname='foundation'
      and c.relname in ('event','event_processing','event_transition')
      and c.relrowsecurity and c.relforcerowsecurity;

    if v_count <> 3 then
        raise exception 'F0 FAIL: RLS and FORCE RLS not enabled on all tables';
    end if;

    raise notice 'F0 PASS: 1 durable raw event, idempotent replay, conflict, immutable canon, 3 audit transitions, denied external role, forced RLS';
end;
$test$;
