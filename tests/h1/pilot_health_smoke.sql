-- Gate H1 pilot acceptance (048): pilot W6 covers Health, the authorization
-- is recorded once, R2 says so, replaying 048 changes nothing, and a
-- W6-marked account can log a use. Fictional content with the pilot marker.
-- Run after sql/048.
do $h1p$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-0000000071c2';
 v_dom text[]; v_e uuid;
begin
 select domains into v_dom from foundation.pilot where pilot='W6' and closed_at is null;
 if v_dom is null or not v_dom @> array['work','identity','office','finance','therapy','health'] then
   raise exception 'H1P FAIL: W6 does not cover health (domains %)', v_dom;
 end if;
 if (select count(*) from foundation.pilot_change where pilot='W6' and added_domain='health')<>1
    or not exists(select 1 from foundation.pilot_change where pilot='W6' and added_domain='health'
                   and authorized_by like '%Te autorizo a uso de datos reales%') then
   raise exception 'H1P FAIL: the health authorization is not recorded exactly once';
 end if;
 if foundation.contract('health.records')#>>'{contract,data_policy}' not like 'Real records under pilot W6%' then
   raise exception 'H1P FAIL: R2 does not say W6 covers health';
 end if;
 if foundation.widen_pilot('W6','health','h1p replay')<>v_dom
    or (select count(*) from foundation.pilot_change where pilot='W6' and added_domain='health')<>1 then
   raise exception 'H1P FAIL: replaying 048 changed the pilot';
 end if;
 select event_id into v_e from foundation.capture_event_internal('h1p-chat','fictional:h1p:real',
   'FICTIONAL CONTENT with the pilot marker: one unit logged','{"pilot":"W6"}'::jsonb,null,v_agent);
 perform health.add_item('fictional-h1p','Fictional H1P item','OTHER','unit',v_e);
 if health.log_use('fictional-h1p',1,'2027-05-01 12:00-05',v_e) is null then
   raise exception 'H1P FAIL: a W6 account was not admitted';
 end if;
 raise notice 'H1P PASS: pilot W6 covers health (048)';
end;
$h1p$;
