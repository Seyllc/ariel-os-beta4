-- Private predicate for retrieval. Evaluate each ancestor and the admitted source
-- baseline independently. Caller-supplied labels cannot weaken either check.
begin;
create function profile.retrieval_permitted(p_id uuid, p_purpose text, p_operation text)
returns boolean language sql stable set search_path='' as $$
 with recursive ancestry(id) as (
   select p_id
   union
   select edge.id from ancestry a join profile.contribution c on c.id=a.id
   cross join lateral (
     select c.parent_id as id where c.parent_id is not null
     union all
     select d.prior_id from profile.contribution_dependency d where d.contribution_id=c.id
   ) edge
 )
 select exists (
   select from profile.contribution root
   where root.id=p_id and root.owner_id=profile.current_owner() and root.lane='synthetic'
     and p_operation in ('RECOGNIZE','ACCESS','USE')
     and not profile.excluded(root.owner_id,root.claim_id,array[root.id],p_purpose)
     and not exists (
       select from ancestry a join profile.contribution c on c.id=a.id
       where c.owner_id<>root.owner_id or c.lane<>root.lane
         or not exists (select from profile.evidence e where e.contribution_id=c.id)
         or exists (
           select from profile.evidence e
           left join profile.fixture_source f on f.event_id=e.fixture_event_id
             and f.owner_id=c.owner_id and f.lane=c.lane
           where e.contribution_id=c.id and (
             f.event_id is null or
             profile.policy_allowed(c.owner_id,c.lane,f.domain,'NATURAL_OBSERVATION','NORMAL',p_purpose,p_operation) is not true or
             profile.policy_allowed(c.owner_id,c.lane,f.domain,'NATURAL_OBSERVATION',c.sensitivity,p_purpose,p_operation) is not true
           )
         )
     )
 )
$$;
revoke all on function profile.retrieval_permitted(uuid,text,text) from public,anon,authenticated,service_role;
commit;
