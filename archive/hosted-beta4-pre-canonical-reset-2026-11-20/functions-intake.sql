-- ARIEL OS BETA 4 PRE-RESET SCHEMA FUNCTION DEFINITIONS (intake)
-- Snapshot for REFERENCE ONLY, not a runnable migration or source of credentials.
-- Captured before canonical 001-011 reset on 2026-11-20.
-- All old pilot_ functions, including dead paths, preserved verbatim.

-- intake.pilot_capture_with_manifest(p_source_ref text, p_raw_text text, p_input_mode text, p_manifest jsonb)
CREATE OR REPLACE FUNCTION intake.pilot_capture_with_manifest(p_source_ref text, p_raw_text text, p_input_mode text DEFAULT 'text'::text, p_manifest jsonb DEFAULT '[]'::jsonb)
 RETURNS TABLE(event_id uuid, capture_receipt text, storage_receipt text, expected_files integer, files_present integer)
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
$function$;

-- intake.pilot_domain_policy()
CREATE OR REPLACE FUNCTION intake.pilot_domain_policy()
 RETURNS TABLE(domain text, work_intake_permitted boolean, required_destination text)
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
select v.domain,v.allowed,v.destination
from (values
 ('work'::text,true,'private_work_pilot'::text),
 ('office',false,'separate_office_store_required'),
 ('finance',false,'separate_finance_store_required'),
 ('personal',false,'separate_personal_store_required'),
 ('health',false,'separate_health_store_required'),
 ('therapy',false,'separate_therapy_store_required')
) v(domain,allowed,destination);
$function$;

-- intake.pilot_effective_receipt(p_event_id uuid)
CREATE OR REPLACE FUNCTION intake.pilot_effective_receipt(p_event_id uuid)
 RETURNS TABLE(event_id uuid, interpretation_id uuid, technical_state text, original_domain_status text, effective_domain_status text, domain_effect text, historical_error_sqlstate text, recovery_status text)
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 select r.event_id,r.interpretation_id,r.technical_state,
        r.domain_status,
        case when r.domain_status='REJECTED'
          and t.status='RECOVERED'
          and (
           (t.recovery_kind='WORK_REVIEW' and exists(
             select 1 from work.pilot_claim_review cr
             where cr.review_interpretation_id=r.interpretation_id
           ))
           or (t.recovery_kind='WORK_PENDING' and
             (exists(select 1 from work.pilot_pending p
               where p.source_interpretation_id=r.interpretation_id)
              or exists(select 1 from work.pilot_pending_closure c
               where c.resolution_interpretation_id=r.interpretation_id)))
          )
          then 'APPLIED_AFTER_RECOVERY'::text
          else r.domain_status end,
        r.domain_effect,r.error_sqlstate,
        t.status
 from work.pilot_operational_receipts(p_event_id,200) r
 left join lateral (
   select q.status,q.recovery_kind from intake.pilot_recovery_ticket q
   where q.source_interpretation_id=r.interpretation_id
     and q.status='RECOVERED'
   order by q.updated_at desc limit 1
 ) t on true;
$function$;

-- intake.pilot_foundation_ready(p_event_id uuid)
CREATE OR REPLACE FUNCTION intake.pilot_foundation_ready(p_event_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 select exists (
   select 1
   from foundation.event e
   join foundation.pilot_interpretation i on i.event_id=e.id
   join identity.pilot_entity site on site.kind='site'
      and site.parent_id is null
      and site.normalized_label =
          lower(btrim(i.interpretation #>> '{facts,site}'))
   join identity.pilot_entity unit on unit.kind='unit'
      and unit.parent_id=site.id
      and unit.normalized_label =
          lower(btrim(i.interpretation #>> '{facts,unit}'))
   where e.id=p_event_id
     and e.raw_payload @> '{"synthetic":true}'::jsonb
     and i.interpretation->>'domain'='work'
     and nullif(btrim(i.interpretation #>> '{facts,action}'),'') is not null
     and nullif(btrim(i.interpretation->>'summary'),'') is not null
     and (
       nullif(btrim(i.interpretation #>> '{facts,equipment}'),'') is null
       or exists(
        select 1 from identity.pilot_entity equip
        where equip.kind='equipment' and equip.parent_id=unit.id
          and equip.normalized_label=
            lower(btrim(i.interpretation #>> '{facts,equipment}'))
       )
     )
     and i.revision=(select max(last_i.revision)
       from foundation.pilot_interpretation last_i
       where last_i.event_id=e.id)
 );
$function$;

-- intake.pilot_manifest_status(p_event_id uuid)
CREATE OR REPLACE FUNCTION intake.pilot_manifest_status(p_event_id uuid)
 RETURNS TABLE(attachment_id uuid, client_ref text, storage_bucket text, storage_key text, expected_bytes bigint, expected_sha256 text, presence_status text)
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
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
$function$;

-- intake.pilot_receipt(p_event_id uuid)
CREATE OR REPLACE FUNCTION intake.pilot_receipt(p_event_id uuid)
 RETURNS TABLE(event_id uuid, capture_confirmed boolean, technical_state text, expected_files bigint, files_present bigint, file_state text, domain_status text)
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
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
$function$;

-- intake.pilot_recovery_discover(p_limit integer)
CREATE OR REPLACE FUNCTION intake.pilot_recovery_discover(p_limit integer DEFAULT 25)
 RETURNS TABLE(ticket_id uuid, recovery_kind text, source_event_id uuid, source_interpretation_id uuid, recovery_status text)
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  v record;
  v_status text;
  v_ticket intake.pilot_recovery_ticket%rowtype;
  v_latest text;
begin
 if p_limit is null or p_limit not between 1 and 100 then
   raise exception 'Recovery discovery limit must be 1..100'
     using errcode='22023';
 end if;
 for v in
   select 'FOUNDATION'::text as kind,p.event_id,
          null::uuid as interpretation_id,
          (p.incident_reason->>'sqlstate')::text as sqlstate
   from foundation.event_processing p
   join foundation.event e on e.id=p.event_id
   where p.technical_state in ('WAITING_IDENTITY','WAITING_INTERPRETATION','INCIDENT')
     and e.raw_payload @> '{"synthetic":true}'::jsonb
     and (
       p.technical_state='INCIDENT'
       or exists(select 1 from foundation.pilot_interpretation i
                 where i.event_id=p.event_id)
     )
   union all
   select 'WORK_PENDING'::text,i.event_id,
          f.source_interpretation_id,f.sqlstate
   from work.pilot_pending_failure f
   join foundation.pilot_interpretation i
     on i.id=f.source_interpretation_id
   join foundation.event e on e.id=i.event_id
   where e.raw_payload @> '{"synthetic":true}'::jsonb
   union all
   select 'WORK_REVIEW'::text,i.event_id,
          f.review_interpretation_id,f.sqlstate
   from work.pilot_claim_review_failure f
   join foundation.pilot_interpretation i
     on i.id=f.review_interpretation_id
   join foundation.event e on e.id=i.event_id
   where e.raw_payload @> '{"synthetic":true}'::jsonb
   order by event_id,kind,interpretation_id
   limit p_limit
 loop
   if v.kind='FOUNDATION' then
     if (select p.technical_state from foundation.event_processing p
         where p.event_id=v.event_id)='INCIDENT' then
       -- F2 refuses to re-enter INCIDENT; operator review is safer than
       -- resetting Foundation technical status speculatively.
       v_status:='REVIEW_REQUIRED';
     elsif intake.pilot_foundation_ready(v.event_id) then
       v_status:='RETRYABLE';
     else
       v_status:='WAITING_DEPENDENCY';
     end if;
   elsif intake.pilot_retryable_sqlstate(v.sqlstate) then
      v_status:='RETRYABLE';
   else
      v_status:='REVIEW_REQUIRED';
   end if;

   insert into intake.pilot_recovery_ticket(
      recovery_kind,source_event_id,source_interpretation_id,
      status,source_sqlstate,last_result_code,
      next_attempt_at
   ) values(
      v.kind,v.event_id,v.interpretation_id,v_status,
      v.sqlstate,'DISCOVERED',
      case when v_status='RETRYABLE' then clock_timestamp()
           else null end
   )
   on conflict on constraint pilot_recovery_case_unique
     do update set
       status=case
         when intake.pilot_recovery_ticket.status in
           ('RETRYABLE','WAITING_DEPENDENCY')
           then excluded.status
         else intake.pilot_recovery_ticket.status end,
       next_attempt_at=case
         when intake.pilot_recovery_ticket.status='WAITING_DEPENDENCY'
           and excluded.status='RETRYABLE'
           then clock_timestamp()
         when intake.pilot_recovery_ticket.status='RETRYABLE'
           and excluded.status='WAITING_DEPENDENCY' then null
         else intake.pilot_recovery_ticket.next_attempt_at end,
       updated_at=clock_timestamp()
   returning * into v_ticket;
   ticket_id:=v_ticket.id;
   recovery_kind:=v_ticket.recovery_kind;
   source_event_id:=v_ticket.source_event_id;
   source_interpretation_id:=v_ticket.source_interpretation_id;
   recovery_status:=v_ticket.status;
   return next;
 end loop;

 -- When an existing F3 Identity trigger already recovered Foundation,
 -- update the ticket without making an additional attempt or false claim
 -- that the manual recovery runner did it.
 for v_ticket in
   select t.* from intake.pilot_recovery_ticket t
   join foundation.event_processing p on p.event_id=t.source_event_id
   where t.recovery_kind='FOUNDATION'
      and t.status in ('WAITING_DEPENDENCY','RETRYABLE')
      and p.technical_state='DONE'
   for update of t
 loop
   update intake.pilot_recovery_ticket t
      set status='RECOVERED',last_result_code='EXTERNALLY_RESOLVED',
          next_attempt_at=null,updated_at=clock_timestamp()
    where t.id=v_ticket.id;
   insert into intake.pilot_recovery_attempt(
      ticket_id,attempt_number,operation_result,result_code
   ) values(v_ticket.id,0,'EXTERNALLY_RESOLVED','FOUNDATION_DONE_OUTSIDE_RUN')
   on conflict on constraint pilot_recovery_attempt_unique do nothing;
 end loop;
end;
$function$;

-- intake.pilot_recovery_run(p_limit integer, p_event_id uuid)
CREATE OR REPLACE FUNCTION intake.pilot_recovery_run(p_limit integer DEFAULT 10, p_event_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(ticket_id uuid, recovery_kind text, operation_result text, recovery_status text, attempt_number integer)
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
 v intake.pilot_recovery_ticket%rowtype;
 v_next_status text;
 v_op text;
 v_code text;
 v_retry_code text;
 v_receipt text;
 v_sqlstate text;
 v_new_attempts integer;
 v_outcome text;
 v_wait timestamptz;
begin
 if p_limit is null or p_limit not between 1 and 25 then
   raise exception 'Recovery runner limit must be 1..25'
     using errcode='22023';
 end if;
 for v in
   select t.* from intake.pilot_recovery_ticket t
   where t.status='RETRYABLE'
     and (p_event_id is null or t.source_event_id=p_event_id)
     and t.attempts<t.max_attempts
     and t.next_attempt_at<=clock_timestamp()
   order by t.created_at,t.id limit p_limit
   for update skip locked
 loop
   v_new_attempts:=v.attempts+1;
   v_sqlstate:=null;
   v_code:=null;
   v_op:='RETRY_FAILED';
   v_next_status:='REVIEW_REQUIRED';
   begin
     if v.recovery_kind='FOUNDATION' then
        v_receipt:=foundation.pilot_process_event(v.source_event_id);
        v_code:=coalesce(v_receipt,'NO_FOUNDATION_RECEIPT');
        if v_receipt='DONE' then
           v_op:='RECOVERED';v_next_status:='RECOVERED';
        elsif v_receipt in ('WAITING_INTERPRETATION','WAITING_IDENTITY') then
           v_op:='STILL_WAITING';v_next_status:='WAITING_DEPENDENCY';
        else
           v_op:='REVIEW_REQUIRED';v_next_status:='REVIEW_REQUIRED';
        end if;
     elsif v.recovery_kind='WORK_PENDING' then
        perform * from work.pilot_process_pending_interpretation(
          v.source_interpretation_id
        );
        v_code:='PENDING_PROCESS_COMPLETED';
        v_op:='RECOVERED';v_next_status:='RECOVERED';
     elsif v.recovery_kind='WORK_REVIEW' then
        select q.receipt_status into v_receipt
          from work.pilot_apply_claim_review(v.source_interpretation_id) q;
        v_code:=coalesce(v_receipt,'NO_REVIEW_RECEIPT');
        if v_receipt in ('RECORDED','DUPLICATE') then
           v_op:='RECOVERED';v_next_status:='RECOVERED';
        elsif v_receipt='WAITING_WORK' then
           v_op:='STILL_WAITING';v_next_status:='WAITING_DEPENDENCY';
        else
           v_op:='REVIEW_REQUIRED';v_next_status:='REVIEW_REQUIRED';
        end if;
     end if;
   exception when others then
     get stacked diagnostics v_sqlstate=returned_sqlstate;
     v_code:=coalesce(v_sqlstate,'UNKNOWN_ERROR');
     if intake.pilot_retryable_sqlstate(v_sqlstate) then
       if v_new_attempts>=v.max_attempts then
         v_op:='EXHAUSTED';v_next_status:='EXHAUSTED';
       else
         v_op:='RETRY_FAILED';v_next_status:='RETRYABLE';
       end if;
     else
       v_op:='REVIEW_REQUIRED';v_next_status:='REVIEW_REQUIRED';
     end if;
   end;
   v_wait:=case when v_next_status='RETRYABLE'
       then clock_timestamp() + make_interval(mins => power(2,v_new_attempts)::integer)
       else null::timestamptz end;
   update intake.pilot_recovery_ticket t
      set attempts=v_new_attempts,
          status=v_next_status,
          next_attempt_at=v_wait,
          last_result_code=v_code,
          updated_at=clock_timestamp()
    where t.id=v.id;
   insert into intake.pilot_recovery_attempt(
      ticket_id,attempt_number,operation_result,result_code,sqlstate
   ) values(v.id,v_new_attempts,v_op,coalesce(v_code,'UNKNOWN'),v_sqlstate);
   ticket_id:=v.id;
   recovery_kind:=v.recovery_kind;
   operation_result:=v_op;
   recovery_status:=v_next_status;
   attempt_number:=v_new_attempts;
   return next;
 end loop;
end;
$function$;

-- intake.pilot_recovery_status(p_event_id uuid)
CREATE OR REPLACE FUNCTION intake.pilot_recovery_status(p_event_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(ticket_id uuid, recovery_kind text, source_event_id uuid, source_interpretation_id uuid, recovery_status text, attempts integer, max_attempts integer, next_attempt_at timestamp with time zone, source_sqlstate text, last_result_code text)
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 select t.id,t.recovery_kind,t.source_event_id,t.source_interpretation_id,
  t.status,t.attempts,t.max_attempts,t.next_attempt_at,
  t.source_sqlstate,t.last_result_code
 from intake.pilot_recovery_ticket t
 where p_event_id is null or t.source_event_id=p_event_id
 order by t.created_at,t.id limit 200;
$function$;

-- intake.pilot_retryable_sqlstate(p_code text)
CREATE OR REPLACE FUNCTION intake.pilot_retryable_sqlstate(p_code text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
 select p_code in ('40001','40P01','55P03','57014','08000',
                   '08001','08003','08006','53300');
$function$;

-- intake.pilot_route_domain(p_source_ref text, p_segments jsonb, p_input_mode text, p_manifest jsonb)
CREATE OR REPLACE FUNCTION intake.pilot_route_domain(p_source_ref text, p_segments jsonb, p_input_mode text DEFAULT 'text'::text, p_manifest jsonb DEFAULT '[]'::jsonb)
 RETURNS TABLE(event_id uuid, disposition text, capture_receipt text, storage_receipt text, destination_domain text)
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
$function$;
