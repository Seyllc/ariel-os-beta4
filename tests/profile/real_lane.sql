-- PRF-REAL (070): real lane with fictional data in a rolled-back transaction.
begin;
create function pg_temp.rl_call(k text,fn text,a jsonb) returns jsonb language sql as $$
 select public.ariel_os_connector(k,'call',jsonb_build_object('fn',fn,'args',a))
$$;
create function pg_temp.rl_grant(o uuid,dom text,cls text,sens text,purp text,ops text[]) returns void language sql as $$
 insert into profile.source_policy(principal_id,owner_id,lane,domain,source_class,sensitivity,purpose,operation,version,allowed,submission_ref,request_hash)
 select b.principal_id,o,'pilot:W6',dom,cls,sens,purp,op,1,true,'rl-'||dom||'-'||cls||'-'||sens||'-'||purp||'-'||op,'fixture'
 from profile_runtime.binding b cross join unnest(ops) op
$$;
do $$
declare k text; k2 text; a uuid; a2 uuid; o uuid; owner_event uuid; e_id uuid; e_pers uuid; e_prof uuid; e_syn uuid; e_unc uuid;
 r jsonb; item jsonb; q jsonb; first_id uuid; cid uuid; pers_id uuid; state0 text;
begin
 select access_key,agent_id into k,a from foundation.connector_issue_key('rl-a');
 select access_key,agent_id into k2,a2 from foundation.connector_issue_key('rl-b');
 select event_id into owner_event from foundation.capture_event_internal('owner_confirmation','fictional:rl:owner','SYNTHETIC FICTION','{"synthetic":true}',null,a);
 select entity_id into o from identity.register_party('person','Fictional RL owner','[{"kind":"email","value":"rl-owner@example.invalid"}]','owner_stated',owner_event);
 perform foundation.set_owner_identity(o,owner_event);
 select event_id into e_id from foundation.capture_event_internal('message','fictional:rl:id','fictional friend named','{"pilot":"W6"}',null,a);
 perform identity.register_party('person','Fictional RL friend','[{"kind":"email","value":"rl-friend@example.invalid"}]','owner_stated',e_id);
 select event_id into e_pers from foundation.capture_event_internal('message','fictional:rl:pers','fictional taste','{"pilot":"W6"}',null,a);
 perform personal.set_preference('fictional-rl-taste','fictional value',e_pers);
 select event_id into e_prof from foundation.capture_event_internal('message','fictional:rl:prof','fictional self remark','{"pilot":"W6","domains":["profile"]}',null,a);
 select event_id into e_syn from foundation.capture_event_internal('message','fictional:rl:syn','fictional','{"synthetic":true}',null,a);
 select event_id into e_unc from foundation.capture_event_internal('message','fictional:rl:unc','fictional uncited','{"pilot":"W6"}',null,a);
 select technical_state into strict state0 from foundation.event_processing where event_id=e_prof;

 -- Closed until enrollment, then default deny until the owner's policy.
 assert (select 'profile'=any(domains) from foundation.pilot where pilot='W6'), 'W6 covers profile';
 assert pg_temp.rl_call(k,'profile.admit_source',jsonb_build_object('event_id',e_id,'domain','identity'))->>'sqlstate'='42501', 'no binding';
 assert (profile_runtime.enroll_owner(gen_random_uuid()))->>'status'='ENROLLED', 'enroll';
 assert pg_temp.rl_call(k,'profile.admit_source',jsonb_build_object('event_id',e_id,'domain','identity'))->>'sqlstate'='42501', 'no policy';
 perform pg_temp.rl_grant(o,'identity','CANONICAL_REFERENCE','NORMAL','DISCOVERY',array['ACCESS','LEARN']);

 -- Admission is derived by the server.
 assert pg_temp.rl_call(k,'profile.admit_source',jsonb_build_object('event_id',e_id,'domain','identity','verified_agent_id',a2))->>'sqlstate'='42501', 'agent injection';
 r:=pg_temp.rl_call(k,'profile.admit_source',jsonb_build_object('event_id',e_id,'domain','identity'));
 assert r#>>'{result,status}'='ADMITTED' and r#>>'{result,source_class}'='CANONICAL_REFERENCE' and r#>>'{result,lane}'='pilot:W6' and r#>>'{result,sensitivity}'='NORMAL', 'admit '||r::text;
 assert pg_temp.rl_call(k,'profile.admit_source',jsonb_build_object('event_id',e_id,'domain','identity'))#>>'{result,status}'='DUPLICATE', 'duplicate';
 assert pg_temp.rl_call(k,'profile.admit_source',jsonb_build_object('event_id',e_id,'domain','work'))->>'sqlstate'='42501', 'wrong producer';
 assert pg_temp.rl_call(k,'profile.admit_source',jsonb_build_object('event_id',e_unc,'domain','identity'))->>'sqlstate'='42501', 'uncited';
 assert pg_temp.rl_call(k,'profile.admit_source',jsonb_build_object('event_id',e_syn,'domain','identity'))->>'sqlstate'='42501', 'synthetic event';
 assert pg_temp.rl_call(k,'profile.admit_source',jsonb_build_object('event_id',e_prof,'domain','profile'))->>'sqlstate'='42501', 'profile capture without policy';
 perform pg_temp.rl_grant(o,'profile','NATURAL_OBSERVATION','NORMAL','DISCOVERY',array['ACCESS','LEARN']);
 assert pg_temp.rl_call(k,'profile.admit_source',jsonb_build_object('event_id',e_prof,'domain','profile'))#>>'{result,source_class}'='NATURAL_OBSERVATION', 'profile capture';

 -- Contributions land in the real lane; unadmitted sources and mixes fail.
 item:='{"kind":"OBSERVATION","relation":"NEW","aspect":"CONDUCT","statement":"Fictional real observation"}';
 r:=pg_temp.rl_call(k,'profile.contribute',jsonb_build_object('submission_ref','rl-1','claim_id',null,'topic_key','rl-topic','item',item,
   'sources',jsonb_build_array(jsonb_build_object('event_id',e_id,'role','SUPPORT')),'dependencies','[]'::jsonb));
 assert r#>>'{result,status}'='RECORDED', 'contribute '||r::text;
 first_id:=(r#>>'{result,contribution_id}')::uuid; cid:=(r#>>'{result,claim_id}')::uuid;
 assert (select lane='pilot:W6' from profile.claim where id=cid), 'claim lane';
 assert pg_temp.rl_call(k,'profile.contribute',jsonb_build_object('submission_ref','rl-2','claim_id',null,'topic_key','rl-topic','item',item,
   'sources',jsonb_build_array(jsonb_build_object('event_id',e_id,'role','SUPPORT'),jsonb_build_object('event_id',e_unc,'role','SUPPORT')),'dependencies','[]'::jsonb))->>'sqlstate'='42501', 'unadmitted mix';

 -- Personal is RESTRICTED: separate grants, and the contribution label is raised.
 assert pg_temp.rl_call(k,'profile.admit_source',jsonb_build_object('event_id',e_pers,'domain','personal'))->>'sqlstate'='42501', 'restricted without policy';
 perform pg_temp.rl_grant(o,'personal','CANONICAL_REFERENCE','RESTRICTED','DISCOVERY',array['ACCESS','LEARN']);
 assert pg_temp.rl_call(k,'profile.admit_source',jsonb_build_object('event_id',e_pers,'domain','personal'))#>>'{result,sensitivity}'='RESTRICTED', 'restricted admit';
 r:=pg_temp.rl_call(k,'profile.contribute',jsonb_build_object('submission_ref','rl-3','claim_id',null,'topic_key','rl-pers','item',item,
   'sources',jsonb_build_array(jsonb_build_object('event_id',e_pers,'role','SUPPORT')),'dependencies','[]'::jsonb));
 pers_id:=(r#>>'{result,contribution_id}')::uuid;
 assert (select sensitivity='RESTRICTED' from profile.contribution where id=pers_id), 'label raised '||r::text;

 -- Facets by the author only; retrieval needs its own CONTEXT grants.
 assert pg_temp.rl_call(k2,'profile.admit_facet',jsonb_build_object('contribution_id',first_id,'route_domain','work','purpose','CONTEXT','guidance_kind','GUIDANCE','guidance','Fictional guidance'))->>'sqlstate'='42501', 'facet by other agent';
 assert pg_temp.rl_call(k,'profile.admit_facet',jsonb_build_object('contribution_id',first_id,'route_domain','work','purpose','CONTEXT','guidance_kind','GUIDANCE','guidance','Fictional guidance'))#>>'{result,status}'='ADMITTED', 'facet';
 q:='{"conversation_ref":"rl","route_domain":"work","purpose":"CONTEXT","audience":"OWNER_INTERNAL","selector":{"domain_topic":"rl-topic"}}';
 assert pg_temp.rl_call(k,'profile.retrieve',jsonb_build_object('query',q,'layer',1))#>>'{result,status}'='EMPTY', 'no context grant';
 perform pg_temp.rl_grant(o,'identity','CANONICAL_REFERENCE','NORMAL','CONTEXT',array['ACCESS','USE']);
 r:=pg_temp.rl_call(k,'profile.retrieve',jsonb_build_object('query',q,'layer',1));
 assert r#>>'{result,status}'='COMPLETE_PAGE' and r#>>'{result,items,0,source,origin_domain}'='identity', 'retrieve '||r::text;
 assert pg_temp.rl_call(k,'profile.retrieve',jsonb_build_object('query',q||'{"audience":"EXTERNAL_DRAFT"}','layer',1))#>>'{result,status}'='EMPTY', 'external closed';

 -- Suspension closes reads and writes; only removing it reopens.
 assert pg_temp.rl_call(k2,'profile.suspend_lane',jsonb_build_object('reason','fictional check'))#>>'{result,status}'='SUSPENDED', 'suspend';
 assert pg_temp.rl_call(k,'profile.retrieve',jsonb_build_object('query',q,'layer',1))#>>'{result,status}'='EMPTY', 'suspended read';
 assert pg_temp.rl_call(k,'profile.contribute',jsonb_build_object('submission_ref','rl-4','claim_id',cid,'topic_key',null,'item',item||jsonb_build_object('relation','REFINE','parent_id',first_id),
   'sources',jsonb_build_array(jsonb_build_object('event_id',e_id,'role','SUPPORT')),'dependencies','[]'::jsonb))->>'sqlstate'='42501', 'suspended write';
 delete from profile_runtime.suspension;
 assert pg_temp.rl_call(k,'profile.retrieve',jsonb_build_object('query',q,'layer',1))#>>'{result,status}'='COMPLETE_PAGE', 'resumed';

 -- An owner exclusion on a real claim applies.
 insert into profile.owner_control(principal_id,owner_id,lane,claim_id,purpose,action,reason,submission_ref,request_hash)
 select principal_id,o,'pilot:W6',cid,'ALL','EXCLUDE_USE','fictional','rl-x','fixture' from profile_runtime.binding;
 assert pg_temp.rl_call(k,'profile.retrieve',jsonb_build_object('query',q,'layer',1))#>>'{result,status}'='EMPTY', 'excluded';

 -- Profile never settles a producer event; revocation closes everything.
 assert exists(select from foundation.event_processing where event_id=e_prof and technical_state=state0), 'event untouched';
 assert (profile_runtime.revoke_owner())->>'status'='REVOKED', 'revoke';
 assert pg_temp.rl_call(k,'profile.admit_source',jsonb_build_object('event_id',e_unc,'domain','profile'))->>'sqlstate'='42501', 'revoked';
 raise notice 'PRF REAL LANE PASS: enrollment, derived admission, restricted domains, facets, retrieval grants, suspension, exclusion, revocation';
end $$;
rollback;
