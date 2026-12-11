-- Included in the 065 fixture transaction only after 067. Private helpers
-- exercise storage semantics; live authentication has a separate HTTP test.
do $$
declare p profile.owner_principal; base uuid; child uuid; claim uuid; k text; a jsonb; r jsonb; x uuid; y uuid;
begin
 select * into strict p from profile.owner_principal;
 select c.id,c.claim_id into strict base,claim from profile.contribution c where parent_id is null;
 select id into strict child from profile.contribution where parent_id=base;
 insert into foundation.owner_identity(entity_id,source_event_id,recorded_at)
 select p.owner_id,source_event_id,clock_timestamp() from foundation.owner_identity limit 1;
 a:=jsonb_build_object('op','submit_owner_control','submission_ref','exclude-1','claim_id',claim,'contribution_id',base,
 'purpose','DISCOVERY','action','EXCLUDE_USE','reason','fixture');
 r:=profile.record_control(p,a,sha256(convert_to(a::text,'UTF8'))); x:=(r->>'id')::uuid;
 assert profile.excluded(p.owner_id,claim,array[child],'DISCOVERY');
 assert not profile.excluded(p.owner_id,claim,array[child],'CONTEXT');
 assert profile.record_control(p,a,sha256(convert_to(a::text,'UTF8')))->>'status'='DUPLICATE';
 a:=a||'{"submission_ref":"exclude-2"}'; r:=profile.record_control(p,a,'fixture'); y:=(r->>'id')::uuid;
 a:=a||jsonb_build_object('submission_ref','restore-1','action','RESTORE_USE','referenced_exclusion',x);
 begin perform profile.record_control(p,a||'{"purpose":"ALL"}','fixture');
 raise exception 'Wrong restore scope'; exception when invalid_parameter_value then null; end;
 perform profile.record_control(p,a,'fixture');
 assert profile.excluded(p.owner_id,claim,array[child],'DISCOVERY');
 perform profile.record_control(p,a||jsonb_build_object('submission_ref','restore-2','referenced_exclusion',y),'fixture');
 assert not profile.excluded(p.owner_id,claim,array[child],'DISCOVERY');
 a:=a-'referenced_exclusion'||'{"submission_ref":"erase","action":"REQUEST_ERASURE","purpose":"ALL"}';
 r:=profile.record_control(p,a,'fixture');
 assert profile.excluded(p.owner_id,claim,array[child],'CONTEXT');
 assert exists(select from profile.contribution where id=base);
 begin perform profile.record_control(p,a||jsonb_build_object('action','RESTORE_USE','submission_ref','invalid','referenced_exclusion',r->>'id'),'fixture');
 raise exception 'Erasure request lifted'; exception when invalid_parameter_value then null; end;
 select access_key into k from foundation.connector_issue_key('p3-control-agent');
 assert public.ariel_os_connector(k,'call',jsonb_build_object('fn','profile.record_control','args','{}'::jsonb))->>'sqlstate'='42501';
 assert public.ariel_os_connector(k,'read','{"rel":"profile.owner_control"}')->>'sqlstate'='42501';
 assert not exists(select from foundation.connector_readable() where rel like 'profile%');
 assert not has_function_privilege('service_role','public.ariel_os_connector(jsonb)','EXECUTE');
 assert not has_function_privilege('authenticated','public.ariel_os_connector(text,text,jsonb)','EXECUTE');
 assert not has_schema_privilege('authenticated','profile_runtime','USAGE');
 assert not exists(select from foundation.backup_tables() where rel like 'profile_runtime.%' or rel like 'auth.%');
 raise notice 'P3 CONTROLS PASS: inherited exclusions, exact restore, erasure, F4 separation';
end $$;
