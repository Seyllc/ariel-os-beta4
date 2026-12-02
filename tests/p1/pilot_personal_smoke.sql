-- Gate P1 pilot acceptance (050): pilot W6 covers Personal, the authorization
-- is recorded once, R2 says so, replaying 050 changes nothing, and a
-- W6-marked account can record a preference. Fictional content.
-- Run after sql/050.
do $p1p$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-0000000071d2';
 v_dom text[]; v_e uuid;
begin
 select domains into v_dom from foundation.pilot where pilot='W6' and closed_at is null;
 if v_dom is null or not v_dom @> array['work','identity','office','finance','therapy','health','personal'] then
   raise exception 'P1P FAIL: W6 does not cover personal (domains %)', v_dom;
 end if;
 if (select count(*) from foundation.pilot_change where pilot='W6' and added_domain='personal')<>1 then
   raise exception 'P1P FAIL: the personal authorization is not recorded exactly once';
 end if;
 if foundation.contract('personal.life')#>>'{contract,data_policy}' not like 'Real records under pilot W6%' then
   raise exception 'P1P FAIL: R2 does not say W6 covers personal';
 end if;
 if foundation.widen_pilot('W6','personal','p1p replay')<>v_dom then raise exception 'P1P FAIL: replay changed the pilot'; end if;
 if (select count(*) from foundation.pilot_change where pilot='W6' and added_domain='personal')<>1 then
   raise exception 'P1P FAIL: replaying 050 recorded again';
 end if;
 select event_id into v_e from foundation.capture_event_internal('p1p-chat','fictional:p1p:real',
   'FICTIONAL CONTENT with the pilot marker: likes a fictional band','{"pilot":"W6"}'::jsonb,null,v_agent);
 if personal.set_preference('fictional.p1p-band','Fictional band',v_e) is null then
   raise exception 'P1P FAIL: a W6 account was not admitted';
 end if;
 raise notice 'P1P PASS: pilot W6 covers personal (050)';
end;
$p1p$;
