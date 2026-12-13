-- RV1.1 acceptance (sql/073): corrections after the review of PR #137.
-- Synthetic texts; everything rolls back. Run after sql/073 and
-- tests/p4/owner_rule_validity_smoke.sql.
do $rv11$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-00000000c019';
 v_own uuid; v_r foundation.owner_rule_current%rowtype; v_top jsonb; v_ver integer; v_until timestamptz;
 v_list jsonb; v_inv uuid; v_n integer; v_hdr integer; v_tmp integer;
begin
 begin
 select event_id into v_own from foundation.capture_event_internal('owner_confirmation','fictional:rv11:owner',
   'SYNTHETIC: sí, esas reglas','{"synthetic":true}'::jsonb,null,v_agent);

 -- 1. Editing a temporary rule without a date keeps its validity (no promotion).
 v_until:=clock_timestamp()+interval '5 days';
 perform foundation.set_owner_rule('global','zz_rv11_a','SYNTHETIC: a v1.','owner',v_own,v_until);
 v_ver:=foundation.set_owner_rule('global','zz_rv11_a','SYNTHETIC: a v2.','owner',v_own);
 select * into v_r from foundation.owner_rule_current where scope='global' and rule_key='zz_rv11_a';
 if v_ver<>2 or v_r.valid_until is distinct from v_until or v_r.tier is not null then
   raise exception 'RV1.1 FAIL: edit without date promoted or lost validity %',row_to_json(v_r);
 end if;
 raise notice 'RV1.1 EDIT PASS: editing keeps validity';

 -- 2. Identical replay returns the current version (with and without the date).
 if foundation.set_owner_rule('global','zz_rv11_a','SYNTHETIC: a v2.','owner',v_own)<>2
    or foundation.set_owner_rule('global','zz_rv11_a','SYNTHETIC: a v2.','owner',v_own,v_until)<>2 then
   raise exception 'RV1.1 FAIL: replay created a version';
 end if;
 raise notice 'RV1.1 REPLAY PASS';

 -- 3. Renewal only with an explicit date.
 v_ver:=foundation.set_owner_rule('global','zz_rv11_a','SYNTHETIC: a v2.','owner',v_own,clock_timestamp()+interval '20 days');
 if v_ver<>3 or (select valid_until from foundation.owner_rule_current where rule_key='zz_rv11_a')<=v_until then
   raise exception 'RV1.1 FAIL: renewal';
 end if;
 raise notice 'RV1.1 RENEW PASS';

 -- 4. Both a date and permanent: rejected. Permanent on purpose: promoted.
 begin perform foundation.set_owner_rule('global','zz_rv11_a','SYNTHETIC: a v2.','owner',v_own,clock_timestamp()+interval '1 day',true);
   raise exception 'RV1.1 FAIL: date and permanent together';
 exception when sqlstate '22023' then null; end;
 perform foundation.set_owner_rule('global','zz_rv11_a','SYNTHETIC: a v2.','owner',v_own,null,true);
 if (select valid_until from foundation.owner_rule_current where rule_key='zz_rv11_a') is not null
    or (select tier from foundation.owner_rule_current where rule_key='zz_rv11_a')<>'STANDARD' then
   raise exception 'RV1.1 FAIL: explicit promotion';
 end if;
 raise notice 'RV1.1 PROMOTE PASS: only with p_permanent';

 -- 5. An expired rule: editing without a decision is rejected; renew or promote works.
 perform foundation.set_owner_rule('work','zz_rv11_exp','SYNTHETIC: soon gone.','owner',v_own,clock_timestamp()+interval '1 second');
 perform pg_sleep(1.3);
 if (select status from foundation.owner_rule_current where scope='work' and rule_key='zz_rv11_exp')<>'EXPIRED' then
   raise exception 'RV1.1 FAIL: expiry';
 end if;
 begin perform foundation.set_owner_rule('work','zz_rv11_exp','SYNTHETIC: soon gone, edited.','owner',v_own);
   raise exception 'RV1.1 FAIL: edited an expired rule without a decision';
 exception when sqlstate '22023' then null; end;

 -- 6. Expired route: indicator points to a bounded list with versioned refs.
 v_top:=foundation.index();
 v_list:=foundation.owner_rule_list('EXPIRED');
 if v_top->'expired_rules'->>'read' is null
    or not exists(select 1 from jsonb_array_elements(v_list->'rules') x
                   where x->>'ref'='work/zz_rv11_exp@v1' and x->>'status'='EXPIRED' and x ? 'valid_until') then
   raise exception 'RV1.1 FAIL: expired route %',v_list;
 end if;
 if not exists(select 1 from foundation.connector_extra where fn='foundation.owner_rule_list') then
   raise exception 'RV1.1 FAIL: list not callable by the connector';
 end if;
 begin perform foundation.owner_rule_list('SUSPENDED'); raise exception 'RV1.1 FAIL: owner rules have no SUSPENDED';
 exception when sqlstate '22023' then null; end;
 perform foundation.set_owner_rule('work','zz_rv11_exp','SYNTHETIC: soon gone.','owner',v_own,clock_timestamp()+interval '3 days');
 if (select status from foundation.owner_rule_current where scope='work' and rule_key='zz_rv11_exp')<>'ACTIVE' then
   raise exception 'RV1.1 FAIL: renew an expired rule';
 end if;
 raise notice 'RV1.1 EXPIRED PASS: no silent edit, indicator with route, renewal';

 -- 7. Texts of a SENSITIVE domain only when that scope is asked for.
 perform foundation.set_owner_rule('therapy','zz_rv11_sens','SYNTHETIC: private text.','owner',v_own);
 update foundation.domain set sensitivity='SENSITIVE' where domain='therapy';
 if exists(select 1 from jsonb_array_elements(foundation.owner_rule_list('ACTIVE')->'rules') x
            where x->>'rule_key'='zz_rv11_sens' and x ? 'rule')
    or not exists(select 1 from jsonb_array_elements(foundation.owner_rule_list('ACTIVE','therapy')->'rules') x
            where x->>'rule'='SYNTHETIC: private text.') then
   raise exception 'RV1.1 FAIL: sensitive texts';
 end if;
 update foundation.domain set sensitivity='NORMAL' where domain='therapy';
 raise notice 'RV1.1 SENSITIVE PASS';

 -- 8. Storage is not capped; presentation is (3 rules / 600 chars), with route.
 for i in 1..5 loop
   perform foundation.set_owner_rule('global','zz_rv11_t'||i,'SYNTHETIC temporary '||i||' '||repeat('.',170),
     'owner',v_own,clock_timestamp()+(i||' days')::interval);
 end loop;
 v_top:=foundation.index();
 select count(*) into v_n from foundation.owner_rule_current where rule_key like 'zz_rv11_t%' and status='ACTIVE';
 if v_n<>5 or jsonb_array_length(v_top->'temporary_rules')>3
    or (select coalesce(sum(length(x->>'rule')),0) from jsonb_array_elements(v_top->'temporary_rules') x)>600
    or (v_top->'temporary_more'->>'total')::int<5
    or v_top->'temporary_more'->>'read' is null or v_top->'temporary_more'->>'must' is null
    or not (v_top->'temporary_rules'->0->>'rule' like 'SYNTHETIC temporary 1 %') then
   raise exception 'RV1.1 FAIL: presentation budget %',v_top->'temporary_more';
 end if;
 if jsonb_array_length(foundation.owner_rule_list('ACTIVE','global')->'rules')
    < (select count(*) from foundation.owner_rule_current where scope='global' and status='ACTIVE') then
   raise exception 'RV1.1 FAIL: the list does not return every active global rule';
 end if;
 -- The permanent budget is untouched by temporary rules.
 perform foundation.check_rule_budget();
 raise notice 'RV1.1 PRESENTATION PASS: 5 stored, % shown nearest first, overflow points to the list',
   jsonb_array_length(v_top->'temporary_rules');

 -- 9. Office: a rule cited for new recipients must be ACTIVE now.
 select id into v_inv from office.invoice limit 1;
 if v_inv is null then
   raise notice 'RV1.1 OFFICE NOT VERIFIED: no invoice fixture in this database';
 else
   perform foundation.set_owner_rule('work','zz_rv11_mail','SYNTHETIC: invoices to books.','owner',v_own,clock_timestamp()+interval '1 second');
   perform pg_sleep(1.3);
   begin perform office.set_invoice_recipients(v_inv,array['books@fictional.test'],null,v_own,'work','zz_rv11_mail');
     raise exception 'RV1.1 FAIL: office accepted an expired rule';
   exception when sqlstate '22023' then null; end;
   raise notice 'RV1.1 OFFICE PASS: an expired rule cannot justify new recipients';
 end if;

 -- 10. R1 worst case (total cap 4100 for 3 rules / 600 chars, owner 2026-12-13 01:41 CST, DECISIONS RV1-02):
 --     14 domains with 80-character lines, 6 CORE rules at their
 --     cap, temporary block at its cap plus overflow and expired indicators.
 for i in 1..6 loop
   perform foundation.set_owner_rule('global','zz_rv11_core_'||i,'SYNTHETIC core rule '||i||repeat('.',80),'owner',v_own);
   perform foundation.set_rule_tier('zz_rv11_core_'||i,'CORE','owner',v_own);
 end loop;
 perform foundation.retire_owner_rule(r.scope,r.rule_key,'SYNTHETIC: make room','owner',v_own)
    from foundation.owner_rule_current r
   where r.scope='global' and r.tier='CORE' and r.status='ACTIVE' and r.rule_key not like 'zz_rv11_core_%';
 select count(*) into v_n from foundation.domain;
 for i in (v_n+1)..14 loop
   insert into foundation.domain(domain,sort_order,purpose,open_when)
   values ('zzrvoneone'||chr(96+i),900+i,'SYNTHETIC placeholder.',repeat('o',80));
 end loop;
 update foundation.domain set open_when=rpad(open_when,80,'.') where open_when is not null;
 perform foundation.set_owner_rule('global','zz_rv11_x','SYNTHETIC: expires.','owner',v_own,clock_timestamp()+interval '1 second');
 perform pg_sleep(1.3);
 v_top:=foundation.index();
 v_hdr:=length((v_top-'domains'-'owner_rules'-'temporary_rules'-'temporary_more'-'expired_rules')::text);
 v_tmp:=length(coalesce(v_top->'temporary_rules','[]')::text);
 if (select count(*) from foundation.domain)<>14 or v_tmp>720 or length(v_top::text)>4100 then
   raise exception 'RV1.1 FAIL: R1 worst case (header %, temporary %, total %)',v_hdr,v_tmp,length(v_top::text);
 end if;
 raise notice 'RV1.1 R1 PASS: worst case 14 domains, 6 CORE, temporary cap + overflow + expired -> header %, temporary %, total % chars',
   v_hdr,v_tmp,length(v_top::text);

 raise exception 'RV11_ROLLBACK';
 exception when others then
   if sqlerrm<>'RV11_ROLLBACK' then raise; end if;
 end;
 if exists(select 1 from foundation.owner_rule where rule_key like 'zz_rv11_%')
    or exists(select 1 from foundation.domain where domain like 'zzrvoneone%') then
   raise exception 'RV1.1 FAIL: fixtures left behind';
 end if;
 raise notice 'RV1.1 PASS: validity kept on edit, explicit renewal and promotion, storage without cap, presentation with route, office requires ACTIVE';
end;
$rv11$;
