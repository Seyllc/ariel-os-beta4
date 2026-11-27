-- Owner pointer: which identity node is the owner of Ariel OS. Append-only; latest row wins.
create table foundation.owner_identity (
  id uuid primary key default gen_random_uuid(),
  entity_id uuid not null references identity.entity(id),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default now()
);
revoke all on foundation.owner_identity from public;
create trigger owner_identity_immutable before update or delete on foundation.owner_identity
  for each row execute function foundation.deny_canonical_mutation();
create trigger owner_identity_no_truncate before truncate on foundation.owner_identity
  for each statement execute function foundation.deny_canonical_mutation();

create or replace function foundation.set_owner_identity(p_entity_id uuid, p_source_event_id uuid)
returns uuid language plpgsql set search_path to '' as $$
declare v_kind text; v_src text; v_id uuid;
begin
  select kind into v_kind from identity.entity where id = p_entity_id;
  if v_kind is distinct from 'person' then
    raise exception 'Owner must be an existing person entity' using errcode = '22023';
  end if;
  select source_kind into v_src from foundation.event where id = p_source_event_id;
  if v_src is distinct from 'owner_confirmation' then
    raise exception 'Owner pointer needs an owner_confirmation event' using errcode = '22023';
  end if;
  insert into foundation.owner_identity(entity_id, source_event_id)
  values (p_entity_id, p_source_event_id) returning id into v_id;
  return v_id;
end $$;
revoke all on function foundation.set_owner_identity(uuid, uuid) from public;

create or replace function foundation.index()
 returns jsonb language sql stable set search_path to ''
as $function$
select jsonb_strip_nulls(jsonb_build_object(
  'system','Ariel OS Beta 4','protocol','ariel-os','protocol_version',5,'level','R1',
  'owner_language','es',
  'owner',(select jsonb_build_object('entity_id',o.entity_id,'label',e.label,
                   'note','This person node is the owner of Ariel OS; relations from it are the owner''s.')
             from foundation.owner_identity o join identity.entity e on e.id = o.entity_id
             order by o.recorded_at desc limit 1),
  'owner_rules',(select jsonb_agg(r.body order by r.rule_key) from foundation.owner_rule_current r
                  where r.scope='global' and r.body is not null),
  'data_policy',coalesce((select 'Real data: pilot '||string_agg(p.pilot||' ('||array_to_string(p.domains,', ')||')',', ')
                                 ||' open. Real capture raw_payload {"pilot":"<pilot>"}; tests {"synthetic":true}.'
                            from foundation.pilot p where p.closed_at is null),
                         'SYNTHETIC ONLY: raw_payload {"synthetic":true}.'),
  'how','Follow owner_rules. Stop once you can answer. Open the domain the conversation touches (open_when): foundation.index(domain) for counts, pointers and that domain''s rules. R3 foundation.browse(area,filters). R2 foundation.contract(area) only to write. R4 only for exact source. Entity: foundation.about(id).',
  'domains',(select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('domain',d.domain,'for',d.purpose,
       'open_when',case when d.sensitivity='SENSITIVE' then null else d.open_when end,
       'areas',case when d.sensitivity='SENSITIVE' then to_jsonb('on request'::text)
                    else (select coalesce(jsonb_agg(c.area order by c.sort_order,c.area),'[]'::jsonb)
                            from foundation.capability c where c.domain=d.domain) end))
       order by d.sort_order,d.domain),'[]'::jsonb)
     from foundation.domain d)));
$function$;