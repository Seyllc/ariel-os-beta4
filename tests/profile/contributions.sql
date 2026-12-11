-- Synthetic cases through the public F4 SQL entry point.
begin;
create function pg_temp.prf_call(k text,fn text,a jsonb) returns jsonb language sql as $$
 select public.ariel_os_connector(k,'call',jsonb_build_object('fn',fn,'args',a))
$$;
select to_regprocedure('profile.recognize(jsonb,uuid)') is not null as has_delivery \gset
\if :has_delivery
\ir retrieval.sql
\endif
do $$
declare k text; k2 text; a uuid; a2 uuid; o uuid; e uuid; other uuid; mixed uuid; owner_event uuid;
 args jsonb; r jsonb; src jsonb; item jsonb; attachment jsonb; cid uuid; first_id uuid; second_id uuid; bad jsonb; initial_state text;
begin
 assert not exists(select from profile.claim);
 select access_key,agent_id into k,a from foundation.connector_issue_key('prf-fixture-a');
 select access_key,agent_id into k2,a2 from foundation.connector_issue_key('prf-fixture-b');
 select event_id into owner_event from foundation.capture_event_internal('owner_confirmation','fictional:prf:owner','SYNTHETIC FICTION','{"synthetic":true}',null,a);
 select entity_id into o from identity.register_party('person','Fictional PRF owner','[{"kind":"email","value":"prf-a@example.invalid"}]','owner_stated',owner_event);
 perform foundation.set_owner_identity(o,owner_event);
 -- Ordinary 065 fixtures need explicit, private setup once P3 gates exist.
 if to_regprocedure('profile.direct_principal()') is not null then
  insert into profile.owner_principal(owner_id) values(o);
  insert into profile_runtime.binding select true,id,o,gen_random_uuid(),true from profile.owner_principal where owner_id=o;
  insert into profile.source_policy(principal_id,owner_id,lane,domain,source_class,sensitivity,purpose,operation,version,allowed,submission_ref,request_hash)
  select principal_id,o,'synthetic','profile','NATURAL_OBSERVATION','NORMAL','DISCOVERY',op,1,true,op,'fixture'
  from profile_runtime.binding cross join unnest(array['ACCESS','LEARN']) ops(op);
 end if;
 select event_id into e from foundation.capture_event_internal('profile_fixture','fictional:prf:source','fictional observation','{"synthetic":true,"domain":"profile"}',null,a);
 select event_id into other from foundation.capture_event_internal('profile_fixture','fictional:prf:echo','fictional observation','{"synthetic":true,"domain":"profile"}',null,a2);
 select event_id into mixed from foundation.capture_event_internal('profile_fixture','fictional:prf:mixed','fictional mixed','{"synthetic":true,"domain":["profile","health"]}',null,a);
 insert into profile.fixture_source values(e,o,'synthetic','profile'),(other,o,'synthetic','profile'),(mixed,o,'synthetic','profile');
 select technical_state into strict initial_state from foundation.event_processing where event_id=e;
 src:=jsonb_build_object('event_id',e,'role','SUPPORT','dependence','INDEPENDENT');
 item:='{"kind":"OBSERVATION","relation":"NEW","aspect":"OTHER","statement":"Fictional observation"}';
 args:=jsonb_build_object('submission_ref','one','topic_key','fixture','claim_id',null,'item',item,'sources',jsonb_build_array(src),'dependencies','[]'::jsonb);
 assert pg_temp.prf_call(k,'profile.contribute',args||jsonb_build_object('verified_agent_id',a2))->>'sqlstate'='42501';
 r:=pg_temp.prf_call(k,'profile.contribute',args);
 if r#>>'{result,status}' is distinct from 'RECORDED' then raise exception 'contribute: %',r; end if;
 cid:=(r#>>'{result,claim_id}')::uuid; first_id:=(r#>>'{result,contribution_id}')::uuid;
 assert (select agent_id=a from profile.contribution where id=first_id);
 assert (select dependence='UNKNOWN' from profile.evidence where contribution_id=first_id);
 assert pg_temp.prf_call(k,'profile.contribute',args)#>>'{result,status}'='DUPLICATE';
 assert pg_temp.prf_call(k,'profile.contribute',args||'{"topic_key":"other"}')->>'sqlstate'='23505';
 foreach bad in array array[jsonb_build_object('event_id',mixed),jsonb_build_object('event_id',owner_event),jsonb_build_object('event_id',gen_random_uuid())] loop
 r:=pg_temp.prf_call(k,'profile.contribute',args||jsonb_build_object('submission_ref','bad','sources',jsonb_build_array(src,src||bad)));
 assert r->>'sqlstate'='42501',r::text;
 end loop;
 assert pg_temp.prf_call(k,'profile.contribute',args||jsonb_build_object('submission_ref','bad','item',item||'{"context":{"scope_note":[]}}'))->>'sqlstate'='22023';
 assert pg_temp.prf_call(k,'profile.contribute',args||jsonb_build_object('submission_ref','bad','item',item||'{"precision":"UNKNOWN","perspective_start":"2020-01-01Z"}'))->>'status'='error';
 assert pg_temp.prf_call(k,'profile.contribute',args||jsonb_build_object('submission_ref','bad','item',item||'{"kind":"SYNTHESIS"}'))->>'sqlstate'='22023';
 assert (select count(*)=1 from profile.claim);
 assert (select count(*)=1 from profile.evidence);
 args:=args||jsonb_build_object('claim_id',cid,'topic_key',null,'item',item||jsonb_build_object('parent_id',first_id,'relation','CHALLENGE','kind','SYNTHESIS'),
 'dependencies',jsonb_build_array(jsonb_build_object('prior_id',first_id,'relation','CONTRASTS')));
 r:=pg_temp.prf_call(k2,'profile.contribute',args);
 assert r#>>'{result,status}'='RECORDED',r::text;
 second_id:=(r#>>'{result,contribution_id}')::uuid;
 assert (select agent_id=a2 and parent_id=first_id from profile.contribution where id=second_id);
 r:=pg_temp.prf_call(k,'profile.contribute',args||jsonb_build_object('submission_ref','bad','dependencies',jsonb_build_array(jsonb_build_object('prior_id',gen_random_uuid(),'relation','CONTRASTS'))));
 assert r->>'sqlstate'='42501',r::text;
 attachment:=jsonb_build_object('contribution_id',first_id,'submission_ref','annex','source',src||jsonb_build_object('event_id',other,'role','CONTRADICT'));
 r:=pg_temp.prf_call(k2,'profile.attach_evidence',attachment);
 assert r#>>'{result,status}'='RECORDED',r::text;
 assert pg_temp.prf_call(k2,'profile.attach_evidence',attachment)#>>'{result,status}'='DUPLICATE';
 assert pg_temp.prf_call(k2,'profile.attach_evidence',attachment||jsonb_build_object('source',src))->>'sqlstate'='23505';
 assert (select count(distinct source_hash)=1 from profile.evidence);
 assert pg_temp.prf_call(k2,'profile.attach_evidence',attachment||jsonb_build_object('submission_ref','echo','source',src||jsonb_build_object('event_id',other)))->>'sqlstate'='23505';
 assert not exists(select from foundation.connector_readable() where rel in ('profile.claim','profile.contribution','profile.evidence','profile.fixture_source','profile.contribution_dependency'));
 assert (select array_agg(fn order by fn)=case when to_regprocedure('profile.recognize(jsonb,uuid)') is null then array['profile.attach_evidence','profile.contribute'] when to_regprocedure('profile.admit_source(uuid,text,uuid)') is not null then array['profile.admit_facet','profile.admit_source','profile.attach_evidence','profile.contribute','profile.inspect_source','profile.link_entity','profile.recognize','profile.record_material_use','profile.retrieve','profile.suspend_lane'] else array['profile.attach_evidence','profile.contribute','profile.inspect_source','profile.link_entity','profile.recognize','profile.record_material_use','profile.retrieve'] end from foundation.connector_callable() where fn like 'profile.%');
 assert public.ariel_os_connector(k,'read','{"rel":"profile.evidence"}')->>'sqlstate'='42501';
 assert not exists(select from unnest(array['anon','authenticated','service_role']) roles(n) where has_schema_privilege(n,'profile','USAGE'));
 assert (select count(*)=5 from foundation.backup_tables() where rel in ('profile.claim','profile.contribution','profile.evidence','profile.fixture_source','profile.contribution_dependency'));
 begin
 insert into profile.contribution_dependency select prior_id,contribution_id,owner_id,lane,prior_ordinal,ordinal,relation,clock_timestamp() from profile.contribution_dependency;
 raise exception 'Cycle accepted'; exception when check_violation then null; end;
 begin
 update profile.claim set topic_key='mutated'; raise exception 'Mutation accepted'; exception when sqlstate '55000' then null; end;
 begin
 insert into profile.fixture_source values(gen_random_uuid(),o,'pilot:fiction','profile'); raise exception 'Pilot accepted'; exception when check_violation then null; end;
 assert exists(select from foundation.event_processing where event_id=e and technical_state=initial_state);
 if to_regprocedure('pg_temp.test_retrieval(text,text,uuid,uuid,uuid,uuid)') is not null then
 perform pg_temp.test_retrieval(k,k2,o,a,first_id,second_id);
 end if;
 perform pg_sleep(0.01);
 select entity_id into o from identity.register_party('person','Fictional PRF other','[{"kind":"email","value":"prf-b@example.invalid"}]','owner_stated',owner_event);
 insert into foundation.owner_identity(entity_id,source_event_id,recorded_at) values(o,owner_event,clock_timestamp());
 assert pg_temp.prf_call(k2,'profile.attach_evidence',attachment)->>'sqlstate'='42501';
 raise notice 'PRF P1/P2 PASS';
end $$;
select to_regprocedure('profile.direct_principal()') is not null as has_p3b \gset
\if :has_p3b
\ir owner_controls.sql
\endif
\if :{?prf_keep_fixture}
commit;
\else
rollback;
\endif
