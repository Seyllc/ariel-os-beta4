-- Gate H1 acceptance (047): Health uses, urges and pain. Synthetic data only.
-- Run after sql/047.
do $h1$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-0000000071c1';
 v_e1 uuid; v_e2 uuid; v_e3 uuid; v_u1 uuid; v_u2 uuid; v_u3 uuid; v_g uuid; v_p uuid; v_s jsonb; v_c uuid;
begin
 select event_id into v_e1 from foundation.capture_event_internal('h1-chat','fictional:h1:1',
   'SYNTHETIC FICTION: two units of a fictional item, back pain','{"synthetic":true}'::jsonb,null,v_agent);
 select event_id into v_e2 from foundation.capture_event_internal('h1-chat','fictional:h1:2',
   'SYNTHETIC FICTION: one more unit at night; earlier count was wrong','{"synthetic":true}'::jsonb,null,v_agent);
 select event_id into v_e3 from foundation.capture_event_internal('h1-chat','fictional:h1:3',
   'SYNTHETIC FICTION: a craving that passed after a walk','{"synthetic":true}'::jsonb,null,v_agent);

 -- 1. Catalog: extensible, idempotent, closed kinds.
 v_c:=health.add_item('fictional-item','Fictional item','SUBSTANCE','unit',v_e1);
 if health.add_item('Fictional-Item','other label','SUBSTANCE','unit',v_e1)<>v_c then raise exception 'H1 FAIL: item replay'; end if;
 perform health.add_item('fictional-coffee','Fictional coffee','CAFFEINE','cup',v_e1);
 begin perform health.add_item('fictional-x','x','DRUG','u',v_e1); raise exception 'H1 FAIL: open kind';
 exception when sqlstate '23514' then null; end;
 begin perform health.log_use('unknown-item',1,'2027-04-01 10:00-05',v_e1); raise exception 'H1 FAIL: unknown item';
 exception when sqlstate '22023' then null; end;
 raise notice 'H1 CATALOG PASS: items are rows, replay-safe, closed kinds, unknown items refused';

 -- 2. One sentence is enough; replay-safe; scales 0-10.
 v_u1:=health.log_use('fictional-item',2,'2027-04-01 10:00-05',v_e1,p_context=>array['Pain',' pain ',''],p_craving_before=>6::smallint);
 if health.log_use('fictional-item',2,'2027-04-01 10:00-05',v_e1)<>v_u1 then raise exception 'H1 FAIL: use replay'; end if;
 if (select context from health.use_record where id=v_u1)<>array['pain']
    or (select unit from health.use_record where id=v_u1)<>'unit' then raise exception 'H1 FAIL: tags or default unit'; end if;
 begin perform health.log_use('fictional-item',1,'2027-04-01 11:00-05',v_e1,p_craving_after=>11::smallint);
   raise exception 'H1 FAIL: craving above 10';
 exception when sqlstate '23514' then null; end;
 begin perform health.log_use('fictional-item',0,'2027-04-01 11:00-05',v_e1); raise exception 'H1 FAIL: zero amount';
 exception when sqlstate '23514' then null; end;
 -- A use without an amount is kept and counted apart, never guessed.
 v_u2:=health.log_use('fictional-item',null,'2027-04-01 23:30-05',v_e2,'DAYPART');
 raise notice 'H1 LOG PASS: item + amount is enough; replay-safe; 0-10 scales; no amount is kept, not guessed';

 -- 3. Corrections and voids replace without editing.
 v_u3:=health.log_use('fictional-item',3,'2027-04-01 10:00-05',v_e2,p_supersedes=>v_u1);
 begin perform health.log_use('fictional-item',4,'2027-04-01 10:00-05',v_e2,p_supersedes=>v_u1);
   raise exception 'H1 FAIL: corrected twice';
 exception when sqlstate '22023' then null; end;
 begin perform health.log_use('fictional-item',1,'2027-04-01 10:00-05',v_e2,p_void=>true);
   raise exception 'H1 FAIL: void without target';
 exception when sqlstate '22023' then null; end;
 begin update health.use_record set amount=9 where id=v_u1; raise exception 'H1 FAIL: use edited';
 exception when sqlstate '55000' then null; end;
 perform health.log_use('fictional-item',1,'2027-04-02 09:00-05',v_e2);
 perform health.log_use('fictional-item',1,'2027-04-02 09:00-05',v_e3,p_supersedes=>
   (select id from health.use_record where occurred_at='2027-04-02 09:00-05' and supersedes_id is null),p_void=>true);
 if (select count(*) from health.use_current where item_key='fictional-item')<>2
    or (select sum(amount) from health.use_current where item_key='fictional-item')<>3 then
   raise exception 'H1 FAIL: current uses after correction and void';
 end if;
 raise notice 'H1 CORRECTION PASS: corrections and voids are new rows; nothing is edited';

 -- 4. Urges and pain.
 v_g:=health.log_urge('2027-04-01 20:00-05',v_e3,'fictional-item',7::smallint,'Fictional: a walk',p_context=>array['night']);
 if health.log_urge('2027-04-01 20:00-05',v_e3)<>v_g then raise exception 'H1 FAIL: urge replay'; end if;
 v_p:=health.log_pain('Lower Back','2027-04-01 09:30-05',v_e1,5::smallint);
 if health.log_pain('lower back','2027-04-01 09:30-05',v_e1)<>v_p then raise exception 'H1 FAIL: pain replay'; end if;
 begin perform health.log_pain('back','2027-04-01 09:30-05',v_e1,12::smallint); raise exception 'H1 FAIL: pain above 10';
 exception when sqlstate '23514' then null; end;
 raise notice 'H1 URGE PAIN PASS: resisted urges and pain are recorded, replay-safe, 0-10';

 -- 5. Counting by the owner's day, with the previous period.
 v_s:=health.use_summary('fictional-item','2027-04-01','2027-04-07');
 if (v_s->>'uses')::int<>2 or (v_s->>'total_amount')::numeric<>3 or (v_s->>'uses_without_amount')::int<>1
    or (v_s->>'days_with_use')::int<>1 or (v_s->>'days_without_use')::int<>6
    or (v_s->>'urges_resisted')::int<>1 or (v_s->>'pain_records')::int<>1
    or (v_s#>>'{previous_period,uses}')::int<>0 then
   raise exception 'H1 FAIL: summary %',v_s;
 end if;
 -- 23:30 CDT on April 1 is April 2 in UTC but April 1 for the owner.
 if (select local_day from health.use_current where id=v_u2)<>'2027-04-01' then raise exception 'H1 FAIL: owner day'; end if;
 raise notice 'H1 SUMMARY PASS: totals, uses without amount, days without use, urges, pain, owner day';

 -- 6. Evidence rules, registration, R1/R2, no third-party output.
 begin perform health.log_use('fictional-item',1,now(),gen_random_uuid()); raise exception 'H1 FAIL: unknown event';
 exception when sqlstate '22023' then null; end;
 if foundation.index('health')#>>'{areas,0,area}'<>'health.records'
    or foundation.contract('health.records')#>>'{contract,output}' not like 'Nothing from Health goes into invoices%'
    or not exists(select 1 from foundation.event_uses(v_e1)) then
   raise exception 'H1 FAIL: registration, contract or event uses';
 end if;
 if exists(select 1 from information_schema.tables t where t.table_schema='health'
             and not (select relrowsecurity from pg_class where oid=(quote_ident(t.table_schema)||'.'||quote_ident(t.table_name))::regclass)
             and t.table_type='BASE TABLE') then
   raise exception 'H1 FAIL: a health table without RLS';
 end if;
 raise notice 'H1 PASS: Health uses, urges and pain (047)';
end;
$h1$;
