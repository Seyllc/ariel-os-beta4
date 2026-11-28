-- Gate T1 acceptance (042): Therapy episodes and statements. Synthetic data
-- only. Run after sql/042.
do $t1$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-0000000071a1';
 v_e1 uuid; v_e2 uuid; v_e3 uuid; v_ep uuid; v_ep2 uuid; v_s1 uuid; v_s2 uuid; v_p uuid; v_t jsonb;
begin
 select event_id into v_e1 from foundation.capture_event_internal('t1-chat','fictional:t1:1',
   'SYNTHETIC FICTION: told the evening for the first time','{"synthetic":true}'::jsonb,null,v_agent);
 select event_id into v_e2 from foundation.capture_event_internal('t1-chat','fictional:t1:2',
   'SYNTHETIC FICTION: told the same evening again','{"synthetic":true}'::jsonb,null,v_agent);
 select event_id into v_e3 from foundation.capture_event_internal('t1-chat','fictional:t1:3',
   'SYNTHETIC FICTION: a different day','{"synthetic":true}'::jsonb,null,v_agent);

 -- 1. One happening, two accounts: one episode.
 v_ep:=therapy.open_episode('fictional-t1-evening','Fictional evening after a long shift',v_e1,'2027-03-02');
 if therapy.open_episode('fictional-t1-evening','other title',v_e1)<>v_ep then raise exception 'T1 FAIL: key replay'; end if;
 if therapy.link_account(v_ep,v_e2)<>'LINKED' or therapy.link_account(v_ep,v_e2)<>'DUPLICATE' then
   raise exception 'T1 FAIL: retelling';
 end if;
 begin perform therapy.open_episode('fictional-t1-again','Same evening, new key',v_e2);
   raise exception 'T1 FAIL: a retelling opened a second episode';
 exception when sqlstate '22023' then null; end;
 v_ep2:=therapy.open_episode('fictional-t1-other','Fictional other day',v_e3);
 begin perform therapy.link_account(v_ep2,v_e1); raise exception 'T1 FAIL: event in two episodes';
 exception when sqlstate '22023' then null; end;
 if (select accounts from therapy.episode_brief where episode_id=v_ep)<>2
    or (select count(*) from therapy.episode)<>2 then
   raise exception 'T1 FAIL: episode count';
 end if;
 raise notice 'T1 EPISODE PASS: one happening told twice is one episode; an event tells one episode only';

 -- 2. Statements: closed classes, frame slot, tags, replay, correction.
 v_s1:=therapy.add_statement(v_ep,'STATE','Fictional: felt wound up',v_e1,'FIRST_CHANGE',array['Fatigue',' fatigue ','']);
 if therapy.add_statement(v_ep,'STATE','Fictional: felt wound up',v_e1,'FIRST_CHANGE')<>v_s1 then
   raise exception 'T1 FAIL: statement replay';
 end if;
 begin perform therapy.add_statement(v_ep,'HYPOTHESIS','x',v_e1); raise exception 'T1 FAIL: open class';
 exception when sqlstate '23514' then null; end;
 begin perform therapy.add_statement(v_ep,'STATE','x',v_e1,'MOOD'); raise exception 'T1 FAIL: open slot';
 exception when sqlstate '23514' then null; end;
 v_s2:=therapy.add_statement(v_ep,'STATE','Fictional: felt tired, not wound up',v_e2,'FIRST_CHANGE',p_supersedes=>v_s1);
 begin perform therapy.add_statement(v_ep,'STATE','Fictional: other fix',v_e2,p_supersedes=>v_s1);
   raise exception 'T1 FAIL: corrected twice';
 exception when sqlstate '22023' then null; end;
 begin perform therapy.add_statement(v_ep2,'STATE','Fictional: wrong episode',v_e3,p_supersedes=>v_s2);
   raise exception 'T1 FAIL: correction across episodes';
 exception when sqlstate '22023' then null; end;
 if (select count(*) from therapy.statement_current where episode_id=v_ep)<>1
    or (select body from therapy.statement_current where episode_id=v_ep)<>'Fictional: felt tired, not wound up'
    or (select tags from therapy.statement where id=v_s1)<>array['fatigue'] then
   raise exception 'T1 FAIL: current statements';
 end if;
 begin update therapy.statement set body='x' where id=v_s1; raise exception 'T1 FAIL: statement edited';
 exception when sqlstate '55000' then null; end;
 raise notice 'T1 STATEMENT PASS: closed classes and slots, replay-safe, corrections replace without editing';

 -- 3. People from Identity; evidence rules; timeline; registration.
 select entity_id into v_p from identity.register_party('person','Fictional Friend T1',
   '[{"kind":"email","value":"friend-t1@fictional.test"}]','owner_stated',v_e1);
 if therapy.add_person(v_ep,v_p,v_e1)<>'LINKED' or therapy.add_person(v_ep,v_p,v_e1)<>'DUPLICATE' then
   raise exception 'T1 FAIL: person';
 end if;
 begin perform therapy.open_episode('fictional-t1-real','x',
   (select event_id from foundation.capture_event_internal('t1-chat','fictional:t1:real','real-looking','{"pilot":"W6"}'::jsonb,null,v_agent)));
   if not exists(select 1 from foundation.pilot where pilot='W6' and closed_at is null and 'therapy'=any(domains)) then
     raise exception 'T1 FAIL: real event without a therapy pilot';
   end if;
 exception when sqlstate '22023' then
   if exists(select 1 from foundation.pilot where pilot='W6' and closed_at is null and 'therapy'=any(domains)) then
     raise exception 'T1 FAIL: pilot W6 covers therapy but a real event was refused';
   end if;
 end;
 v_t:=therapy.episode_timeline(v_ep);
 if jsonb_array_length(v_t->'accounts')<>2 or jsonb_array_length(v_t->'statements')<>1
    or v_t#>>'{people,0,label}'<>'Fictional Friend T1' then
   raise exception 'T1 FAIL: timeline %',v_t;
 end if;
 if not exists(select 1 from foundation.event_uses(v_e2) u where u.used_in like 'therapy.%') then
   raise exception 'T1 FAIL: therapy rows are not event uses';
 end if;
 if (foundation.index('therapy')->'areas'->0->>'area')<>'therapy.episodes'
    or not (foundation.contract('therapy.episodes')->'contract' ?& array['write','rules','output']) then
   raise exception 'T1 FAIL: registration';
 end if;
 if exists(select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace
            where n.nspname='therapy' and c.relkind='r' and not c.relrowsecurity) then
   raise exception 'T1 FAIL: therapy table without RLS';
 end if;
 raise notice 'T1 PASS: Therapy episodes - one episode per happening, closed statements, corrections, people, pilot gate, registration, RLS';
end;
$t1$;
