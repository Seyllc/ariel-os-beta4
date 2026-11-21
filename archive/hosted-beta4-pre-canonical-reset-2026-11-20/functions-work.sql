-- ARIEL OS BETA 4 PRE-RESET SCHEMA FUNCTION DEFINITIONS (work)
-- Snapshot for REFERENCE ONLY, not a runnable migration or source of credentials.
-- Captured before canonical 001-011 reset on 2026-11-20.
-- All old pilot_ functions, including dead paths, preserved verbatim.

-- work.pilot_after_claim_review()
CREATE OR REPLACE FUNCTION work.pilot_after_claim_review()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
 if new.source_interpretation_id is not null and exists (
   select 1 from foundation.pilot_interpretation i
   where i.id=new.source_interpretation_id
     and i.interpretation ? 'claim_review'
 ) then
   perform work.pilot_try_claim_review(new.source_interpretation_id);
 end if;
 return null;
end;
$function$;

-- work.pilot_after_interpretation_review()
CREATE OR REPLACE FUNCTION work.pilot_after_interpretation_review()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
 if new.interpretation ? 'claim_review' then
   perform work.pilot_try_claim_review(new.id);
 end if;
 return null;
end;
$function$;

-- work.pilot_apply_claim_review(p_interpretation_id uuid)
CREATE OR REPLACE FUNCTION work.pilot_apply_claim_review(p_interpretation_id uuid)
 RETURNS TABLE(review_id uuid, receipt_status text)
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
 v_interpretation foundation.pilot_interpretation%rowtype;
 v_payload jsonb;
 v_target work.pilot_claim%rowtype;
 v_evidence work.pilot_claim%rowtype;
 v_previous work.pilot_claim_review%rowtype;
 v_current_correction uuid;
 v_expected_correction uuid;
 v_kind text;
 v_reason text;
 v_target_id uuid;
 v_id uuid;
begin
 select * into v_interpretation from foundation.pilot_interpretation
  where id=p_interpretation_id;
 if not found then
  raise exception 'Unknown interpretation' using errcode='22023';
 end if;
 v_payload:=v_interpretation.interpretation->'claim_review';
 if v_payload is null then
  return query select null::uuid,'NOT_REVIEW'::text;
  return;
 end if;
 if jsonb_typeof(v_payload) is distinct from 'object'
   or v_interpretation.interpretation->>'domain'<>'work'
   or jsonb_typeof(v_payload->'target_claim_id') is distinct from 'string'
   or jsonb_typeof(v_payload->'kind') is distinct from 'string'
   or v_payload->>'kind' not in ('CORRECTION','CONTRADICTION')
   or jsonb_typeof(v_payload->'reason') is distinct from 'string'
   or length(btrim(v_payload->>'reason')) not between 1 and 500
   or (v_payload ? 'expected_current_review_id'
      and jsonb_typeof(v_payload->'expected_current_review_id')
          not in ('null','string')) then
  raise exception 'Invalid explicit claim review envelope'
   using errcode='22023';
 end if;
 v_target_id:=(v_payload->>'target_claim_id')::uuid;
 v_kind:=v_payload->>'kind';
 v_reason:=btrim(v_payload->>'reason');
 if v_payload->>'expected_current_review_id' is not null then
   v_expected_correction:=(v_payload->>'expected_current_review_id')::uuid;
 end if;

 -- Serialize competing review requests on a stable *root claim*.
 select * into v_target from work.pilot_claim
  where id=v_target_id for update;
 if not found then
   raise exception 'Target Work claim does not exist' using errcode='22023';
 end if;
 if v_target.site_id is null or v_target.unit_id is null
    or exists(select 1 from work.pilot_claim_review r
              where r.review_claim_id=v_target.id)
    or exists(select 1 from foundation.pilot_interpretation i
              where i.id=v_target.source_interpretation_id
                and i.interpretation ? 'claim_review') then
   raise exception 'Review must target a scoped root claim, not another review'
     using errcode='22023';
 end if;

 select * into v_previous from work.pilot_claim_review
  where review_interpretation_id=p_interpretation_id;
 if found then
   if v_previous.target_claim_id is distinct from v_target_id
     or v_previous.review_kind is distinct from v_kind
     or v_previous.reason is distinct from v_reason then
      raise exception 'Conflicting review replay' using errcode='23505';
   end if;
   return query select v_previous.id,'DUPLICATE'::text;
   return;
 end if;

 -- F3 may still be awaiting an identity. Keep the interpretation durable;
 -- the Work-claim INSERT trigger will retry this review later.
 select * into v_evidence from work.pilot_claim
  where source_event_id=v_interpretation.event_id
    and source_interpretation_id=p_interpretation_id;
 if not found then
   return query select null::uuid,'WAITING_WORK'::text;
   return;
 end if;
 if v_evidence.id=v_target.id
   or v_evidence.source_event_id=v_target.source_event_id
   or v_evidence.site_id is distinct from v_target.site_id
   or v_evidence.unit_id is distinct from v_target.unit_id
   or v_evidence.equipment_id is distinct from v_target.equipment_id
   or not exists(
    select 1 from foundation.event e
    where e.id=v_evidence.source_event_id
      and e.raw_payload @> '{"synthetic":true}'::jsonb
   )
   or not exists(
    select 1 from foundation.event e
    where e.id=v_target.source_event_id
      and e.raw_payload @> '{"synthetic":true}'::jsonb
   ) then
   raise exception 'Review evidence must be separate, synthetic and same scoped asset'
      using errcode='22023';
 end if;

 -- Latest in the linear correction chain; target lock serializes appends.
 select r.id into v_current_correction
   from work.pilot_claim_review r
  where r.target_claim_id=v_target_id and r.review_kind='CORRECTION'
  order by r.recorded_at desc,r.id desc limit 1;
 if v_current_correction is distinct from v_expected_correction then
   raise exception 'Stale or incorrect expected current correction'
      using errcode='23505';
 end if;
 insert into work.pilot_claim_review(
    target_claim_id,review_claim_id,review_interpretation_id,
    review_kind,prior_correction_id,reason
 ) values(
    v_target_id,v_evidence.id,p_interpretation_id,
    v_kind,v_current_correction,v_reason
 ) returning id into v_id;
 return query select v_id,'RECORDED'::text;
end;
$function$;

-- work.pilot_apply_versioned(p_event_id uuid, p_interpretation_id uuid, p_site_id uuid, p_unit_id uuid, p_equipment_id uuid)
CREATE OR REPLACE FUNCTION work.pilot_apply_versioned(p_event_id uuid, p_interpretation_id uuid, p_site_id uuid, p_unit_id uuid, p_equipment_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(claim_id uuid, receipt_status text)
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
$function$;

-- work.pilot_claim_review_history(p_target_claim_id uuid)
CREATE OR REPLACE FUNCTION work.pilot_claim_review_history(p_target_claim_id uuid)
 RETURNS TABLE(review_id uuid, review_kind text, review_claim_id uuid, review_interpretation_id uuid, prior_correction_id uuid, reason text, evidence_event_id uuid, evidence_raw_text text, evidence_action text, evidence_summary text, recorded_at timestamp with time zone)
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 select r.id,r.review_kind,r.review_claim_id,r.review_interpretation_id,
        r.prior_correction_id,r.reason,c.source_event_id,e.raw_text,
        c.action_code,c.summary,r.recorded_at
 from work.pilot_claim_review r
 join work.pilot_claim c on c.id=r.review_claim_id
 join foundation.event e on e.id=c.source_event_id
 where r.target_claim_id=p_target_claim_id
 order by r.recorded_at,r.id;
$function$;

-- work.pilot_current_claims(p_site text, p_unit text, p_equipment text)
CREATE OR REPLACE FUNCTION work.pilot_current_claims(p_site text DEFAULT NULL::text, p_unit text DEFAULT NULL::text, p_equipment text DEFAULT NULL::text)
 RETURNS TABLE(target_claim_id uuid, current_claim_id uuid, current_correction_id uuid, current_state text, current_category text, current_action text, current_summary text, site text, unit text, equipment text, active_contradictions bigint, total_review_events bigint)
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
select base.id,coalesce(curr.review_claim_id,base.id),curr.id,
  case when coalesce(active_conflicts.n,0)>0 then 'DISPUTED'::text
       when curr.id is not null then 'CORRECTED'::text
       else 'ORIGINAL'::text end,
  effective.repair_category,effective.action_code,effective.summary,
  s.label,u.label,eq.label,
  coalesce(active_conflicts.n,0)::bigint,
  (select count(*) from work.pilot_claim_review all_reviews
    where all_reviews.target_claim_id=base.id)
from work.pilot_claim base
join identity.pilot_entity s on s.id=base.site_id
join identity.pilot_entity u on u.id=base.unit_id
left join identity.pilot_entity eq on eq.id=base.equipment_id
left join lateral (
 select r.id,r.review_claim_id
 from work.pilot_claim_review r
 where r.target_claim_id=base.id and r.review_kind='CORRECTION'
 order by r.recorded_at desc,r.id desc limit 1
) curr on true
join work.pilot_claim effective
 on effective.id=coalesce(curr.review_claim_id,base.id)
left join lateral (
 select count(*) as n from work.pilot_claim_review conflict
 where conflict.target_claim_id=base.id
   and conflict.review_kind='CONTRADICTION'
   and conflict.prior_correction_id is not distinct from curr.id
) active_conflicts on true
where not exists(
 select 1 from foundation.pilot_interpretation i
 where i.id=base.source_interpretation_id
   and i.interpretation ? 'claim_review'
)
and (p_site is null or s.normalized_label=lower(btrim(p_site)))
and (p_unit is null or u.normalized_label=lower(btrim(p_unit)))
and (p_equipment is null
  or eq.normalized_label=lower(btrim(p_equipment)))
order by base.interpreted_at,base.id
limit 200;
$function$;

-- work.pilot_history(p_site_label text, p_unit_label text, p_equipment_label text)
CREATE OR REPLACE FUNCTION work.pilot_history(p_site_label text, p_unit_label text, p_equipment_label text DEFAULT NULL::text)
 RETURNS TABLE(source_event_id uuid, category text, action text, summary text, site text, unit text, equipment text, original_text text, event_recorded_at timestamp with time zone, interpreted_at timestamp with time zone)
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
select e.id, c.repair_category, c.action_code, c.summary,
       s.label,u.label,eq.label,e.raw_text,e.recorded_at,c.interpreted_at
from work.pilot_claim c
join foundation.event e on e.id=c.source_event_id
join identity.pilot_entity s on s.id=c.site_id and s.kind='site'
join identity.pilot_entity u on u.id=c.unit_id and u.kind='unit'
left join identity.pilot_entity eq on eq.id=c.equipment_id and eq.kind='equipment'
where s.normalized_label=lower(btrim(p_site_label))
  and u.normalized_label=lower(btrim(p_unit_label))
  and (p_equipment_label is null or eq.normalized_label=lower(btrim(p_equipment_label)))
order by e.recorded_at,e.id;
$function$;

-- work.pilot_interpret(p_event_id uuid, p_category text, p_action text, p_summary text, p_site_id uuid, p_unit_id uuid, p_equipment_id uuid)
CREATE OR REPLACE FUNCTION work.pilot_interpret(p_event_id uuid, p_category text, p_action text, p_summary text, p_site_id uuid DEFAULT NULL::uuid, p_unit_id uuid DEFAULT NULL::uuid, p_equipment_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(claim_id uuid, receipt_status text, link_status text)
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v_id uuid; v_existing work.pilot_claim%rowtype;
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
        select kind into v_site from identity.pilot_entity where id=p_site_id;
        if v_site is distinct from 'site' then
            raise exception 'Invalid site' using errcode='22023';
        end if;
    end if;
    if p_unit_id is not null then
        select kind into v_unit from identity.pilot_entity
          where id=p_unit_id and parent_id=p_site_id;
        if v_unit is distinct from 'unit' then
            raise exception 'Unit not registered under this site'
                using errcode='22023';
        end if;
    end if;
    if p_equipment_id is not null then
        select kind into v_equipment from identity.pilot_entity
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

    insert into work.pilot_claim
        (source_event_id,repair_category,action_code,summary,
         site_id,unit_id,equipment_id)
    values (p_event_id,btrim(p_category),btrim(p_action),btrim(p_summary),
            p_site_id,p_unit_id,p_equipment_id)
    on conflict (source_event_id) do nothing
    returning id into v_id;

    if v_id is not null then
        return query select v_id,'INTERPRETED'::text,v_link;
        return;
    end if;

    select * into v_existing from work.pilot_claim where source_event_id=p_event_id;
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
$function$;

-- work.pilot_on_interpretation_insert()
CREATE OR REPLACE FUNCTION work.pilot_on_interpretation_insert()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  v_state text;
  v_message text;
begin
  begin
    perform work.pilot_process_pending_interpretation(new.id);
  exception when others then
    get stacked diagnostics v_state=returned_sqlstate,v_message=message_text;
    begin
      insert into work.pilot_pending_failure(
        source_interpretation_id,sqlstate,error_message
      ) values(new.id,v_state,left(v_message,500))
      on conflict(source_interpretation_id) do nothing;
    exception when others then
      -- Do not lose the newly submitted interpretation.
      null;
    end;
  end;
  return null;
end;
$function$;

-- work.pilot_operational_receipts(p_event_id uuid, p_limit integer)
CREATE OR REPLACE FUNCTION work.pilot_operational_receipts(p_event_id uuid DEFAULT NULL::uuid, p_limit integer DEFAULT 200)
 RETURNS TABLE(event_id uuid, source_ref text, technical_state text, interpretation_id uuid, interpretation_revision integer, domain_status text, domain_effect text, work_claim_id uuid, review_id uuid, created_pending_count bigint, resolved_pending_count bigint, error_sqlstate text, error_message text, recorded_at timestamp with time zone)
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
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
          when p.technical_state in ('WAITING_INTERPRETATION','WAITING_IDENTITY')
            then p.technical_state
          else 'NONE'::text
        end,
        claim.id,review.id,opened.n,closed.n,
        coalesce(fr.sqlstate,fp.sqlstate,p.incident_reason->>'sqlstate'),
        coalesce(fr.error_message,fp.error_message,p.incident_reason->>'message'),
        e.recorded_at
 from foundation.event e
 join foundation.event_processing p on p.event_id=e.id
 left join foundation.pilot_interpretation i on i.event_id=e.id
 left join work.pilot_claim claim on claim.source_event_id=e.id
   and (
     claim.source_interpretation_id=i.id
     or (i.id is null and claim.source_interpretation_id is null)
   )
 left join work.pilot_claim_review review
   on review.review_interpretation_id=i.id
 left join work.pilot_claim_review_failure fr
   on fr.review_interpretation_id=i.id
 left join work.pilot_pending_failure fp
   on fp.source_interpretation_id=i.id
 left join lateral (
   select count(*) n from work.pilot_pending x
   where x.source_interpretation_id=i.id
 ) opened on true
 left join lateral (
   select count(*) n from work.pilot_pending_closure x
   where x.resolution_interpretation_id=i.id
 ) closed on true
 where (p_event_id is null or e.id=p_event_id)
 order by e.recorded_at,e.id,i.revision nulls first
 limit p_limit;
end;
$function$;

-- work.pilot_pending_list(p_status text, p_site text, p_unit text, p_equipment text)
CREATE OR REPLACE FUNCTION work.pilot_pending_list(p_status text DEFAULT 'OPEN'::text, p_site text DEFAULT NULL::text, p_unit text DEFAULT NULL::text, p_equipment text DEFAULT NULL::text)
 RETURNS TABLE(pending_id uuid, pending_key text, pending_label text, status text, site text, unit text, equipment text, source_event_id uuid, source_interpretation_id uuid, opened_at timestamp with time zone, resolution_event_id uuid, resolution_interpretation_id uuid, closed_at timestamp with time zone)
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
begin
 if p_status is not null and p_status not in ('OPEN','RESOLVED','ALL') then
   raise exception 'Status must be OPEN, RESOLVED or ALL'
      using errcode='22023';
 end if;
 return query
   select q.id,q.pending_key,q.pending_label,
     case when c.id is null then 'OPEN'::text else 'RESOLVED'::text end,
     q.site_label,q.unit_label,q.equipment_label,
     q.source_event_id,q.source_interpretation_id,q.opened_at,
     c.resolution_event_id,c.resolution_interpretation_id,c.closed_at
   from work.pilot_pending q
   left join work.pilot_pending_closure c on c.pending_id=q.id
   where (
     p_status is null or p_status='ALL'
     or (p_status='OPEN' and c.id is null)
     or (p_status='RESOLVED' and c.id is not null)
   )
   and (p_site is null or lower(btrim(q.site_label))=lower(btrim(p_site)))
   and (p_unit is null or lower(btrim(q.unit_label))=lower(btrim(p_unit)))
   and (p_equipment is null
        or lower(btrim(q.equipment_label))=lower(btrim(p_equipment)))
   order by q.opened_at,q.id limit 200;
end;
$function$;

-- work.pilot_process_pending_interpretation(p_interpretation_id uuid)
CREATE OR REPLACE FUNCTION work.pilot_process_pending_interpretation(p_interpretation_id uuid)
 RETURNS TABLE(new_pending_count integer, new_resolution_count integer)
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  v_interp foundation.pilot_interpretation%rowtype;
  v_origin foundation.event%rowtype;
  v_raw jsonb;
  v_item jsonb;
  v_text text;
  v_key text;
  v_count integer:=0;
  v_closed integer:=0;
  v_resolution_id uuid;
  v_receipt text;
begin
  select * into v_interp from foundation.pilot_interpretation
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
      insert into work.pilot_pending(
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
        from work.pilot_resolve_pending(
          (v_item #>> '{}')::uuid,v_interp.id
        ) r;
      if v_receipt='RESOLVED' then v_closed:=v_closed+1; end if;
    end loop;
  end if;
  return query select v_count,v_closed;
end;
$function$;

-- work.pilot_reconcile_claim_reviews(p_limit integer)
CREATE OR REPLACE FUNCTION work.pilot_reconcile_claim_reviews(p_limit integer DEFAULT 25)
 RETURNS TABLE(interpretation_id uuid, review_receipt text)
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v_id uuid;
begin
 if p_limit is null or p_limit not between 1 and 100 then
   raise exception 'Limit must be 1..100' using errcode='22023';
 end if;
 for v_id in
   select i.id from foundation.pilot_interpretation i
   join work.pilot_claim c on c.source_event_id=i.event_id
      and c.source_interpretation_id=i.id
   where i.interpretation ? 'claim_review'
     and not exists(select 1 from work.pilot_claim_review r
                    where r.review_interpretation_id=i.id)
     and not exists(select 1 from work.pilot_claim_review_failure f
                    where f.review_interpretation_id=i.id)
   order by i.recorded_at,i.id limit p_limit
 loop
   interpretation_id:=v_id;
   review_receipt:=work.pilot_try_claim_review(v_id);
   return next;
 end loop;
end;
$function$;

-- work.pilot_reconcile_pending(p_limit integer)
CREATE OR REPLACE FUNCTION work.pilot_reconcile_pending(p_limit integer DEFAULT 25)
 RETURNS TABLE(source_interpretation_id uuid, added integer, closed integer)
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v_id uuid; v_a integer; v_b integer;
begin
 if p_limit is null or p_limit not between 1 and 100 then
   raise exception 'Limit must be 1..100' using errcode='22023';
 end if;
 for v_id in
   select i.id from foundation.pilot_interpretation i
   where i.interpretation->>'domain'='work'
     and jsonb_typeof(i.interpretation->'pending')='array'
     and exists(
       select 1 from jsonb_array_elements_text(i.interpretation->'pending') t(key)
       where not exists(
         select 1 from work.pilot_pending q
         where q.source_event_id=i.event_id
           and q.pending_key=lower(btrim(t.key))
       )
     )
   order by i.recorded_at,i.id
   limit p_limit
 loop
   source_interpretation_id:=v_id;
   select r.new_pending_count,r.new_resolution_count into v_a,v_b
     from work.pilot_process_pending_interpretation(v_id) r;
   added:=v_a;closed:=v_b;
   return next;
 end loop;
end;
$function$;

-- work.pilot_resolve_pending(p_pending_id uuid, p_resolution_interpretation_id uuid)
CREATE OR REPLACE FUNCTION work.pilot_resolve_pending(p_pending_id uuid, p_resolution_interpretation_id uuid)
 RETURNS TABLE(resolution_id uuid, receipt_status text)
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  v_pending work.pilot_pending%rowtype;
  v_interpretation foundation.pilot_interpretation%rowtype;
  v_previous work.pilot_pending_closure%rowtype;
  v_new uuid;
  v_site text;
  v_unit text;
  v_equipment text;
  v_resolution_site text;
  v_resolution_unit text;
  v_resolution_equipment text;
begin
  select * into v_pending from work.pilot_pending
   where id=p_pending_id;
  if not found then
    raise exception 'Unknown pilot pending' using errcode='22023';
  end if;

  select * into v_interpretation from foundation.pilot_interpretation
   where id=p_resolution_interpretation_id;
  if not found
     or v_interpretation.interpretation->>'domain'<>'work'
     or v_interpretation.event_id=v_pending.source_event_id
     or not exists(select 1 from foundation.event e
        where e.id=v_pending.source_event_id
          and e.raw_payload @> '{"synthetic":true}'::jsonb)
     or not exists(select 1 from foundation.event e
        where e.id=v_interpretation.event_id
          and e.raw_payload @> '{"synthetic":true}'::jsonb)
     or jsonb_typeof(v_interpretation.interpretation->'resolved_pending_ids')
       is distinct from 'array'
     or not (
       v_interpretation.interpretation->'resolved_pending_ids'
         @> jsonb_build_array(p_pending_id::text)
     )
  then
    raise exception 'Closure requires distinct synthetic Work evidence and explicit pending id'
      using errcode='22023';
  end if;

  -- Fail closed when scope is incomplete. A site-only event cannot prove
  -- which unit/equipment a later closure applies to.
  v_site:=nullif(lower(btrim(v_pending.site_label)),'');
  v_unit:=nullif(lower(btrim(v_pending.unit_label)),'');
  v_equipment:=nullif(lower(btrim(v_pending.equipment_label)),'');
  v_resolution_site:=nullif(lower(btrim(v_interpretation.interpretation #>> '{facts,site}')),'');
  v_resolution_unit:=nullif(lower(btrim(v_interpretation.interpretation #>> '{facts,unit}')),'');
  v_resolution_equipment:=nullif(lower(btrim(v_interpretation.interpretation #>> '{facts,equipment}')),'');

  if v_site is null or v_unit is null
     or v_resolution_site is null or v_resolution_unit is null
     or v_site is distinct from v_resolution_site
     or v_unit is distinct from v_resolution_unit
     or v_equipment is distinct from v_resolution_equipment then
    raise exception 'Pending closure scope mismatch or incomplete origin: same site/unit/equipment required'
      using errcode='22023';
  end if;

  -- Preserve the existing immutable, idempotent closure semantics.
  insert into work.pilot_pending_closure(
    pending_id,resolution_event_id,resolution_interpretation_id,resolution_summary
  ) values(
    p_pending_id,v_interpretation.event_id,v_interpretation.id,
    v_interpretation.interpretation->>'summary'
  )
  on conflict(pending_id) do nothing
  returning id into v_new;
  if v_new is not null then
    return query select v_new,'RESOLVED'::text;
    return;
  end if;

  select * into v_previous from work.pilot_pending_closure
   where pending_id=p_pending_id;
  if v_previous.id is null then
    raise exception 'Concurrent resolution requires retry' using errcode='40001';
  end if;
  if v_previous.resolution_interpretation_id is distinct from
      p_resolution_interpretation_id then
    raise exception 'Already resolved with different evidence'
      using errcode='23505';
  end if;
  return query select v_previous.id,'DUPLICATE'::text;
end;
$function$;

-- work.pilot_try_claim_review(p_interpretation_id uuid)
CREATE OR REPLACE FUNCTION work.pilot_try_claim_review(p_interpretation_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v_status text; v_sqlstate text; v_message text;
begin
 begin
   select q.receipt_status into v_status
     from work.pilot_apply_claim_review(p_interpretation_id) q;
   return v_status;
 exception when others then
   get stacked diagnostics v_sqlstate=returned_sqlstate,
                           v_message=message_text;
   begin
     insert into work.pilot_claim_review_failure(
      review_interpretation_id,sqlstate,error_message
     ) values(p_interpretation_id,v_sqlstate,left(v_message,500))
     on conflict(review_interpretation_id) do nothing;
   exception when others then
     null;
   end;
   return 'INCIDENT';
 end;
end;
$function$;
