-- Ariel OS Beta 4: synthetic-only domain privacy ingress boundary.
-- No role/identity of individual AI agent required.
-- This is a FAIL-CLOSED domain gate, NOT full production privacy isolation.
-- The administrative Supabase connector still has broad project authority;
-- real sensitive domains must use separately authorized stores and connectors.
-- No raw Personal/Health/Therapy/Office/Finance payload enters Foundation.
-- Beta 3 unchanged.

create table intake.pilot_work_domain_route (
  event_id uuid primary key references foundation.event(id),
  domain text not null default 'work' check(domain='work'),
  policy_version text not null default 'synthetic_work_only_v1'
    check(policy_version='synthetic_work_only_v1'),
  routed_at timestamptz not null default clock_timestamp()
);

create function intake.pilot_route_domain(
  p_source_ref text,
  p_segments jsonb,
  p_input_mode text default 'text',
  p_manifest jsonb default '[]'::jsonb
) returns table(
  event_id uuid,
  disposition text,
  capture_receipt text,
  storage_receipt text,
  destination_domain text
)
language plpgsql security invoker set search_path=''
as $body$
declare
  v_seg jsonb;
  v_domain text;
  v_text text;
  v_class text;
  v_result record;
begin
  -- Do not persist a rejected payload, hash it, or emit its raw text.
  -- A mixed event MUST be split at a trusted, owner-authorized boundary.
  if p_segments is null or jsonb_typeof(p_segments)<>'array'
    or jsonb_array_length(p_segments)<>1 then
    return query select null::uuid,'SPLIT_OR_CLASSIFICATION_REQUIRED'::text,
      'NOT_CAPTURED'::text,'NOT_CAPTURED'::text,null::text;
    return;
  end if;
  v_seg:=p_segments->0;
  if jsonb_typeof(v_seg) <> 'object'
    or (select count(*) from jsonb_object_keys(v_seg))<>3
    or jsonb_typeof(v_seg->'domain') <> 'string'
    or jsonb_typeof(v_seg->'content_class') <> 'string'
    or jsonb_typeof(v_seg->'text') <> 'string' then
    return query select null::uuid,'CLASSIFICATION_REQUIRED'::text,
      'NOT_CAPTURED'::text,'NOT_CAPTURED'::text,null::text;
    return;
  end if;
  v_domain:=lower(btrim(v_seg->>'domain'));
  v_class:=v_seg->>'content_class';
  v_text:=v_seg->>'text';

  -- Never call any Work/Foundation ingestion with a non-Work segment,
  -- even if its text appears to describe a repair. No silent leakage.
  if v_domain<>'work' then
    return query select null::uuid,
      case when v_domain in ('office','finance','personal','health','therapy')
        then 'EXTERNAL_DOMAIN_REQUIRED'::text
        else 'CLASSIFICATION_REQUIRED'::text end,
      'NOT_CAPTURED'::text,'NOT_CAPTURED'::text,v_domain;
    return;
  end if;

  if v_class<>'synthetic_work_only'
     or v_text !~ '^SYNTHETIC: WORK:'
     or p_source_ref is null
     or p_source_ref !~ '^sim-[a-z0-9][a-z0-9_-]{4,119}$' then
    return query select null::uuid,'REVIEW_REQUIRED'::text,
      'NOT_CAPTURED'::text,'NOT_CAPTURED'::text,'work'::text;
    return;
  end if;

  -- Reuse the proven private immutable receipt/manifest contract.
  select c.event_id,c.capture_receipt,c.storage_receipt into v_result
  from intake.pilot_capture_with_manifest(
    p_source_ref,v_text,p_input_mode,p_manifest
  ) c;
  if v_result.event_id is null
     or v_result.capture_receipt not in ('RECEIVED','DUPLICATE') then
    raise exception 'Domain route cannot acknowledge unconfirmed storage'
      using errcode='P0001';
  end if;
  insert into intake.pilot_work_domain_route(event_id)
    values(v_result.event_id)
    on conflict on constraint pilot_work_domain_route_pkey do nothing;
  if not exists(select 1 from intake.pilot_work_domain_route r
      where r.event_id=v_result.event_id and r.domain='work') then
    raise exception 'Domain-route readback failed' using errcode='P0001';
  end if;
  return query select v_result.event_id,'WORK_CAPTURED'::text,
    v_result.capture_receipt,v_result.storage_receipt,'work'::text;
end;
$body$;

create function intake.pilot_domain_policy()
returns table(
  domain text,
  work_intake_permitted boolean,
  required_destination text
)
language sql stable security invoker set search_path=''
as $body$
select v.domain,v.allowed,v.destination
from (values
 ('work'::text,true,'private_work_pilot'::text),
 ('office',false,'separate_office_store_required'),
 ('finance',false,'separate_finance_store_required'),
 ('personal',false,'separate_personal_store_required'),
 ('health',false,'separate_health_store_required'),
 ('therapy',false,'separate_therapy_store_required')
) v(domain,allowed,destination);
$body$;

create trigger pilot_work_domain_route_immutable before update or delete
 on intake.pilot_work_domain_route for each row
 execute function foundation.deny_canonical_mutation();
create trigger pilot_work_domain_route_no_truncate before truncate
 on intake.pilot_work_domain_route for each statement
 execute function foundation.deny_canonical_mutation();
alter table intake.pilot_work_domain_route enable row level security;
alter table intake.pilot_work_domain_route force row level security;
revoke all on intake.pilot_work_domain_route
 from public,anon,authenticated,service_role;
revoke all on function intake.pilot_route_domain(text,jsonb,text,jsonb)
 from public,anon,authenticated,service_role;
revoke all on function intake.pilot_domain_policy()
 from public,anon,authenticated,service_role;
