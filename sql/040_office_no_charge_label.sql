-- Canonical clean-build migration 040 / Ariel OS Beta 4.
-- Office: an invoice whose total is 0 (waived work, O10) shows "NO CHARGE" in
-- the email banner instead of "PAID" (owner decision 2026-11-27 19:18 CST).
-- Patched in place from the live definition; the replacement must match once.
do $m$
declare d text; f constant text:=$s$  elsif v_balance<=0 then v_label:='PAID';$s$;
begin
  d:=pg_get_functiondef('office.invoice_email_body(jsonb)'::regprocedure);
  if (length(d)-length(replace(d,f,'')))/length(f)<>1 then
    raise exception '040: expected 1 match in office.invoice_email_body';
  end if;
  execute replace(d,f,$s$  elsif coalesce(v_total,0)<=0 then v_label:='NO CHARGE'; v_bg:='#f3f4f6'; v_fg:='#374151';
$s$||f);
end;
$m$;
