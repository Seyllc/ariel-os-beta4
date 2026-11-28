-- Gate T1 pilot acceptance (043, DECISIONS T1-01): pilot W6 covers Therapy,
-- the authorization is recorded once, R1 and R2 say so, replaying 043 changes
-- nothing, and a W6-marked account can open an episode. Fictional content
-- with the pilot marker. Run after sql/043.
do $t1p$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-0000000071b1';
 v_dom text[]; v_changes bigint; v_e uuid; v_ep uuid;
begin
 -- 1. Visible: domains, recorded authorization, index and contract.
 select domains into v_dom from foundation.pilot where pilot='W6' and closed_at is null;
 if v_dom is null or not v_dom @> array['work','identity','office','finance','therapy'] then
   raise exception 'T1P FAIL: W6 does not cover therapy (domains %)', v_dom;
 end if;
 select count(*) into v_changes from foundation.pilot_change where pilot='W6' and added_domain='therapy';
 if v_changes<>1 or not exists(select 1 from foundation.pilot_change where pilot='W6' and added_domain='therapy'
                                and authorized_by like '%ahoritizo la expansión del piloto w6%') then
   raise exception 'T1P FAIL: the therapy authorization is not recorded exactly once (% rows)', v_changes;
 end if;
 if foundation.index()->>'data_policy' not like '%pilot W6 (%therapy%) open%'
    or foundation.contract('therapy.episodes')#>>'{contract,data_policy}' not like 'Real accounts under pilot W6%' then
   raise exception 'T1P FAIL: R1/R2 do not say W6 covers therapy';
 end if;
 raise notice 'T1P VISIBLE PASS: W6 covers therapy; the authorization is recorded once; R1 and R2 say so';

 -- 2. Replay of 043 is a no-op.
 if foundation.widen_pilot('W6','therapy','t1p replay')<>v_dom
    or (select count(*) from foundation.pilot_change where pilot='W6' and added_domain='therapy')<>1 then
   raise exception 'T1P FAIL: replaying 043 changed the pilot';
 end if;
 raise notice 'T1P REPLAY PASS: widening again changes nothing';

 -- 3. A W6-marked account is admitted as Therapy evidence.
 select event_id into v_e from foundation.capture_event_internal('t1p-chat','fictional:t1p:real',
   'FICTIONAL CONTENT with the pilot marker: an evening told for the record','{"pilot":"W6"}'::jsonb,null,v_agent);
 v_ep:=therapy.open_episode('fictional-t1p-w6','Fictional W6-marked evening',v_e);
 if therapy.add_statement(v_ep,'STATE','Fictional: felt calm',v_e) is null
    or (select accounts from therapy.episode_brief where episode_id=v_ep)<>1 then
   raise exception 'T1P FAIL: a W6 account was not admitted';
 end if;
 raise notice 'T1P REAL PASS: a W6-marked account opens an episode and takes a statement';

 raise notice 'T1P PASS: pilot W6 covers therapy (043)';
end;
$t1p$;
