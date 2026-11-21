-- ARIEL OS BETA 4 PRE-RESET SCHEMA FUNCTION DEFINITIONS (identity)
-- Snapshot for REFERENCE ONLY, not a runnable migration or source of credentials.
-- Captured before canonical 001-011 reset on 2026-11-20.
-- All old pilot_ functions, including dead paths, preserved verbatim.

-- identity.pilot_register(p_kind text, p_label text, p_parent_id uuid)
CREATE OR REPLACE FUNCTION identity.pilot_register(p_kind text, p_label text, p_parent_id uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v_parent_kind text; v_id uuid;
begin
    if p_kind is null or p_kind not in ('site','unit','equipment')
       or p_label is null or length(btrim(p_label)) not between 1 and 120 then
        raise exception 'Invalid synthetic identity label/kind' using errcode='22023';
    end if;
    if p_kind='site' then
        if p_parent_id is not null then
            raise exception 'Site cannot have a parent' using errcode='22023';
        end if;
    else
        select kind into v_parent_kind from identity.pilot_entity where id=p_parent_id;
        if (p_kind='unit' and v_parent_kind is distinct from 'site')
           or (p_kind='equipment' and v_parent_kind is distinct from 'unit') then
            raise exception 'Invalid or missing parent for synthetic %',p_kind
              using errcode='22023';
        end if;
    end if;

    insert into identity.pilot_entity(kind,label,parent_id)
      values (p_kind,btrim(p_label),p_parent_id)
      on conflict on constraint pilot_entity_scoped_unique do nothing
      returning id into v_id;

    if v_id is null then
        select id into v_id from identity.pilot_entity
         where kind=p_kind and parent_id is not distinct from p_parent_id
           and normalized_label=lower(btrim(p_label));
    end if;
    if v_id is null then
        raise exception 'Concurrent identity registration needs retry'
          using errcode='40001';
    end if;
    return v_id;
end;
$function$;

-- identity.pilot_resolve(p_kind text, p_label text, p_site_label text)
CREATE OR REPLACE FUNCTION identity.pilot_resolve(p_kind text, p_label text, p_site_label text DEFAULT NULL::text)
 RETURNS TABLE(status text, candidate_count bigint, candidates jsonb)
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
with matches as (
 select e.id, e.kind, e.label,
        case when e.kind='site' then e.label
             when e.kind='unit' then parent.label
             else grandparent.label end as site_label,
        parent.label as parent_label
 from identity.pilot_entity e
 left join identity.pilot_entity parent on parent.id=e.parent_id
 left join identity.pilot_entity grandparent on grandparent.id=parent.parent_id
 where e.kind=p_kind and e.normalized_label=lower(btrim(p_label))
), scoped as (
 select * from matches
 where p_site_label is null
    or lower(btrim(site_label))=lower(btrim(p_site_label))
), collected as (
 select count(*) as n,
        coalesce(jsonb_agg(jsonb_build_object(
          'id',id,'kind',kind,'label',label,'site',site_label,
          'parent',parent_label) order by site_label,parent_label,id),
          '[]'::jsonb) as items
 from scoped
)
select case when n=0 then 'NONE'::text
            when n=1 then 'RESOLVED'::text
            else 'AMBIGUOUS'::text end,
       n, items
from collected;
$function$;

-- identity.pilot_retry_waiting_identity()
CREATE OR REPLACE FUNCTION identity.pilot_retry_waiting_identity()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
$function$;

-- identity.pilot_scope_assess(p_event_id uuid, p_site_label text, p_unit_label text, p_equipment_label text)
CREATE OR REPLACE FUNCTION identity.pilot_scope_assess(p_event_id uuid, p_site_label text DEFAULT NULL::text, p_unit_label text DEFAULT NULL::text, p_equipment_label text DEFAULT NULL::text)
 RETURNS TABLE(review_id uuid, review_revision integer, resolution_status text, site_id uuid, unit_id uuid, equipment_id uuid, candidate_ids jsonb, receipt_status text)
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
 v_site text;
 v_unit text;
 v_equipment text;
 v_site_id uuid;
 v_unit_id uuid;
 v_equipment_id uuid;
 v_candidates jsonb:='[]'::jsonb;
 v_n bigint:=0;
 v_status text;
 v_previous identity.pilot_scope_review%rowtype;
 v_id uuid;
 v_rev integer;
begin
 if p_event_id is null
    or not exists(
      select 1 from foundation.event e where e.id=p_event_id
       and e.raw_payload @> '{"synthetic":true}'::jsonb
    )
 then
   raise exception 'Identity assessment requires existing synthetic Foundation event'
    using errcode='22023';
 end if;
 if (p_site_label is not null and
       length(btrim(p_site_label)) not between 1 and 120)
   or (p_unit_label is not null and
       length(btrim(p_unit_label)) not between 1 and 120)
   or (p_equipment_label is not null and
       length(btrim(p_equipment_label)) not between 1 and 120)
 then
   raise exception 'Invalid identity label length' using errcode='22023';
 end if;
 v_site:=nullif(lower(btrim(p_site_label)),'');
 v_unit:=nullif(lower(btrim(p_unit_label)),'');
 v_equipment:=nullif(lower(btrim(p_equipment_label)),'');
 -- Lock unchanged original source to serialize competing version append.
 perform 1 from foundation.event e where e.id=p_event_id for update;

 if v_site is null and v_unit is null then
   v_status:='MISSING_SCOPE';
 elsif v_site is null then
   select count(*),coalesce(jsonb_agg(u.id::text order by u.id),'[]'::jsonb)
     into v_n,v_candidates
    from identity.pilot_entity u
   where u.kind='unit' and u.normalized_label=v_unit;
   if v_n=0 then v_status:='UNKNOWN_UNIT';
   elsif v_n>1 then v_status:='AMBIGUOUS_UNIT';
   else
     select u.id,u.parent_id into v_unit_id,v_site_id
       from identity.pilot_entity u
      where u.kind='unit' and u.normalized_label=v_unit;
   end if;
 else
   select s.id into v_site_id from identity.pilot_entity s
    where s.kind='site' and s.parent_id is null
      and s.normalized_label=v_site;
   if v_site_id is null then
     v_status:='UNKNOWN_SITE';
   elsif v_unit is null then
     v_status:='MISSING_UNIT';
   else
     select u.id into v_unit_id from identity.pilot_entity u
     where u.kind='unit' and u.parent_id=v_site_id
       and u.normalized_label=v_unit;
     if v_unit_id is null then v_status:='UNKNOWN_UNIT'; end if;
   end if;
 end if;

 if v_status is null and v_unit_id is not null then
   if v_equipment is null then
     v_status:='RESOLVED_UNIT';
   else
     select eq.id into v_equipment_id from identity.pilot_entity eq
     where eq.kind='equipment' and eq.parent_id=v_unit_id
       and eq.normalized_label=v_equipment;
     if v_equipment_id is null then
       v_status:='UNKNOWN_EQUIPMENT';
     else
       v_status:='RESOLVED';
     end if;
   end if;
 end if;
 if v_status is null then
   raise exception 'Cannot resolve synthetic scope status' using errcode='P0001';
 end if;

 select * into v_previous from identity.pilot_scope_review r
  where r.event_id=p_event_id order by r.revision desc limit 1;
 if found
   and v_previous.reported_site is not distinct from v_site
   and v_previous.reported_unit is not distinct from v_unit
   and v_previous.reported_equipment is not distinct from v_equipment
   and v_previous.resolution_status=v_status
   and v_previous.site_id is not distinct from v_site_id
   and v_previous.unit_id is not distinct from v_unit_id
   and v_previous.equipment_id is not distinct from v_equipment_id
   and v_previous.candidate_ids=v_candidates
 then
   return query select v_previous.id,v_previous.revision,
     v_previous.resolution_status,v_previous.site_id,
     v_previous.unit_id,v_previous.equipment_id,
     v_previous.candidate_ids,'DUPLICATE'::text;
   return;
 end if;
 v_rev:=coalesce(v_previous.revision,0)+1;
 insert into identity.pilot_scope_review(
   event_id,revision,reported_site,reported_unit,reported_equipment,
   resolution_status,site_id,unit_id,equipment_id,candidate_ids
 ) values (
   p_event_id,v_rev,v_site,v_unit,v_equipment,
   v_status,v_site_id,v_unit_id,v_equipment_id,v_candidates
 ) returning id into v_id;

 return query select v_id,v_rev,v_status,v_site_id,v_unit_id,
   v_equipment_id,v_candidates,'RECORDED'::text;
end;
$function$;

-- identity.pilot_scope_latest(p_event_id uuid, p_limit integer)
CREATE OR REPLACE FUNCTION identity.pilot_scope_latest(p_event_id uuid DEFAULT NULL::uuid, p_limit integer DEFAULT 200)
 RETURNS TABLE(event_id uuid, source_ref text, review_id uuid, review_revision integer, resolution_status text, reported_site text, reported_unit text, reported_equipment text, site_id uuid, unit_id uuid, equipment_id uuid, candidate_ids jsonb, recorded_at timestamp with time zone)
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
begin
 if p_limit is null or p_limit not between 1 and 200 then
   raise exception 'Limit must be 1..200' using errcode='22023';
 end if;
 return query
 select e.id,e.source_ref,r.id,r.revision,r.resolution_status,
   r.reported_site,r.reported_unit,r.reported_equipment,
   r.site_id,r.unit_id,r.equipment_id,r.candidate_ids,r.recorded_at
 from identity.pilot_scope_review r
 join foundation.event e on e.id=r.event_id
 where (p_event_id is null or r.event_id=p_event_id)
  and not exists (
    select 1 from identity.pilot_scope_review newer
    where newer.event_id=r.event_id and newer.revision>r.revision
  )
 order by r.recorded_at,r.id limit p_limit;
end;
$function$;
