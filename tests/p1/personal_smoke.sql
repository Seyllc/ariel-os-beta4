-- Gate P1 acceptance (049): Personal goals, preferences and life events.
-- Synthetic data only. Run after sql/049.
do $p1$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-0000000071d1';
 v_e1 uuid; v_e2 uuid; v_g uuid; v_p1 uuid; v_p2 uuid; v_l1 uuid; v_l2 uuid; v_who uuid; v_o jsonb;
begin
 select event_id into v_e1 from foundation.capture_event_internal('p1-chat','fictional:p1:1',
   'SYNTHETIC FICTION: wants to learn guitar; likes a fictional band; moved houses in 2020','{"synthetic":true}'::jsonb,null,v_agent);
 select event_id into v_e2 from foundation.capture_event_internal('p1-chat','fictional:p1:2',
   'SYNTHETIC FICTION: paused the guitar; now prefers another band; the move was in 2021','{"synthetic":true}'::jsonb,null,v_agent);

 -- 1. Goals: start ACTIVE, status history, replay-safe, closed statuses.
 v_g:=personal.set_goal('fictional-guitar','Learn fictional guitar',v_e1,'Fictional: for fun');
 if personal.set_goal('fictional-guitar','other',v_e1)<>v_g
    or (select status from personal.goal_current where goal_id=v_g)<>'ACTIVE' then raise exception 'P1 FAIL: goal start'; end if;
 if personal.goal_set_status('fictional-guitar','PAUSED',v_e2)<>'PAUSED' then raise exception 'P1 FAIL: pause'; end if;
 if personal.goal_set_status('fictional-guitar','PAUSED',v_e2)<>'UNCHANGED' then raise exception 'P1 FAIL: pause replay'; end if;
 if (select status from personal.goal_current where goal_id=v_g)<>'PAUSED'
    or (select count(*) from personal.goal_status where goal_id=v_g)<>2 then
   raise exception 'P1 FAIL: goal status history';
 end if;
 begin perform personal.goal_set_status('fictional-guitar','FORGOTTEN',v_e2); raise exception 'P1 FAIL: open status';
 exception when sqlstate '23514' then null; end;
 raise notice 'P1 GOAL PASS: goals start active, keep their status history, closed statuses';

 -- 2. Preferences: new value replaces, history kept, retire, replay-safe.
 v_p1:=personal.set_preference('music.favorite-band','Fictional Band A',v_e1);
 if personal.set_preference('Music.Favorite-Band','Fictional Band A',v_e1)<>v_p1 then raise exception 'P1 FAIL: preference replay'; end if;
 v_p2:=personal.set_preference('music.favorite-band','Fictional Band B',v_e2);
 if (select value from personal.preference_current where pref_key='music.favorite-band')<>'Fictional Band B'
    or (select count(*) from personal.preference where pref_key='music.favorite-band')<>2 then
   raise exception 'P1 FAIL: preference replace';
 end if;
 perform personal.set_preference('music.favorite-band',null,v_e2);
 if exists(select 1 from personal.preference_current where pref_key='music.favorite-band') then raise exception 'P1 FAIL: retire'; end if;
 begin perform personal.set_preference('fictional.never-set',null,v_e2); raise exception 'P1 FAIL: retire nothing';
 exception when sqlstate '22023' then null; end;
 begin update personal.preference set value='x' where id=v_p1; raise exception 'P1 FAIL: preference edited';
 exception when sqlstate '55000' then null; end;
 raise notice 'P1 PREFERENCE PASS: a new value replaces the old one, history kept, retire, replay-safe';

 -- 3. Life events: approximate dates, closed kinds, correction, people from Identity.
 v_l1:=personal.record_life_event('fictional-move','Fictional move to a new house','HOME',v_e1,'2020-01-01','YEAR');
 if personal.record_life_event('fictional-move','again','HOME',v_e1)<>v_l1 then raise exception 'P1 FAIL: life event replay'; end if;
 v_l2:=personal.record_life_event('fictional-move','Fictional move to a new house','HOME',v_e2,'2021-01-01','YEAR',p_correct=>true);
 if (select id from personal.life_event_current where event_key='fictional-move')<>v_l2 then raise exception 'P1 FAIL: correction'; end if;
 begin perform personal.record_life_event('fictional-x','x','PARTY',v_e1); raise exception 'P1 FAIL: open kind';
 exception when sqlstate '23514' then null; end;
 begin perform personal.record_life_event('fictional-y','y','OTHER',v_e1,null,'DAY'); raise exception 'P1 FAIL: precision without date';
 exception when sqlstate '23514' then null; end;
 select entity_id into v_who from identity.register_party('person','Fictional Friend P1',
   '[{"kind":"email","value":"friend-p1@fictional.test"}]','owner_stated',v_e1);
 if personal.add_person('fictional-move',v_who,v_e1)<>'LINKED' then raise exception 'P1 FAIL: link person'; end if;
 if personal.add_person('fictional-move',v_who,v_e1)<>'DUPLICATE'
    or (select people from personal.life_event_current where event_key='fictional-move')<>array['Fictional Friend P1'] then
   raise exception 'P1 FAIL: people';
 end if;
 raise notice 'P1 LIFE EVENT PASS: approximate dates, closed kinds, corrections replace, people linked from Identity';

 -- 4. Overview, registration, evidence rules, RLS.
 v_o:=personal.life_overview();
 if jsonb_array_length(v_o->'goals')<>1 or jsonb_array_length(v_o->'life_events')<>1 or jsonb_array_length(v_o->'preferences')<>0 then
   raise exception 'P1 FAIL: overview %',v_o;
 end if;
 begin perform personal.set_preference('fictional.x','x',gen_random_uuid()); raise exception 'P1 FAIL: unknown event';
 exception when sqlstate '22023' then null; end;
 if foundation.index('personal')#>>'{areas,0,area}'<>'personal.life'
    or foundation.contract('personal.life')#>>'{contract,output}' not like 'Nothing from Personal goes into invoices%'
    or not exists(select 1 from foundation.event_uses(v_e1)) then
   raise exception 'P1 FAIL: registration, contract or event uses';
 end if;
 if exists(select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace
            where n.nspname='personal' and c.relkind='r' and not c.relrowsecurity) then
   raise exception 'P1 FAIL: a personal table without RLS';
 end if;
 raise notice 'P1 PASS: Personal goals, preferences and life events (049)';
end;
$p1$;
