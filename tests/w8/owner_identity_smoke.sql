-- Gate W8 (sql/037): owner pointer in the index. Synthetic data only. Run after sql/038.
do $w8$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-00000000c037';
 v_owner uuid; v_other uuid; v_org uuid; v_conf uuid; v_chat uuid; v_ok boolean;
begin
 if foundation.index() ? 'owner' then
   raise exception 'W8 FAIL: index shows an owner before one is set';
 end if;

 select event_id into v_conf from foundation.capture_event_internal('owner_confirmation','fictional:w8:conf',
   'SYNTHETIC FICTION: yes, that node is me','{"synthetic":true,"owner_confirmation":{"answer":"YES"}}'::jsonb,null,v_agent);
 select event_id into v_chat from foundation.capture_event_internal('w8-chat','fictional:w8:chat',
   'SYNTHETIC FICTION: ordinary chat','{"synthetic":true}'::jsonb,null,v_agent);

 select entity_id into v_owner from identity.register_party('person','Fictional Owner W8',
   '[{"kind":"email","value":"owner.w8@example.invalid"}]'::jsonb,'owner_stated',v_conf);
 select entity_id into v_other from identity.register_party('person','Fictional Other W8',
   '[{"kind":"email","value":"other.w8@example.invalid"}]'::jsonb,'owner_stated',v_conf);
 v_org:=identity.register('site','Fictional Site W8');


 -- 1. Only a person can be the owner.
 v_ok:=false;
 begin perform foundation.set_owner_identity(v_org,v_conf);
 exception when sqlstate '22023' then v_ok:=true; end;
 if not v_ok then raise exception 'W8 FAIL: a non-person (site) became the owner'; end if;

 -- 2. Only an owner_confirmation event can set it.
 v_ok:=false;
 begin perform foundation.set_owner_identity(v_owner,v_chat);
 exception when sqlstate '22023' then v_ok:=true; end;
 if not v_ok then raise exception 'W8 FAIL: an ordinary event set the owner'; end if;
 raise notice 'W8 GUARDS PASS: person only, owner_confirmation only';

 -- 3. The index names the owner.
 perform foundation.set_owner_identity(v_owner,v_conf);
 if foundation.index()->'owner'->>'entity_id' is distinct from v_owner::text
    or foundation.bootstrap()->'owner'->>'label' is distinct from 'Fictional Owner W8' then
   raise exception 'W8 FAIL: index/bootstrap do not name the owner';
 end if;

 -- 4. Append-only: the latest row wins; rows cannot be edited or deleted.
 perform pg_sleep(0.01);
 perform foundation.set_owner_identity(v_other,v_conf);
 if foundation.index()->'owner'->>'entity_id' is distinct from v_other::text then
   raise exception 'W8 FAIL: latest owner row does not win';
 end if;
 v_ok:=false;
 begin delete from foundation.owner_identity; exception when others then v_ok:=true; end;
 if not v_ok then raise exception 'W8 FAIL: owner rows can be deleted'; end if;
 v_ok:=false;
 begin update foundation.owner_identity set entity_id=v_owner; exception when others then v_ok:=true; end;
 if not v_ok then raise exception 'W8 FAIL: owner rows can be edited'; end if;
 raise notice 'W8 INDEX PASS: owner in index and bootstrap; append-only, latest wins';
 raise notice 'W8 PASS';
end $w8$;
