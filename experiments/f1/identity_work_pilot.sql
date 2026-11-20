-- Ariel OS Beta 4 — F1 pilot: Identity + Work MINIMUM VERTICAL SLICE
-- Connected ChatGPT Supabase plugin, synthetic fixtures only.
-- Depends on deployed Foundation migration beta4_f0_foundation_capture_pilot.
-- Does NOT install agent-auth lab, a worker, semantic APPLIED receipts,
-- or canonical production Identity/Work. Do not copy real tenant data.
-- Pilot tables are deliberately named "pilot_*" to avoid falsely promoting
-- test records into canonical identity/work registries.

create schema identity;
create schema work;
revoke all on schema identity, work from public;

-- Scoped, explicit, synthetic referents; never infer existence by suffix.
create table identity.pilot_entity (
    id uuid primary key default gen_random_uuid(),
    kind text not null check (kind in ('site','unit','equipment')),
    parent_id uuid references identity.pilot_entity(id),
    label text not null check (length(btrim(label)) between 1 and 120),
    normalized_label text generated always as (lower(btrim(label))) stored,
    synthetic boolean not null default true check (synthetic),
    recorded_at timestamptz not null default clock_timestamp(),
    constraint pilot_entity_parent_shape check (
        (kind='site' and parent_id is null) or
        (kind in ('unit','equipment') and parent_id is not null)
    ),
    constraint pilot_entity_scoped_unique
      unique nulls not distinct (kind,parent_id,normalized_label)
);

create function identity.pilot_register(
    p_kind text, p_label text, p_parent_id uuid default null
) returns uuid
language plpgsql security invoker set search_path = ''
as $body$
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
$body$;

-- Identical unit labels under different sites are AMBIGUOUS, not merged.
create function identity.pilot_resolve(
    p_kind text, p_label text, p_site_label text default null
) returns table(status text, candidate_count bigint, candidates jsonb)
language sql stable security invoker set search_path = ''
as $body$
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
$body$;

-- A structured assertion derived explicitly by the agent from a synthetic
-- source event. It is NOT a verified physical repair and NOT an automatic NLP.
-- Work keeps only identity references, not duplicate site->unit FKs.
create table work.pilot_claim (
    id uuid primary key default gen_random_uuid(),
    source_event_id uuid not null unique references foundation.event(id),
    repair_category text not null check (length(btrim(repair_category)) between 1 and 80),
    action_code text not null check (length(btrim(action_code)) between 1 and 80),
    summary text not null check (length(btrim(summary)) between 1 and 500),
    assertion_basis text not null default 'agent_interpretation_of_synthetic_source'
        check (assertion_basis='agent_interpretation_of_synthetic_source'),
    site_id uuid references identity.pilot_entity(id),
    unit_id uuid references identity.pilot_entity(id),
    equipment_id uuid references identity.pilot_entity(id),
    synthetic boolean not null default true check (synthetic),
    interpreted_at timestamptz not null default clock_timestamp(),
    constraint claim_requires_parent_scope check (
        (unit_id is null or site_id is not null)
        and (equipment_id is null or unit_id is not null)
    )
);

create index pilot_claim_equipment_idx on work.pilot_claim(equipment_id,interpreted_at);
create index pilot_claim_unit_idx on work.pilot_claim(unit_id,interpreted_at);

create function work.pilot_interpret(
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
$body$;

create function work.pilot_history(
    p_site_label text,
    p_unit_label text,
    p_equipment_label text default null
) returns table(
    source_event_id uuid, category text, action text, summary text,
    site text, unit text, equipment text, original_text text,
    event_recorded_at timestamptz, interpreted_at timestamptz
)
language sql stable security invoker set search_path = ''
as $body$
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
$body$;

-- The original Foundation QUEUED state is intentionally untouched: this pilot
-- establishes a Work interpretation, not a final semantic APPLIED receipt.
-- Canonical pilot facts are immutable; later corrections must append evidence.
create trigger pilot_entity_immutable before update or delete on identity.pilot_entity
    for each row execute function foundation.deny_canonical_mutation();
create trigger pilot_entity_no_truncate before truncate on identity.pilot_entity
    for each statement execute function foundation.deny_canonical_mutation();
create trigger pilot_claim_immutable before update or delete on work.pilot_claim
    for each row execute function foundation.deny_canonical_mutation();
create trigger pilot_claim_no_truncate before truncate on work.pilot_claim
    for each statement execute function foundation.deny_canonical_mutation();

alter table identity.pilot_entity enable row level security;
alter table identity.pilot_entity force row level security;
alter table work.pilot_claim enable row level security;
alter table work.pilot_claim force row level security;

-- Only the existing administrative Supabase plugin reaches these private
-- pilot operations. No anon/authenticated/Data API exposure.
revoke all on all tables in schema identity,work from public,anon,authenticated,service_role;
revoke all on all sequences in schema identity,work from public,anon,authenticated,service_role;
revoke all on all functions in schema identity,work from public,anon,authenticated,service_role;
revoke all on schema identity,work from public,anon,authenticated,service_role;
