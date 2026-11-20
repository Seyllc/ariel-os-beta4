-- Ariel OS Beta4: controlled synthetic conversational intake + Identity assessment.
-- NOT a ChatGPT automatic ingestion hook, NOT a real-data gateway.
-- Deliberately private SECURITY INVOKER functions; no agent identity gate.
-- Original source is saved before any identity/Work resolution.
-- Depends on F0-F5 and P0 hardening. Beta 3 must remain untouched.

create function foundation.pilot_capture_conversation(
    p_source_ref text,
    p_raw_text text,
    p_input_mode text default 'text',
    p_attachment_refs jsonb default '[]'::jsonb
) returns table(event_id uuid, receipt_status text, attachment_count integer)
language plpgsql security invoker set search_path=''
as $body$
declare
  v_result record;
begin
 if p_source_ref is null or p_source_ref !~ '^sim-[a-z0-9][a-z0-9_-]{4,119}$'
    or p_input_mode is null or p_input_mode not in ('text','voice_transcript')
    or p_raw_text is null or length(btrim(p_raw_text)) not between 1 and 8000
    or p_attachment_refs is null
    or jsonb_typeof(p_attachment_refs) is distinct from 'array'
    or jsonb_array_length(p_attachment_refs)>10
 then
  raise exception 'Synthetic conversation envelope invalid or not explicitly scoped'
    using errcode='22023';
 end if;
 if exists(
   select 1 from jsonb_array_elements(p_attachment_refs) a(item)
   where jsonb_typeof(a.item) is distinct from 'object'
      or a.item->>'kind' is distinct from 'image_ref'
      or (a.item->>'ref') is null
      or (a.item->>'ref') !~ '^synthetic://[a-zA-Z0-9/_-]{1,140}$'
      or (select count(*) from jsonb_object_keys(a.item))<>2
 ) then
  raise exception 'Only opaque synthetic image references are accepted; no photo bytes or external URLs'
    using errcode='22023';
 end if;

 -- Existing F0 requires a UUID in its legacy verified_agent_id column.
 -- This constant identifies the *test transport namespace*, NOT a verified
 -- individual provider. No provider attribution is required or implied.
 select e.event_id,e.receipt_status into v_result
 from foundation.capture_event_internal(
   'beta4-synthetic-conversation',
   p_source_ref,
   p_raw_text,
   jsonb_build_object(
     'synthetic',true,
     'capture_contract','pilot_conversation_v1',
     'input_mode',p_input_mode,
     'attachment_refs',p_attachment_refs,
     'verified_human_or_agent',false
   ),
   null,
   '00000000-0000-4000-8000-00000000f901'::uuid
 ) e;
 return query select v_result.event_id,v_result.receipt_status,
   jsonb_array_length(p_attachment_refs);
end;
$body$;

create table identity.pilot_scope_review (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references foundation.event(id),
  revision integer not null check(revision>0),
  reported_site text,
  reported_unit text,
  reported_equipment text,
  resolution_status text not null check (
    resolution_status in (
     'RESOLVED','RESOLVED_UNIT','MISSING_SCOPE','MISSING_UNIT',
     'UNKNOWN_SITE','UNKNOWN_UNIT','UNKNOWN_EQUIPMENT','AMBIGUOUS_UNIT'
    )
  ),
  site_id uuid references identity.pilot_entity(id),
  unit_id uuid references identity.pilot_entity(id),
  equipment_id uuid references identity.pilot_entity(id),
  candidate_ids jsonb not null default '[]'::jsonb
    check(jsonb_typeof(candidate_ids)='array'),
  recorded_at timestamptz not null default clock_timestamp(),
  constraint pilot_scope_revision_unique unique(event_id,revision),
  constraint pilot_scope_resolved_identity_check check (
    (resolution_status='RESOLVED' and
      site_id is not null and unit_id is not null and equipment_id is not null)
    or (resolution_status='RESOLVED_UNIT' and
      site_id is not null and unit_id is not null and equipment_id is null)
    or resolution_status not in ('RESOLVED','RESOLVED_UNIT')
  )
);
create index pilot_scope_review_event_rev
 on identity.pilot_scope_review(event_id,revision desc);

create function identity.pilot_scope_assess(
 p_event_id uuid,
 p_site_label text default null,
 p_unit_label text default null,
 p_equipment_label text default null
) returns table(
 review_id uuid,
 review_revision integer,
 resolution_status text,
 site_id uuid,
 unit_id uuid,
 equipment_id uuid,
 candidate_ids jsonb,
 receipt_status text
)
language plpgsql security invoker set search_path=''
as $body$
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
$body$;

create function identity.pilot_scope_latest(
 p_event_id uuid default null,
 p_limit integer default 200
) returns table(
 event_id uuid,source_ref text,
 review_id uuid,review_revision integer,resolution_status text,
 reported_site text,reported_unit text,reported_equipment text,
 site_id uuid,unit_id uuid,equipment_id uuid,
 candidate_ids jsonb,recorded_at timestamptz
)
language plpgsql stable security invoker set search_path=''
as $body$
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
$body$;

create trigger pilot_scope_review_immutable
 before update or delete on identity.pilot_scope_review
 for each row execute function foundation.deny_canonical_mutation();
create trigger pilot_scope_review_no_truncate
 before truncate on identity.pilot_scope_review
 for each statement execute function foundation.deny_canonical_mutation();

alter table identity.pilot_scope_review enable row level security;
alter table identity.pilot_scope_review force row level security;
revoke all on identity.pilot_scope_review
 from public,anon,authenticated,service_role;
revoke all on function foundation.pilot_capture_conversation(text,text,text,jsonb)
 from public,anon,authenticated,service_role;
revoke all on function identity.pilot_scope_assess(uuid,text,text,text)
 from public,anon,authenticated,service_role;
revoke all on function identity.pilot_scope_latest(uuid,integer)
 from public,anon,authenticated,service_role;
