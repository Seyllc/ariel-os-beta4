-- Called inside the existing synthetic F4 fixture before its owner switch.
create function pg_temp.test_retrieval(k text,k2 text,o uuid,a uuid,base uuid,child uuid) returns void language plpgsql as $$
declare p profile.owner_principal; q jsonb:='{"conversation_ref":"fixture-127","route_domain":"work","purpose":"CONTEXT","audience":"OWNER_INTERNAL","selector":{"domain_topic":"fixture"}}';
 req jsonb; recognized jsonb; denied jsonb; page jsonb; receipt jsonb; use_args jsonb; ref uuid; saved_binding profile_runtime.binding;
begin
 select * into strict p from profile.owner_principal;
 insert into profile.retrieval_facet values(base,'work','REFLECTION',o,a,'GUIDANCE','Ask once.',default);
 req:=jsonb_build_object('query',q);
 denied:=pg_temp.prf_call(k,'profile.recognize',req)->'result';
 assert denied='{"available":false}', coalesce(denied::text,'NULL');
 insert into profile.source_policy(principal_id,owner_id,lane,domain,source_class,sensitivity,purpose,operation,version,allowed,submission_ref,request_hash)
 select p.id,o,'synthetic','profile','NATURAL_OBSERVATION','NORMAL',purpose,op,1,true,purpose||op,'fixture'
 from (values ('REFLECTION','RECOGNIZE'),('CONTEXT','RECOGNIZE')) x(purpose,op);
 recognized:=pg_temp.prf_call(k,'profile.recognize',req)->'result';
 assert recognized='{"available":true}',recognized::text;
 assert pg_temp.prf_call(k,'profile.retrieve',req||'{"layer":2}')#>>'{result,status}'='EMPTY';
 q:=q||'{"purpose":"REFLECTION"}'; req:=jsonb_build_object('query',q);
 assert pg_temp.prf_call(k,'profile.retrieve',req||'{"layer":1}')#>>'{result,status}'='EMPTY';
 insert into profile.source_policy(principal_id,owner_id,lane,domain,source_class,sensitivity,purpose,operation,version,allowed,submission_ref,request_hash)
 select p.id,o,'synthetic','profile','NATURAL_OBSERVATION','NORMAL','REFLECTION',op,1,true,'reflect-'||op,'fixture'
 from unnest(array['ACCESS','USE']) u(op);
 page:=pg_temp.prf_call(k,'profile.retrieve',req||'{"layer":1}')->'result';
 assert page#>>'{items,0,guidance}'='Ask once.' and not ((page#>'{items,0}')?'statement'),page::text;
 page:=pg_temp.prf_call(k,'profile.retrieve',req||'{"layer":2}')->'result';
 assert jsonb_array_length(page#>'{items,0,evidence}')=2,page::text;
 ref:=(page->>'query_ref')::uuid;
 use_args:=req||jsonb_build_object('query_ref',ref,'selection',jsonb_build_array(base),'submission_ref','use-127','impact','QUESTION');
 receipt:=pg_temp.prf_call(k,'profile.record_material_use',use_args);
 assert receipt#>>'{result,receipt}' is not null,receipt::text;
 assert pg_temp.prf_call(k,'profile.record_material_use',use_args)=receipt;
 assert pg_temp.prf_call(k2,'profile.record_material_use',use_args)->>'sqlstate'='42501';
 assert pg_temp.prf_call(k,'profile.retrieve',jsonb_build_object('query',q||'{"audience":"EXTERNAL_DRAFT"}','layer',2))#>>'{result,status}'='EMPTY';
 assert pg_temp.prf_call(k,'profile.record_material_use',use_args||jsonb_build_object('query',q||'{"purpose":"CONTEXT"}'))->>'sqlstate'='42501';
 assert pg_temp.prf_call(k,'profile.retrieve',req||jsonb_build_object('layer',2,'verified_agent_id',a))->>'sqlstate'='42501';
 insert into profile.source_policy(principal_id,owner_id,lane,domain,source_class,sensitivity,purpose,operation,version,allowed,submission_ref,request_hash)
 values(p.id,o,'synthetic','profile','NATURAL_OBSERVATION','NORMAL','REFLECTION','USE',2,false,'deny-use','fixture');
 assert pg_temp.prf_call(k,'profile.record_material_use',use_args)->>'sqlstate'='42501';
 assert pg_temp.prf_call(k,'profile.inspect_source',req||jsonb_build_object('ref',page#>>'{items,0,evidence,0,ref}'))#>>'{result,role}' is not null;
 insert into profile.source_policy(principal_id,owner_id,lane,domain,source_class,sensitivity,purpose,operation,version,allowed,submission_ref,request_hash)
 values(p.id,o,'synthetic','profile','NATURAL_OBSERVATION','NORMAL','REFLECTION','USE',3,true,'restore-use','fixture');
 -- Identical output after reauthorization cannot revive any prior handle.
 assert pg_temp.prf_call(k,'profile.record_material_use',use_args)->>'sqlstate'='42501';
 assert pg_temp.prf_call(k,'profile.retrieve',req||jsonb_build_object('layer',2,'revalidate',ref))#>>'{result,status}'='EMPTY';
 assert pg_temp.prf_call(k,'profile.retrieve',req||jsonb_build_object('layer',2,'cursor',ref))#>>'{result,status}'='EMPTY';
 page:=pg_temp.prf_call(k,'profile.retrieve',req||'{"layer":2}')->'result';
 ref:=(page->>'query_ref')::uuid;
 use_args:=use_args||jsonb_build_object('query_ref',ref,'submission_ref','binding-cycle');
 assert pg_temp.prf_call(k,'profile.record_material_use',use_args)#>>'{result,receipt}' is not null;
 delete from profile_runtime.binding returning * into strict saved_binding;
 insert into profile_runtime.binding select saved_binding.*;
 assert pg_temp.prf_call(k,'profile.record_material_use',use_args)->>'sqlstate'='42501';
 assert pg_temp.prf_call(k,'profile.retrieve',req||jsonb_build_object('layer',2,'revalidate',ref))#>>'{result,status}'='EMPTY';
 page:=pg_temp.prf_call(k,'profile.retrieve',req||'{"layer":2}')->'result';
 ref:=(page->>'query_ref')::uuid;
 use_args:=use_args||jsonb_build_object('query_ref',ref,'submission_ref','correction-cycle');
 assert pg_temp.prf_call(k,'profile.record_material_use',use_args)#>>'{result,receipt}' is not null;
 assert pg_temp.prf_call(k,'profile.recognize',jsonb_build_object('query',q||jsonb_build_object('selector',jsonb_build_object('entity_id',o))))->'result'=recognized;
 assert pg_temp.prf_call(k,'profile.recognize',jsonb_build_object('query',q||jsonb_build_object('selector',jsonb_build_object('entity_id',gen_random_uuid()))))->'result'=denied;
 insert into profile.retrieval_facet values(child,'work','REFLECTION',o,a,'CORRECTION','Ask twice.',default);
 assert pg_temp.prf_call(k,'profile.record_material_use',use_args)->>'sqlstate'='42501';
 assert pg_temp.prf_call(k,'profile.retrieve',req||jsonb_build_object('layer',2,'revalidate',ref))#>>'{result,status}'='EMPTY';
 perform profile.record_control(p,jsonb_build_object('op','submit_owner_control','submission_ref','exclude-127','claim_id',(select claim_id from profile.contribution where id=base),'contribution_id',base,'purpose','REFLECTION','action','EXCLUDE_USE','reason','fixture'),'fixture');
 assert pg_temp.prf_call(k,'profile.recognize',req)->'result'=denied;
 assert pg_temp.prf_call(k,'profile.retrieve',req||'{"layer":2}')#>>'{result,status}'='EMPTY';
 assert pg_temp.prf_call(k,'profile.recognize',jsonb_build_object('query',q||'{"selector":{"domain_topic":"absent"}}'))->'result'=denied;
 raise notice 'PRF retrieval and material use through F4 PASS';
end $$;
