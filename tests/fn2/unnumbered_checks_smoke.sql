-- Gate FN2 acceptance (sql/045): several unnumbered checks in one capture
-- are separate payments; the amount tells them apart. Replays, with
-- fictional data, the bank-app deposit of 2026-11-25 (three checks, no
-- numbers, one capture). Synthetic data only. Run after sql/045.
do $fn2$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-00000000f045';
 v_e uuid; v_e2 uuid; v_p1 uuid; v_p2 uuid; v_p3 uuid; v_x uuid; v_st text; v_n bigint;
 v_day constant date:='2032-04-01';
begin
 select event_id into v_e from foundation.capture_event_internal('fn2-chat','fictional:fn2:deposit',
   'SYNTHETIC FICTION: deposited three checks from the bank app, no numbers visible','{"synthetic":true}'::jsonb,null,v_agent);
 select count(*) into v_n from finance.payment;

 -- 1. Three amounts, one capture, no numbers: three payments.
 select payment_id,receipt_status into v_p1,v_st from finance.record_payment('Fictional Payer FN2',60,v_day,v_e);
 if v_st<>'RECORDED' then raise exception 'FN2 FAIL: first check %',v_st; end if;
 select payment_id,receipt_status into v_p2,v_st from finance.record_payment('Fictional Payer FN2',85,v_day,v_e);
 if v_st<>'RECORDED' then raise exception 'FN2 FAIL: second check %',v_st; end if;
 select payment_id,receipt_status into v_p3,v_st from finance.record_payment(' fictional payer fn2 ',227.50,v_day,v_e);
 if v_st<>'RECORDED' or (select count(*) from finance.payment)<>v_n+3
    or v_p1=v_p2 or v_p2=v_p3 then
   raise exception 'FN2 FAIL: three unnumbered checks are not three payments';
 end if;
 raise notice 'FN2 SEPARATE PASS: three unnumbered checks of different amounts in one capture are three payments';

 -- 2. Replays are still DUPLICATE; another date for the same amount is a conflict.
 select payment_id,receipt_status into v_x,v_st from finance.record_payment('Fictional Payer FN2',85,v_day,v_e);
 if v_st<>'DUPLICATE' or v_x<>v_p2 or (select count(*) from finance.payment)<>v_n+3 then
   raise exception 'FN2 FAIL: replay of an unnumbered check is not DUPLICATE';
 end if;
 begin perform finance.record_payment('Fictional Payer FN2',85,v_day+1,v_e);
   raise exception 'FN2 FAIL: same capture and amount on another date accepted';
 exception when sqlstate '23505' then null; end;
 raise notice 'FN2 REPLAY PASS: the same unnumbered check again is DUPLICATE; another date is a conflict';

 -- 3. Same amount, same capture: still one (cannot tell them apart); from
 --    another capture it is another payment.
 select receipt_status into v_st from finance.record_payment('Fictional Payer FN2',60,v_day,v_e);
 if v_st<>'DUPLICATE' then raise exception 'FN2 FAIL: same amount same capture %',v_st; end if;
 select event_id into v_e2 from foundation.capture_event_internal('fn2-chat','fictional:fn2:deposit-2',
   'SYNTHETIC FICTION: another deposit, one check of 60','{"synthetic":true}'::jsonb,null,v_agent);
 select receipt_status into v_st from finance.record_payment('Fictional Payer FN2',60,v_day,v_e2);
 if v_st<>'RECORDED' then raise exception 'FN2 FAIL: same amount from another capture %',v_st; end if;
 raise notice 'FN2 SAME AMOUNT PASS: same amount in one capture is one payment; from another capture it is another';

 -- 4. Numbered checks unchanged: the number decides, not the amount.
 select receipt_status into v_st from finance.record_payment('Fictional Payer FN2',40,v_day,v_e,'CHECK','FN2-1');
 if v_st<>'RECORDED' then raise exception 'FN2 FAIL: numbered check %',v_st; end if;
 begin perform finance.record_payment('Fictional Payer FN2',41,v_day,v_e,'CHECK','FN2-1');
   raise exception 'FN2 FAIL: same number, other amount accepted';
 exception when sqlstate '23505' then null; end;
 raise notice 'FN2 NUMBERED PASS: with a number, same number is the same check and another amount is a conflict';

 raise notice 'FN2 PASS: unnumbered checks are told apart by amount';
end;
$fn2$;
