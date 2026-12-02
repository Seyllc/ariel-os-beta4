-- Gate W6b acceptance: pilot W6 covers Office; a pilot only grows with a
-- recorded authorization. Content is fictional with the pilot marker.
-- Run after sql/025.
do $w6b$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-00000000c014';
 v_e uuid; v_case uuid; v_d uuid; v_n bigint; v_dom text[];
begin
 if not (select domains from foundation.pilot where pilot='W6') @> array['work','identity','office']
    or not exists(select 1 from foundation.pilot_change where pilot='W6' and added_domain='office'
                   and authorized_by like '%Office ya puede guardar%')
    or foundation.index()->>'data_policy' not like '%pilot W6 (work, identity, office%) open%'
    or foundation.contract('office.cases')#>>'{contract,data_policy}' not like 'Real data under pilot W6%' then
   raise exception 'W6b FAIL: W6 does not visibly cover office';
 end if;
 raise notice 'W6b VISIBLE PASS: W6 covers work, identity, office; the authorization is recorded; R1 and R2 say so';

 -- A real-marked event writes Office; legal stays sensitive.
 select event_id into v_e from foundation.capture_event_internal('screenshot','w6btest:invoice',
   'Invoice draft for a finished job','{"pilot":"W6"}'::jsonb,null,v_agent);
 v_case:=office.open_case('w6b-test-invoice','INVOICE','Test invoice case',v_e,null,'Test Client');
 v_d:=office.add_document('w6b-test-invoice-pdf','INVOICE','Test invoice PDF',v_e);
 perform office.link_document(v_case,v_d,'invoice',v_e);
 v_case:=office.open_case('w6b-test-legal','LEGAL','Test legal',v_e);
 if office.add_version(v_d,repeat('d',64),'INV-test.pdf','application/pdf','DRAFT',v_e)<>1
    or (select sensitive from office.cases where id=v_case) is not true then
   raise exception 'W6b FAIL: real Office write';
 end if;
 raise notice 'W6b OFFICE PASS: a W6 event opens a case, a document and a version; a legal case is sensitive';

 -- Only grows, only with a record; closed pilots stay closed.
 begin update foundation.pilot set domains=domains||'zz_fictional'::text where pilot='W6';
   raise exception 'W6b FAIL: widened without a record';
 exception when sqlstate '55000' then null; end;
 begin update foundation.pilot set domains=array['work','identity'] where pilot='W6';
   raise exception 'W6b FAIL: pilot narrowed';
 exception when sqlstate '55000' then null; end;
 begin perform foundation.widen_pilot('W6','no_such','x');
   raise exception 'W6b FAIL: unknown domain added';
 exception when sqlstate '23503' then null; end;
 begin delete from foundation.pilot_change where pilot='W6';
   raise exception 'W6b FAIL: authorization record deleted';
 exception when sqlstate '55000' then null; end;
 -- Widening again is idempotent (033 added finance later: compare with what is there, not a fixed list).
 v_n:=(select count(*) from foundation.pilot_change where pilot='W6');
 v_dom:=(select domains from foundation.pilot where pilot='W6');
 if foundation.widen_pilot('W6','office','again')<>v_dom
    or (select count(*) from foundation.pilot_change where pilot='W6')<>v_n then
   raise exception 'W6b FAIL: widening is not idempotent';
 end if;
 begin
   update foundation.pilot set closed_at=clock_timestamp(),close_reason='test' where pilot='W6';
   begin perform foundation.widen_pilot('W6','work','x'); raise exception 'W6b FAIL: closed pilot widened';
   exception when sqlstate '22023' then null; end;
   begin perform office.open_case('w6b-after-close','OTHER','x',v_e);
     raise exception 'W6b FAIL: Office write after close';
   exception when sqlstate '22023' then null; end;
   raise exception 'W6B_ROLLBACK_CLOSE';
 exception when others then
   if sqlerrm<>'W6B_ROLLBACK_CLOSE' then raise; end if;
 end;
 raise notice 'W6b PASS: Office under pilot W6 - grows only with a recorded authorization, never shrinks, kill switch still applies';
end;
$w6b$;
