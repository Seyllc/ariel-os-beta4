-- Called inside the existing synthetic F4 fixture before its owner switch.
create function pg_temp.test_retrieval(k text,k2 text,o uuid,a uuid,base uuid,child uuid) returns void language plpgsql as $$
declare p profile.owner_principal; q jsonb:='{"conversation_ref":"fixture-127","route_domain":"work","purpose":"CONTEXT","audience":"OWNER_INTERNAL","selector":{"domain_topic":"fixture"}}';
 req jsonb; recognized jsonb; denied jsonb; page jsonb; receipt jsonb; use_args jsonb; ref uuid; saved_binding profile_runtime.binding; sibling uuid; next_page jsonb; paged_ref uuid; paged_args jsonb; seed jsonb;
begin
 select * into strict p from profile.owner_principal;
 insert into profile.retrieval_facet values(base,'work','REFLECTION',a,'GUIDANCE','Ask once.',default);
 assert pg_temp.prf_call(k2,'profile.link_entity',jsonb_build_object('contribution_id',base,'entity_id',o))->>'sqlstate'='42501';
 assert pg_temp.prf_call(k,'profile.link_entity',jsonb_build_object('contribution_id',base,'entity_id',gen_random_uuid()))->>'sqlstate'='22023';
 assert pg_temp.prf_call(k,'profile.link_entity',jsonb_build_object('contribution_id',base,'entity_id',o))#>>'{result,status}'='LINKED';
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
 assert pg_temp.prf_call(k,'profile.retrieve',jsonb_build_object('query',q||'{"known_at":"2000-01-01T00:00:00Z"}','layer',2))#>>'{result,status}'='EMPTY';
 assert pg_temp.prf_call(k,'profile.retrieve',jsonb_build_object('query',q||'{"as_of":"2020-01-01T00:00:00Z"}','layer',2))#>>'{result,status}'='EMPTY';
 assert pg_temp.prf_call(k,'profile.retrieve',jsonb_build_object('query',q||'{"route_domain":"therapy"}','layer',2))#>>'{result,status}'='EMPTY';
 receipt:=pg_temp.prf_call(k,'profile.record_material_use',use_args);
 assert receipt#>>'{result,receipt}' is not null,receipt::text;
 assert pg_temp.prf_call(k,'profile.record_material_use',use_args)=receipt;
 assert pg_temp.prf_call(k2,'profile.record_material_use',use_args)->>'sqlstate'='42501';
 assert pg_temp.prf_call(k,'profile.retrieve',jsonb_build_object('query',q||'{"audience":"EXTERNAL_DRAFT"}','layer',2))#>>'{result,status}'='EMPTY';
 assert pg_temp.prf_call(k,'profile.record_material_use',use_args||jsonb_build_object('query',q||'{"purpose":"CONTEXT"}'))->>'sqlstate'='42501';
 assert pg_temp.prf_call(k,'profile.retrieve',req||jsonb_build_object('layer',2,'verified_agent_id',a))->>'sqlstate'='42501';
 -- Exercise a cursor actually returned by F4, with an authorized second page.
 begin
 select jsonb_build_object('claim_id',claim_id,'item',jsonb_build_object('parent_id',base,'relation','REFINE','kind','OBSERVATION','aspect','OTHER','statement','Fixture page'),
 'sources',jsonb_build_array(jsonb_build_object('event_id',(select fixture_event_id from profile.evidence where contribution_id=base limit 1),'role','SUPPORT')),
 'dependencies','[]'::jsonb,'topic_key',null) into seed from profile.contribution where id=base;
 for i in 1..6 loop
 select (pg_temp.prf_call(k,'profile.contribute',seed||jsonb_build_object('submission_ref','page-'||i))#>>'{result,contribution_id}')::uuid into sibling;
 insert into profile.retrieval_facet values(sibling,'work','REFLECTION',a,'GUIDANCE','Fixture form',default);
 end loop;
 next_page:=pg_temp.prf_call(k,'profile.retrieve',req||'{"layer":2}')->'result';
 assert next_page->>'status'='LIMIT' and jsonb_array_length(next_page->'items')=5 and octet_length((next_page->'items')::text)<=8192,next_page::text;
 paged_ref:=(next_page->>'cursor')::uuid;
 paged_args:=req||jsonb_build_object('layer',2,'cursor',paged_ref);
 assert jsonb_array_length(pg_temp.prf_call(k,'profile.retrieve',paged_args)#>'{result,items}')=2;
 next_page:=pg_temp.prf_call(k,'profile.retrieve',req||'{"layer":1}')->'result';
 assert jsonb_array_length(next_page->'items')=3 and octet_length((next_page->'items')::text)<=2048;
 update profile_runtime.binding set reconciled=false;
 update profile_runtime.binding set reconciled=true;
 assert pg_temp.prf_call(k,'profile.retrieve',paged_args)#>>'{result,status}'='EMPTY';
 raise exception using errcode='P0127',message='roll back pagination fixture';
 exception when sqlstate 'P0127' then null; end;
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
 insert into profile.retrieval_facet values(child,'work','REFLECTION',a,'CORRECTION','Ask twice.',default);
 assert pg_temp.prf_call(k,'profile.record_material_use',use_args)->>'sqlstate'='42501';
 assert pg_temp.prf_call(k,'profile.retrieve',req||jsonb_build_object('layer',2,'revalidate',ref))#>>'{result,status}'='EMPTY';
 perform profile.record_control(p,jsonb_build_object('op','submit_owner_control','submission_ref','exclude-127','claim_id',(select claim_id from profile.contribution where id=base),'contribution_id',base,'purpose','REFLECTION','action','EXCLUDE_USE','reason','fixture'),'fixture');
 assert pg_temp.prf_call(k,'profile.recognize',req)->'result'=denied;
 assert pg_temp.prf_call(k,'profile.retrieve',req||'{"layer":2}')#>>'{result,status}'='EMPTY';
 assert pg_temp.prf_call(k,'profile.recognize',jsonb_build_object('query',q||'{"selector":{"domain_topic":"absent"}}'))->'result'=denied;
 raise notice 'PRF retrieval and material use through F4 PASS';
end $$;
