-- Migration 014: deterministic, read-only as-of reconstruction of a Work
-- claim from immutable review evidence. Does not alter historical claims.
create function work.claim_state_at(
  p_root_claim_id uuid,
  p_as_of timestamptz
) returns table(
  target_claim_id uuid,
  effective_claim_id uuid,
  current_state text,
  action_code text,
  summary text,
  correction_id uuid,
  active_contradictions bigint
)
language sql stable security invoker set search_path=''
as $body$
with base as (
  select * from work.claim
  where id=p_root_claim_id and interpreted_at<=p_as_of
), correction as (
 select r.* from work.claim_review r
 where r.target_claim_id=p_root_claim_id and r.review_kind='CORRECTION'
   and r.recorded_at<=p_as_of
 order by r.recorded_at desc,r.id desc limit 1
), contradictions as (
 select count(*) as n from work.claim_review r
 where r.target_claim_id=p_root_claim_id
   and r.review_kind='CONTRADICTION' and r.recorded_at<=p_as_of
   and r.prior_correction_id is not distinct from (select id from correction)
)
select b.id,coalesce(c.review_claim_id,b.id),
 case when conflict.n>0 then 'DISPUTED'::text
      when c.id is not null then 'CORRECTED'::text
      else 'ORIGINAL'::text end,
 effective.action_code,effective.summary,c.id,conflict.n
from base b left join correction c on true
join work.claim effective on effective.id=coalesce(c.review_claim_id,b.id)
cross join contradictions conflict;
$body$;
revoke all on function work.claim_state_at(uuid,timestamptz)
 from public,anon,authenticated,service_role;
