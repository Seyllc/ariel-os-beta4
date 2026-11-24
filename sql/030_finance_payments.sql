-- Canonical clean-build migration 030 / Ariel OS Beta 4.
-- Gate FN1, Finance minimum (owner 2026-11-23/24, prompt 2026-11-24 030-032):
-- money received, applied to Office invoices.
--   * Domain rule: Office never takes a payment for granted. A payment exists
--     only when Finance records it with its evidence event (and, optionally,
--     the photo of the check as an Office document).
--   * finance.payment: what was received (ClearRiver pays by check, usually
--     one check per invoice). finance.payment_allocation: which part of a
--     payment goes to which invoice; partial payments and one check for two
--     invoices need no schema change.
--   * Allocations go only to released invoices (O-03). An allocation that
--     would leave a negative balance is refused unless the caller says so
--     with a reason (recorded as an overpayment).
--   * Append-only: a payment or an allocation captured by mistake is voided
--     (finance.payment_void), never deleted; every view ignores what is
--     voided and the history stays.
--   * Status is computed: finance.invoice_balance (DRAFT / UNPAID / PARTIAL /
--     PAID / OVERPAID, days outstanding and overdue) and
--     finance.receivables_aging (open balances by "Billed To" in 0-15,
--     16-30, 31-60 and 60+ day buckets, with the average days to pay).
--   * office.invoice_payload fills "payments" and adds "balance_due"; no
--     other field changes (the client's layout depends on it).
--   * Real payments need a pilot that covers finance. Pilot W6 covers work,
--     identity and office; widening it to finance needs the owner's recorded
--     authorization (foundation.widen_pilot). Until then Finance takes
--     synthetic events only.

create schema finance;
revoke all on schema finance from public,anon,authenticated,service_role;

-- A Finance write's evidence: an admitted event, and if real, a pilot that
-- covers Finance.
create function finance.require_event(p_event_id uuid) returns void
language plpgsql stable security invoker set search_path='' as $body$
declare v_payload jsonb;
begin
  select e.raw_payload into v_payload from foundation.event e where e.id=p_event_id;
  if v_payload is null or not foundation.event_admitted(v_payload)
     or (v_payload ? 'pilot' and not exists(select 1 from foundation.pilot p
           where p.pilot=v_payload->>'pilot' and p.closed_at is null and 'finance'=any(p.domains))) then
    raise exception 'Finance evidence must be an admitted event (synthetic, or a pilot that covers finance)'
      using errcode='22023';
  end if;
end;
$body$;

create function finance.today() returns date
language sql stable security invoker set search_path='' as $body$
select (clock_timestamp() at time zone 'America/Chicago')::date;
$body$;

create function finance.payer_key(p_label text) returns text
language sql immutable security invoker set search_path='' as $body$
select lower(regexp_replace(btrim(p_label),'\s+',' ','g'));
$body$;

create table finance.payment (
  id uuid primary key default gen_random_uuid(),
  payer_label text not null check (length(btrim(payer_label)) between 1 and 160),
  payer_entity_id uuid references identity.entity(id),
  method text not null default 'CHECK' check (method in ('CHECK','ACH','ZELLE','CASH','OTHER')),
  amount numeric(12,2) not null check (amount>0),
  received_on date not null,
  deposited_on date check (deposited_on is null or deposited_on>=received_on),
  check_number text check (check_number is null or btrim(check_number) ~ '^[A-Za-z0-9-]{1,30}$'),
  evidence_document_id uuid references office.document(id),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp()
);
create index payment_check on finance.payment(method,finance.payer_key(payer_label),check_number)
  where check_number is not null;

create table finance.payment_allocation (
  id uuid primary key default gen_random_uuid(),
  payment_id uuid not null references finance.payment(id),
  invoice_id uuid not null references office.invoice(id),
  amount numeric(12,2) not null check (amount>0),
  overpayment_reason text check (overpayment_reason is null or length(btrim(overpayment_reason)) between 1 and 300),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp()
);
create index payment_allocation_invoice on finance.payment_allocation(invoice_id);
create index payment_allocation_payment on finance.payment_allocation(payment_id);

create table finance.payment_void (
  target_kind text not null check (target_kind in ('PAYMENT','ALLOCATION')),
  target_id uuid not null,
  reason text not null check (length(btrim(reason)) between 1 and 300),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp(),
  primary key (target_kind,target_id)
);

do $ao$
declare t text;
begin
  foreach t in array array['payment','payment_allocation','payment_void'] loop
    execute format('create trigger %I before update or delete on finance.%I
                      for each row execute function foundation.deny_canonical_mutation()',t||'_immutable',t);
    execute format('create trigger %I before truncate on finance.%I
                      for each statement execute function foundation.deny_canonical_mutation()',t||'_no_truncate',t);
  end loop;
end;
$ao$;

-- What counts: payments and allocations that are not voided.
create view finance.payment_live as
select p.* from finance.payment p
 where not exists(select 1 from finance.payment_void v where v.target_kind='PAYMENT' and v.target_id=p.id);

create view finance.allocation_live as
select a.*,p.method,p.check_number,p.received_on,p.payer_label
  from finance.payment_allocation a
  join finance.payment_live p on p.id=a.payment_id
 where not exists(select 1 from finance.payment_void v where v.target_kind='ALLOCATION' and v.target_id=a.id);

create function finance.invoice_total(p_invoice_id uuid) returns numeric
language sql stable security invoker set search_path='' as $body$
select round(coalesce(sum(l.rate*l.quantity),0),2) from office.invoice_line_billed l where l.invoice_id=p_invoice_id;
$body$;

create function finance.invoice_paid(p_invoice_id uuid) returns numeric
language sql stable security invoker set search_path='' as $body$
select coalesce(sum(a.amount),0)::numeric(12,2) from finance.allocation_live a where a.invoice_id=p_invoice_id;
$body$;

-- A payment received. A check is the same check when method, payer and
-- number match: the same capture again is DUPLICATE; another amount for the
-- same check is a conflict (void the wrong one first).
create function finance.record_payment(
  p_payer_label text, p_amount numeric, p_received_on date, p_source_event_id uuid,
  p_method text default 'CHECK', p_check_number text default null, p_payer_entity_id uuid default null,
  p_deposited_on date default null, p_evidence_document_id uuid default null
) returns table(payment_id uuid, receipt_status text)
language plpgsql security invoker set search_path='' as $body$
declare v finance.payment%rowtype; v_check text:=nullif(btrim(p_check_number),'');
begin
  perform finance.require_event(p_source_event_id);
  if p_amount is null or p_amount<=0 or p_received_on is null or nullif(btrim(p_payer_label),'') is null then
    raise exception 'A payment needs a payer, an amount above 0 and the date it was received' using errcode='22023';
  end if;
  if p_payer_entity_id is not null and not exists(select 1 from identity.entity e
       where e.id=p_payer_entity_id and e.kind in ('person','organization')) then
    raise exception 'The payer must be a person or an organization from Identity' using errcode='22023';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('finance.payment|'||coalesce(p_method,'')||'|'
    ||finance.payer_key(p_payer_label)||'|'||coalesce(v_check,p_source_event_id::text),0));
  if v_check is not null then
    select * into v from finance.payment_live x
     where x.method=p_method and finance.payer_key(x.payer_label)=finance.payer_key(p_payer_label)
       and x.check_number=v_check;
  else
    select * into v from finance.payment_live x
     where x.source_event_id=p_source_event_id and x.method=p_method
       and finance.payer_key(x.payer_label)=finance.payer_key(p_payer_label);
  end if;
  if found then
    if v.amount<>p_amount or v.received_on<>p_received_on then
      raise exception 'That payment is already recorded with % on %; void it first to correct it',v.amount,v.received_on
        using errcode='23505';
    end if;
    return query select v.id,'DUPLICATE'::text;
    return;
  end if;
  insert into finance.payment(payer_label,payer_entity_id,method,amount,received_on,deposited_on,check_number,
                              evidence_document_id,source_event_id)
  values (btrim(p_payer_label),p_payer_entity_id,p_method,p_amount,p_received_on,p_deposited_on,v_check,
          p_evidence_document_id,p_source_event_id)
  returning id into v.id;
  return query select v.id,'RECORDED'::text;
end;
$body$;

-- Part of a payment applied to one released invoice.
create function finance.allocate(
  p_payment_id uuid, p_invoice_id uuid, p_amount numeric, p_source_event_id uuid,
  p_allow_overpayment boolean default false, p_reason text default null
) returns text
language plpgsql security invoker set search_path='' as $body$
declare v_pay finance.payment%rowtype; v_used numeric; v_balance numeric; v_existing numeric;
begin
  perform finance.require_event(p_source_event_id);
  if p_amount is null or p_amount<=0 then
    raise exception 'An allocation needs an amount above 0' using errcode='22023';
  end if;
  select * into v_pay from finance.payment_live where id=p_payment_id;
  if not found then raise exception 'Unknown or voided payment' using errcode='22023'; end if;
  perform 1 from finance.payment where id=p_payment_id for update;
  perform 1 from office.invoice where id=p_invoice_id for update;
  if not found then raise exception 'Unknown invoice' using errcode='22023'; end if;
  if not exists(select 1 from office.invoice_release r where r.invoice_id=p_invoice_id) then
    raise exception 'Only a released invoice can receive a payment (rule O-03)' using errcode='22023';
  end if;
  select a.amount into v_existing from finance.allocation_live a
   where a.payment_id=p_payment_id and a.invoice_id=p_invoice_id;
  if found then
    if v_existing=p_amount then return 'DUPLICATE'; end if;
    raise exception 'This payment already applies % to that invoice; void that allocation first',v_existing
      using errcode='23505';
  end if;
  select coalesce(sum(a.amount),0) into v_used from finance.allocation_live a where a.payment_id=p_payment_id;
  if v_used+p_amount>v_pay.amount then
    raise exception 'The payment is % and % is already applied; % does not fit',v_pay.amount,v_used,p_amount
      using errcode='22023';
  end if;
  v_balance:=finance.invoice_total(p_invoice_id)-finance.invoice_paid(p_invoice_id);
  if p_amount>v_balance then
    if not coalesce(p_allow_overpayment,false) or nullif(btrim(p_reason),'') is null then
      raise exception 'The invoice owes %; applying % would overpay it (allow it with a reason)',v_balance,p_amount
        using errcode='22023';
    end if;
  end if;
  insert into finance.payment_allocation(payment_id,invoice_id,amount,overpayment_reason,source_event_id)
  values (p_payment_id,p_invoice_id,p_amount,case when p_amount>v_balance then btrim(p_reason) end,p_source_event_id);
  return case when p_amount>v_balance then 'OVERPAID' else 'ALLOCATED' end;
end;
$body$;

-- The usual case: one check for one invoice, in one transaction. The payer
-- is the invoice's "Billed To".
create function finance.record_check_for_invoice(
  p_invoice_id uuid, p_amount numeric, p_check_number text, p_received_on date, p_source_event_id uuid,
  p_evidence_document_id uuid default null
) returns table(payment_id uuid, receipt_status text)
language plpgsql security invoker set search_path='' as $body$
declare i office.invoice%rowtype; v_pay uuid; v_status text; v_alloc text;
begin
  select * into i from office.invoice where id=p_invoice_id;
  if not found then raise exception 'Unknown invoice' using errcode='22023'; end if;
  if nullif(btrim(p_check_number),'') is null then
    raise exception 'A check needs its number' using errcode='22023';
  end if;
  select x.payment_id,x.receipt_status into v_pay,v_status
    from finance.record_payment(i.billed_to[1],p_amount,p_received_on,p_source_event_id,'CHECK',p_check_number,
                                i.bill_to_entity_id,null,p_evidence_document_id) x;
  v_alloc:=finance.allocate(v_pay,p_invoice_id,p_amount,p_source_event_id);
  return query select v_pay,case when v_status='DUPLICATE' and v_alloc='DUPLICATE' then 'DUPLICATE' else 'RECORDED' end;
end;
$body$;

-- A payment or an allocation captured by mistake. Voiding a payment voids
-- what it applied.
create function finance.void(p_target_kind text, p_target_id uuid, p_reason text, p_source_event_id uuid)
returns text
language plpgsql security invoker set search_path='' as $body$
declare v finance.payment_void%rowtype;
begin
  perform finance.require_event(p_source_event_id);
  if p_target_kind='PAYMENT' and not exists(select 1 from finance.payment where id=p_target_id)
     or p_target_kind='ALLOCATION' and not exists(select 1 from finance.payment_allocation where id=p_target_id)
     or p_target_kind is null or p_target_kind not in ('PAYMENT','ALLOCATION') then
    raise exception 'Nothing to void: unknown % %',p_target_kind,p_target_id using errcode='22023';
  end if;
  select * into v from finance.payment_void where target_kind=p_target_kind and target_id=p_target_id;
  if found then return 'DUPLICATE'; end if;
  insert into finance.payment_void(target_kind,target_id,reason,source_event_id)
  values (p_target_kind,p_target_id,p_reason,p_source_event_id);
  return 'VOIDED';
end;
$body$;

-- Computed state of each invoice. Days count to p_as_of (today in
-- America/Chicago by default), or to the last payment once it is paid.
create function finance.invoice_balance(p_invoice_id uuid default null, p_as_of date default null)
returns table(invoice_id uuid, number text, place text, bill_to text, issued_on date, due_on date,
              total numeric, paid numeric, balance numeric, status text,
              days_outstanding integer, days_overdue integer)
language sql stable security invoker set search_path='' as $body$
with b as (
  select i.id,i.number,i.place,i.billed_to[1] as bill_to,i.issued_on,i.due_on,
         finance.invoice_total(i.id) as total,finance.invoice_paid(i.id) as paid,
         exists(select 1 from office.invoice_release r where r.invoice_id=i.id) as released,
         (select max(a.received_on) from finance.allocation_live a where a.invoice_id=i.id) as last_paid,
         coalesce(p_as_of,finance.today()) as as_of
    from office.invoice i
   where p_invoice_id is null or i.id=p_invoice_id),
s as (
  select b.*,case when not b.released then 'DRAFT'
                  when b.paid=0 then 'UNPAID'
                  when b.paid<b.total then 'PARTIAL'
                  when b.paid=b.total then 'PAID'
                  else 'OVERPAID' end as status
    from b)
select s.id,s.number,s.place,s.bill_to,s.issued_on,s.due_on,s.total,s.paid,s.total-s.paid,s.status,
       case when s.status='DRAFT' then null
            else (case when s.status in ('PAID','OVERPAID') then s.last_paid else s.as_of end)-s.issued_on end,
       case when s.status='DRAFT' then null
            else greatest(0,(case when s.status in ('PAID','OVERPAID') then s.last_paid else s.as_of end)-s.due_on) end
  from s
 order by s.issued_on,s.number;
$body$;

-- Open balances by "Billed To", with how long that payer usually takes.
create function finance.receivables_aging(p_as_of date default null)
returns table(bill_to text, open_invoices integer, open_balance numeric,
              d0_15 numeric, d16_30 numeric, d31_60 numeric, d60_plus numeric,
              paid_invoices integer, avg_days_to_pay numeric)
language sql stable security invoker set search_path='' as $body$
with b as (select * from finance.invoice_balance(null,p_as_of) where status<>'DRAFT')
select b.bill_to,
       count(*) filter (where b.status in ('UNPAID','PARTIAL'))::integer,
       coalesce(sum(b.balance) filter (where b.status in ('UNPAID','PARTIAL')),0),
       coalesce(sum(b.balance) filter (where b.status in ('UNPAID','PARTIAL') and b.days_outstanding<=15),0),
       coalesce(sum(b.balance) filter (where b.status in ('UNPAID','PARTIAL') and b.days_outstanding between 16 and 30),0),
       coalesce(sum(b.balance) filter (where b.status in ('UNPAID','PARTIAL') and b.days_outstanding between 31 and 60),0),
       coalesce(sum(b.balance) filter (where b.status in ('UNPAID','PARTIAL') and b.days_outstanding>60),0),
       count(*) filter (where b.status in ('PAID','OVERPAID'))::integer,
       round(avg(b.days_outstanding) filter (where b.status in ('PAID','OVERPAID')),1)
  from b
 group by b.bill_to
 order by 3 desc,1;
$body$;

create function finance.count_payments() returns jsonb
language sql stable security invoker set search_path='' as $body$
select jsonb_build_object(
  'open_invoices',(select count(*) from finance.invoice_balance() where status in ('UNPAID','PARTIAL')),
  'open_balance',(select coalesce(sum(balance),0) from finance.invoice_balance() where status in ('UNPAID','PARTIAL')),
  'overdue_invoices',(select count(*) from finance.invoice_balance() where status in ('UNPAID','PARTIAL') and days_overdue>0),
  'payments',(select count(*) from finance.payment_live));
$body$;

-- The PDF JSON: payments from Finance and the balance due. Nothing else changes.
create or replace function office.invoice_payload(p_invoice_id uuid) returns jsonb
language plpgsql stable security invoker set search_path='' as $body$
declare i office.invoice%rowtype; s office.issuer%rowtype; v_total numeric; v_paid numeric;
begin
  select * into i from office.invoice where id=p_invoice_id;
  if not found then raise exception 'Unknown invoice' using errcode='22023'; end if;
  select * into s from office.issuer order by recorded_at desc limit 1;
  if not found then
    raise exception 'No issuer block yet; set it with office.set_issuer(name, lines, event)' using errcode='22023';
  end if;
  v_total:=(select sum(l.rate*l.quantity) from office.invoice_line_billed l where l.invoice_id=i.id);
  v_paid:=finance.invoice_paid(i.id);
  return jsonb_build_object(
    'title',upper(i.place),
    'issuer',jsonb_build_object('name',s.name,'lines',to_jsonb(s.lines)),
    'billed_to',to_jsonb(i.billed_to),
    'date_issued',trim(to_char(i.issued_on,'FMMonth DD, YYYY')),
    'due_date',trim(to_char(i.due_on,'FMMonth DD, YYYY')),
    'number',i.number,
    'reference',i.reference,
    'items',(select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('title',l.title,'description',l.description,
               'rate',l.rate,'qty',l.quantity)) order by l.line_no)
               from office.invoice_line_billed l where l.invoice_id=i.id),
    'payments',coalesce((select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                   'date',trim(to_char(a.received_on,'FMMonth DD, YYYY')),'method',a.method,
                   'check_number',a.check_number,'amount',a.amount)) order by a.received_on,a.recorded_at)
                 from finance.allocation_live a where a.invoice_id=i.id),'[]'::jsonb),
    'notes',to_jsonb(i.notes),
    'attachments','[]'::jsonb,
    'total',v_total,
    'balance_due',coalesce(v_total,0)-v_paid,
    'charges_waiting',(select count(*) from office.invoice_line l where l.invoice_id=i.id and l.kind='CHARGE'
                         and not exists(select 1 from office.charge_decision d where d.invoice_id=l.invoice_id and d.line_no=l.line_no)),
    'released',exists(select 1 from office.invoice_release r where r.invoice_id=i.id));
end;
$body$;

-- Registration: a domain and an area. The effects between invoices and
-- payments are declared with the office.invoices area (032).
insert into foundation.domain(domain,sort_order,purpose,open_when) values
('finance',50,'Money received: payments, what each invoice still owes, aging.',
 'A payment, a check, a deposit, or who still owes what.');
insert into foundation.capability(area,domain,sort_order,purpose,counter,list_fns,detail_fns,contract) values
('finance.payments','finance',80,'Payments applied to invoices; balances and aging by payer.',
 'finance.count_payments()',
 array['finance.invoice_balance(uuid,date)','finance.receivables_aging(date)']::regprocedure[],'{}',
 jsonb_build_object(
  'owner','Finance owns money received. Office never takes a payment for granted: an invoice is paid only by an allocation recorded here.',
  'write','Every write names its source event. Usual case, one check for one invoice: finance.record_check_for_invoice(invoice, amount, check_number, received_on, event[, evidence_document]). General: finance.record_payment(payer_label, amount, received_on, event[, method CHECK|ACH|ZELLE|CASH|OTHER, check_number, payer_entity, deposited_on, evidence_document]) then finance.allocate(payment, invoice, amount, event[, allow_overpayment, reason]). A mistake: finance.void(PAYMENT|ALLOCATION, id, reason, event).',
  'rules','The same check (method, payer, number) again is DUPLICATE. Only released invoices receive payments. The sum applied never exceeds the payment; overpaying an invoice needs allow_overpayment and a reason. Nothing is deleted; voided rows stop counting.',
  'read','finance.invoice_balance([invoice, as_of]): total, paid, balance, DRAFT|UNPAID|PARTIAL|PAID|OVERPAID, days outstanding/overdue. finance.receivables_aging([as_of]): open balance by Billed To in 0-15, 16-30, 31-60, 60+ days and average days to pay. office.invoice_payload shows payments and balance_due.',
  'data_policy','Synthetic only until the owner widens a pilot to finance (foundation.widen_pilot with his authorization).'));

revoke all on all tables in schema finance from public,anon,authenticated,service_role;
revoke all on all functions in schema finance from public,anon,authenticated,service_role;
revoke all on function office.invoice_payload(uuid) from public,anon,authenticated,service_role;
