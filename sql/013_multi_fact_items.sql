-- Canonical clean-build migration 013 / Ariel OS Beta 4.
-- Synthetic acceptance only until owner authorizes real data.
-- W1 (docs/beta4/WORK_V1.md): several typed Work facts per capture.
--
-- A single screenshot routinely carries several facts (symptoms, what was
-- already done, availability, next step). Until now work.claim allowed ONE
-- claim per Foundation event, so the rest was silently lost.
--
-- Contract v2 (opt-in; v1 `facts` keeps working unchanged):
--   interpretation.items = 1..20 objects, each
--     key       ^[a-z0-9][a-z0-9_-]{0,39}$, unique within the revision
--     category, action (1..80), summary (1..500)
--     site, unit (required), equipment (optional)
--     pending   optional array of follow-ups scoped to THIS item
--   `items` excludes `facts`, top-level `pending` and `claim_review`.
--   Agent-declared ambiguity keeps using the v1 `facts` form (012).
-- Semantics: all items of a revision resolve and apply atomically (all or
-- none). If any item's scope is unknown the event waits for identity; if it
-- is a shared alias the server opens a SERVER confirmation naming the item.
-- Claims are unique per (event, item_key); v1 claims use item_key 'main'.

alter table work.claim
  add column item_key text not null default 'main'
    check (item_key ~ '^[a-z0-9][a-z0-9_-]{0,39}$');
alter table work.claim drop constraint claim_source_event_id_key;
alter table work.claim
  add constraint claim_event_item_unique unique (source_event_id,item_key);

-- Rejects a malformed v2 envelope at submission, before anything is stored.
create function foundation.validate_items()
returns trigger
language plpgsql security invoker set search_path=''
as $body$
declare
  v_items jsonb; v_item jsonb; v_p jsonb;
  v_keys text[]:='{}'; v_pkeys text[]:='{}'; v_k text;
begin
  if not (new.interpretation ? 'items') then return new; end if;
  v_items:=new.interpretation->'items';
  if new.interpretation->>'domain' is distinct from 'work'
     or jsonb_typeof(v_items) is distinct from 'array'
     or jsonb_array_length(v_items) not between 1 and 20 then
    raise exception 'items requires domain work and an array of 1..20 objects'
      using errcode='22023';
  end if;
  if new.interpretation ?| array['facts','pending','claim_review'] then
    raise exception 'items cannot be combined with facts, pending or claim_review'
      using errcode='22023';
  end if;
  for v_item in select x.value from jsonb_array_elements(v_items) x
  loop
    if jsonb_typeof(v_item) is distinct from 'object'
       or jsonb_typeof(v_item->'key') is distinct from 'string'
       or (v_item->>'key') !~ '^[a-z0-9][a-z0-9_-]{0,39}$'
       or (v_item->>'key')=any(v_keys)
       or jsonb_typeof(v_item->'category') is distinct from 'string'
       or length(btrim(v_item->>'category')) not between 1 and 80
       or jsonb_typeof(v_item->'action') is distinct from 'string'
       or length(btrim(v_item->>'action')) not between 1 and 80
       or jsonb_typeof(v_item->'summary') is distinct from 'string'
       or length(btrim(v_item->>'summary')) not between 1 and 500
       or jsonb_typeof(v_item->'site') is distinct from 'string'
       or length(btrim(v_item->>'site')) not between 1 and 120
       or jsonb_typeof(v_item->'unit') is distinct from 'string'
       or length(btrim(v_item->>'unit')) not between 1 and 120
       or (v_item ? 'equipment' and (
             jsonb_typeof(v_item->'equipment') is distinct from 'string'
             or length(btrim(v_item->>'equipment')) not between 1 and 120))
    then
      raise exception 'Invalid item (key, category, action, summary, site, unit, equipment)'
        using errcode='22023';
    end if;
    v_keys:=v_keys||(v_item->>'key');
    if v_item ? 'pending' then
      if jsonb_typeof(v_item->'pending') is distinct from 'array'
         or jsonb_array_length(v_item->'pending')>25 then
        raise exception 'Item pending must be an array of <=25 strings'
          using errcode='22023';
      end if;
      for v_p in select x.value from jsonb_array_elements(v_item->'pending') x
      loop
        v_k:=lower(btrim(v_p #>> '{}'));
        if jsonb_typeof(v_p)<>'string' or length(v_k) not between 1 and 80
           or v_k=any(v_pkeys) then
          raise exception 'Item pending entries must be distinct 1..80 character strings'
            using errcode='22023';
        end if;
        v_pkeys:=v_pkeys||v_k;
      end loop;
    end if;
  end loop;
  return new;
end;
$body$;

create trigger interpretation_validate_items
  before insert on foundation.interpretation
  for each row execute function foundation.validate_items();

-- Applies one already-resolved item. Idempotent per (event, item_key):
-- a replay with identical content is DUPLICATE, anything else is refused.
create function work.apply_item(
  p_event_id uuid,
  p_interpretation_id uuid,
  p_item jsonb,
  p_site_id uuid,
  p_unit_id uuid,
  p_equipment_id uuid default null
) returns table(claim_id uuid, receipt_status text)
language plpgsql security invoker set search_path=''
as $body$
declare
  v_key text:=p_item->>'key';
  v_category text:=btrim(p_item->>'category');
  v_action text:=btrim(p_item->>'action');
  v_summary text:=btrim(p_item->>'summary');
  v_id uuid;
  v_existing work.claim%rowtype;
begin
  if not exists(select 1 from foundation.interpretation i
                 where i.id=p_interpretation_id and i.event_id=p_event_id
                   and i.interpretation->'items' @> jsonb_build_array(p_item))
     or not exists(select 1 from foundation.event e
                    where e.id=p_event_id
                      and e.raw_payload @> '{"synthetic":true}'::jsonb) then
    raise exception 'Item must belong to a synthetic event revision'
      using errcode='22023';
  end if;
  if (select kind from identity.entity where id=p_site_id) is distinct from 'site'
     or (select kind from identity.entity
          where id=p_unit_id and parent_id=p_site_id) is distinct from 'unit'
     or (p_equipment_id is not null and
         (select kind from identity.entity
           where id=p_equipment_id and parent_id=p_unit_id)
           is distinct from 'equipment') then
    raise exception 'Wrong site, unit or equipment scope for item'
      using errcode='22023';
  end if;

  insert into work.claim(
    source_event_id,item_key,repair_category,action_code,summary,
    site_id,unit_id,equipment_id,source_interpretation_id
  ) values (
    p_event_id,v_key,v_category,v_action,v_summary,
    p_site_id,p_unit_id,p_equipment_id,p_interpretation_id
  )
  on conflict (source_event_id,item_key) do nothing
  returning id into v_id;
  if v_id is not null then
    return query select v_id,'INTERPRETED'::text;
    return;
  end if;
  select * into v_existing from work.claim
   where source_event_id=p_event_id and item_key=v_key;
  if v_existing.id is null then
    raise exception 'Concurrent item claim needs retry' using errcode='40001';
  end if;
  if v_existing.source_interpretation_id is distinct from p_interpretation_id
     or v_existing.repair_category is distinct from v_category
     or v_existing.action_code is distinct from v_action
     or v_existing.summary is distinct from v_summary
     or v_existing.site_id is distinct from p_site_id
     or v_existing.unit_id is distinct from p_unit_id
     or v_existing.equipment_id is distinct from p_equipment_id then
    raise exception 'Conflicting Work effect: immutable prior item claim'
      using errcode='23505';
  end if;
  return query select v_existing.id,'DUPLICATE'::text;
end;
$body$;

-- v1 paths: only the conflict target changes (item_key 'main').
create or replace function work.interpret(
    p_event_id uuid,
    p_category text,
    p_action text,
    p_summary text,
    p_site_id uuid default null,
    p_unit_id uuid default null,
    p_equipment_id uuid default null
) returns table(claim_id uuid, receipt_status text, link_status text)
language plpgsql security invoker set search_path = ''
as $body$
declare v_id uuid; v_existing work.claim%rowtype;
        v_site text; v_unit text; v_equipment text;
        v_link text;
begin
    if not exists (
        select 1 from foundation.event e
         where e.id=p_event_id and e.raw_payload->>'synthetic'='true'
    ) then
        raise exception 'Pilot only accepts an existing synthetic source event'
            using errcode='22023';
    end if;

    if p_category is null or length(btrim(p_category)) not between 1 and 80
       or p_action is null or length(btrim(p_action)) not between 1 and 80
       or p_summary is null or length(btrim(p_summary)) not between 1 and 500 then
        raise exception 'Invalid interpretation' using errcode='22023';
    end if;

    if p_site_id is not null then
        select kind into v_site from identity.entity where id=p_site_id;
        if v_site is distinct from 'site' then
            raise exception 'Invalid site' using errcode='22023';
        end if;
    end if;
    if p_unit_id is not null then
        select kind into v_unit from identity.entity
          where id=p_unit_id and parent_id=p_site_id;
        if v_unit is distinct from 'unit' then
            raise exception 'Unit not registered under this site'
                using errcode='22023';
        end if;
    end if;
    if p_equipment_id is not null then
        select kind into v_equipment from identity.entity
          where id=p_equipment_id and parent_id=p_unit_id;
        if v_equipment is distinct from 'equipment' then
            raise exception 'Equipment not registered under this unit'
                using errcode='22023';
        end if;
    end if;
    v_link := case when p_equipment_id is not null then 'EQUIPMENT_LINKED'
                   when p_unit_id is not null then 'UNIT_LINKED'
                   when p_site_id is not null then 'SITE_ONLY'
                   else 'UNRESOLVED' end;

    insert into work.claim
        (source_event_id,repair_category,action_code,summary,
         site_id,unit_id,equipment_id)
    values (p_event_id,btrim(p_category),btrim(p_action),btrim(p_summary),
            p_site_id,p_unit_id,p_equipment_id)
    on conflict (source_event_id,item_key) do nothing
    returning id into v_id;

    if v_id is not null then
        return query select v_id,'INTERPRETED'::text,v_link;
        return;
    end if;

    select * into v_existing from work.claim
     where source_event_id=p_event_id and item_key='main';
    if v_existing.id is null then
        raise exception 'Concurrent interpretation needs retry' using errcode='40001';
    end if;
    if v_existing.repair_category is distinct from btrim(p_category)
       or v_existing.action_code is distinct from btrim(p_action)
       or v_existing.summary is distinct from btrim(p_summary)
       or v_existing.site_id is distinct from p_site_id
       or v_existing.unit_id is distinct from p_unit_id
       or v_existing.equipment_id is distinct from p_equipment_id then
        raise exception 'Existing interpretation differs; never overwrite evidence'
            using errcode='23505';
    end if;
    return query select v_existing.id,'DUPLICATE'::text,v_link;
end;
$body$;

create or replace function work.apply_versioned(
    p_event_id uuid,
    p_interpretation_id uuid,
    p_site_id uuid,
    p_unit_id uuid,
    p_equipment_id uuid default null
) returns table(claim_id uuid, receipt_status text)
language plpgsql security invoker set search_path=''
as $body$
declare
 v_interp foundation.interpretation%rowtype;
 v_facts jsonb;
 v_category text;
 v_action text;
 v_summary text;
 v_site_kind text;
 v_unit_kind text;
 v_equipment_kind text;
 v_id uuid;
 v_existing work.claim%rowtype;
begin
 select * into v_interp from foundation.interpretation i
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
 select kind into v_site_kind from identity.entity where id=p_site_id;
 select kind into v_unit_kind from identity.entity
  where id=p_unit_id and parent_id=p_site_id;
 if v_site_kind is distinct from 'site'
    or v_unit_kind is distinct from 'unit' then
  raise exception 'Wrong site or scoped unit for Work pilot'
    using errcode='22023';
 end if;
 if p_equipment_id is not null then
  select kind into v_equipment_kind from identity.entity
   where id=p_equipment_id and parent_id=p_unit_id;
  if v_equipment_kind is distinct from 'equipment' then
   raise exception 'Wrong equipment scope for Work pilot' using errcode='22023';
  end if;
 end if;
 -- Recheck that the explicit IDs correspond to the asserted scope.
 if not exists(
    select 1 from identity.entity s
    join identity.entity u on u.parent_id=s.id
    left join identity.entity eq on eq.parent_id=u.id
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

 insert into work.claim(
    source_event_id,repair_category,action_code,summary,
    site_id,unit_id,equipment_id,source_interpretation_id
 ) values (
    p_event_id,v_category,btrim(v_action),btrim(v_summary),
    p_site_id,p_unit_id,p_equipment_id,p_interpretation_id
 )
 on conflict(source_event_id,item_key) do nothing
 returning id into v_id;

 if v_id is not null then
   return query select v_id,'INTERPRETED'::text;
   return;
 end if;
 select * into v_existing from work.claim
  where source_event_id=p_event_id and item_key='main';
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

-- Processor: adds the atomic items branch; v1 behaviour unchanged.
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
  v_interpretation_id uuid;
  v_interpretation jsonb;
  v_facts jsonb;
  v_items jsonb;
  v_item jsonb;
  v_scopes jsonb:='[]'::jsonb;
  v_missing boolean:=false;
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
        -- For text-only captures, a separate append-only agent
        -- interpretation is the source of Work's structured fields.
        -- Only the latest revision is considered while still pending.
        select i.id,i.interpretation
          into v_interpretation_id,v_interpretation
          from foundation.interpretation i
         where i.event_id=p_event_id
         order by i.revision desc
         limit 1;
        -- W1: a versioned interpretation may carry several typed items.
        -- They resolve and apply atomically: all items or none.
        if v_interpretation_id is not null
           and v_interpretation->>'domain'='work'
           and jsonb_typeof(v_interpretation->'items')='array' then
          v_items:=v_interpretation->'items';
          for v_item in select x.value from jsonb_array_elements(v_items) x
          loop
            v_site_id:=null; v_unit_id:=null; v_equipment_id:=null;
            v_site_label:=nullif(btrim(v_item->>'site'),'');
            v_unit_label:=nullif(btrim(v_item->>'unit'),'');
            v_equipment_label:=nullif(btrim(v_item->>'equipment'),'');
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
              v_missing:=true;
              exit;
            end if;
            v_scopes:=v_scopes||jsonb_build_array(jsonb_build_object(
              'item',v_item,'site_id',v_site_id,'unit_id',v_unit_id,
              'equipment_id',v_equipment_id));
          end loop;
          if v_missing then
            v_result:='WAITING_IDENTITY';
          else
            for v_item in select x.value from jsonb_array_elements(v_scopes) x
            loop
              select c.claim_id,c.receipt_status into v_claim_id,v_receipt
                from work.apply_item(
                  p_event_id,v_interpretation_id,v_item->'item',
                  (v_item->>'site_id')::uuid,(v_item->>'unit_id')::uuid,
                  (v_item->>'equipment_id')::uuid
                ) c;
              if v_claim_id is null
                 or v_receipt not in ('INTERPRETED','DUPLICATE') then
                raise exception 'Item interpretation did not return a claim'
                  using errcode='P0001';
              end if;
            end loop;
            v_result:='DONE';
          end if;
        elsif v_interpretation_id is not null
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
      if v_result is not null then
        null; -- decided by the W1 items branch above
      elsif jsonb_typeof(v_payload) is distinct from 'object' then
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
            if v_interpretation_id is not null then
              select c.claim_id,c.receipt_status
                into v_claim_id,v_receipt
                from work.apply_versioned(
                  p_event_id,v_interpretation_id,v_site_id,
                  v_unit_id,v_equipment_id
                ) c;
            else
              select c.claim_id,c.receipt_status
                into v_claim_id,v_receipt
                from work.interpret(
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

-- Identity retry: an item may name the newly registered scope.
create or replace function identity.retry_waiting_identity()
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
      left join lateral (
        select i.interpretation as interp
          from foundation.interpretation i
         where i.event_id=e.id
           and i.interpretation->>'domain'='work'
         order by i.revision desc limit 1
      ) agent on true
      where p.technical_state='WAITING_IDENTITY'
        and e.raw_payload @> '{"synthetic":true}'::jsonb
        -- W1: raw work payload, single facts or any item may name the scope.
        and exists (
          select 1 from (
            select e.raw_payload->'work'
             where jsonb_typeof(e.raw_payload->'work')='object'
            union all
            select agent.interp->'facts'
             where jsonb_typeof(agent.interp->'facts')='object'
            union all
            select x.value from jsonb_array_elements(
              case when jsonb_typeof(agent.interp->'items')='array'
                   then agent.interp->'items' else '[]'::jsonb end) x
          ) s(sc)
          where lower(btrim(s.sc->>'site'))=v_site_key
            and (new.kind='site' or lower(btrim(s.sc->>'unit'))=v_unit_key)
            and (new.kind<>'equipment'
                 or lower(btrim(s.sc->>'equipment'))=new.normalized_label)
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

-- Follow-ups: item-scoped pending entries.
create or replace function work.process_pending_interpretation(
    p_interpretation_id uuid
) returns table(new_pending_count integer,new_resolution_count integer)
language plpgsql security invoker set search_path=''
as $body$
declare
  v_interp foundation.interpretation%rowtype;
  v_origin foundation.event%rowtype;
  v_raw jsonb;
  v_item jsonb;
  v_text text;
  v_key text;
  v_count integer:=0;
  v_closed integer:=0;
  v_resolution_id uuid;
  v_receipt text;
  v_scope jsonb;
begin
  select * into v_interp from foundation.interpretation
   where id=p_interpretation_id;
  if not found then
    raise exception 'Unknown versioned interpretation' using errcode='22023';
  end if;
  select * into v_origin from foundation.event
   where id=v_interp.event_id and raw_payload @> '{"synthetic":true}'::jsonb;
  if not found then
    raise exception 'Pending pilot requires synthetic Foundation event'
      using errcode='22023';
  end if;
  if v_interp.interpretation->>'domain'<>'work' then
    return query select 0,0;
    return;
  end if;

  v_raw:=v_interp.interpretation->'pending';
  if v_raw is not null then
    if jsonb_typeof(v_raw)<>'array' or jsonb_array_length(v_raw)>25 then
      raise exception 'Invalid pending list (requires array <=25)'
        using errcode='22023';
    end if;
    for v_item in select value from jsonb_array_elements(v_raw)
    loop
      if jsonb_typeof(v_item)<>'string' then
        raise exception 'Pending entries must be strings' using errcode='22023';
      end if;
      v_text:=btrim(v_item #>> '{}');
      v_key:=lower(v_text);
      if length(v_key) not between 1 and 80 then
        raise exception 'Invalid pending key length' using errcode='22023';
      end if;
      insert into work.pending(
        source_event_id,source_interpretation_id,pending_key,pending_label,
        site_label,unit_label,equipment_label
      ) values (
        v_interp.event_id,v_interp.id,v_key,v_text,
        nullif(btrim(v_interp.interpretation #>> '{facts,site}'),''),
        nullif(btrim(v_interp.interpretation #>> '{facts,unit}'),''),
        nullif(btrim(v_interp.interpretation #>> '{facts,equipment}'),'')
      ) on conflict(source_event_id,pending_key) do nothing;
      if found then v_count:=v_count+1; end if;
    end loop;
  end if;

  -- W1: follow-ups declared inside an item inherit that item's scope.
  -- Validated at submission by foundation.validate_items().
  if jsonb_typeof(v_interp.interpretation->'items')='array' then
    for v_scope in select x.value
                     from jsonb_array_elements(v_interp.interpretation->'items') x
    loop
      if jsonb_typeof(v_scope->'pending')='array' then
        for v_item in select value from jsonb_array_elements(v_scope->'pending')
        loop
          v_text:=btrim(v_item #>> '{}');
          v_key:=lower(v_text);
          insert into work.pending(
            source_event_id,source_interpretation_id,pending_key,pending_label,
            site_label,unit_label,equipment_label
          ) values (
            v_interp.event_id,v_interp.id,v_key,v_text,
            nullif(btrim(v_scope->>'site'),''),
            nullif(btrim(v_scope->>'unit'),''),
            nullif(btrim(v_scope->>'equipment'),'')
          ) on conflict(source_event_id,pending_key) do nothing;
          if found then v_count:=v_count+1; end if;
        end loop;
      end if;
    end loop;
  end if;

  v_raw:=v_interp.interpretation->'resolved_pending_ids';
  if v_raw is not null then
    if jsonb_typeof(v_raw)<>'array' or jsonb_array_length(v_raw)>25 then
      raise exception 'Invalid resolved_pending_ids list (requires array <=25)'
        using errcode='22023';
    end if;
    for v_item in select value from jsonb_array_elements(v_raw)
    loop
      if jsonb_typeof(v_item)<>'string' then
        raise exception 'Resolution identifiers must be UUID strings'
          using errcode='22023';
      end if;
      select r.resolution_id,r.receipt_status
        into v_resolution_id,v_receipt
        from work.resolve_pending(
          (v_item #>> '{}')::uuid,v_interp.id
        ) r;
      if v_receipt='RESOLVED' then v_closed:=v_closed+1; end if;
    end loop;
  end if;
  return query select v_count,v_closed;
end;
$body$;

-- Confirmations: server ambiguity detection per item.
create or replace function foundation.route_confirmation()
returns trigger
language plpgsql security invoker set search_path=''
as $body$
declare
  v_interp foundation.interpretation%rowtype;
  v_facts jsonb;
  v_candidates jsonb;
  v_question text;
  v_detected_by text;
  v_open foundation.confirmation%rowtype;
  v_item jsonb;
begin
  if old.technical_state is distinct from 'PROCESSING'
     or new.technical_state not in
        ('WAITING_INTERPRETATION','WAITING_IDENTITY','DONE') then
    return new;
  end if;

  -- Only versioned interpretations can open or answer a question.
  select * into v_interp from foundation.interpretation i
   where i.event_id=new.event_id
   order by i.revision desc limit 1;
  if not found then return new; end if;

  select * into v_open from foundation.confirmation c
   where c.event_id=new.event_id and c.status='OPEN'
   for update;

  v_facts:=v_interp.interpretation->'facts';
  if jsonb_typeof(v_facts)='object'
     and v_facts->>'scope_status'='AMBIGUOUS' then
    -- Envelope already validated by foundation.validate_ambiguity().
    if new.technical_state<>'WAITING_INTERPRETATION' then
      raise exception 'Ambiguous interpretation must not carry a resolvable scope'
        using errcode='22023';
    end if;
    v_detected_by:='AGENT';
    v_candidates:=v_facts->'scope_candidates';
    v_question:=coalesce(
      nullif(btrim(v_facts->>'confirmation_question'),''),
      'Alcance ambiguo: elegir uno de los candidatos'
    );
  elsif new.technical_state='WAITING_IDENTITY'
        and jsonb_typeof(v_interp.interpretation->'items')='array' then
    -- W1: the first item whose scope is a shared alias raises the question.
    for v_item in select x.value
                    from jsonb_array_elements(v_interp.interpretation->'items') x
    loop
      select d.question,d.candidates into v_question,v_candidates
        from foundation.detect_scope_ambiguity(v_item) d;
      if v_candidates is not null then
        v_question:=left(format('[%s] %s',v_item->>'key',v_question),500);
        v_detected_by:='SERVER';
        exit;
      end if;
    end loop;
  elsif new.technical_state='WAITING_IDENTITY' then
    select d.question,d.candidates into v_question,v_candidates
      from foundation.detect_scope_ambiguity(v_facts) d;
    if v_candidates is not null then v_detected_by:='SERVER'; end if;
  end if;

  if v_detected_by is not null then
    if v_open.id is not null
       and v_open.opened_by_interpretation_id<>v_interp.id then
      update foundation.confirmation
         set status='SUPERSEDED',closed_by_interpretation_id=v_interp.id,
             closed_at=clock_timestamp()
       where id=v_open.id;
    end if;
    insert into foundation.confirmation(
      event_id,opened_by_interpretation_id,question,candidates,detected_by
    ) values (new.event_id,v_interp.id,v_question,v_candidates,v_detected_by)
    on conflict (opened_by_interpretation_id) do nothing;

    new.technical_state:='AWAITING_CONFIRMATION';
    return new;
  end if;

  -- Latest revision raises no question: it answers any older open one.
  if v_open.id is not null
     and v_open.opened_by_interpretation_id<>v_interp.id then
    update foundation.confirmation
       set status='ANSWERED',closed_by_interpretation_id=v_interp.id,
           closed_at=clock_timestamp()
     where id=v_open.id;
  end if;
  return new;
end;
$body$;

-- Receipts: one row per interpretation plus its claim count.
drop function work.operational_receipts(uuid,integer);
create function work.operational_receipts(
  p_event_id uuid default null,
  p_limit integer default 200
) returns table (
  event_id uuid,
  source_ref text,
  technical_state text,
  interpretation_id uuid,
  interpretation_revision integer,
  domain_status text,
  domain_effect text,
  work_claim_id uuid,
  review_id uuid,
  created_pending_count bigint,
  resolved_pending_count bigint,
  error_sqlstate text,
  error_message text,
  recorded_at timestamptz,
  work_claim_count bigint
)
language plpgsql stable security invoker set search_path=''
as $body$
begin
 if p_limit is null or p_limit not between 1 and 200 then
  raise exception 'Limit must be 1..200' using errcode='22023';
 end if;
 return query
 select e.id,e.source_ref,p.technical_state,
        i.id,i.revision,
        case
          when fr.review_interpretation_id is not null
               or fp.source_interpretation_id is not null
            then 'REJECTED'::text
          when review.id is not null
               or closed.n > 0 or claim.id is not null
            then 'APPLIED'::text
          when opened.n > 0
            then 'RECORDED'::text
          when p.technical_state='INCIDENT'
            then 'INCIDENT'::text
          when p.technical_state='AWAITING_CONFIRMATION'
            then 'AWAITING_CONFIRMATION'::text
          when p.technical_state in (
            'WAITING_INTERPRETATION','WAITING_IDENTITY','QUEUED','PROCESSING'
          ) then 'WAITING'::text
          else 'NO_DOMAIN_EFFECT'::text
        end,
        case
          when fr.review_interpretation_id is not null
            then 'REVIEW_REJECTED'::text
          when fp.source_interpretation_id is not null
            then 'PENDING_OPERATION_REJECTED'::text
          when review.review_kind='CORRECTION'
            then 'CORRECTION_RECORDED'::text
          when review.review_kind='CONTRADICTION'
            then 'CONTRADICTION_RECORDED'::text
          when closed.n>0
            then 'PENDING_RESOLUTION_RECORDED'::text
          when opened.n>0
            then 'PENDING_CREATED'::text
          when claim.id is not null
            then 'WORK_CLAIM_RECORDED'::text
          when p.technical_state='INCIDENT'
            then 'TECHNICAL_INCIDENT'::text
          when p.technical_state in (
            'WAITING_INTERPRETATION','WAITING_IDENTITY','AWAITING_CONFIRMATION'
          ) then p.technical_state
          else 'NONE'::text
        end,
        claim.id,review.id,opened.n,closed.n,
        coalesce(fr.sqlstate,fp.sqlstate,p.incident_reason->>'sqlstate'),
        coalesce(fr.error_message,fp.error_message,p.incident_reason->>'message'),
        e.recorded_at,
        coalesce(claim.n,0)
 from foundation.event e
 join foundation.event_processing p on p.event_id=e.id
 left join foundation.interpretation i on i.event_id=e.id
 -- W1: one row per interpretation even when it produced several claims.
 left join lateral (
   select min(c.id::text)::uuid as id,count(*) as n
     from work.claim c
    where c.source_event_id=e.id
      and (
        c.source_interpretation_id=i.id
        or (i.id is null and c.source_interpretation_id is null)
      )
   having count(*)>0
 ) claim on true
 left join work.claim_review review
   on review.review_interpretation_id=i.id
 left join work.claim_review_failure fr
   on fr.review_interpretation_id=i.id
 left join work.pending_failure fp
   on fp.source_interpretation_id=i.id
 left join lateral (
   select count(*) n from work.pending x
   where x.source_interpretation_id=i.id
 ) opened on true
 left join lateral (
   select count(*) n from work.pending_closure x
   where x.resolution_interpretation_id=i.id
 ) closed on true
 where (p_event_id is null or e.id=p_event_id)
 order by e.recorded_at,e.id,i.revision nulls first
 limit p_limit;
end;
$body$;

revoke all on function foundation.validate_items()
  from public,anon,authenticated,service_role;
revoke all on function work.apply_item(uuid,uuid,jsonb,uuid,uuid,uuid)
  from public,anon,authenticated,service_role;
revoke all on function work.interpret(uuid,text,text,text,uuid,uuid,uuid)
  from public,anon,authenticated,service_role;
revoke all on function work.apply_versioned(uuid,uuid,uuid,uuid,uuid)
  from public,anon,authenticated,service_role;
revoke all on function foundation.process_event(uuid)
  from public,anon,authenticated,service_role;
revoke all on function identity.retry_waiting_identity()
  from public,anon,authenticated,service_role;
revoke all on function work.process_pending_interpretation(uuid)
  from public,anon,authenticated,service_role;
revoke all on function foundation.route_confirmation()
  from public,anon,authenticated,service_role;
revoke all on function work.operational_receipts(uuid,integer)
  from public,anon,authenticated,service_role;
