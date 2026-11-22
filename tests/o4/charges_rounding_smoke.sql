-- Gate O4 acceptance: fixed charges proposed for the owner, one service call
-- per job, billing in 30-minute blocks on the total. Synthetic data only.
-- Run after sql/027.
do $o4$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-00000000c016';
 v_s uuid; v_e uuid; v_own uuid; v_own2 uuid; v_job uuid; v_inv uuid; v_p jsonb; v_bad jsonb; ja jsonb;
begin
 -- 1. Rounding: the total, up to 30-minute blocks, shared by largest remainder.
 if office.billed_hours(array[40])<>array[1.00]::numeric[]
    or office.billed_hours(array[20,20])<>array[0.50,0.50]::numeric[]
    or office.billed_hours(array[90,60])<>array[1.50,1.00]::numeric[]
    or office.billed_hours(array[70,25,25])<>array[1.00,0.50,0.50]::numeric[]
    or office.billed_hours(array[30])<>array[0.50]::numeric[]
    or office.billed_hours(array[31])<>array[1.00]::numeric[] then
   raise exception 'O4 FAIL: rounding';
 end if;
 raise notice 'O4 ROUNDING PASS: 40 min -> 1 h; 20+20 -> 0.5+0.5; 30 stays 0.5; 31 -> 1 h; splitting by type never adds time';

 -- 2. A 40-minute job: plumbing 25 + general 15 -> billed 1 h in total.
 v_s:=identity.register('site','Fictional Birch Row');
 perform identity.register('unit','2',v_s);
 select event_id into v_e from foundation.capture_event_internal('o4-chat','fictional:o4:job',
   'SYNTHETIC FICTION: 40 minutes, emergency call','{"synthetic":true}'::jsonb,null,v_agent);
 ja:=jsonb_build_object('system','portal','ref','o4-1','title','Leak and shelf','site','Fictional Birch Row','unit','2');
 perform foundation.submit_interpretation(v_e,'fictional:o4:job:1','Agent I (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: job','job',ja||'{"state":{"state":"DONE"}}',
     'visit',jsonb_build_object('key','v1','state','DONE','start','2027-05-03T19:00:00-05:00','end','2027-05-03T19:40:00-05:00'),
     'time_marks',jsonb_build_array(
       jsonb_build_object('visit_key','v1','kind','ARRIVAL','at','2027-05-03T19:00:00-05:00','origin','STATED'),
       jsonb_build_object('visit_key','v1','kind','DEPARTURE','at','2027-05-03T19:40:00-05:00','origin','STATED'))));
 select job_id into v_job from work.job_current where system='portal' and ref='o4-1';
 perform office.set_issuer('Fictional Contractor',array['1 Example St'],v_e);
 -- Two service calls, an unknown charge, a line left without a block: refused.
 foreach v_bad in array array[
   '[{"code":"service_call"},{"code":"service_call_emergency"}]',
   '[{"code":"service_call"},{"code":"service_call"}]',
   '[{"code":"pizza_fee"}]']::jsonb[] loop
   begin
     perform office.draft_invoice(v_job,'fictional-invoice-o4','200 Fictional Birch 2',array['Fictional Manager'],
       '[{"work_type":"plumbing","minutes":25,"title":"Leak"},{"work_type":"general","minutes":15,"title":"Shelf"}]',
       v_e,'[]',null,array['x'],15,v_bad);
     raise exception 'O4 FAIL: bad charges accepted %',v_bad;
   exception when sqlstate '22023' then null; end;
 end loop;
 begin
   perform office.draft_invoice(v_job,'fictional-invoice-o4','200 Fictional Birch 2',array['Fictional Manager'],
     '[{"work_type":"plumbing","minutes":35,"title":"Leak"},{"work_type":"general","minutes":5,"title":"Shelf"}]',v_e);
   raise exception 'O4 FAIL: a line without a block accepted';
 exception when sqlstate '22023' then null; end;
 v_inv:=office.draft_invoice(v_job,'fictional-invoice-o4','200 Fictional Birch 2',array['Fictional Manager'],
   '[{"work_type":"plumbing","minutes":25,"title":"Leak Repair (Labor x hour)"},{"work_type":"general","minutes":15,"title":"Shelf (Labor x hour)"}]',
   v_e,'[{"title":"Materials & Supplies","amount":12}]',null,
   array['Prices reflect labor, experience, tools, and warranty on workmanship.'],15,
   '[{"code":"service_call_emergency","description":"Evening call","amount":999},{"code":"disposal_toilet"}]');
 v_p:=office.invoice_payload(v_inv);
 -- 50 + 40 + 45*0.5 + 35*0.5 + 12 = 142
 if (v_p->>'total')::numeric<>142 or (v_p->>'charges_waiting')::int<>2
    or v_p#>>'{items,0,title}'<>'Emergency / After-Hours Service Call' or (v_p#>>'{items,0,rate}')::numeric<>50
    or (select sum(quantity) from office.invoice_line where invoice_id=v_inv and kind='LABOR')<>1.00
    or (select sum(minutes) from office.invoice_line where invoice_id=v_inv and kind='LABOR')<>40
    or (select counted_minutes from work.job_hours(v_job))<>40 then
   raise exception 'O4 FAIL: draft %',v_p;
 end if;
 raise notice 'O4 DRAFT PASS: 25+15 min billed as 0.5+0.5 h; emergency call at the catalog amount (typed amount ignored); total 142; Work keeps 40 exact minutes';

 -- 3. The owner decides each charge; nothing is released while one waits.
 begin perform office.release_invoice(v_inv,v_e); raise exception 'O4 FAIL: released with charges waiting';
 exception when sqlstate '22023' then null; end;
 begin perform office.decide_charge(v_inv,1,'APPROVED',v_e); raise exception 'O4 FAIL: an agent decided a charge';
 exception when sqlstate '22023' then null; end;
 select event_id into v_own from foundation.capture_event_internal('owner_confirmation','fictional:o4:yes',
   'sí al service call','{"synthetic":true}'::jsonb,null,v_agent);
 select event_id into v_own2 from foundation.capture_event_internal('owner_confirmation','fictional:o4:no',
   'no cobres el inodoro','{"synthetic":true}'::jsonb,null,v_agent);
 begin perform office.decide_charge(v_inv,3,'APPROVED',v_own); raise exception 'O4 FAIL: decided a labor line';
 exception when sqlstate '22023' then null; end;
 if office.decide_charge(v_inv,1,'APPROVED',v_own)<>'APPROVED'
    or office.decide_charge(v_inv,2,'REJECTED',v_own2)<>'REJECTED'
    or office.decide_charge(v_inv,2,'APPROVED',v_own)<>'DUPLICATE' then
   raise exception 'O4 FAIL: decisions';
 end if;
 v_p:=office.invoice_payload(v_inv);
 if (v_p->>'total')::numeric<>102 or (v_p->>'charges_waiting')::int<>0 or v_p::text like '%Toilet%'
    or (select total from office.invoice_status where invoice_id=v_inv)<>102 then
   raise exception 'O4 FAIL: rejected charge still billed %',v_p;
 end if;
 if office.release_invoice(v_inv,v_e)<>'JOB_DONE' then raise exception 'O4 FAIL: release'; end if;
 begin perform office.decide_charge(v_inv,1,'REJECTED',v_own2); raise exception 'O4 FAIL: decided after release';
 exception when sqlstate '22023' then null; end;
 begin update office.charge set amount=1 where code='service_call'; raise exception 'O4 FAIL: catalog updated';
 exception when sqlstate '55000' then null; end;
 raise notice 'O4 OWNER PASS: charges wait for the owner (not an agent); approved counts, rejected disappears (total 102); release only after every answer; catalog append-only';
 raise notice 'O4 PASS: fixed charges proposed to the owner, one service call per job, 30-minute blocks on the total';
end;
$o4$;
