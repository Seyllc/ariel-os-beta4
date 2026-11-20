-- Ariel OS Beta 4 — F5: append-only Work correction vs contradiction.
-- Synthetic-only, interoperable across connected agents. No F0–F4 mutation.
-- Correction changes the *derived current projection*, never the historical claim.
-- A contradiction records disagreement and never chooses a winner by recency.

create table work.pilot_claim_review (
  id uuid primary key default gen_random_uuid(),
  target_claim_id uuid not null references work.pilot_claim(id),
  review_claim_id uuid not null unique references work.pilot_claim(id),
  review_interpretation_id uuid not null unique
    references foundation.pilot_interpretation(id),
  review_kind text not null check (review_kind in ('CORRECTION','CONTRADICTION')),
  prior_correction_id uuid references work.pilot_claim_review(id),
  reason text not null check (length(btrim(reason)) between 1 and 500),
  recorded_at timestamptz not null default clock_timestamp(),
  constraint pilot_claim_review_not_self check (review_claim_id<>target_claim_id)
);
-- One initial correction per root, then one child per preceding correction.
-- A stale correction cannot branch into a second "current" truth.
create unique index pilot_review_initial_correction_unique
  on work.pilot_claim_review(target_claim_id)
  where review_kind='CORRECTION' and prior_correction_id is null;
create unique index pilot_review_next_correction_unique
  on work.pilot_claim_review(prior_correction_id)
  where review_kind='CORRECTION' and prior_correction_id is not null;
create index pilot_claim_review_target_idx
  on work.pilot_claim_review(target_claim_id,recorded_at,id);

create table work.pilot_claim_review_failure (
  review_interpretation_id uuid primary key
    references foundation.pilot_interpretation(id),
  sqlstate text not null check (sqlstate ~ '^[A-Z0-9]{5}$'),
  error_message text not null check(length(error_message)<=500),
  recorded_at timestamptz not null default clock_timestamp()
);

create function work.pilot_apply_claim_review(
 p_interpretation_id uuid
) returns table(review_id uuid, receipt_status text)
language plpgsql security invoker set search_path=''
as $body$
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
$body$;

-- Automatic dispatch is safe if F3 has not emitted the new Work claim yet.
-- Every error is preserved without rolling back source capture/interpretation.
create function work.pilot_try_claim_review(p_interpretation_id uuid)
returns text
language plpgsql security invoker set search_path=''
as $body$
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
$body$;

-- PostgreSQL fires same-kind triggers alphabetically; the F3
-- "pilot_auto_apply_interpretation" fires before this F5 trigger.
create function work.pilot_after_interpretation_review()
returns trigger
language plpgsql security invoker set search_path=''
as $body$
begin
 if new.interpretation ? 'claim_review' then
   perform work.pilot_try_claim_review(new.id);
 end if;
 return null;
end;
$body$;
create trigger pilot_review_after_interpretation
after insert on foundation.pilot_interpretation
for each row execute function work.pilot_after_interpretation_review();

-- When F3 initially waited for Identity, its later Work INSERT wakes F5.
create function work.pilot_after_claim_review()
returns trigger
language plpgsql security invoker set search_path=''
as $body$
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
$body$;
create trigger pilot_review_after_work_claim
after insert on work.pilot_claim
for each row execute function work.pilot_after_claim_review();

-- Current projection never mutates historical claims and excludes
-- supporting correction/dispute events from "independent root" results.
create function work.pilot_current_claims(
  p_site text default null,
  p_unit text default null,
  p_equipment text default null
) returns table (
  target_claim_id uuid,
  current_claim_id uuid,
  current_correction_id uuid,
  current_state text,
  current_category text,
  current_action text,
  current_summary text,
  site text,
  unit text,
  equipment text,
  active_contradictions bigint,
  total_review_events bigint
)
language sql stable security invoker set search_path=''
as $body$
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
$body$;

create function work.pilot_claim_review_history(p_target_claim_id uuid)
returns table(
  review_id uuid,
  review_kind text,
  review_claim_id uuid,
  review_interpretation_id uuid,
  prior_correction_id uuid,
  reason text,
  evidence_event_id uuid,
  evidence_raw_text text,
  evidence_action text,
  evidence_summary text,
  recorded_at timestamptz
)
language sql stable security invoker set search_path=''
as $body$
 select r.id,r.review_kind,r.review_claim_id,r.review_interpretation_id,
        r.prior_correction_id,r.reason,c.source_event_id,e.raw_text,
        c.action_code,c.summary,r.recorded_at
 from work.pilot_claim_review r
 join work.pilot_claim c on c.id=r.review_claim_id
 join foundation.event e on e.id=c.source_event_id
 where r.target_claim_id=p_target_claim_id
 order by r.recorded_at,r.id;
$body$;

-- Explicit reconciliation of historical, still-pending review interpretations.
create function work.pilot_reconcile_claim_reviews(p_limit integer default 25)
returns table(
 interpretation_id uuid,
 review_receipt text
)
language plpgsql security invoker set search_path=''
as $body$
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
$body$;

create trigger pilot_claim_review_immutable before update or delete
 on work.pilot_claim_review for each row
 execute function foundation.deny_canonical_mutation();
create trigger pilot_claim_review_no_truncate before truncate
 on work.pilot_claim_review for each statement
 execute function foundation.deny_canonical_mutation();
create trigger pilot_claim_review_failure_immutable before update or delete
 on work.pilot_claim_review_failure for each row
 execute function foundation.deny_canonical_mutation();
create trigger pilot_claim_review_failure_no_truncate before truncate
 on work.pilot_claim_review_failure for each statement
 execute function foundation.deny_canonical_mutation();

alter table work.pilot_claim_review enable row level security;
alter table work.pilot_claim_review force row level security;
alter table work.pilot_claim_review_failure enable row level security;
alter table work.pilot_claim_review_failure force row level security;
revoke all on work.pilot_claim_review,work.pilot_claim_review_failure
 from public,anon,authenticated,service_role;
revoke all on function work.pilot_apply_claim_review(uuid)
 from public,anon,authenticated,service_role;
revoke all on function work.pilot_try_claim_review(uuid)
 from public,anon,authenticated,service_role;
revoke all on function work.pilot_after_interpretation_review()
 from public,anon,authenticated,service_role;
revoke all on function work.pilot_after_claim_review()
 from public,anon,authenticated,service_role;
revoke all on function work.pilot_current_claims(text,text,text)
 from public,anon,authenticated,service_role;
revoke all on function work.pilot_claim_review_history(uuid)
 from public,anon,authenticated,service_role;
revoke all on function work.pilot_reconcile_claim_reviews(integer)
 from public,anon,authenticated,service_role;
