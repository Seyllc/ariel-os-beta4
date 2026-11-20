-- Ariel OS Beta4 / private, controlled, SYNTHETIC-ONLY intake handoff.
-- The ChatGPT conversation stream is not observable automatically here.
-- This creates a durable, read-back-confirmed receipt and a private Storage
-- object manifest. A file manifest NEVER means file bytes were uploaded.
-- GATE: real-world or sensitive content NOT ACCEPTED by this implementation.
-- No rights for anon/authenticated/service_role; administrative connector only.
-- Depends on F0-F5, P0 hardening and pilot_capture_conversation.
-- Never apply to Beta3.

create schema intake;
revoke all on schema intake from public,anon,authenticated,service_role;

-- Supabase Storage: create a PRIVATE bucket for eventual connector uploads.
-- No storage.objects policies and NO upload gateway added here.
-- RLS/default permissions keep anonymous/authenticated callers out.
insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values(
  'beta4-private-intake-stage',
  'beta4-private-intake-stage',
  false,
  10485760,
  array['image/jpeg','image/png','image/webp','application/pdf']::text[]
)
on conflict(id) do nothing;

create table intake.pilot_attachment_manifest (
  id uuid primary key default gen_random_uuid(),
  source_event_id uuid not null references foundation.event(id),
  client_ref text not null
    check (client_ref ~ '^[a-z0-9][a-z0-9_-]{1,62}$'),
  media_kind text not null check (media_kind in ('image','document')),
  mime_type text not null check (
    (media_kind='image' and mime_type in
       ('image/jpeg','image/png','image/webp'))
    or (media_kind='document' and mime_type='application/pdf')
  ),
  expected_bytes bigint not null check(expected_bytes between 1 and 10485760),
  expected_sha256 text not null
     check(expected_sha256 ~ '^[0-9a-f]{64}$'),
  storage_bucket text not null default 'beta4-private-intake-stage'
     check(storage_bucket='beta4-private-intake-stage'),
  storage_key text generated always as (
     'pilot/' || source_event_id::text || '/' || client_ref
  ) stored,
  received_at timestamptz not null default clock_timestamp(),
  constraint pilot_manifest_unique_client unique(source_event_id,client_ref),
  constraint pilot_manifest_unique_storage_key unique(storage_bucket,storage_key)
);
create index pilot_manifest_by_event on intake.pilot_attachment_manifest(source_event_id);

-- Each call is opt-in/explicit, not an automatic chat hook. Source text must
-- be clearly fabricated, so an accidental real private message fails closed.
-- Manifest metadata is accepted, but no object is claimed to have been stored.
create function intake.pilot_capture_with_manifest(
  p_source_ref text,
  p_raw_text text,
  p_input_mode text default 'text',
  p_manifest jsonb default '[]'::jsonb
) returns table(
  event_id uuid,
  capture_receipt text,
  storage_receipt text,
  expected_files integer,
  files_present integer
)
language plpgsql security invoker set search_path=''
as $body$
declare
  v_data jsonb;
  v_item jsonb;
  v_ref text;
  v_kind text;
  v_mime text;
  v_bytes bigint;
  v_hash text;
  v_event uuid;
  v_capture text;
  v_count int;
  v_present int;
  v_meta_hash text;
  v_source text;
begin
 if p_source_ref is null or
    p_source_ref !~ '^sim-[a-z0-9][a-z0-9_-]{4,119}$'
    or p_raw_text is null
    or p_raw_text !~ '^SYNTHETIC:'
    or length(p_raw_text) not between 12 and 8000
    or p_input_mode not in ('text','voice_transcript')
    or p_input_mode is null
    or p_manifest is null
    or jsonb_typeof(p_manifest) is distinct from 'array'
    or jsonb_array_length(p_manifest)>10
 then
    raise exception 'Only explicit synthetic conversation intake is enabled'
       using errcode='22023';
 end if;
 for v_item in select value from jsonb_array_elements(p_manifest)
 loop
   if jsonb_typeof(v_item) is distinct from 'object'
     or (select count(*) from jsonb_object_keys(v_item))<>5
     or jsonb_typeof(v_item->'client_ref') is distinct from 'string'
     or jsonb_typeof(v_item->'media_kind') is distinct from 'string'
     or jsonb_typeof(v_item->'mime_type') is distinct from 'string'
     or jsonb_typeof(v_item->'bytes') is distinct from 'number'
     or jsonb_typeof(v_item->'sha256') is distinct from 'string'
   then
     raise exception 'Invalid file manifest structure' using errcode='22023';
   end if;
   v_ref:=v_item->>'client_ref';
   v_kind:=v_item->>'media_kind';
   v_mime:=v_item->>'mime_type';
   v_hash:=v_item->>'sha256';
   if (v_item->>'bytes') !~ '^[0-9]+$'
     or v_ref !~ '^[a-z0-9][a-z0-9_-]{1,62}$'
     or v_hash !~ '^[0-9a-f]{64}$'
     or (v_kind='image' and v_mime not in
       ('image/jpeg','image/png','image/webp'))
     or (v_kind='document' and v_mime<>'application/pdf')
     or v_kind not in ('image','document')
   then
     raise exception 'Unsupported private manifest item' using errcode='22023';
   end if;
   v_bytes:=(v_item->>'bytes')::bigint;
   if v_bytes not between 1 and 10485760 then
      raise exception 'Attachment exceeds allowed 10 MB' using errcode='22023';
   end if;
 end loop;
 if (select count(distinct x.value->>'client_ref')
     from jsonb_array_elements(p_manifest) x)<>jsonb_array_length(p_manifest)
 then
   raise exception 'Duplicated file client reference in single message'
     using errcode='23505';
 end if;

 -- Hash the normalized expected manifest; F0's immutable source equality
 -- then detects replay with changed metadata even when raw text is equal.
 v_meta_hash:=pg_catalog.encode(
     pg_catalog.sha256(pg_catalog.convert_to(p_manifest::text,'UTF8')),'hex'
 );
 select c.event_id,c.receipt_status into v_event,v_capture
 from foundation.capture_event_internal(
   'beta4-private-intake-stage',p_source_ref,p_raw_text,
   jsonb_build_object(
      'synthetic',true,
      'source_contract','private_intake_manifest_v1',
      'input_mode',p_input_mode,
      'attachment_manifest_sha256',v_meta_hash,
      'attachment_count',jsonb_array_length(p_manifest),
      'content_sensitive',false
   ),
   null,'00000000-0000-4000-8000-00000000f902'::uuid
 ) c;

 if v_capture='RECEIVED' then
   for v_item in select value from jsonb_array_elements(p_manifest)
   loop
     insert into intake.pilot_attachment_manifest(
       source_event_id,client_ref,media_kind,mime_type,
       expected_bytes,expected_sha256
     ) values (
       v_event,v_item->>'client_ref',v_item->>'media_kind',
       v_item->>'mime_type',(v_item->>'bytes')::bigint,
       v_item->>'sha256'
     );
   end loop;
 end if;

 select count(*) into v_count
 from intake.pilot_attachment_manifest a where a.source_event_id=v_event;
 if v_count<>jsonb_array_length(p_manifest) then
    raise exception 'Incomplete manifest persistence; capture not acknowledged'
       using errcode='P0001';
 end if;
 if not exists (
   select 1 from foundation.event e
   where e.id=v_event and e.source_ref=p_source_ref
     and e.raw_text=p_raw_text and e.raw_payload->>'source_contract'=
        'private_intake_manifest_v1'
 ) then
   raise exception 'F0 read-back failed; capture not acknowledged'
      using errcode='P0001';
 end if;

 select count(*) into v_present
 from intake.pilot_attachment_manifest a
 where a.source_event_id=v_event
   and exists(select 1 from storage.objects o
       where o.bucket_id=a.storage_bucket and o.name=a.storage_key);
 return query select v_event,v_capture,
    case when v_count=0 then 'TEXT_PERSISTED'::text
         when v_present=0 then 'FILES_NOT_UPLOADED'::text
         when v_present<v_count then 'FILES_PARTIALLY_PRESENT_UNVERIFIED'::text
         else 'FILES_PRESENT_UNVERIFIED'::text end,
    v_count,v_present;
end;
$body$;

-- Recheck private Storage metadata; a database object row is NOT a
-- cryptographic verification of its contents, and no one can invent one
-- merely by submitting a manifest.
create function intake.pilot_receipt(
  p_event_id uuid
) returns table(
 event_id uuid,
 capture_confirmed boolean,
 technical_state text,
 expected_files bigint,
 files_present bigint,
 file_state text,
 domain_status text
)
language plpgsql stable security invoker set search_path=''
as $body$
declare v_total bigint; v_present bigint; v_tech text; v_domain text;
begin
 if p_event_id is null then
   raise exception 'An event UUID is required' using errcode='22023';
 end if;
 select p.technical_state into v_tech
 from foundation.event e join foundation.event_processing p on p.event_id=e.id
 where e.id=p_event_id and e.source_kind='beta4-private-intake-stage';
 if not found then
   raise exception 'Unknown private synthetic intake event'
       using errcode='22023';
 end if;
 select count(*),count(*) filter(where exists(
    select 1 from storage.objects o
    where o.bucket_id=a.storage_bucket and o.name=a.storage_key
 )) into v_total,v_present
 from intake.pilot_attachment_manifest a where a.source_event_id=p_event_id;
 select r.domain_status into v_domain
 from work.pilot_operational_receipts(p_event_id,200) r
 order by r.interpretation_revision desc nulls last limit 1;
 return query select p_event_id,true,v_tech,v_total,v_present,
    case when v_total=0 then 'NO_FILES'::text
         when v_present=0 then 'FILES_NOT_UPLOADED'::text
         when v_total>v_present then 'FILES_PARTIALLY_PRESENT_UNVERIFIED'::text
         else 'FILES_PRESENT_UNVERIFIED'::text end,
    coalesce(v_domain,'NO_INTERPRETATION')::text;
end;
$body$;

create function intake.pilot_manifest_status(p_event_id uuid)
returns table (
  attachment_id uuid,
  client_ref text,
  storage_bucket text,
  storage_key text,
  expected_bytes bigint,
  expected_sha256 text,
  presence_status text
)
language sql stable security invoker set search_path=''
as $body$
select a.id,a.client_ref,a.storage_bucket,a.storage_key,
       a.expected_bytes,a.expected_sha256,
       case when exists(select 1 from storage.objects o
         where o.bucket_id=a.storage_bucket and o.name=a.storage_key)
       then 'OBJECT_PRESENT_UNVERIFIED'::text
       else 'UPLOAD_PENDING'::text end
from intake.pilot_attachment_manifest a
where a.source_event_id=p_event_id
order by a.received_at,a.id
limit 10;
$body$;

create trigger pilot_attachment_manifest_immutable
 before update or delete on intake.pilot_attachment_manifest for each row
 execute function foundation.deny_canonical_mutation();
create trigger pilot_attachment_manifest_no_truncate
 before truncate on intake.pilot_attachment_manifest for each statement
 execute function foundation.deny_canonical_mutation();
alter table intake.pilot_attachment_manifest enable row level security;
alter table intake.pilot_attachment_manifest force row level security;
revoke all on intake.pilot_attachment_manifest
 from public,anon,authenticated,service_role;
revoke all on function intake.pilot_capture_with_manifest(text,text,text,jsonb)
 from public,anon,authenticated,service_role;
revoke all on function intake.pilot_receipt(uuid)
 from public,anon,authenticated,service_role;
revoke all on function intake.pilot_manifest_status(uuid)
 from public,anon,authenticated,service_role;
revoke all on schema intake from public,anon,authenticated,service_role;
