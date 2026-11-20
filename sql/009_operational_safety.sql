-- Canonical clean-build migration 009 / Ariel OS Beta 4.
-- Synthetic acceptance only until owner authorizes real data.
-- Rebuilt from verified experimental lineage; no production data copied.
-- Ariel OS Beta 4 — P0 hardening, 2026-11-20.
-- H1 F4 closes only within the EXACT same reported synthetic scope.
-- H2 F5 semantic outcome is distinct from Foundation technical processing.
-- Replaces one private function and adds a private read-only per-interpretation
-- receipt. No Foundation event, Work claim, or historical evidence is rewritten.
-- Depends on all eight Beta 4 F0–F5 pilot migrations.
-- NEVER deploy this SQL to Beta 3 or a real-data project.

create or replace function work.resolve_pending(
    p_pending_id uuid,
    p_resolution_interpretation_id uuid
) returns table(resolution_id uuid,receipt_status text)
language plpgsql security invoker set search_path=''
as $body$
declare
  v_pending work.pending%rowtype;
  v_interpretation foundation.interpretation%rowtype;
  v_previous work.pending_closure%rowtype;
  v_new uuid;
  v_site text;
  v_unit text;
  v_equipment text;
  v_resolution_site text;
  v_resolution_unit text;
  v_resolution_equipment text;
begin
  select * into v_pending from work.pending
   where id=p_pending_id;
  if not found then
    raise exception 'Unknown pilot pending' using errcode='22023';
  end if;

  select * into v_interpretation from foundation.interpretation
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
  insert into work.pending_closure(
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

  select * into v_previous from work.pending_closure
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
$body$;

-- An event may be technically DONE although a Work correction or pending
-- closure was rejected by F4/F5. An agent MUST consult this per-version
-- receipt before reporting an action as successfully applied.
--
-- A single event can have multiple immutable interpretation versions.
-- Returning one row PER interpretation avoids hiding a rejected version
-- behind an earlier successful one. Source-only events still return a row
-- with interpretation_id NULL. "APPLIED" here means a DB Work effect
-- was recorded; it never certifies a physical real-world repair.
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
  recorded_at timestamptz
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
 left join foundation.interpretation i on i.event_id=e.id
 left join work.claim claim on claim.source_event_id=e.id
   and (
     claim.source_interpretation_id=i.id
     or (i.id is null and claim.source_interpretation_id is null)
   )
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

revoke all on function work.resolve_pending(uuid,uuid)
  from public,anon,authenticated,service_role;
revoke all on function work.operational_receipts(uuid,integer)
  from public,anon,authenticated,service_role;
