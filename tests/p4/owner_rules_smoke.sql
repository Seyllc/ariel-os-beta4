-- Gate P4 acceptance: the owner's rules for agents, global in R1 and per
-- domain in index(domain); only the owner writes them. Synthetic texts.
-- Run after sql/029.
do $p4$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-00000000c018';
 v_own uuid; v_ag uuid; v_top jsonb; v_w jsonb; v_o jsonb; v_x jsonb; v_long text:=repeat('x',230);
begin
 -- 1. The entry and the probe point to the rules; each domain says when to open it.
 if public.ariel_os_probe()->>'first' not like '%owner_rules%' or length(public.ariel_os_probe()::text)>300
    or (foundation.index()->>'protocol_version')::int<>5
    or (select d.value->>'open_when' from jsonb_array_elements(foundation.index()->'domains') d where d.value->>'domain'='work') not like '%screenshot%' then
   raise exception 'P4 FAIL: pointers';
 end if;
 raise notice 'P4 POINTERS PASS: R0 says read the index and follow owner_rules; every domain says when to open it';

 -- 2. Only the owner writes.
 select event_id into v_ag from foundation.capture_event_internal('agent_note','fictional:p4:agent',
   'SYNTHETIC: an agent wants a rule','{"synthetic":true}'::jsonb,null,v_agent);
 select event_id into v_own from foundation.capture_event_internal('owner_confirmation','fictional:p4:owner',
   'SYNTHETIC: sí, guarda esas reglas','{"synthetic":true}'::jsonb,null,v_agent);
 begin perform foundation.set_owner_rule('global','test_rule','Agent-made rule','agent',v_ag);
   raise exception 'P4 FAIL: an agent set a rule';
 exception when sqlstate '22023' then null; end;
 begin perform foundation.set_owner_rule('nowhere','test_rule','x','owner',v_own);
   raise exception 'P4 FAIL: unknown scope';
 exception when sqlstate '22023' then null; end;
 if foundation.set_owner_rule('global','zz_test_critic','SYNTHETIC: be a critical mentor.','owner in chat',v_own)<>1 then
   raise exception 'P4 FAIL: set global'; end if;
 if foundation.set_owner_rule('work','zz_test_screens','SYNTHETIC: work screenshot rule.','owner in chat',v_own)<>1 then
   raise exception 'P4 FAIL: set work'; end if;
 if foundation.set_owner_rule('global','zz_test_critic','SYNTHETIC: be a critical mentor.','owner in chat',v_own)<>1 then
   raise exception 'P4 FAIL: replay'; end if;
 raise notice 'P4 OWNER PASS: only an owner_confirmation event sets a rule; unknown scope refused; same text replays';

 -- 3. Global rules travel with the entry; a domain's rules only with that domain.
 v_top:=foundation.index(); v_w:=foundation.index('work'); v_o:=foundation.index('office');
 -- From 052 (X2) a new global rule is STANDARD: it travels in foundation.rules(), not in R1.
 if to_regprocedure('foundation.rules()') is null then v_x:=v_top->'owner_rules';
 else execute 'select foundation.rules()->''owner_rules''' into v_x; end if;
 if not (v_x ? 'SYNTHETIC: be a critical mentor.')
    or v_top::text like '%work screenshot rule%'
    or not (v_w->'owner_rules' ? 'SYNTHETIC: work screenshot rule.') or v_o::text like '%work screenshot rule%' then
   raise exception 'P4 FAIL: scopes';
 end if;
 -- New version replaces; an empty body retires; history stays.
 -- Side effects run one per statement (OR evaluation order is not guaranteed).
 if foundation.set_owner_rule('work','zz_test_screens','SYNTHETIC: work screenshot rule v2.','owner in chat',v_own)<>2 then
   raise exception 'P4 FAIL: version number';
 end if;
 if not (foundation.index('work')->'owner_rules' ? 'SYNTHETIC: work screenshot rule v2.')
    or jsonb_array_length(foundation.index('work')->'owner_rules')<>1 then
   raise exception 'P4 FAIL: version';
 end if;
 perform foundation.set_owner_rule('work','zz_test_screens',null,'owner in chat',v_own);
 if foundation.index('work') ? 'owner_rules'
    or (select count(*) from foundation.owner_rule where rule_key='zz_test_screens')<>3 then
   raise exception 'P4 FAIL: retire';
 end if;
 begin update foundation.owner_rule set body='x' where rule_key='zz_test_critic'; raise exception 'P4 FAIL: rule edited in place';
 exception when sqlstate '55000' then null; end;
 raise notice 'P4 SCOPE PASS: global rules in R1, work rules only in index(work); new versions replace, empty retires, history kept';

 -- 4. Budget: the entry never saturates.
 begin
   for i in 1..8 loop
     perform foundation.set_owner_rule('global','zz_test_long_'||i,v_long,'owner in chat',v_own);
   end loop;
   raise exception 'P4 FAIL: global budget not enforced';
 exception when sqlstate '22023' then null; end;
 begin perform foundation.set_owner_rule('global','zz_test_huge',repeat('y',241),'owner',v_own);
   raise exception 'P4 FAIL: rule over 240';
 exception when sqlstate '23514' then null; end;
 raise notice 'P4 PASS: owner rules - only the owner writes, global in R1, per domain in index(domain), versioned, budgeted';
end;
$p4$;
