-- Canonical clean-build migration 006 / Ariel OS Beta 4.
-- Synthetic acceptance only until owner authorizes real data.
-- Rebuilt from verified experimental lineage; no production data copied.
-- Ariel OS Beta 4: F2 pilot, automatic Foundation queue dispatch.
-- SYNTHETIC ONLY: uses an explicit work JSON object supplied at capture.
-- DOES NOT perform general natural-language AI interpretation.
-- Requires deployed F0 and F1 pilot migrations. Existing canonical event
-- history is never updated. Technical status transitions are auto-audited.
-- No pg_cron, external MCP service, API key, real data or network worker.

-- These are TECHNICAL processing states. They are not the domain-level
-- APPLIED/REJECTED/AWAITING_CONFIRMATION semantic receipts.
alter table foundation.event_processing
  drop constraint event_processing_technical_state_check;
alter table foundation.event_processing
  add constraint event_processing_technical_state_check
  check (technical_state in (
    'QUEUED','PROCESSING','INCIDENT',
    'DONE','WAITING_INTERPRETATION','WAITING_IDENTITY'
  ));

-- A small, isolated, idempotent dispatcher. Lock one technical row so
-- concurrent retries cannot materialize two independent claim effects.
create function foundation.process_event(p_event_id uuid)
returns text
language plpgsql security invoker set search_path = ''
as $body$
declare
  v_event foundation.event%rowtype;
  v_state text;
  v_payload jsonb;
  v_site_label text;
  v_unit_label text;
  v_equipment_label text;
  v_site_id uuid;
  v_unit_id uuid;
  v_equipment_id uuid;
  v_claim_id uuid;
  v_receipt text;
  v_result text;
begin
  select * into v_event from foundation.event where id=p_event_id;
  if not found then
    raise exception 'Unknown source event' using errcode='22023';
  end if;

  -- The automatic route is restricted to synthetic pilot events. Real and
  -- sensitive domain events are not classified by this experimental function.
  if v_event.raw_payload @> '{"synthetic":true}'::jsonb is not true then
    return 'NOT_PILOT';
  end if;

  select p.technical_state into v_state
    from foundation.event_processing p
   where p.event_id=p_event_id for update;
  if not found then
    raise exception 'Missing Foundation technical projection' using errcode='23503';
  end if;
  if v_state='DONE' then return 'DONE'; end if;
  if v_state='INCIDENT' then return 'INCIDENT'; end if;

  update foundation.event_processing
     set technical_state='PROCESSING', attempts=attempts+1,
         lease_until=clock_timestamp()+interval '1 minute'
   where event_id=p_event_id;

  begin
    -- Historical F1 events may already have been manually interpreted.
    if exists (select 1 from work.claim
                where source_event_id=p_event_id) then
      v_result := 'DONE';
    else
      v_payload:=v_event.raw_payload->'work';
      if jsonb_typeof(v_payload) is distinct from 'object' then
        v_result := 'WAITING_INTERPRETATION';
      elsif nullif(btrim(v_payload->>'category'),'') is null
         or nullif(btrim(v_payload->>'action'),'') is null
         or nullif(btrim(v_payload->>'summary'),'') is null then
        v_result := 'WAITING_INTERPRETATION';
      else
        v_site_label:=nullif(btrim(v_payload->>'site'),'');
        v_unit_label:=nullif(btrim(v_payload->>'unit'),'');
        v_equipment_label:=nullif(btrim(v_payload->>'equipment'),'');
        if v_site_label is null or v_unit_label is null then
          v_result := 'WAITING_IDENTITY';
        else
          -- NEVER create an identity from an event. Match explicit scope
          -- against previously registered synthetic site/unit/equipment.
          select id into v_site_id from identity.entity
           where kind='site' and parent_id is null
             and normalized_label=lower(v_site_label);

          if v_site_id is not null then
            select id into v_unit_id from identity.entity
             where kind='unit' and parent_id=v_site_id
               and normalized_label=lower(v_unit_label);
          end if;
          if v_unit_id is not null and v_equipment_label is not null then
            select id into v_equipment_id from identity.entity
             where kind='equipment' and parent_id=v_unit_id
               and normalized_label=lower(v_equipment_label);
          end if;

          if v_site_id is null or v_unit_id is null
             or (v_equipment_label is not null and v_equipment_id is null) then
            v_result := 'WAITING_IDENTITY';
          else
            select c.claim_id,c.receipt_status
              into v_claim_id,v_receipt
              from work.interpret(
                p_event_id,v_payload->>'category',v_payload->>'action',
                v_payload->>'summary',v_site_id,v_unit_id,v_equipment_id
              ) c;
            if v_claim_id is null
               or v_receipt not in ('INTERPRETED','DUPLICATE') then
              raise exception 'Pilot interpretation did not return a claim'
                using errcode='P0001';
            end if;
            v_result := 'DONE';
          end if;
        end if;
      end if;
    end if;

    update foundation.event_processing
       set technical_state=v_result, lease_until=null
     where event_id=p_event_id;
    return v_result;
  exception when others then
    raise notice 'F2 synthetic pilot incident for event %: SQLSTATE %: %',
      p_event_id, SQLSTATE, SQLERRM;
    -- A failed interpretation must not roll back the raw event captured by
    -- Foundation. Technical incidents remain visible for investigation.
    update foundation.event_processing
       set technical_state='INCIDENT',lease_until=null
     where event_id=p_event_id;
    return 'INCIDENT';
  end;
end;
$body$;

-- PostgreSQL invokes the F0 enqueue trigger before z_auto_process
-- (AFTER INSERT triggers of the same kind run alphabetically). The event
-- already has its projection when the automatic dispatcher starts.
create function foundation.after_event_insert()
returns trigger
language plpgsql security invoker set search_path = ''
as $body$
begin
  if new.raw_payload @> '{"synthetic":true}'::jsonb then
    perform foundation.process_event(new.id);
  end if;
  return null;
end;
$body$;

create trigger z_auto_process
  after insert on foundation.event
  for each row execute function foundation.after_event_insert();

-- One-shot recovery/reconciliation for synthetic QUEUED records captured
-- before installing F2. Never scans non-synthetic payloads. No scheduler
-- required for fresh events because the insert trigger runs automatically.
create function foundation.process_batch(p_limit integer default 25)
returns table(event_id uuid, technical_result text)
language plpgsql security invoker set search_path = ''
as $body$
declare v_id uuid;
begin
  if p_limit is null or p_limit not between 1 and 100 then
    raise exception 'Batch size must be between 1 and 100'
      using errcode='22023';
  end if;
  for v_id in
    select p.event_id
      from foundation.event_processing p
      join foundation.event e on e.id=p.event_id
     where p.technical_state='QUEUED'
       and e.raw_payload @> '{"synthetic":true}'::jsonb
     order by e.recorded_at,e.id limit p_limit
  loop
    event_id:=v_id;
    technical_result:=foundation.process_event(v_id);
    return next;
  end loop;
end;
$body$;

-- One-time private-pilot ACL closure (the connected plugin currently executes
-- as privileged postgres, not as a cryptographically authenticated agent).
revoke all on function foundation.process_event(uuid) from public,anon,authenticated,service_role;
revoke all on function foundation.after_event_insert() from public,anon,authenticated,service_role;
revoke all on function foundation.process_batch(integer) from public,anon,authenticated,service_role;
