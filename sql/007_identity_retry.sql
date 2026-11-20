-- Canonical clean-build migration 007 / Ariel OS Beta 4.
-- Synthetic acceptance only until owner authorizes real data.
-- Rebuilt from verified experimental lineage; no production data copied.
-- Ariel OS Beta 4 — F2 targeted improvement ONLY:
--   (1) retry up to 25 WAITING_IDENTITY events on scoped entity INSERT;
--   (2) persist bounded INCIDENT diagnostics and clear on DONE.
-- Synthetic pilot only. Depends on F0+F1+F2 migrations.
-- Never creates Identity from event contents and never retries
-- WAITING_INTERPRETATION on entity registration.

alter table foundation.event_processing
 add column incident_reason jsonb;

alter table foundation.event_processing
 add constraint incident_reason_shape check (
   incident_reason is null or (
     jsonb_typeof(incident_reason)='object'
     and jsonb_typeof(incident_reason->'sqlstate')='string'
     and (incident_reason->>'sqlstate') ~ '^[A-Z0-9]{5}$'
     and jsonb_typeof(incident_reason->'message')='string'
     and length(incident_reason->>'message')<=500
   )
 );

-- Clear any prior diagnostic on ANY transition to DONE, even if a future
-- tool updates the technical projection directly (without this pilot worker).
create or replace function foundation.stamp_processing_update()
returns trigger
language plpgsql security invoker set search_path = ''
as $body$
begin
  if new.event_id is distinct from old.event_id then
    raise exception 'Cannot change event_id of a technical projection'
        using errcode='55000';
  end if;
  if new.technical_state='DONE' then
    new.incident_reason:=null;
  end if;
  new.updated_at:=clock_timestamp();
  return new;
end;
$body$;

-- Replace the existing processor only to record a durable incident
-- and clear it on successful processing. Matching/idempotence unchanged.

create or replace function foundation.process_event(p_event_id uuid)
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
  v_error_state text;
  v_error_message text;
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
       set technical_state=v_result, lease_until=null,
           incident_reason=null
     where event_id=p_event_id;
    return v_result;
  exception when others then
    -- Store only the PostgreSQL diagnostic, never raw_text or raw_payload.
    -- The exception subtransaction rolls back any partial Work write.
    get stacked diagnostics v_error_state = returned_sqlstate,
                            v_error_message = message_text;
    update foundation.event_processing
       set technical_state='INCIDENT',
           lease_until=null,
           incident_reason=jsonb_build_object(
             'sqlstate',v_error_state,
             'message',left(v_error_message,500)
           )
     where event_id=p_event_id;
    return 'INCIDENT';
  end;
end;
$body$;


-- A failure in automatic processing must not undo a successful raw-event
-- INSERT. Capture remains durable even if the pilot processor throws before
-- reaching its own inner handler (e.g., projection lock/update failure).
create or replace function foundation.after_event_insert()
returns trigger
language plpgsql security invoker set search_path = ''
as $body$
declare
  v_error_state text;
  v_error_message text;
begin
  if new.raw_payload @> '{"synthetic":true}'::jsonb then
    begin
      perform foundation.process_event(new.id);
    exception when others then
      get stacked diagnostics v_error_state=returned_sqlstate,
                              v_error_message=message_text;
      begin
        update foundation.event_processing
           set technical_state='INCIDENT',
               lease_until=null,
               incident_reason=jsonb_build_object(
                 'sqlstate',v_error_state,
                 'message',left(v_error_message,500)
               )
         where event_id=new.id;
      exception when others then
        -- Do not turn a pilot dispatch failure into a lost raw capture.
        null;
      end;
    end;
  end if;
  return null;
end;
$body$;

-- Trigger on the underlying Identity table (covers register AND
-- direct INSERT). Match the newly created entity's actual scoped identity.
-- Never infer/create entities, never select WAITING_INTERPRETATION or DONE,
-- and take no more than 25 previously waiting synthetic events per INSERT.
create function identity.retry_waiting_identity()
returns trigger
language plpgsql security invoker set search_path = ''
as $body$
declare
  v_site_key text;
  v_unit_key text;
  v_event_id uuid;
  v_error_state text;
  v_error_message text;
begin
  begin
    if new.kind='site' then
      v_site_key:=new.normalized_label;
    elsif new.kind='unit' then
      select s.normalized_label into v_site_key
        from identity.entity s
       where s.id=new.parent_id and s.kind='site';
      v_unit_key:=new.normalized_label;
    elsif new.kind='equipment' then
      select s.normalized_label,u.normalized_label
        into v_site_key,v_unit_key
        from identity.entity u
        join identity.entity s on s.id=u.parent_id
       where u.id=new.parent_id and u.kind='unit'
         and s.kind='site';
    end if;

    if v_site_key is null then return new; end if;

    for v_event_id in
      select p.event_id
      from foundation.event_processing p
      join foundation.event e on e.id=p.event_id
      where p.technical_state='WAITING_IDENTITY'
        and e.raw_payload @> '{"synthetic":true}'::jsonb
        and jsonb_typeof(e.raw_payload->'work')='object'
        and lower(btrim(e.raw_payload #>> '{work,site}'))=v_site_key
        and (
          new.kind='site'
          or lower(btrim(e.raw_payload #>> '{work,unit}'))=v_unit_key
        )
        and (
          new.kind<>'equipment'
          or lower(btrim(e.raw_payload #>> '{work,equipment}'))=new.normalized_label
        )
      order by e.recorded_at,p.event_id
      limit 25
      for update of p skip locked
    loop
      begin
        perform foundation.process_event(v_event_id);
      exception when others then
        get stacked diagnostics v_error_state=returned_sqlstate,
                                v_error_message=message_text;
        begin
          update foundation.event_processing
             set technical_state='INCIDENT',
                 lease_until=null,
                 incident_reason=jsonb_build_object(
                   'sqlstate',v_error_state,
                   'message',left(v_error_message,500)
                 )
           where event_id=v_event_id;
        exception when others then
          -- A diagnostic write may fail too. Never abort the new entity.
          null;
        end;
      end;
    end loop;
  exception when others then
    -- Trigger-side SQL errors (including selection/lock errors) must not
    -- roll back a successfully inserted site/unit/equipment.
    null;
  end;
  return new;
end;
$body$;

create trigger retry_waiting_identity
after insert on identity.entity
for each row execute function identity.retry_waiting_identity();

revoke all on function identity.retry_waiting_identity()
  from public,anon,authenticated,service_role;
