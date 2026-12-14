-- Regression for 074; synthetic payload, then existing synthetic O9 invoices.
do $test$
declare p jsonb; b jsonb; m jsonb; i uuid; marker text; before_hash text; owner_event uuid;
begin
  p:='{"title":"Fictional location","number":"INV-FICT","issuer":{"name":"Fictional contractor","lines":["1 Example St","5550100","me@fictional.test"]},"billed_to":["Fictional client"],"date_issued":"December 1, 2026","due_date":"December 31, 2026","items":[{"title":"Labor","description":"Repair <fixture> & test","rate":45,"qty":3},{"title":"Materials","description":"Fictional gasket","rate":12.34,"qty":1}],"payments":[{"date":"December 5, 2026","amount":50,"check_number":"1042"}],"notes":["Fictional warranty."],"total":147.34,"balance_due":97.34}'::jsonb;
  b:=office.invoice_email_body(p);
  foreach marker in array array['Labor','Materials','3.00 × $45.00','$135.00',
      '1.00 × $12.34','Fictional gasket','Payment December 5, 2026 (check #1042)',
      '-$50.00','Fictional warranty.','$97.34'] loop
    if strpos(b->>'text',marker)=0 or strpos(b->>'html',marker)=0 then
      raise exception 'Office document integrity: missing %',marker;
    end if;
  end loop;
  if strpos(b->>'text','Repair <fixture> & test')=0
      or strpos(b->>'html','Repair &lt;fixture&gt; &amp; test')=0 then
    raise exception 'Office document integrity: description mismatch';
  end if;
  b:=office.invoice_email_body(p || '{"items":[],"payments":[],"total":0,"balance_due":0}'::jsonb);
  if strpos(b->>'text','NO CHARGE')=0 or strpos(b->>'html','NO CHARGE')=0 then
    raise exception 'Office document integrity: no-charge regression';
  end if;
  select inv.id into i from office.invoice inv
    join work.job_current j on j.job_id=inv.job_id where j.ref='o9-2';
  if i is null then raise exception 'Office document integrity: missing O9 fixture'; end if;
  m:=office.invoice_email(i);
  if m->'payload' is distinct from office.invoice_payload(i)
      or m->>'bundle_sha256' is null
      or m->>'bundle_sha256' is distinct from office.invoice_email(i)->>'bundle_sha256'
      or m->>'bundle_sha256' is distinct from encode(sha256(convert_to((m-'bundle_sha256')::text,'UTF8')),'hex') then
    raise exception 'Office document integrity: snapshot mismatch';
  end if;
  before_hash:=m->>'bundle_sha256';
  select source_event_id into owner_event from office.invoice where id=i;
  perform office.edit_invoice(i,'[{"op":"update","line":1,"description":"Fictional revised wording"}]',owner_event);
  m:=office.invoice_email(i);
  if m->>'bundle_sha256'=before_hash or m->'payload' is distinct from office.invoice_payload(i) then
    raise exception 'Office document integrity: stale snapshot undetected';
  end if;
  raise notice 'OFFICE DOCUMENT INTEGRITY PASS';
end;
$test$;
