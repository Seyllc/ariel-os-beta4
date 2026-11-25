-- Canonical clean-build migration 035 / Ariel OS Beta 4.
-- Gate O9: the price list has an owner-controlled write path, and the invoice
-- email is built in the database. Source: OFFICE_INVOICE_FEEDBACK_2026-11-24.md
-- problems 3 and 5; owner 2026-11-24 21:16 CST: prices are only now being
-- standardized ("un récord limpio de cuánto estoy cobrando"), so Invoicer's
-- names are not copied; Beta 4 is where the prices are set from now on.
--   * office.set_charge / office.set_rate: only the owner sets a price
--     (owner_confirmation event, kept as a foreign key). A price is a new row
--     from a date; nothing is overwritten. Direct inserts into office.charge
--     and office.rate are refused (on 2026-11-24 an agent inserted three
--     diagnostic prices by hand).
--   * Charge kind DIAGNOSTIC. Rows already recorded as OTHER stay as they are.
--   * office.price_note: a correction or remark on a price row that cannot be
--     edited (diagnostic_standard says "visual diagnostic included in service
--     call", which the owner replaced the same day with diagnostic_visual).
--   * office.price_list(on, code): what each price is on a date, with the one
--     before it, or the whole history of one code.
--   * office.invoice_email(invoice): subject, recipients, HTML and text of
--     the invoice email (the Invoicer client-page layout of
--     tools/office/invoice_email.py) plus what still blocks sending. An agent
--     with Supabase and Gmail can create the draft without the repository.
--   * office.record_invoice_sent(invoice, sent_at, event[, attachment sha256,
--     message id]): the sent invoice in one step (document, version,
--     PREPARED, SUBMITTED). After it the invoice is closed (O8).

-- 1. Prices.
alter table office.charge add column source_event_id uuid references foundation.event(id);
alter table office.rate add column source_event_id uuid references foundation.event(id);
alter table office.charge drop constraint charge_kind_check;
alter table office.charge add constraint charge_kind_check
  check (kind in ('SERVICE_CALL','TRIP','DISPOSAL','DIAGNOSTIC','OTHER'));

create function office.price_guard() returns trigger
language plpgsql set search_path='' as $body$
begin
  if current_setting('office.price_write',true) is distinct from 'on' then
    raise exception 'Prices are set only through office.set_charge / office.set_rate (owner decision)' using errcode='55000';
  end if;
  return new;
end;
$body$;
create trigger charge_insert_guard before insert on office.charge for each row execute function office.price_guard();
create trigger rate_insert_guard before insert on office.rate for each row execute function office.price_guard();

create table office.price_note (
  id uuid primary key default gen_random_uuid(),
  price_kind text not null check (price_kind in ('CHARGE','RATE')),
  code text not null,
  effective_from date not null,
  note text not null check (length(btrim(note)) between 1 and 300),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp()
);
create trigger price_note_immutable before update or delete on office.price_note
  for each row execute function foundation.deny_canonical_mutation();
create trigger price_note_no_truncate before truncate on office.price_note
  for each statement execute function foundation.deny_canonical_mutation();

create function office.set_charge(p_code text, p_kind text, p_label text, p_amount numeric, p_effective_from date,
                                  p_source_event_id uuid, p_note text default null) returns text
language plpgsql security invoker set search_path='' as $body$
declare c office.charge%rowtype;
begin
  perform office.require_owner(p_source_event_id,'sets a price');
  select * into c from office.charge where code=p_code and effective_from=p_effective_from;
  if found then
    if c.kind=p_kind and c.label=btrim(p_label) and c.amount=p_amount then return 'ALREADY_CURRENT'; end if;
    raise exception '% already has a price from %; set the change from another date',p_code,p_effective_from
      using errcode='23505';
  end if;
  perform set_config('office.price_write','on',true);
  insert into office.charge(code,kind,label,amount,effective_from,source,source_event_id)
  values (p_code,p_kind,btrim(p_label),p_amount,p_effective_from,
          left(coalesce(nullif(btrim(p_note),''),'Owner decision'),200),p_source_event_id);
  perform set_config('office.price_write','',true);
  return 'RECORDED';
end;
$body$;

create function office.set_rate(p_work_type text, p_label text, p_hourly_rate numeric, p_effective_from date,
                                p_source_event_id uuid, p_note text default null) returns text
language plpgsql security invoker set search_path='' as $body$
declare r office.rate%rowtype;
begin
  perform office.require_owner(p_source_event_id,'sets a price');
  select * into r from office.rate where work_type=p_work_type and effective_from=p_effective_from;
  if found then
    if r.label=btrim(p_label) and r.hourly_rate=p_hourly_rate then return 'ALREADY_CURRENT'; end if;
    raise exception '% already has a rate from %; set the change from another date',p_work_type,p_effective_from
      using errcode='23505';
  end if;
  perform set_config('office.price_write','on',true);
  insert into office.rate(work_type,label,hourly_rate,effective_from,source,source_event_id)
  values (p_work_type,btrim(p_label),p_hourly_rate,p_effective_from,
          left(coalesce(nullif(btrim(p_note),''),'Owner decision'),200),p_source_event_id);
  perform set_config('office.price_write','',true);
  return 'RECORDED';
end;
$body$;

create function office.note_price(p_price_kind text, p_code text, p_effective_from date, p_note text,
                                  p_source_event_id uuid) returns uuid
language plpgsql security invoker set search_path='' as $body$
declare v uuid;
begin
  perform office.require_event(p_source_event_id);
  if p_price_kind='CHARGE' and not exists(select 1 from office.charge where code=p_code and effective_from=p_effective_from)
     or p_price_kind='RATE' and not exists(select 1 from office.rate where work_type=p_code and effective_from=p_effective_from)
     or p_price_kind is null or p_price_kind not in ('CHARGE','RATE') then
    raise exception 'No % price % from %',p_price_kind,p_code,p_effective_from using errcode='22023';
  end if;
  select id into v from office.price_note
   where price_kind=p_price_kind and code=p_code and effective_from=p_effective_from and note=btrim(p_note);
  if found then return v; end if;
  insert into office.price_note(price_kind,code,effective_from,note,source_event_id)
  values (p_price_kind,p_code,p_effective_from,btrim(p_note),p_source_event_id) returning id into v;
  return v;
end;
$body$;

-- Prices on a date (each code's current row and the one before), or every
-- version of one code.
create function office.price_list(p_on date default null, p_code text default null)
returns table(price_kind text, code text, kind text, label text, amount numeric, unit text, effective_from date,
              current boolean, previous_amount numeric, previous_from date, source text, notes text[])
language sql stable security invoker set search_path='' as $body$
with d as (select coalesce(p_on,(clock_timestamp() at time zone 'America/Chicago')::date) as on_date),
p as (
  select 'CHARGE'::text as price_kind,c.code,c.kind,c.label,c.amount,'each'::text as unit,c.effective_from,
         c.source,c.source_event_id from office.charge c
  union all
  select 'RATE',r.work_type,'HOURLY',r.label,r.hourly_rate,'hour',r.effective_from,r.source,r.source_event_id from office.rate r),
v as (
  select p.*,
         p.effective_from=(select max(q.effective_from) from p q, d
                            where q.price_kind=p.price_kind and q.code=p.code and q.effective_from<=d.on_date) as current,
         lag(p.amount) over w as previous_amount,lag(p.effective_from) over w as previous_from
    from p window w as (partition by p.price_kind,p.code order by p.effective_from))
select v.price_kind,v.code,v.kind,v.label,v.amount,v.unit,v.effective_from,v.current,v.previous_amount,v.previous_from,
       v.source||case when v.source_event_id is not null then ' (event '||v.source_event_id||')' else '' end,
       (select array_agg(n.note order by n.recorded_at) from office.price_note n
         where n.price_kind=v.price_kind and n.code=v.code and n.effective_from=v.effective_from)
  from v
 where (p_code is null and v.current) or v.code=p_code
 order by v.price_kind desc,v.kind,v.code,v.effective_from;
$body$;

create function office.count_prices() returns jsonb
language sql stable security invoker set search_path='' as $body$
select jsonb_build_object(
  'rates',(select count(*) from office.price_list() where price_kind='RATE'),
  'charges',(select count(*) from office.price_list() where price_kind='CHARGE'),
  'set_last_30d',(select count(*) from (select recorded_at from office.charge union all select recorded_at from office.rate) x
                   where x.recorded_at>clock_timestamp()-interval '30 days'));
$body$;

-- 2. The invoice email.
create function office.html(p text) returns text
language sql immutable security invoker set search_path='' as $body$
select replace(replace(replace(replace(replace(coalesce(p,''),'&','&amp;'),'<','&lt;'),'>','&gt;'),'"','&quot;'),'''','&#39;');
$body$;

create function office.money(p numeric) returns text
language sql immutable security invoker set search_path='' as $body$
select case when coalesce(p,0)<0 then '-$'||to_char(-p,'FM999,999,990.00') else '$'||to_char(coalesce(p,0),'FM999,999,990.00') end;
$body$;

-- HTML and text of the email from office.invoice_payload (same layout as
-- tools/office/invoice_email.py). No "Pay Now": Beta 4 takes no cards.
create function office.invoice_email_body(p jsonb) returns jsonb
language plpgsql stable security invoker set search_path='' as $body$
declare
  f constant text:='font-family:Helvetica,Arial,sans-serif;';
  v_issuer text:=p#>>'{issuer,name}'; v_phone text; v_email text; v_address text;
  v_total numeric:=coalesce((p->>'total')::numeric,0); v_balance numeric; v_label text; v_bg text; v_fg text;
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
  v_text:=concat_ws(E'\n',v_subject,'',p->>'title',v_issuer,'','Status: '||v_label,'Balance Due: '||office.money(v_balance),'',
    'Invoice #: '||(p->>'number'),'Billed To: '||(p#>>'{billed_to,0}'),'Date Issued: '||(p->>'date_issued'),
    'Due Date: '||(p->>'due_date'),'Total: '||office.money(v_total),'Balance: '||office.money(v_balance),'',
    'The invoice is attached as a PDF.','',v_issuer,v_phone,v_address,'',
    'Please email '||coalesce(v_email,'')||' if you have any questions.','Thanks for your business!');
  return jsonb_build_object('subject',v_subject,'html',v_html,'text',v_text);
end;
$body$;

-- Everything an agent needs for the Gmail draft, and what still blocks it.
create function office.invoice_email(p_invoice_id uuid) returns jsonb
language plpgsql stable security invoker set search_path='' as $body$
declare i office.invoice%rowtype; v_payload jsonb; v_body jsonb; r office.invoice_recipient%rowtype;
  v_problems text[]:='{}'; v_waiting integer; v_suggest jsonb;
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
  return jsonb_strip_nulls(jsonb_build_object(
    'invoice_id',i.id,'number',i.number,'ready',cardinality(v_problems)=0,'problems',to_jsonb(v_problems),
    'subject',v_body->>'subject','to',to_jsonb(r.to_emails),'cc',to_jsonb(r.cc_emails),
    'rule',case when r.rule_key is not null then r.rule_scope||'/'||r.rule_key||' v'||r.rule_version end,
    'suggested_recipients',v_suggest,
    'pdf_filename',i.number||'.pdf','pdf_payload','office.invoice_payload(invoice) -> tools/office/invoice_pdf.py',
    'html',v_body->>'html','text',v_body->>'text'));
end;
$body$;

-- The owner sent it (from Gmail or by hand): one step records it and closes the invoice.
create function office.record_invoice_sent(p_invoice_id uuid, p_sent_at timestamptz, p_source_event_id uuid,
                                           p_attachment_sha256 text default null, p_message_id text default null)
returns text
language plpgsql security invoker set search_path='' as $body$
declare i office.invoice%rowtype; v_doc uuid; v_ver integer; v_sha text; v_file text; v_mime text;
begin
  perform office.require_event(p_source_event_id);
  select * into i from office.invoice where id=p_invoice_id for update;
  if not found then raise exception 'Unknown invoice' using errcode='22023'; end if;
  if office.invoice_is_voided(i.id) then raise exception 'This invoice is voided' using errcode='22023'; end if;
  if office.invoice_sent(i.id) then return 'DUPLICATE'; end if;
  if p_sent_at is null or p_sent_at>clock_timestamp()+interval '5 minutes' then
    raise exception 'Say when it was sent (not in the future)' using errcode='22023';
  end if;
  if p_attachment_sha256 is not null then
    if p_attachment_sha256 !~ '^[0-9a-f]{64}$' then
      raise exception 'The attachment hash is a sha256 in lowercase hex' using errcode='22023';
    end if;
    v_sha:=p_attachment_sha256; v_file:=i.number||'.pdf'; v_mime:='application/pdf';
  else
    v_sha:=encode(sha256(convert_to(office.invoice_email(i.id)->>'html','UTF8')),'hex');
    v_file:=i.number||' (email).html'; v_mime:='text/html';
  end if;
  v_doc:=office.add_document('invoice-'||i.id,'INVOICE',i.number,p_source_event_id);
  perform office.link_document(i.case_id,v_doc,'invoice sent',p_source_event_id);
  v_ver:=office.add_version(v_doc,v_sha,v_file,v_mime,'APPROVED',p_source_event_id);
  perform office.record_milestone(i.case_id,'PREPARED',p_sent_at,p_source_event_id,v_doc,v_ver,null,
    'Invoice and email generated by Beta 4');
  perform office.record_milestone(i.case_id,'SUBMITTED',p_sent_at,p_source_event_id,v_doc,v_ver,null,
    left('Sent'||coalesce(' (message '||p_message_id||')',''),300));
  return 'SENT';
end;
$body$;

-- 3. Registration: a price area; the invoice contract says how sending goes.
insert into foundation.capability(area,domain,sort_order,purpose,counter,list_fns,detail_fns,contract) values
('office.prices','office',73,'Price list: hourly rates and fixed charges, with their history.',
 'office.count_prices()',array['office.price_list(date,text)']::regprocedure[],'{}',
 jsonb_build_object(
  'read','office.price_list([on date, code]): each price in force on a date (default today) with the one before it; with a code, every version of it. Rates are per hour (office.rate), charges per job (office.charge).',
  'write','Only the owner sets prices (owner_confirmation event): office.set_charge(code, SERVICE_CALL|TRIP|DISPOSAL|DIAGNOSTIC|OTHER, label, amount, effective_from, event[, note]) and office.set_rate(work_type, label, hourly_rate, effective_from, event[, note]). A change is a new row from a date; nothing is overwritten; direct inserts are refused. A remark on a row: office.note_price(CHARGE|RATE, code, effective_from, note, event).',
  'rules','Invoice lines keep the price they were drafted with; a new price applies to drafts from its date. Ask the owner when a price is missing; never guess one.'));
update foundation.capability
   set contract=jsonb_set(contract,'{send}',to_jsonb(
  'office.invoice_email(invoice) gives subject, to/cc, html, text and problems. None left: Gmail draft (htmlBody; PDF from tools/office/invoice_pdf.py if it can run). Once the owner sends it: office.record_invoice_sent(invoice, sent_at, event[, pdf sha256, message_id]). Recipients: office.set_invoice_recipients.'::text))
 where area='office.invoices';

revoke all on office.price_note from public,anon,authenticated,service_role;
revoke all on all functions in schema office from public,anon,authenticated,service_role;
