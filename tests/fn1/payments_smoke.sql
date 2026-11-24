-- Gate FN1 acceptance (030): payments applied to invoices, computed balances
-- and aging. Synthetic data only. Run after sql/030.
-- A released invoice of 2 h general labor (70.00) for a fictional job.
create or replace function pg_temp.fn1_invoice(p_ref text, p_day date, p_payer text, p_release boolean default true)
returns uuid language plpgsql as $f$
declare v_agent constant uuid:='00000000-0000-4000-8000-00000000f001';
  v_e uuid; v_job uuid; v_inv uuid; v_start timestamptz; ja jsonb;
begin
  perform identity.register('site','Fictional Birch Row');
  perform identity.register('unit','B-'||p_ref,(select id from identity.entity where kind='site' and normalized_label='fictional birch row'));
  v_start:=(p_day::text||' 09:00:00-06')::timestamptz;
  select event_id into v_e from foundation.capture_event_internal('fn1-chat','fictional:fn1:'||p_ref,
    'SYNTHETIC FICTION: job '||p_ref||' done, 9 to 11','{"synthetic":true}'::jsonb,null,v_agent);
  ja:=jsonb_build_object('system','portal','ref','fn1-'||p_ref,'title','Fictional job '||p_ref,
        'site','Fictional Birch Row','unit','B-'||p_ref,'state','{"state":"DONE"}'::jsonb);
  perform foundation.submit_interpretation(v_e,'fictional:fn1:'||p_ref||':1','Agent F (unverified)',
    jsonb_build_object('domain','work','summary','SYNTHETIC: fn1 '||p_ref,'job',ja,
      'visit',jsonb_build_object('key','v1','state','DONE','start',v_start,'end',v_start+interval '2 hours'),
      'time_marks',jsonb_build_array(
        jsonb_build_object('visit_key','v1','kind','ARRIVAL','at',v_start,'origin','STATED'),
        jsonb_build_object('visit_key','v1','kind','DEPARTURE','at',v_start+interval '2 hours','origin','STATED'))));
  select job_id into v_job from work.job_current where system='portal' and ref='fn1-'||p_ref;
  v_inv:=office.draft_invoice(v_job,'fictional-invoice-fn1-'||lower(p_ref),'Fictional Birch '||p_ref,array[p_payer],
    '[{"work_type":"general","minutes":120,"title":"General repair (Labor x hour)"}]',v_e);
  if p_release then
    if office.release_invoice(v_inv,v_e)<>'JOB_DONE' then raise exception 'FN1 FAIL: setup release'; end if;
  end if;
  return v_inv;
end;
$f$;

do $fn1$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-00000000f001';
 v_today date:=finance.today();
 v_e uuid; v_real uuid; v_i1 uuid; v_i2 uuid; v_i3 uuid; v_i4 uuid; v_i5 uuid; v_i6 uuid; v_i7 uuid;
 v_pay uuid; v_pay2 uuid; v_st text; v_b record; v_p jsonb; v_case uuid; v_job uuid; r record;
begin
 select event_id into v_e from foundation.capture_event_internal('fn1-chat','fictional:fn1:payments',
   'SYNTHETIC FICTION: checks received','{"synthetic":true}'::jsonb,null,v_agent);
 if not exists(select 1 from office.issuer) then
   perform office.set_issuer('Fictional Contractor',array['1 Example St','Austin, Texas'],v_e);
 end if;
 v_i1:=pg_temp.fn1_invoice('1','2027-05-03','Fictional Payer A');
 v_i2:=pg_temp.fn1_invoice('2','2027-05-04','Fictional Payer A');
 v_i3:=pg_temp.fn1_invoice('3','2027-05-05','Fictional Payer A');
 v_i4:=pg_temp.fn1_invoice('4','2027-05-06','Fictional Payer A');
 v_i5:=pg_temp.fn1_invoice('5','2027-05-07','Fictional Payer B');
 v_i6:=pg_temp.fn1_invoice('6','2027-05-10','Fictional Payer B',false);
 if (select total from finance.invoice_balance(v_i1))<>70 or (select status from finance.invoice_balance(v_i1))<>'UNPAID'
    or (select status from finance.invoice_balance(v_i6))<>'DRAFT' then
   raise exception 'FN1 FAIL: setup balances';
 end if;

 -- Evidence: a real (pilot) event writes Finance only while its pilot covers finance (033 widens W6).
 select event_id into v_real from foundation.capture_event_internal('fn1-chat','fictional:fn1:pilot-event',
   'pilot marker','{"pilot":"W6"}'::jsonb,null,v_agent);
 if exists(select 1 from foundation.pilot where pilot='W6' and closed_at is null and 'finance'=any(domains)) then
   begin
     perform finance.record_payment('Fictional Payer A',70,v_today,v_real);
     raise exception 'FN1 SENTINEL';
   exception when others then
     if sqlerrm<>'FN1 SENTINEL' then raise exception 'FN1 FAIL: W6 covers finance but refused: %',sqlerrm; end if;
   end;
 else
   begin perform finance.record_payment('Fictional Payer A',70,v_today,v_real);
     raise exception 'FN1 FAIL: pilot event wrote finance';
   exception when sqlstate '22023' then null; end;
 end if;
 raise notice 'FN1 EVIDENCE PASS: finance takes synthetic events; a pilot event only when its pilot covers finance';

 -- 1. One check, one invoice: PAID, balance 0; the payload shows it.
 select payment_id,receipt_status into v_pay,v_st from finance.record_check_for_invoice(v_i1,70,'1001',v_today,v_e);
 select * into v_b from finance.invoice_balance(v_i1);
 v_p:=office.invoice_payload(v_i1);
 if v_st<>'RECORDED' or v_b.status<>'PAID' or v_b.balance<>0 or v_b.days_outstanding<>0
    or jsonb_array_length(v_p->'payments')<>1 or (v_p#>>'{payments,0,amount}')::numeric<>70
    or v_p#>>'{payments,0,check_number}'<>'1001' or v_p#>>'{payments,0,method}'<>'CHECK'
    or v_p#>>'{payments,0,date}'<>trim(to_char(v_today,'FMMonth DD, YYYY'))
    or (v_p->>'balance_due')::numeric<>0 or (v_p->>'total')::numeric<>70 then
   raise exception 'FN1 FAIL: one check one invoice % %',to_jsonb(v_b),v_p;
 end if;
 raise notice 'FN1 CHECK PASS: one check for one invoice -> PAID, balance 0; payload payments and balance_due filled';

 -- 2. The same capture again: DUPLICATE, no second payment. Another amount for that check: conflict.
 select receipt_status into v_st from finance.record_check_for_invoice(v_i1,70,'1001',v_today,v_e);
 if v_st<>'DUPLICATE' or (select count(*) from finance.payment where check_number='1001')<>1
    or (select count(*) from finance.payment_allocation where invoice_id=v_i1)<>1 then
   raise exception 'FN1 FAIL: duplicate check';
 end if;
 begin perform finance.record_payment(' fictional  payer a ',75,v_today,v_e,'CHECK','1001');
   raise exception 'FN1 FAIL: same check, other amount accepted';
 exception when sqlstate '23505' then null; end;
 raise notice 'FN1 DUPLICATE PASS: the same check again is DUPLICATE (payer matched ignoring case/spaces); another amount is a conflict';

 -- 3. A partial payment.
 select payment_id into v_pay2 from finance.record_check_for_invoice(v_i2,30,'1002',v_today,v_e);
 select * into v_b from finance.invoice_balance(v_i2);
 if v_b.status<>'PARTIAL' or v_b.paid<>30 or v_b.balance<>40 then
   raise exception 'FN1 FAIL: partial %',to_jsonb(v_b);
 end if;
 raise notice 'FN1 PARTIAL PASS: 30 of 70 -> PARTIAL, balance 40';

 -- 4. One check for two invoices, received five days later.
 select payment_id into v_pay from finance.record_payment('Fictional Payer A',140,v_today+5,v_e,'CHECK','1003');
 v_st:=finance.allocate(v_pay,v_i3,70,v_e);
 v_st:=v_st||','||finance.allocate(v_pay,v_i4,70,v_e);
 v_st:=v_st||','||finance.allocate(v_pay,v_i4,70,v_e);
 if v_st<>'ALLOCATED,ALLOCATED,DUPLICATE' then
   raise exception 'FN1 FAIL: one check two invoices %',v_st;
 end if;
 begin perform finance.allocate(v_pay,v_i2,1,v_e); raise exception 'FN1 FAIL: allocated beyond the payment';
 exception when sqlstate '22023' then null; end;
 if (select string_agg(status,',' order by number) from finance.invoice_balance() where invoice_id in (v_i3,v_i4))<>'PAID,PAID'
    or (select sum(amount) from finance.allocation_live where payment_id=v_pay)<>140
    or (select days_outstanding from finance.invoice_balance(v_i3))<>5 then
   raise exception 'FN1 FAIL: two invoices state';
 end if;
 raise notice 'FN1 SPLIT PASS: one check of 140 -> two invoices PAID, the sum matches; nothing applied beyond the check';

 -- 5. An invoice that is not released cannot receive a payment.
 select payment_id into v_pay from finance.record_payment('Fictional Payer B',70,v_today,v_e,'ZELLE');
 begin perform finance.allocate(v_pay,v_i6,70,v_e); raise exception 'FN1 FAIL: allocated to a draft';
 exception when sqlstate '22023' then null; end;
 raise notice 'FN1 DRAFT PASS: an unreleased invoice refuses a payment (rule O-03)';

 -- 6. Overpayment: refused, then accepted only with a reason.
 select payment_id into v_pay from finance.record_payment('Fictional Payer B',100,v_today,v_e,'CHECK','2001');
 begin perform finance.allocate(v_pay,v_i5,100,v_e); raise exception 'FN1 FAIL: overpaid silently';
 exception when sqlstate '22023' then null; end;
 begin perform finance.allocate(v_pay,v_i5,100,v_e,true); raise exception 'FN1 FAIL: overpaid without a reason';
 exception when sqlstate '22023' then null; end;
 v_st:=finance.allocate(v_pay,v_i5,100,v_e,true,'Fictional: payer added a tip');
 if v_st<>'OVERPAID'
    or (select status||'/'||balance::numeric::float8 from finance.invoice_balance(v_i5))<>'OVERPAID/-30' then
   raise exception 'FN1 FAIL: overpayment with reason % %',v_st,(select to_jsonb(x) from finance.invoice_balance(v_i5) x);
 end if;
 raise notice 'FN1 OVERPAY PASS: above the balance is refused; with allow_overpayment and a reason -> OVERPAID (balance -30)';

 -- 7. A payment captured by mistake is voided: the invoice is UNPAID again; history kept.
 v_st:=finance.void('PAYMENT',v_pay2,'Fictional: wrong check photo',v_e);
 v_st:=v_st||','||finance.void('PAYMENT',v_pay2,'Fictional: wrong check photo',v_e);
 if v_st<>'VOIDED,DUPLICATE'
    or (select status from finance.invoice_balance(v_i2))<>'UNPAID'
    or not exists(select 1 from finance.payment where id=v_pay2)
    or not exists(select 1 from finance.payment_allocation where payment_id=v_pay2) then
   raise exception 'FN1 FAIL: void';
 end if;
 begin delete from finance.payment where id=v_pay2; raise exception 'FN1 FAIL: payment deleted';
 exception when sqlstate '55000' then null; end;
 -- The corrected capture of the same check is accepted after the void.
 perform finance.record_check_for_invoice(v_i2,35,'1002',v_today,v_e);
 if (select status||'/'||balance::numeric::float8 from finance.invoice_balance(v_i2))<>'PARTIAL/35' then
   raise exception 'FN1 FAIL: recapture after void';
 end if;
 raise notice 'FN1 VOID PASS: voided payment stops counting (UNPAID), rows kept, delete refused; the corrected check is accepted';

 -- 8. Aging with two payers and different ages (one older invoice made by hand).
 v_i7:=pg_temp.fn1_invoice('7','2027-05-11','Fictional Payer B',false);
 select case_id,job_id into v_case,v_job from office.invoice where id=v_i7;
 -- A second, older invoice for payer B: built as a fixture with issued_on 50 days ago.
 select event_id into v_real from foundation.capture_event_internal('fn1-chat','fictional:fn1:old-job',
   'SYNTHETIC FICTION: old job','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_real,'fictional:fn1:old-job:1','Agent F (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: old',
     'job',jsonb_build_object('system','portal','ref','fn1-old','title','Old job','site','Fictional Birch Row','unit','B-7','state','{"state":"DONE"}'::jsonb)));
 select job_id into v_job from work.job_current where system='portal' and ref='fn1-old';
 v_case:=office.open_case('fictional-invoice-fn1-old','INVOICE','Invoice: old',v_real);
 insert into office.invoice(case_id,job_id,number,place,billed_to,issued_on,due_on,work_date,source_event_id)
 values (v_case,v_job,'INV-99001-Fictional Old','Fictional Old',array['Fictional Payer B'],v_today-50,v_today-35,v_today-50,v_real)
 returning id into v_i7;
 insert into office.invoice_line(invoice_id,line_no,kind,title,rate,quantity) values (v_i7,1,'MATERIALS','Fictional parts',70,1);
 insert into office.invoice_release(invoice_id,mode,source_event_id) values (v_i7,'JOB_DONE',v_real);
 for r in select * from finance.receivables_aging(v_today+20) where bill_to like 'Fictional Payer _' loop
   if r.bill_to='Fictional Payer A' and (r.open_invoices<>1 or r.open_balance<>35 or r.d16_30<>35
        or r.d0_15+r.d31_60+r.d60_plus<>0 or r.paid_invoices<>3 or r.avg_days_to_pay<>3.3) then
     raise exception 'FN1 FAIL: aging A %',to_jsonb(r);
   elsif r.bill_to='Fictional Payer B' and (r.open_invoices<>1 or r.open_balance<>70 or r.d60_plus<>70
        or r.d0_15+r.d16_30+r.d31_60<>0 or r.paid_invoices<>1 or r.avg_days_to_pay<>0) then
     raise exception 'FN1 FAIL: aging B %',to_jsonb(r);
   end if;
 end loop;
 if (select count(*) from finance.receivables_aging(v_today+20) where bill_to like 'Fictional Payer _')<>2
    or (select days_overdue from finance.invoice_balance(v_i7,v_today+20))<>55 then
   raise exception 'FN1 FAIL: aging rows';
 end if;
 raise notice 'FN1 AGING PASS: payer A 35 in 16-30 days, avg 3.3 days to pay; payer B 70 in 60+ (55 days overdue), avg 0';

 -- Registration: a finance domain and area, one pointer away.
 if foundation.index()->'domains' @> '[{"domain":"finance"}]'::jsonb is not true
    or (foundation.index('finance')#>>'{areas,0,area}')<>'finance.payments'
    or not (foundation.contract('finance.payments')->'contract' ?& array['write','rules','read','data_policy']) then
   raise exception 'FN1 FAIL: registration';
 end if;
 raise notice 'FN1 PASS: Finance minimum - checks, partial, split, overpayment with reason, void, computed balance and aging';
end;
$fn1$;
