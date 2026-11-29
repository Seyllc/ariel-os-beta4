-- Canonical clean-build migration 045 / Ariel OS Beta 4.
-- Gate FN2 (owner 2026-11-28 17:31 CST: «El monto cuenta»). Several checks
-- without a number in one capture (a bank-app deposit) are separate payments:
-- without a check number, a payment is the same one only if payer, method,
-- capture AND amount match. Before this, the second and third checks of the
-- 2026-11-25 deposit were refused as duplicates of the first.
--   * With a check number nothing changes: same number = same check.
--   * Two unnumbered checks of the same amount in one capture still count as
--     one (no way to tell them apart); record them from separate captures.
--
-- finance.record_payment is patched in place from its live definition (030);
-- the replacement must match exactly once or the migration aborts.

do $m$
declare d text; f constant text:=$s$     where x.source_event_id=p_source_event_id and x.method=p_method
       and finance.payer_key(x.payer_label)=finance.payer_key(p_payer_label);$s$;
begin
  d:=pg_get_functiondef('finance.record_payment(text,numeric,date,uuid,text,text,uuid,date,uuid)'::regprocedure);
  if (length(d)-length(replace(d,f,'')))/length(f)<>1 then
    raise exception '045: expected 1 match in finance.record_payment';
  end if;
  execute replace(d,f,$s$     where x.source_event_id=p_source_event_id and x.method=p_method
       and finance.payer_key(x.payer_label)=finance.payer_key(p_payer_label)
       and x.amount=p_amount;  -- 045: without a number, the amount tells checks apart$s$);
end;
$m$;
