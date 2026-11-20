-- Ariel OS Beta 4 — F3 bridge: versioned interpretation -> Work pilot.
-- F0 event/raw payload stay immutable; processing state is a separate
-- technical projection. Only explicit synthetic events and pre-registered
-- identity.pilot_entity rows are eligible. No agent-auth claim is made.
-- Requires F0/F1/F2/F2R/F3 provider-neutral migrations.

-- Attach the EXACT interpretation version that caused a Work pilot effect.
-- Existing F1/F2 Work claims remain valid with null source_interpretation_id.
alter table foundation.pilot_interpretation
 add constraint pilot_interpretation_event_id_pair unique(event_id,id);

alter table work.pilot_claim
 add column source_interpretation_id uuid;

alter table work.pilot_claim
 add constraint pilot_claim_interpretation_fk
 foreign key (source_event_id,source_interpretation_id)
 references foundation.pilot_interpretation(event_id,id);

-- The Work pilot stores ONE immutable effect per Foundation event.
-- Subsequent interpretation revisions remain evidence and cannot silently
-- rewrite that effect. Corrective effects require a separate future feature.
create function work.pilot_apply_versioned(
    p_event_id uuid,
    p_interpretation_id uuid,
    p_site_id uuid,
    p_unit_id uuid,
    p_equipment_id uuid default null
) returns table(claim_id uuid, receipt_status text)
language plpgsql security invoker set search_path=''
as $body$
declare
 v_interp foundation.pilot_interpretation%rowtype;
 v_facts jsonb;
 v_category text;
 v_action text;
 v_summary text;
 v_site_kind text;
 v_unit_kind text;
 v_equipment_kind text;
 v_id uuid;
 v_existing work.pilot_claim%rowtype;
begin
 select * into v_interp from foundation.pilot_interpretation i
  where i.id=p_interpretation_id and i.event_id=p_event_id;
 if not found or v_interp.interpretation->>'domain'<>'work' then
  raise exception 'Work pilot requires a matching versioned work interpretation'
     using errcode='22023';
 end if;
 if not exists(select 1 from foundation.event e
   where e.id=p_event_id and e.raw_payload @> '{"synthetic":true}'::jsonb) then
  raise exception 'Versioned Work pilot requires a synthetic Foundation event'
     using errcode='22023';
 end if;
 v_facts:=v_interp.interpretation->'facts';
 v_category:=coalesce(nullif(btrim(v_facts->>'category'),''),'uncategorized');
 v_action:=v_facts->>'action';
 v_summary:=v_interp.interpretation->>'summary';

 if v_action is null or length(btrim(v_action)) not between 1 and 80
    or v_summary is null or length(btrim(v_summary)) not between 1 and 500
    or length(v_category) not between 1 and 80 then
  raise exception 'Invalid versioned Work pilot fields'
    using errcode='22023';
 end if;
 if p_site_id is null or p_unit_id is null then
  raise exception 'Versioned Work pilot requires explicit registered site and unit'
    using errcode='22023';
 end if;
 select kind into v_site_kind from identity.pilot_entity where id=p_site_id;
 select kind into v_unit_kind from identity.pilot_entity
  where id=p_unit_id and parent_id=p_site_id;
 if v_site_kind is distinct from 'site'
    or v_unit_kind is distinct from 'unit' then
  raise exception 'Wrong site or scoped unit for Work pilot'
    using errcode='22023';
 end if;
 if p_equipment_id is not null then
  select kind into v_equipment_kind from identity.pilot_entity
   where id=p_equipment_id and parent_id=p_unit_id;
  if v_equipment_kind is distinct from 'equipment' then
   raise exception 'Wrong equipment scope for Work pilot' using errcode='22023';
  end if;
 end if;
 -- Recheck that the explicit IDs correspond to the asserted scope.
 if not exists(
    select 1 from identity.pilot_entity s
    join identity.pilot_entity u on u.parent_id=s.id
    left join identity.pilot_entity eq on eq.parent_id=u.id
       and eq.id=p_equipment_id
    where s.id=p_site_id and u.id=p_unit_id
      and s.normalized_label=lower(btrim(v_facts->>'site'))
      and u.normalized_label=lower(btrim(v_facts->>'unit'))
      and (v_facts->>'equipment' is null
          or (p_equipment_id is not null
            and eq.normalized_label=lower(btrim(v_facts->>'equipment'))))
 ) then
  raise exception 'Interpretation scope does not match resolved identity'
    using errcode='22023';
 end if;

 insert into work.pilot_claim(
    source_event_id,repair_category,action_code,summary,
    site_id,unit_id,equipment_id,source_interpretation_id
 ) values (
    p_event_id,v_category,btrim(v_action),btrim(v_summary),
    p_site_id,p_unit_id,p_equipment_id,p_interpretation_id
 )
 on conflict(source_event_id) do nothing
 returning id into v_id;

 if v_id is not null then
   return query select v_id,'INTERPRETED'::text;
   return;
 end if;
 select * into v_existing from work.pilot_claim
  where source_event_id=p_event_id;
 if v_existing.id is null then
  raise exception 'Concurrent Work claim needs retry' using errcode='40001';
 end if;
 if v_existing.source_interpretation_id is distinct from p_interpretation_id
    or v_existing.repair_category is distinct from v_category
    or v_existing.action_code is distinct from btrim(v_action)
    or v_existing.summary is distinct from btrim(v_summary)
    or v_existing.site_id is distinct from p_site_id
    or v_existing.unit_id is distinct from p_unit_id
    or v_existing.equipment_id is distinct from p_equipment_id then
  raise exception 'Conflicting Work effect: immutable prior claim'
    using errcode='23505';
 end if;
 return query select v_existing.id,'DUPLICATE'::text;
end;
$body$;

-- Existing F2 worker is kept, with a strictly scoped fallback for text-only
-- events whose *separate* versioned interpretation supplies Work fields.

create or replace function foundation.pilot_process_event(p_event_id uuid)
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
$body$;



-- New interpretation revisions trigger a retry only when the original
-- event is technically pending. After DONE it is never reprocessed.
-- Caught worker failures must not undo an interpretation INSERT.
create function foundation.pilot_on_interpretation_insert()
returns trigger
language plpgsql security invoker set search_path=''
as $body$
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
$body$;

create trigger pilot_auto_apply_interpretation
 after insert on foundation.pilot_interpretation
 for each row execute function foundation.pilot_on_interpretation_insert();

-- Extend F2 identity-insert retries to match site/unit/equipment from
-- the most recent *stored version* when raw pilot_work is absent.
-- Its existing bounded 25 / SKIP LOCKED / exception isolation stays.

create or replace function identity.pilot_retry_waiting_identity()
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
        from identity.pilot_entity s
       where s.id=new.parent_id and s.kind='site';
      v_unit_key:=new.normalized_label;
    elsif new.kind='equipment' then
      select s.normalized_label,u.normalized_label
        into v_site_key,v_unit_key
        from identity.pilot_entity u
        join identity.pilot_entity s on s.id=u.parent_id
       where u.id=new.parent_id and u.kind='unit'
         and s.kind='site';
    end if;

    if v_site_key is null then return new; end if;

    for v_event_id in
      select p.event_id
      from foundation.event_processing p
      join foundation.event e on e.id=p.event_id
      left join lateral (
        select i.interpretation->'facts' as facts
          from foundation.pilot_interpretation i
         where i.event_id=e.id
           and i.interpretation->>'domain'='work'
         order by i.revision desc limit 1
      ) agent on true
      where p.technical_state='WAITING_IDENTITY'
        and e.raw_payload @> '{"synthetic":true}'::jsonb
        and (jsonb_typeof(e.raw_payload->'pilot_work')='object' or jsonb_typeof(agent.facts)='object')
        and lower(btrim(coalesce(e.raw_payload #>> '{pilot_work,site}',agent.facts->>'site')))=v_site_key
        and (
          new.kind='site'
          or lower(btrim(coalesce(e.raw_payload #>> '{pilot_work,unit}',agent.facts->>'unit')))=v_unit_key
        )
        and (
          new.kind<>'equipment'
          or lower(btrim(coalesce(e.raw_payload #>> '{pilot_work,equipment}',agent.facts->>'equipment')))=new.normalized_label
        )
      order by e.recorded_at,p.event_id
      limit 25
      for update of p skip locked
    loop
      begin
        perform foundation.pilot_process_event(v_event_id);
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


-- One-shot reconciliation for interpretations written BEFORE deploying
-- this bridge. Do not retry arbitrary WAITING_INTERPRETATION text:
-- only those with an independently stored versioned interpretation.
create function foundation.pilot_reconcile_versioned(p_limit integer default 25)
returns table(event_id uuid, technical_result text)
language plpgsql security invoker set search_path=''
as $body$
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
$body$;

revoke all on function work.pilot_apply_versioned(uuid,uuid,uuid,uuid,uuid)
 from public,anon,authenticated,service_role;
revoke all on function foundation.pilot_on_interpretation_insert()
 from public,anon,authenticated,service_role;
revoke all on function foundation.pilot_reconcile_versioned(integer)
 from public,anon,authenticated,service_role;
