-- Gate X2 acceptance (052): the entry index is a router with a budget per
-- section; global rules have tiers; rules can be retired with a reason.
-- Synthetic texts; everything rolls back. Run after sql/052.
do $x2$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-0000000071f1';
 v_own uuid; v_ag uuid; v_top jsonb; v_hdr integer; v_core integer; v_n integer;
begin
 begin
 select event_id into v_own from foundation.capture_event_internal('owner_confirmation','fictional:x2:owner',
   'SYNTHETIC: sí, esas reglas y esos niveles','{"synthetic":true}'::jsonb,null,v_agent);
 select event_id into v_ag from foundation.capture_event_internal('agent_note','fictional:x2:agent',
   'SYNTHETIC: an agent wants to change a tier','{"synthetic":true}'::jsonb,null,v_agent);

 -- 1. Tiers: a new global rule is STANDARD (foundation.rules()); CORE travels in R1.
 perform foundation.set_owner_rule('global','zz_x2_lang','SYNTHETIC: speak plainly.','owner',v_own);
 if foundation.index()->'owner_rules' ? 'SYNTHETIC: speak plainly.'
    or not (foundation.rules()->'owner_rules' ? 'SYNTHETIC: speak plainly.')
    or (foundation.index()#>>'{more_rules,count}')::int<1 then
   raise exception 'X2 FAIL: a new global rule is not STANDARD';
 end if;
 begin perform foundation.set_rule_tier('zz_x2_lang','CORE','agent',v_ag); raise exception 'X2 FAIL: agent re-tiered';
 exception when sqlstate '22023' then null; end;
 perform foundation.set_rule_tier('zz_x2_lang','CORE','owner',v_own,'SYNTHETIC: every reply');
 if not (foundation.index()->'owner_rules' ? 'SYNTHETIC: speak plainly.')
    or foundation.rules()->'owner_rules' ? 'SYNTHETIC: speak plainly.'
    or (select why from foundation.owner_rule_current where rule_key='zz_x2_lang')<>'SYNTHETIC: every reply' then
   raise exception 'X2 FAIL: CORE does not travel in R1';
 end if;
 -- A new version keeps tier and why.
 perform foundation.set_owner_rule('global','zz_x2_lang','SYNTHETIC: speak plainly, v2.','owner',v_own);
 if (select tier from foundation.owner_rule_current where rule_key='zz_x2_lang')<>'CORE'
    or (select why from foundation.owner_rule_current where rule_key='zz_x2_lang') is null then
   raise exception 'X2 FAIL: a new version lost its tier or why';
 end if;
 raise notice 'X2 TIERS PASS: new global rules are STANDARD, CORE travels in R1, only the owner re-tiers, versions keep tier and why';

 -- 2. Retire with a reason; history stays.
 begin perform foundation.retire_owner_rule('global','zz_x2_lang','','owner',v_own); raise exception 'X2 FAIL: retired without reason';
 exception when sqlstate '22023' then null; end;
 perform foundation.retire_owner_rule('global','zz_x2_lang','SYNTHETIC: no longer needed','owner',v_own);
 if foundation.index()::text like '%speak plainly%' or foundation.rules()::text like '%speak plainly%'
    or (select retired_reason from foundation.owner_rule_current where rule_key='zz_x2_lang')<>'SYNTHETIC: no longer needed'
    or (select count(*) from foundation.owner_rule where rule_key='zz_x2_lang')<4 then
   raise exception 'X2 FAIL: retire';
 end if;
 raise notice 'X2 RETIRE PASS: a retired rule leaves R1 and rules(), keeps its reason and history';

 -- 3. CORE budget: at most 6 rules and 650 characters.
 for i in 1..6 loop
   perform foundation.set_owner_rule('global','zz_x2_core_'||i,'SYNTHETIC core rule '||i||repeat('.',60),'owner',v_own);
   perform foundation.set_rule_tier('zz_x2_core_'||i,'CORE','owner',v_own);
 end loop;
 begin
   perform foundation.set_owner_rule('global','zz_x2_core_7','SYNTHETIC core rule 7','owner',v_own);
   perform foundation.set_rule_tier('zz_x2_core_7','CORE','owner',v_own);
   raise exception 'X2 FAIL: a seventh CORE rule';
 exception when sqlstate '22023' then null; end;
 raise notice 'X2 CORE BUDGET PASS: at most 6 CORE rules';

 -- 4. Domain lines: max 80 characters; R1 carries no areas.
 begin update foundation.domain set open_when=repeat('w',81) where domain='work'; raise exception 'X2 FAIL: open_when over 80';
 exception when sqlstate '23514' then null; end;
 v_top:=foundation.index();
 if exists(select 1 from jsonb_array_elements(v_top->'domains') d
            where d.value ? 'for' or (d.value ? 'areas' and d.value->>'areas'<>'on request'))
    or not exists(select 1 from jsonb_array_elements(foundation.index('work')->'areas')) then
   raise exception 'X2 FAIL: R1 still carries areas';
 end if;

 -- 5. Budget at full size: 14 domains with 80-character lines and 6 CORE rules at their cap.
 select count(*) into v_n from foundation.domain;
 for i in (v_n+1)..14 loop
   insert into foundation.domain(domain,sort_order,purpose,open_when)
   values ('zzxtwo'||chr(96+i),900+i,'SYNTHETIC placeholder.',repeat('o',80));
 end loop;
 update foundation.domain set open_when=rpad(open_when,80,'.') where open_when is not null;
 v_top:=foundation.index();
 v_hdr:=length((v_top-'domains'-'owner_rules')::text);
 v_core:=length(coalesce(v_top->'owner_rules','[]')::text);
 if (select count(*) from foundation.domain)<>14 or v_hdr>750 or v_core>700 or length(v_top::text)>3000 then
   raise exception 'X2 FAIL: budget at 14 domains (header %, core rules %, total %)',v_hdr,v_core,length(v_top::text);
 end if;
 raise notice 'X2 PASS: R1 router with budgets - 14 domains, 6 CORE rules -> header %, core %, total % chars (052)',
   v_hdr,v_core,length(v_top::text);
 raise exception 'X2_ROLLBACK';
 exception when others then
   if sqlerrm<>'X2_ROLLBACK' then raise; end if;
 end;
 if exists(select 1 from foundation.owner_rule where rule_key like 'zz_x2_%')
    or exists(select 1 from foundation.domain where domain like 'zzxtwo%') then
   raise exception 'X2 FAIL: fixtures left behind';
 end if;
end;
$x2$;
