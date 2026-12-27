-- B1 fixture: a fictional REAL-lane (pilot:W6) Profile contribution, KEPT
-- (committed) in the disposable fixture database so the B1 round trip covers
-- real-lane provenance. Run after tests/profile/contributions.sql with
-- prf_keep_fixture=1 and before public.ariel_os_backup. Fictional data only:
-- the pilot marker is what a real capture carries; no real person or source.
begin;
create function pg_temp.b1r_call(k text,fn text,a jsonb) returns jsonb language sql as $$
 select public.ariel_os_connector(k,'call',jsonb_build_object('fn',fn,'args',a))
$$;
do $$
declare k text; a uuid; o uuid; owner_event uuid; e_id uuid; r jsonb;
begin
 select access_key,agent_id into k,a from foundation.connector_issue_key('b1-real-fixture');
 select event_id into owner_event from foundation.capture_event_internal('owner_confirmation','fictional:b1r:owner','SYNTHETIC FICTION','{"synthetic":true}',null,a);
 select entity_id into o from identity.register_party('person','Fictional B1R owner','[{"kind":"email","value":"b1r-owner@example.invalid"}]','owner_stated',owner_event);
 perform foundation.set_owner_identity(o,owner_event);
 assert (profile_runtime.enroll_owner(gen_random_uuid()))->>'status'='ENROLLED', 'B1R enroll';
 insert into profile.source_policy(principal_id,owner_id,lane,domain,source_class,sensitivity,purpose,operation,version,allowed,submission_ref,request_hash)
 select b.principal_id,o,'pilot:W6','identity','CANONICAL_REFERENCE','NORMAL','DISCOVERY',op,1,true,'b1r-identity-'||op,'fixture'
   from profile_runtime.binding b cross join unnest(array['ACCESS','LEARN']) op;
 select event_id into e_id from foundation.capture_event_internal('message','fictional:b1r:id','fictional friend named','{"pilot":"W6"}',null,a);
 perform identity.register_party('person','Fictional B1R friend','[{"kind":"email","value":"b1r-friend@example.invalid"}]','owner_stated',e_id);
 r:=pg_temp.b1r_call(k,'profile.admit_source',jsonb_build_object('event_id',e_id,'domain','identity'));
 assert r#>>'{result,lane}'='pilot:W6', 'B1R admit '||r::text;
 r:=pg_temp.b1r_call(k,'profile.contribute',jsonb_build_object('submission_ref','b1r-1','claim_id',null,'topic_key','b1r-topic',
   'item','{"kind":"OBSERVATION","relation":"NEW","aspect":"CONDUCT","statement":"Fictional real-lane observation"}'::jsonb,
   'sources',jsonb_build_array(jsonb_build_object('event_id',e_id,'role','SUPPORT')),'dependencies','[]'::jsonb));
 assert r#>>'{result,status}'='RECORDED', 'B1R contribute '||r::text;
 assert exists(select from profile.evidence where lane='pilot:W6'), 'B1R real-lane evidence';
 -- A valid parent edge lets the negative test change only parent_id.
 r:=pg_temp.b1r_call(k,'profile.contribute',jsonb_build_object(
   'submission_ref','b1r-2','claim_id',r#>>'{result,claim_id}','topic_key',null,
   'item',jsonb_build_object('kind','OBSERVATION','relation','REFINE','aspect','CONDUCT',
      'statement','Fictional refinement','parent_id',r#>>'{result,contribution_id}'),
   'sources',jsonb_build_array(jsonb_build_object('event_id',e_id,'role','SUPPORT')),'dependencies','[]'::jsonb));
 assert r#>>'{result,status}' is not distinct from 'RECORDED', 'B1R refinement '||r::text;
 raise notice 'B1R FIXTURE PASS: a fictional pilot:W6 Profile contribution kept for the round trip';
end $$;
commit;
