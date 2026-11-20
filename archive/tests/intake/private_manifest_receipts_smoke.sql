-- Private intake manifest/receipt regression. 100% synthetic fixtures.
do $test_intake_receipt$
declare v_e uuid;v_r text;v_storage text;v_count int;v_present int;
 v_sha text:=repeat('a',64);v_manifest jsonb;
begin
 v_manifest:=jsonb_build_array(jsonb_build_object(
   'client_ref','demo_photo_1','media_kind','image','mime_type','image/jpeg',
   'bytes',512,'sha256',v_sha
 ));
 select event_id,capture_receipt,storage_receipt,expected_files,files_present
 into v_e,v_r,v_storage,v_count,v_present
 from intake.pilot_capture_with_manifest(
   'sim-private-file-001',
   'SYNTHETIC: a fictional field technician dictated a demo test report.',
   'voice_transcript',v_manifest
 );
 if v_e is null or v_r<>'RECEIVED'
    or v_storage<>'FILES_NOT_UPLOADED'
    or v_count<>1 or v_present<>0
    or (select raw_payload->>'source_contract'
        from foundation.event where id=v_e)<>'private_intake_manifest_v1'
    or (select technical_state from foundation.event_processing
        where event_id=v_e)<>'WAITING_INTERPRETATION'
 then raise exception 'INTAKE MANIFEST FAIL: no durable F0 receipt or premature file claim';end if;
 if not exists(select 1 from intake.pilot_receipt(v_e) x
   where x.capture_confirmed and x.expected_files=1 and x.files_present=0
     and x.file_state='FILES_NOT_UPLOADED') then
   raise exception 'INTAKE MANIFEST FAIL: expected pending file receipt';end if;
 if not exists(select 1 from intake.pilot_manifest_status(v_e) x
    where x.client_ref='demo_photo_1' and x.presence_status='UPLOAD_PENDING'
      and x.storage_bucket='beta4-private-intake-stage') then
    raise exception 'INTAKE MANIFEST FAIL: expected immutable upload manifest';end if;

 select event_id,capture_receipt,storage_receipt,expected_files
 into v_e,v_r,v_storage,v_count
 from intake.pilot_capture_with_manifest(
   'sim-private-file-001',
   'SYNTHETIC: a fictional field technician dictated a demo test report.',
   'voice_transcript',v_manifest
 );
 if v_r<>'DUPLICATE' or v_count<>1
   or (select count(*) from intake.pilot_attachment_manifest
       where source_event_id=v_e)<>1 then
  raise exception 'INTAKE MANIFEST FAIL: replay duplicated data';end if;

 -- A synthetic fake object in the isolated CI-only Storage stub models
 -- object presence, NOT cryptographic verification or a real upload.
 insert into storage.objects(bucket_id,name,metadata)
 select storage_bucket,storage_key,
   '{"size":512,"mimetype":"image/jpeg"}'::jsonb
 from intake.pilot_attachment_manifest
 where source_event_id=v_e;
 if not exists(select 1 from intake.pilot_receipt(v_e) x
   where x.files_present=1 and x.file_state='FILES_PRESENT_UNVERIFIED')
   or not exists(select 1 from intake.pilot_manifest_status(v_e) x
      where x.presence_status='OBJECT_PRESENT_UNVERIFIED') then
   raise exception 'INTAKE MANIFEST FAIL: storage presence not reflected honestly';end if;

 if has_function_privilege('anon',
    'intake.pilot_capture_with_manifest(text,text,text,jsonb)','EXECUTE')
  or has_function_privilege('authenticated',
    'intake.pilot_receipt(uuid)','EXECUTE') then
   raise exception 'INTAKE MANIFEST FAIL: public permissions granted';end if;
 if (select public from storage.buckets
     where id='beta4-private-intake-stage') is distinct from false then
  raise exception 'INTAKE MANIFEST FAIL: bucket not private';end if;
 raise notice 'PRIVATE INTAKE PASS: readback RECEIVED/DUPLICATE; pending file distinct from actual object; private bucket + object presence never claims content verified';
end;
$test_intake_receipt$;

do $test_negative_private$
declare v_r jsonb;v_error text;
begin
 begin
  perform * from intake.pilot_capture_with_manifest(
    'sim-private-file-002','Real incident report, must not pass synthetic gate',
    'text','[]'::jsonb
  );
  raise exception 'PRIVATE INTAKE FAIL: real text accepted';
 exception when invalid_parameter_value then null;
 end;
 begin
  perform * from intake.pilot_capture_with_manifest(
    'sim-private-file-003','SYNTHETIC: external URL masquerades as file',
    'text','[{"client_ref":"a123","media_kind":"image","mime_type":"image/jpeg","bytes":100,"sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","url":"https://example.com/real.jpg"}]'::jsonb
  );
  raise exception 'PRIVATE INTAKE FAIL: URL accepted';
 exception when invalid_parameter_value then null;
 end;
 begin
  perform * from intake.pilot_capture_with_manifest(
    'sim-private-file-004','SYNTHETIC: too many bytes',
    'text',jsonb_build_array(jsonb_build_object(
      'client_ref','badbytes','media_kind','image','mime_type','image/png',
      'bytes',10485761,'sha256',repeat('a',64)
    ))
  );
  raise exception 'PRIVATE INTAKE FAIL: oversize accepted';
 exception when invalid_parameter_value then null;
 end;
 begin
  perform * from intake.pilot_capture_with_manifest(
    'sim-private-file-001',
    'SYNTHETIC: changed source text should not overwrite original',
    'voice_transcript',jsonb_build_array(jsonb_build_object(
     'client_ref','demo_photo_1','media_kind','image','mime_type','image/jpeg',
     'bytes',512,'sha256',repeat('a',64)
    ))
  );
  raise exception 'PRIVATE INTAKE FAIL: mutated same source accepted';
 exception when unique_violation then null;
 end;
 if (select count(*) from foundation.event
   where source_ref in ('sim-private-file-002','sim-private-file-003','sim-private-file-004'))<>0 then
  raise exception 'PRIVATE INTAKE FAIL: invalid source persisted';
 end if;
 raise notice 'PRIVATE INTAKE NEGATIVE PASS: real content gate, external URLs, oversize files and conflicting replays rejected';
end;
$test_negative_private$;

do $test_text_only$
declare v_e uuid;v_storage text;
begin
 select event_id,storage_receipt into v_e,v_storage
 from intake.pilot_capture_with_manifest(
   'sim-text-only-001','SYNTHETIC: simple standalone mock maintenance note.',
   'text','[]'::jsonb
 );
 if v_storage<>'TEXT_PERSISTED'
 or not exists(select 1 from intake.pilot_receipt(v_e) x
   where x.file_state='NO_FILES' and x.expected_files=0 and x.capture_confirmed) then
   raise exception 'PRIVATE INTAKE FAIL: zero-file text does not work';end if;
 raise notice 'PRIVATE INTAKE TEXT PASS: text-only captured with durable receipt, no file upload implied';
end;
$test_text_only$;
