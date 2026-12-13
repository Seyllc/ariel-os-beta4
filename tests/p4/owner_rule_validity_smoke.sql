-- RV1 acceptance (sql/072): temporary owner rules and the shared availability
-- contract (scope, authority, valid_from, valid_until, status, ref).
-- Synthetic texts. Run after sql/073 and tests/p4/owner_rules_smoke.sql.
-- Steps 4 and 5 follow 073 (storage without temporary cap; explicit promotion).
do $rv1$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-00000000c018';
 v_own uuid; v_r foundation.owner_rule_current%rowtype; v_top jsonb; v_ver integer;
begin
 select event_id into v_own from foundation.capture_event_internal('owner_confirmation','fictional:rv1:owner',
   'SYNTHETIC: sí, regla temporal','{"synthetic":true}'::jsonb,null,v_agent);

 -- 1. Contract columns on a permanent rule.
 perform foundation.set_owner_rule('global','zz_rv1_perm','SYNTHETIC: permanent rule.','owner in chat',v_own);
 select * into v_r from foundation.owner_rule_current where scope='global' and rule_key='zz_rv1_perm';
 if v_r.status<>'ACTIVE' or v_r.authority<>'OWNER' or v_r.valid_until is not null
    or v_r.valid_from<>v_r.recorded_at or v_r.ref<>'global/zz_rv1_perm@v1' or v_r.tier<>'STANDARD' then
   raise exception 'RV1 FAIL: contract columns %',row_to_json(v_r);
 end if;
 raise notice 'RV1 CONTRACT PASS: scope, authority, valid_from, valid_until, status, ref';

 -- 2. Temporary global rule: no tier, own block in the entry, not in rules().
 perform foundation.set_owner_rule('global','zz_rv1_tmp','SYNTHETIC: temporary rule.','owner in chat',v_own,
   clock_timestamp()+interval '10 days');
 select * into v_r from foundation.owner_rule_current where scope='global' and rule_key='zz_rv1_tmp';
 v_top:=foundation.index();
 if v_r.tier is not null or v_r.status<>'ACTIVE'
    or not exists(select 1 from jsonb_array_elements(v_top->'temporary_rules') t where t->>'rule'='SYNTHETIC: temporary rule.')
    or (foundation.rules()->'owner_rules') ? 'SYNTHETIC: temporary rule.'
    or coalesce(v_top->'owner_rules','[]'::jsonb) ? 'SYNTHETIC: temporary rule.' then
   raise exception 'RV1 FAIL: temporary rule placement';
 end if;
 begin perform foundation.set_rule_tier('zz_rv1_tmp','CORE','owner',v_own);
   raise exception 'RV1 FAIL: temporary rule got a tier';
 exception when sqlstate '22023' then null; end;
 raise notice 'RV1 TEMPORARY PASS: own block in R1, no tier, not in rules()';

 -- 3. Limits: not in the past, not beyond 30 days, not on a retirement.
 begin perform foundation.set_owner_rule('global','zz_rv1_bad','SYNTHETIC: x','owner',v_own,clock_timestamp()-interval '1 minute');
   raise exception 'RV1 FAIL: past validity';
 exception when sqlstate '22023' then null; end;
 begin perform foundation.set_owner_rule('global','zz_rv1_bad','SYNTHETIC: x','owner',v_own,clock_timestamp()+interval '31 days');
   raise exception 'RV1 FAIL: validity over 30 days';
 exception when sqlstate '22023' then null; end;
 begin perform foundation.set_owner_rule('global','zz_rv1_tmp',null,'owner',v_own,clock_timestamp()+interval '1 day');
   raise exception 'RV1 FAIL: retirement with validity';
 exception when sqlstate '22023' then null; end;
 raise notice 'RV1 LIMITS PASS';

 -- 4. Temporary rules are not capped in storage (073): a fourth is stored;
 --    presentation in R1 is limited (tests/p4/owner_rule_validity_fixes_smoke.sql).
 perform foundation.set_owner_rule('global','zz_rv1_tmp2','SYNTHETIC: t2','owner',v_own,clock_timestamp()+interval '1 day');
 perform foundation.set_owner_rule('global','zz_rv1_tmp3','SYNTHETIC: t3','owner',v_own,clock_timestamp()+interval '1 day');
 perform foundation.set_owner_rule('global','zz_rv1_tmp4','SYNTHETIC: t4','owner',v_own,clock_timestamp()+interval '1 day');
 if (select status from foundation.owner_rule_current where scope='global' and rule_key='zz_rv1_tmp4')<>'ACTIVE' then
   raise exception 'RV1 FAIL: a fourth temporary rule was not stored';
 end if;
 raise notice 'RV1 BUDGET PASS: temporary rules are stored without a cap (073)';

 -- 5. Make permanent only on purpose (073): p_permanent => true.
 v_ver:=foundation.set_owner_rule('global','zz_rv1_tmp3','SYNTHETIC: t3','owner',v_own,null,true);
 select * into v_r from foundation.owner_rule_current where scope='global' and rule_key='zz_rv1_tmp3';
 if v_ver<>2 or v_r.valid_until is not null or v_r.tier<>'STANDARD' then
   raise exception 'RV1 FAIL: make permanent';
 end if;
 raise notice 'RV1 PERMANENT PASS';

 -- 6. Domain temporary rule shows its date in index(domain).
 perform foundation.set_owner_rule('work','zz_rv1_dom','SYNTHETIC: domain temp.','owner',v_own,clock_timestamp()+interval '2 days');
 if not exists(select 1 from jsonb_array_elements_text(foundation.index('work')->'owner_rules') x
                where x like 'SYNTHETIC: domain temp. (vence %)') then
   raise exception 'RV1 FAIL: domain temporary rule';
 end if;
 raise notice 'RV1 DOMAIN PASS';

 -- 7. Retire keeps history; status RETIRED.
 perform foundation.retire_owner_rule('global','zz_rv1_tmp2','SYNTHETIC: done','owner',v_own);
 if (select status from foundation.owner_rule_current where scope='global' and rule_key='zz_rv1_tmp2')<>'RETIRED' then
   raise exception 'RV1 FAIL: retire';
 end if;
 raise notice 'RV1 RETIRE PASS';
end;
$rv1$;

-- 8. Expiry by the clock alone (separate statement so the clock moves).
do $rv1e$
declare v_agent constant uuid:='00000000-0000-4000-8000-00000000c018'; v_own uuid; v_top jsonb;
begin
 select event_id into v_own from foundation.capture_event_internal('owner_confirmation','fictional:rv1:expiry',
   'SYNTHETIC: regla de un segundo','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.set_owner_rule('global','zz_rv1_exp','SYNTHETIC: expires soon.','owner',v_own,clock_timestamp()+interval '1 second');
 perform pg_sleep(1.5);
 v_top:=foundation.index();
 if (select status from foundation.owner_rule_current where scope='global' and rule_key='zz_rv1_exp')<>'EXPIRED'
    or exists(select 1 from jsonb_array_elements(coalesce(v_top->'temporary_rules','[]'::jsonb)) t where t->>'rule'='SYNTHETIC: expires soon.')
    or coalesce((v_top->'expired_rules'->>'count')::int,0)<1 then
   raise exception 'RV1 FAIL: expiry';
 end if;
 -- An expired rule does not count against the temporary budget.
 perform foundation.check_rule_budget();
 raise notice 'RV1 EXPIRY PASS: expired by the clock, out of R1, counted for the owner';

 -- 9. Leave no synthetic rule active or expired behind (later suites measure R1).
 perform foundation.retire_owner_rule(r.scope,r.rule_key,'SYNTHETIC: cleanup','owner',v_own)
    from foundation.owner_rule_current r where r.rule_key like 'zz_rv1_%' and r.status<>'RETIRED';
 if exists(select 1 from foundation.owner_rule_current where rule_key like 'zz_rv1_%' and status<>'RETIRED')
    or (foundation.index() ? 'temporary_rules') or (foundation.index() ? 'expired_rules') then
   raise exception 'RV1 FAIL: cleanup';
 end if;
 raise notice 'RV1 PASS: owner rules with validity and the shared availability contract';
end;
$rv1e$;
