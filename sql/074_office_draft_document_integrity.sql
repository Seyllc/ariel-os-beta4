-- Canonical migration 074 / Ariel OS Beta 4: Office draft document integrity.
-- Additive replacement of the 035/040 renderers; preserve public signatures.
-- The PDF input travels inside the same snapshot as both MIME alternatives.
-- Do not copy/reconstruct any of these fields in an agent. No new write gate.
create or replace function office.invoice_email_body(p jsonb) returns jsonb
language plpgsql stable security invoker set search_path='' as $body$
declare
  f constant text:='font-family:Helvetica,Arial,sans-serif;';
  v_issuer text:=p#>>'{issuer,name}'; v_phone text; v_email text; v_address text;
  v_total numeric:=coalesce((p->>'total')::numeric,0); v_balance numeric; v_label text; v_bg text; v_fg text;
  v_text_details text; v_text_items text; v_text_pays text; v_text_notes text;
  v_details text; v_items text; v_pays text; v_notes text; v_contact text; v_subject text; v_html text; v_text text;
begin
  v_balance:=coalesce((p->>'balance_due')::numeric,v_total);
  select min(l) filter (where regexp_replace(l,'[- ()]','','g') ~ '^\+?[0-9]{7,15}$'),
         min(l) filter (where l like '%@%')
    into v_phone,v_email from jsonb_array_elements_text(p#>'{issuer,lines}') l;
  select string_agg(l,', ' order by o) into v_address
    from jsonb_array_elements_text(p#>'{issuer,lines}') with ordinality t(l,o)
   where l is distinct from v_phone and l is distinct from v_email;
  if p ? 'voided' then v_label:='VOID'; v_bg:='#fee2e2'; v_fg:='#991b1b';
  elsif coalesce(v_total,0)<=0 then v_label:='NO CHARGE'; v_bg:='#f3f4f6'; v_fg:='#374151';
  elsif v_balance<=0 then v_label:='PAID'; v_bg:='#d1fae5'; v_fg:='#065f46';
  elsif v_balance<v_total then v_label:='PARTIALLY PAID'; v_bg:='#fef3c7'; v_fg:='#92400e';
  else v_label:='UNPAID'; v_bg:='#dbeafe'; v_fg:='#1e40af'; end if;
  v_subject:='Invoice '||(p->>'number')||' from '||v_issuer;
  select string_agg(format('<tr><td style="%spadding:10px 0;color:#4b5563;font-size:15px;border-bottom:1px solid #f3f4f6;white-space:nowrap;padding-right:12px;vertical-align:top">%s</td><td style="%spadding:10px 0;color:#111827;font-size:15px;border-bottom:1px solid #f3f4f6;text-align:right;%s">%s</td></tr>',
           f,k,f,w,v),'' order by o)
    into v_details
    from (values (1,'Invoice #',office.html(p->>'number'),'font-weight:bold'),
                 (2,'Billed To',office.html(p#>>'{billed_to,0}'),'font-weight:bold'),
                 (3,'Date Issued',office.html(p->>'date_issued'),''),
                 (4,'Due Date',office.html(p->>'due_date'),''),
                 (5,'Total',office.money(v_total),''),
                 (6,'Balance',office.money(v_balance),'font-weight:bold')) t(o,k,v,w);
  select coalesce(string_agg(format('<tr><td style="%spadding:8px 0;font-size:14px;color:#111827;border-bottom:1px solid #f3f4f6">%s%s</td><td style="%spadding:8px 0;font-size:14px;color:#374151;text-align:right;white-space:nowrap;border-bottom:1px solid #f3f4f6">%s × %s</td><td style="%spadding:8px 0 8px 12px;font-size:14px;color:#111827;text-align:right;border-bottom:1px solid #f3f4f6">%s</td></tr>',
           f,office.html(i->>'title'),
           case when nullif(i->>'description','') is not null
                then format('<div style="color:#6b7280;font-size:13px;margin-top:2px">%s</div>',office.html(i->>'description')) else '' end,
           f,to_char((i->>'qty')::numeric,'FM999990.00'),office.money((i->>'rate')::numeric),
           f,office.money(round((i->>'rate')::numeric*(i->>'qty')::numeric,2))),'' order by o),'')
    into v_items from jsonb_array_elements(coalesce(p->'items','[]')) with ordinality t(i,o);
  select coalesce(string_agg(format('<tr><td colspan="2" style="%spadding:6px 0;font-size:14px;color:#374151">%s</td><td style="%spadding:6px 0;font-size:14px;color:#374151;text-align:right">-%s</td></tr>',
           f,office.html('Payment '||(x->>'date')||coalesce(' (check #'||(x->>'check_number')||')','')),f,office.money((x->>'amount')::numeric)),'' order by o),'')
    into v_pays from jsonb_array_elements(coalesce(p->'payments','[]')) with ordinality t(x,o);
  select coalesce(string_agg(format('<p style="%smargin:0 0 4px;font-size:13px;color:#6b7280">%s</p>',f,office.html(n)),'' order by o),'')
    into v_notes from jsonb_array_elements_text(coalesce(p->'notes','[]')) with ordinality t(n,o);
  select coalesce(string_agg(format('<p style="%smargin:6px 0;font-size:15px;color:#2563eb">%s</p>',f,office.html(c)),'' order by o),'')
    into v_contact from unnest(array[v_phone,v_address]) with ordinality t(c,o) where c is not null;
  v_html:=format($h$<!doctype html><html><body style="margin:0;padding:0;background:#f3f4f6">
<span style="display:none;font-size:1px;line-height:1px;max-height:0;max-width:0;opacity:0;overflow:hidden">%1$s for %2$s</span>
<table role="presentation" width="100%%" cellpadding="0" cellspacing="0" style="background:#f3f4f6;padding:24px 0"><tr><td align="center">
<table role="presentation" width="600" cellpadding="0" cellspacing="0" style="width:100%%;max-width:600px;background:#ffffff;border:1px solid #e5e7eb;border-radius:8px;overflow:hidden">
<tr><td style="%3$sbackground:%4$s;color:%5$s;text-align:center;padding:12px;font-size:15px;letter-spacing:1px">%6$s</td></tr>
<tr><td style="padding:28px 24px 8px;text-align:center">
  <h1 style="%3$smargin:0;font-size:34px;color:#1f2937;font-weight:bold">%7$s</h1>
  <p style="%3$smargin:18px 0 0;font-size:22px;color:#1f2937">%8$s</p>
</td></tr>
<tr><td align="center" style="padding:20px 24px 8px">
  <table role="presentation" cellpadding="0" cellspacing="0" style="background:#eff6ff;border-radius:8px;width:100%%;max-width:320px">
  <tr><td style="%3$stext-align:center;padding:16px 12px 4px;font-size:14px;color:#1e40af;letter-spacing:1px">BALANCE DUE</td></tr>
  <tr><td style="%3$stext-align:center;padding:0 12px 16px;font-size:36px;font-weight:bold;color:#1e3a8a">%2$s</td></tr>
  </table>
  <p style="%3$smargin:14px 0 0;font-size:13px;color:#6b7280">The invoice is attached as a PDF.</p>
</td></tr>
<tr><td style="padding:20px 24px 4px">
  <table role="presentation" width="100%%" cellpadding="0" cellspacing="0" style="border:1px solid #e5e7eb;border-radius:8px;padding:6px 18px">%9$s</table>
</td></tr>
<tr><td style="padding:16px 24px 4px">
  <p style="%3$smargin:0 0 6px;font-size:15px;color:#2563eb;text-align:center">Invoice Details</p>
  <table role="presentation" width="100%%" cellpadding="0" cellspacing="0">%10$s%11$s
  <tr><td colspan="2" style="%3$spadding:10px 0 0;font-size:15px;color:#111827;font-weight:bold">Balance Due</td>
      <td style="%3$spadding:10px 0 0;font-size:15px;color:#111827;font-weight:bold;text-align:right">%2$s</td></tr>
  </table>
  <div style="margin-top:12px">%12$s</div>
</td></tr>
<tr><td style="padding:20px 24px 28px;text-align:center;border-top:1px solid #f3f4f6">
  <p style="%3$smargin:0 0 4px;font-size:17px;color:#111827">%8$s</p>
  %13$s
  <p style="%3$smargin:18px 0 0;font-size:14px;color:#374151">Please email <a href="mailto:%14$s" style="color:#2563eb">%14$s</a> if you have any questions.</p>
  <p style="%3$smargin:10px 0 0;font-size:14px;color:#374151">Thanks for your business!</p>
</td></tr>
</table></td></tr></table></body></html>$h$,
    office.html(v_subject),office.money(v_balance),f,v_bg,v_fg,v_label,office.html(p->>'title'),office.html(v_issuer),
    v_details,v_items,v_pays,v_notes,v_contact,office.html(v_email));
  select string_agg(concat_ws(E'\n',format('%s | %s × %s | %s',i->>'title',
           to_char((i->>'qty')::numeric,'FM999990.00'),office.money((i->>'rate')::numeric),
           office.money(round((i->>'rate')::numeric*(i->>'qty')::numeric,2))),
           nullif(i->>'description','')),E'\n' order by o)
    into v_text_items from jsonb_array_elements(coalesce(p->'items','[]')) with ordinality t(i,o);
  select string_agg(format('Payment %s%s | -%s',x->>'date',
           case when nullif(x->>'check_number','') is not null then ' (check #'||(x->>'check_number')||')' else '' end,
           office.money((x->>'amount')::numeric)),E'\n' order by o)
    into v_text_pays from jsonb_array_elements(coalesce(p->'payments','[]')) with ordinality t(x,o);
  select string_agg(n,E'\n' order by o)
    into v_text_notes from jsonb_array_elements_text(coalesce(p->'notes','[]')) with ordinality t(n,o);
  v_text_details:=concat_ws(E'\n','Invoice Details',v_text_items,v_text_pays,
    'Balance Due: '||office.money(v_balance),v_text_notes);
  v_text:=concat_ws(E'\n',v_subject,'',p->>'title',v_issuer,'','Status: '||v_label,'Balance Due: '||office.money(v_balance),'',
    'Invoice #: '||(p->>'number'),'Billed To: '||(p#>>'{billed_to,0}'),'Date Issued: '||(p->>'date_issued'),
    'Due Date: '||(p->>'due_date'),'Total: '||office.money(v_total),'Balance: '||office.money(v_balance),'',
    'The invoice is attached as a PDF.','',v_text_details,'',v_issuer,v_phone,v_address,'',
    'Please email '||coalesce(v_email,'')||' if you have any questions.','Thanks for your business!');
  return jsonb_build_object('subject',v_subject,'html',v_html,'text',v_text);
end;
$body$;

-- Everything an agent needs for the Gmail draft, and what still blocks it.
create or replace function office.invoice_email(p_invoice_id uuid) returns jsonb
language plpgsql stable security invoker set search_path='' as $body$
declare i office.invoice%rowtype; v_payload jsonb; v_body jsonb; r office.invoice_recipient%rowtype;
  v_problems text[]:='{}'; v_waiting integer; v_suggest jsonb; v_bundle jsonb;
begin
  select * into i from office.invoice where id=p_invoice_id;
  if not found then raise exception 'Unknown invoice' using errcode='22023'; end if;
  v_payload:=office.invoice_payload(i.id);
  v_body:=office.invoice_email_body(v_payload);
  select * into r from office.invoice_recipient_current where invoice_id=i.id;
  if office.invoice_is_voided(i.id) then v_problems:=array_append(v_problems,'VOIDED: send its replacement'); end if;
  if office.invoice_sent(i.id) then v_problems:=array_append(v_problems,'ALREADY_SENT: sending again would duplicate it'); end if;
  if not exists(select 1 from office.invoice_release x where x.invoice_id=i.id) then
    v_problems:=array_append(v_problems,'NOT_RELEASED: office.release_invoice (job DONE or owner override)');
  end if;
  select count(*) into v_waiting from office.invoice_line l where l.invoice_id=i.id and l.kind='CHARGE'
     and not exists(select 1 from office.charge_decision d where d.invoice_id=l.invoice_id and d.line_no=l.line_no);
  if v_waiting>0 then v_problems:=array_append(v_problems,(v_waiting||' CHARGE(S)_WAITING: office.decide_charge')); end if;
  if r.id is null then
    v_problems:=array_append(v_problems,'NO_RECIPIENTS: office.set_invoice_recipients (ask the owner or follow his rule)');
    select jsonb_build_object('to',to_jsonb(x.to_emails),'cc',to_jsonb(x.cc_emails),'rule_scope',x.rule_scope,
             'rule_key',x.rule_key,'from_invoice',o.number)
      into v_suggest
      from office.invoice o join office.invoice_recipient_current x on x.invoice_id=o.id
     where o.bill_to_entity_id=i.bill_to_entity_id and i.bill_to_entity_id is not null and o.id<>i.id
     order by x.recorded_at desc limit 1;
  end if;
  v_bundle:=jsonb_strip_nulls(jsonb_build_object(
    'invoice_id',i.id,'number',i.number,'ready',cardinality(v_problems)=0,'problems',to_jsonb(v_problems),
    'subject',v_body->>'subject','to',to_jsonb(r.to_emails),'cc',to_jsonb(r.cc_emails),
    'rule',case when r.rule_key is not null then r.rule_scope||'/'||r.rule_key||' v'||r.rule_version end,
    'suggested_recipients',v_suggest,
    'pdf_filename',i.number||'.pdf','pdf_payload','office.invoice_payload(invoice) -> tools/office/invoice_pdf.py',
    'html',v_body->>'html','text',v_body->>'text')) || jsonb_build_object('payload',v_payload);
  -- Hash the complete snapshot, including recipients, both bodies and PDF input.
  return v_bundle || jsonb_build_object('bundle_sha256',encode(sha256(convert_to(v_bundle::text,'UTF8')),'hex'));
end;
$body$;


-- Compact only these known keys; preserve other contract metadata.
update foundation.capability set contract=contract || '{"draft":"office.draft_invoice(job,case_key,place,billed_to[] or null,labor[{work_type,minutes,title,description}],event[,materials[{title,amount}],reference,notes[],due_days,charges[{code,description}],bill_to,flat[{title,description,amount}],work_date]). Bill_to Identity: office.suggest_bill_to(job). Confirmed minutes, 30-min total blocks, office.rate. No hours: FLAT/charges. One service call/job; office.decide_charge(invoice,line,APPROVED|REJECTED,owner event).","edit":"office.edit_invoice(invoice,ops[],event) unsent only. ops {op:update,line,title,description,amount(FLAT/MATERIALS),code(CHARGE)}, {op:remove,line}, {op:add,kind:CHARGE,code|FLAT/MATERIALS,title,amount}, {op:set_labor,labor[]}. Text: any admitted event; money/lines: owner_confirmation. New/changed charge redecide. Log invoice_line_change.","release":"office.release_invoice(invoice,event[,owner override reason]): charges decided, job DONE. PDF office.invoice_payload(invoice); payments/balance Finance.","correct":"Owner event: office.void_invoice(invoice,reason,event); office.reissue_invoice(invoice,changes{reason,bill_to|billed_to,reference,notes,due_on},event). Sent never edited; same case, new number if sent. Voided takes no payments.","send":"office.invoice_email(invoice): ready/problems,subject,to/cc,html,text,payload (PDF input),pdf_filename,bundle_sha256. Use verbatim bodies/same payload; read saved MIME, verify recipients, subject, bodies, attachment bytes, current hash. Missing PDF/mismatch: incomplete. Owner sends; then office.record_invoice_sent(invoice,sent_at,event[,pdf sha256,message_id]). office.set_invoice_recipients(invoice,to[],cc[],event[,rule_scope,rule_key])."}'::jsonb
 where area='office.invoices';
