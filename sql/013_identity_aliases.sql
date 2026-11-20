-- Migration 013: explicit, scoped Identity aliases for ambiguous equipment mentions.
-- Generic identity relationship, not a maintenance-specific canonical job.
-- Aliases and event sources are immutable; no alias is inferred by similarity.
create table identity.entity_alias (
  id uuid primary key default gen_random_uuid(),
  entity_id uuid not null references identity.entity(id),
  alias_label text not null check(length(btrim(alias_label)) between 1 and 120),
  normalized_alias text generated always as (lower(btrim(alias_label))) stored,
  source_event_id uuid references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp(),
  constraint entity_alias_unique unique(entity_id,normalized_alias)
);
create index entity_alias_lookup on identity.entity_alias(normalized_alias,entity_id);

create function identity.add_alias(
  p_entity_id uuid,p_alias_label text,p_source_event_id uuid default null
) returns uuid
language plpgsql security invoker set search_path=''
as $body$
declare v_id uuid;
begin
  if p_entity_id is null
     or not exists(select 1 from identity.entity where id=p_entity_id)
     or p_alias_label is null
     or length(btrim(p_alias_label)) not between 1 and 120
     or (p_source_event_id is not null and not exists(
       select 1 from foundation.event e
       where e.id=p_source_event_id
         and e.raw_payload @> '{"synthetic":true}'::jsonb
     )) then
     raise exception 'Unknown entity, invalid alias or unverified source'
       using errcode='22023';
  end if;
  insert into identity.entity_alias(entity_id,alias_label,source_event_id)
  values(p_entity_id,btrim(p_alias_label),p_source_event_id)
  on conflict on constraint entity_alias_unique do nothing
  returning id into v_id;
  if v_id is null then
    select id into v_id from identity.entity_alias
     where entity_id=p_entity_id
       and normalized_alias=lower(btrim(p_alias_label));
  end if;
  if v_id is null then raise exception 'Alias registration requires retry'
       using errcode='40001';end if;
  return v_id;
end;
$body$;

-- Resolve within an explicit site/unit when known; ambiguous aliases
-- return ALL matching candidates rather than arbitrarily choosing one.
create function identity.resolve_mention(
 p_kind text,p_mention text,p_site_label text default null,p_unit_label text default null
) returns table(status text,candidate_count bigint,candidates jsonb)
language sql stable security invoker set search_path=''
as $body$
with matched as (
  select e.id,e.kind,e.label,
    case when e.kind='site' then e.label
         when e.kind='unit' then parent.label else grandparent.label end site_label,
    case when e.kind='equipment' then parent.label
         when e.kind='unit' then e.label else null end unit_label
  from identity.entity e
  left join identity.entity parent on parent.id=e.parent_id
  left join identity.entity grandparent on grandparent.id=parent.parent_id
  where e.kind=p_kind and (
    e.normalized_label=lower(btrim(p_mention))
    or exists(select 1 from identity.entity_alias a
      where a.entity_id=e.id and a.normalized_alias=lower(btrim(p_mention)))
  )
), scoped as (
  select * from matched m
  where (p_site_label is null or lower(btrim(m.site_label))=lower(btrim(p_site_label)))
    and (p_unit_label is null or lower(btrim(m.unit_label))=lower(btrim(p_unit_label)))
), collected as (
 select count(*) as n,
    coalesce(jsonb_agg(jsonb_build_object(
     'id',id,'kind',kind,'label',label,'site',site_label,'unit',unit_label)
     order by site_label,unit_label,label,id),'[]'::jsonb) as items
 from scoped
)
select case when n=0 then 'NONE'::text
            when n=1 then 'RESOLVED'::text
            else 'AMBIGUOUS'::text end,
 n,items from collected;
$body$;

create trigger entity_alias_immutable before update or delete
on identity.entity_alias for each row
execute function foundation.deny_canonical_mutation();
create trigger entity_alias_no_truncate before truncate
on identity.entity_alias for each statement
execute function foundation.deny_canonical_mutation();
alter table identity.entity_alias enable row level security;
alter table identity.entity_alias force row level security;
revoke all on identity.entity_alias from public,anon,authenticated,service_role;
revoke all on function identity.add_alias(uuid,text,uuid)
 from public,anon,authenticated,service_role;
revoke all on function identity.resolve_mention(text,text,text,text)
 from public,anon,authenticated,service_role;
