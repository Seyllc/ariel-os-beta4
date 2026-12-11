begin;
do $$
declare o uuid; p uuid; ev uuid; mask int; i int; ops text[]:=array['RECOGNIZE','ACCESS','LEARN','USE'];
begin
 select event_id into ev from foundation.capture_event_internal('owner_confirmation','fictional:p3:matrix','SYNTHETIC','{"synthetic":true}',null,gen_random_uuid());
 select entity_id into o from identity.register_party('person','Fictional Matrix','[{"kind":"email","value":"matrix@example.invalid"}]','owner_stated',ev);
 insert into profile.owner_principal(owner_id) values(o) returning id into p;
 insert into profile_runtime.binding values(true,p,o,gen_random_uuid(),true);
 assert not profile.policy_allowed(o,'synthetic','profile','NATURAL_OBSERVATION','NORMAL','DISCOVERY','ACCESS');
 for mask in 0..15 loop
  for i in 1..4 loop
   insert into profile.source_policy(principal_id,owner_id,lane,domain,source_class,sensitivity,purpose,operation,version,allowed,submission_ref,request_hash)
   values(p,o,'synthetic','profile','NATURAL_OBSERVATION','NORMAL','DISCOVERY',ops[i],mask+1,(mask & (1<<(i-1)))<>0,mask||':'||i,'fixture');
  end loop;
  for i in 1..4 loop
   assert profile.policy_allowed(o,'synthetic','profile','NATURAL_OBSERVATION','NORMAL','DISCOVERY',ops[i])=((mask & (1<<(i-1)))<>0);
  end loop;
 end loop;
 assert not profile.policy_allowed(o,'synthetic','profile','NATURAL_OBSERVATION','NORMAL','CONTEXT','ACCESS');
 assert not profile.policy_allowed(o,'synthetic','profile','NATURAL_OBSERVATION','RESTRICTED','DISCOVERY','ACCESS');
 assert not profile.policy_allowed(o,'pilot','profile','NATURAL_OBSERVATION','NORMAL','DISCOVERY','ACCESS');
 assert not profile.policy_allowed(gen_random_uuid(),'synthetic','profile','NATURAL_OBSERVATION','NORMAL','DISCOVERY','ACCESS');
 update profile_runtime.binding set reconciled=false;
 assert not profile.policy_allowed(o,'synthetic','profile','NATURAL_OBSERVATION','NORMAL','DISCOVERY','ACCESS');
 raise notice 'P3 POLICY PASS: 16 independent combinations, exact scope and reconciliation';
end $$;
rollback;
