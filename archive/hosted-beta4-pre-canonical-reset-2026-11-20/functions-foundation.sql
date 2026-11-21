-- ARIEL OS BETA 4 PRE-RESET SCHEMA FUNCTION DEFINITIONS (foundation)
-- Snapshot for REFERENCE ONLY, not a runnable migration or source of credentials.
-- Captured before canonical 001-011 reset on 2026-11-20.
-- All old pilot_ functions, including dead paths, preserved verbatim.

-- foundation.capture_event_internal(p_source_kind text, p_source_ref text, p_raw_text text, p_raw_payload jsonb, p_occurred_at timestamp with time zone, p_verified_agent_id uuid)
CREATE OR REPLACE FUNCTION foundation.capture_event_internal(p_source_kind text, p_source_ref text, p_raw_text text, p_raw_payload jsonb, p_occurred_at timestamp with time zone, p_verified_agent_id uuid)
 RETURNS TABLE(event_id uuid, receipt_status text, content_hash text)
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
$function$;

-- foundation.deny_canonical_mutation()
CREATE OR REPLACE FUNCTION foundation.deny_canonical_mutation()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
    raise exception 'Canonical event history is append-only: %.%', tg_table_schema, tg_table_name
        using errcode = '55000';
end;
$function$;

-- foundation.enqueue_new_event()
CREATE OR REPLACE FUNCTION foundation.enqueue_new_event()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
    insert into foundation.event_processing(event_id)
    values (new.id);
    return null; -- AFTER trigger return value is ignored
end;
$function$;

-- foundation.log_processing_change()
CREATE OR REPLACE FUNCTION foundation.log_processing_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
$function$;

-- foundation.pilot_after_event_insert()
CREATE OR REPLACE FUNCTION foundation.pilot_after_event_insert()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  v_error_state text;
  v_error_message text;
begin
  if new.raw_payload @> '{"synthetic":true}'::jsonb then
    begin
      perform foundation.pilot_process_event(new.id);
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
$function$;

-- foundation.pilot_capture_conversation(p_source_ref text, p_raw_text text, p_input_mode text, p_attachment_refs jsonb)
CREATE OR REPLACE FUNCTION foundation.pilot_capture_conversation(p_source_ref text, p_raw_text text, p_input_mode text DEFAULT 'text'::text, p_attachment_refs jsonb DEFAULT '[]'::jsonb)
 RETURNS TABLE(event_id uuid, receipt_status text, attachment_count integer)
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  v_result record;
begin
 if p_source_ref is null or p_source_ref !~ '^sim-[a-z0-9][a-z0-9_-]{4,119}$'
    or p_input_mode is null or p_input_mode not in ('text','voice_transcript')
    or p_raw_text is null or length(btrim(p_raw_text)) not between 1 and 8000
    or p_attachment_refs is null
    or jsonb_typeof(p_attachment_refs) is distinct from 'array'
    or jsonb_array_length(p_attachment_refs)>10
 then
  raise exception 'Synthetic conversation envelope invalid or not explicitly scoped'
    using errcode='22023';
 end if;
 if exists(
   select 1 from jsonb_array_elements(p_attachment_refs) a(item)
   where jsonb_typeof(a.item) is distinct from 'object'
      or a.item->>'kind' is distinct from 'image_ref'
      or (a.item->>'ref') is null
      or (a.item->>'ref') !~ '^synthetic://[a-zA-Z0-9/_-]{1,140}$'
      or (select count(*) from jsonb_object_keys(a.item))<>2
 ) then
  raise exception 'Only opaque synthetic image references are accepted; no photo bytes or external URLs'
    using errcode='22023';
 end if;

 -- Existing F0 requires a UUID in its legacy verified_agent_id column.
 -- This constant identifies the *test transport namespace*, NOT a verified
 -- individual provider. No provider attribution is required or implied.
 select e.event_id,e.receipt_status into v_result
 from foundation.capture_event_internal(
   'beta4-synthetic-conversation',
   p_source_ref,
   p_raw_text,
   jsonb_build_object(
     'synthetic',true,
     'capture_contract','pilot_conversation_v1',
     'input_mode',p_input_mode,
     'attachment_refs',p_attachment_refs,
     'verified_human_or_agent',false
   ),
   null,
   '00000000-0000-4000-8000-00000000f901'::uuid
 ) e;
 return query select v_result.event_id,v_result.receipt_status,
   jsonb_array_length(p_attachment_refs);
end;
$function$;

-- foundation.pilot_interpretation_history(p_event_id uuid)
CREATE OR REPLACE FUNCTION foundation.pilot_interpretation_history(p_event_id uuid)
 RETURNS TABLE(interpretation_id uuid, source_event_id uuid, version integer, submission_ref text, reported_agent text, server_role_observed text, agent_identity_verified boolean, interpretation jsonb, recorded_at timestamp with time zone)
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select i.id,i.event_id,i.revision,i.submission_ref,
         i.reported_agent,i.server_role_observed,
         i.agent_identity_verified,i.interpretation,i.recorded_at
    from foundation.pilot_interpretation i
   where i.event_id=p_event_id
   order by i.revision,i.id;
$function$;

-- foundation.pilot_on_interpretation_insert()
CREATE OR REPLACE FUNCTION foundation.pilot_on_interpretation_insert()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v_sqlstate text; v_message text;
begin
 if exists (
    select 1 from foundation.event_processing p
     where p.event_id=new.event_id
       and p.technical_state in ('WAITING_INTERPRETATION','WAITING_IDENTITY')
 ) then
   begin
     perform foundation.pilot_process_event(new.event_id);
   exception when others then
     get stacked diagnostics v_sqlstate=returned_sqlstate,
                             v_message=message_text;
     begin
       update foundation.event_processing
        set technical_state='INCIDENT',lease_until=null,
            incident_reason=jsonb_build_object(
               'sqlstate',v_sqlstate,'message',left(v_message,500)
            )
        where event_id=new.event_id;
     exception when others then
       -- Never roll back a new interpretation due to its pilot consumer.
       null;
     end;
   end;
 end if;
 return null;
end;
$function$;

-- foundation.pilot_process_batch(p_limit integer)
CREATE OR REPLACE FUNCTION foundation.pilot_process_batch(p_limit integer DEFAULT 25)
 RETURNS TABLE(event_id uuid, technical_result text)
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
    technical_result:=foundation.pilot_process_event(v_id);
    return next;
  end loop;
end;
$function$;

-- foundation.pilot_process_event(p_event_id uuid)
CREATE OR REPLACE FUNCTION foundation.pilot_process_event(p_event_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
  v_interpretation_id uuid;
  v_interpretation jsonb;
  v_facts jsonb;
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
    if exists (select 1 from work.pilot_claim
                where source_event_id=p_event_id) then
      v_result := 'DONE';
    else
      v_payload:=v_event.raw_payload->'pilot_work';
      if jsonb_typeof(v_payload) is distinct from 'object' then
        -- For text-only captures, a separate append-only agent
        -- interpretation is the source of Work's structured fields.
        -- Only the latest revision is considered while still pending.
        select i.id,i.interpretation
          into v_interpretation_id,v_interpretation
          from foundation.pilot_interpretation i
         where i.event_id=p_event_id
         order by i.revision desc
         limit 1;
        if v_interpretation_id is not null
           and v_interpretation->>'domain'='work'
           and jsonb_typeof(v_interpretation->'facts')='object' then
          v_facts:=v_interpretation->'facts';
          v_payload:=jsonb_build_object(
            'category',coalesce(
               nullif(btrim(v_facts->>'category'),''),
               'uncategorized'
            ),
            'action',v_facts->>'action',
            'summary',v_interpretation->>'summary',
            'site',v_facts->>'site',
            'unit',v_facts->>'unit',
            'equipment',v_facts->>'equipment'
          );
        end if;
      end if;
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
          -- An incomplete *versioned interpretation* requires another
          -- interpretation revision; entity registration cannot fix
          -- missing labels in an immutable interpretation.
          v_result := case when v_interpretation_id is not null
                            then 'WAITING_INTERPRETATION'
                            else 'WAITING_IDENTITY' end;
        else
          -- NEVER create an identity from an event. Match explicit scope
          -- against previously registered synthetic site/unit/equipment.
          select id into v_site_id from identity.pilot_entity
           where kind='site' and parent_id is null
             and normalized_label=lower(v_site_label);

          if v_site_id is not null then
            select id into v_unit_id from identity.pilot_entity
             where kind='unit' and parent_id=v_site_id
               and normalized_label=lower(v_unit_label);
          end if;
          if v_unit_id is not null and v_equipment_label is not null then
            select id into v_equipment_id from identity.pilot_entity
             where kind='equipment' and parent_id=v_unit_id
               and normalized_label=lower(v_equipment_label);
          end if;

          if v_site_id is null or v_unit_id is null
             or (v_equipment_label is not null and v_equipment_id is null) then
            v_result := 'WAITING_IDENTITY';
          else
            if v_interpretation_id is not null then
              select c.claim_id,c.receipt_status
                into v_claim_id,v_receipt
                from work.pilot_apply_versioned(
                  p_event_id,v_interpretation_id,v_site_id,
                  v_unit_id,v_equipment_id
                ) c;
            else
              select c.claim_id,c.receipt_status
                into v_claim_id,v_receipt
                from work.pilot_interpret(
                  p_event_id,v_payload->>'category',v_payload->>'action',
                  v_payload->>'summary',v_site_id,v_unit_id,v_equipment_id
                ) c;
            end if;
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
$function$;

-- foundation.pilot_reconcile_versioned(p_limit integer)
CREATE OR REPLACE FUNCTION foundation.pilot_reconcile_versioned(p_limit integer DEFAULT 25)
 RETURNS TABLE(event_id uuid, technical_result text)
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v_id uuid;
begin
 if p_limit is null or p_limit not between 1 and 25 then
  raise exception 'Limit must be 1..25' using errcode='22023';
 end if;
 for v_id in
   select p.event_id from foundation.event_processing p
   join foundation.event e on e.id=p.event_id
   where p.technical_state in ('WAITING_INTERPRETATION','WAITING_IDENTITY')
     and e.raw_payload @> '{"synthetic":true}'::jsonb
     and exists(select 1 from foundation.pilot_interpretation i
                where i.event_id=p.event_id)
   order by e.recorded_at,p.event_id
   limit p_limit
 loop
   event_id:=v_id;
   technical_result:=foundation.pilot_process_event(v_id);
   return next;
 end loop;
end;
$function$;

-- foundation.pilot_submit_interpretation(p_event_id uuid, p_submission_ref text, p_reported_agent text, p_interpretation jsonb)
CREATE OR REPLACE FUNCTION foundation.pilot_submit_interpretation(p_event_id uuid, p_submission_ref text, p_reported_agent text, p_interpretation jsonb)
 RETURNS TABLE(interpretation_id uuid, version integer, receipt_status text, actor_verification text)
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  v_locked_event uuid;
  v_previous foundation.pilot_interpretation%rowtype;
  v_version integer;
  v_interpretation_id uuid;
begin
  if p_event_id is null
    or p_submission_ref is null
    or length(btrim(p_submission_ref)) not between 1 and 128
    or p_reported_agent is null
    or length(btrim(p_reported_agent)) not between 1 and 80
    or p_interpretation is null
    or jsonb_typeof(p_interpretation) is distinct from 'object'
    or octet_length(p_interpretation::text)>8192
    or jsonb_typeof(p_interpretation->'domain') is distinct from 'string'
    or coalesce(length(btrim(p_interpretation->>'domain')),0) not between 1 and 80
    or jsonb_typeof(p_interpretation->'summary') is distinct from 'string'
    or coalesce(length(btrim(p_interpretation->>'summary')),0) not between 1 and 1000 then
    raise exception 'Invalid synthetic interpretation envelope' using errcode='22023';
  end if;

  -- Serialize submissions for a given source event, including concurrent
  -- submissions by different agents. Does NOT update the immutable event.
  select e.id into v_locked_event
    from foundation.event e
   where e.id=p_event_id
     and e.raw_payload @> '{"synthetic":true}'::jsonb
   for update;
  if v_locked_event is null then
    raise exception 'Source event absent or not synthetic' using errcode='22023';
  end if;

  select * into v_previous
    from foundation.pilot_interpretation i
   where i.event_id=p_event_id
     and i.submission_ref=btrim(p_submission_ref);

  if found then
    if v_previous.reported_agent <> btrim(p_reported_agent)
       or v_previous.interpretation is distinct from p_interpretation then
      raise exception 'Conflicting interpretation submission_ref'
        using errcode='23505';
    end if;
    return query select v_previous.id,v_previous.revision,
                        'DUPLICATE'::text,'UNVERIFIED'::text;
    return;
  end if;

  select coalesce(max(i.revision),0)+1 into v_version
    from foundation.pilot_interpretation i where i.event_id=p_event_id;

  insert into foundation.pilot_interpretation(
      event_id,revision,submission_ref,reported_agent,
      interpretation,server_role_observed,agent_identity_verified
  ) values (
      p_event_id,v_version,btrim(p_submission_ref),btrim(p_reported_agent),
      p_interpretation,current_user,false
  ) returning id into v_interpretation_id;

  return query select v_interpretation_id,v_version,
                      'RECORDED'::text,'UNVERIFIED'::text;
end;
$function$;

-- foundation.stamp_processing_update()
CREATE OR REPLACE FUNCTION foundation.stamp_processing_update()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
$function$;
