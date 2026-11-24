-- Canonical clean-build migration 032 / Ariel OS Beta 4.
-- Gate O7, invoice corrections from the first real pilot invoice
-- (INV-00101-606B Bracewood, 2026-11-23; prompt 2026-11-24 030-032).
--   1. Void and reissue. office.void_invoice keeps the original, marked
--      VOIDED with its reason; office.reissue_invoice makes the replacement
--      in the same case. The replacement keeps the number when the original
--      was never sent (no SUBMITTED milestone in its case); once sent, the
--      replacement takes a new number. The rule is now one *current*
--      invoice per job. Both are owner decisions (owner_confirmation
--      event): an invoice is money.
--   2. FLAT lines: a fixed amount, no minutes and no hourly rate. A job with
--      no confirmed hours can be billed with FLAT lines (plus materials and
--      charges); LABOR still needs the confirmed minutes.
--   3. New relation types in Identity: identity.propose_predicate. With the
--      owner's own words (owner_confirmation event) it is created directly;
--      inferred, it waits OPEN for identity.decide_predicate. A type can
--      take more than one subject kind (person|organization).
--   4. Who receives each invoice (to, cc), with the owner rule it follows.
--      Only recorded: the real sending still goes through Invoicer.
--   5. Office gets an office.invoices area; office.cases keeps the paper
--      process (its R2 contract was close to the 2,500-character budget).
-- The PDF quantity now prints with two decimals, like Invoicer (6.50).

-- 1. Void and reissue.
alter table office.invoice drop constraint invoice_case_id_key,
  drop constraint invoice_job_id_key, drop constraint invoice_number_key;
alter table office.invoice add column replaces_invoice_id uuid references office.invoice(id);
create unique index invoice_replaced_once on office.invoice(replaces_invoice_id) where replaces_invoice_id is not null;
create unique index invoice_one_original_per_job on office.invoice(job_id) where replaces_invoice_id is null;
create unique index invoice_one_original_per_case on office.invoice(case_id) where replaces_invoice_id is null;
create unique index invoice_number_original on office.invoice(number) where replaces_invoice_id is null;

create table office.invoice_void (
  invoice_id uuid primary key references office.invoice(id),
  reason text not null check (length(btrim(reason)) between 1 and 300),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp()
);
create trigger invoice_void_immutable before update or delete on office.invoice_void
  for each row execute function foundation.deny_canonical_mutation();
create trigger invoice_void_no_truncate before truncate on office.invoice_void
  for each statement execute function foundation.deny_canonical_mutation();

create function office.invoice_is_voided(p_invoice_id uuid) returns boolean
language sql stable security invoker set search_path='' as $body$
select exists(select 1 from office.invoice_void v where v.invoice_id=p_invoice_id);
$body$;

-- 4. Who receives it. Latest row wins.
create table office.invoice_recipient (
  id uuid primary key default gen_random_uuid(),
  invoice_id uuid not null references office.invoice(id),
  to_emails text[] not null check (cardinality(to_emails) between 1 and 5),
  cc_emails text[] not null default '{}' check (cardinality(cc_emails)<=8),
  rule_scope text,
  rule_key text,
  rule_version integer,
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp(),
  check ((rule_key is null)=(rule_version is null) and (rule_key is null)=(rule_scope is null))
);
create trigger invoice_recipient_immutable before update or delete on office.invoice_recipient
  for each row execute function foundation.deny_canonical_mutation();
create trigger invoice_recipient_no_truncate before truncate on office.invoice_recipient
  for each statement execute function foundation.deny_canonical_mutation();

create view office.invoice_recipient_current as
select distinct on (r.invoice_id) r.* from office.invoice_recipient r order by r.invoice_id,r.recorded_at desc,r.id desc;

-- 2. FLAT lines.
alter table office.invoice_line drop constraint invoice_line_kind_check;
alter table office.invoice_line add constraint invoice_line_kind_check
  check (kind in ('LABOR','MATERIALS','CHARGE','FLAT'));

create or replace view office.invoice_status as
select i.id as invoice_id,i.number,i.place,i.issued_on,i.work_date,
       (select sum(l.rate*l.quantity) from office.invoice_line_billed l where l.invoice_id=i.id) as total,
       j.internal_state as job_state,j.internal_reason as job_reason,
       r.mode as release_mode,
       (select m.kind from office.milestone m where m.case_id=i.case_id order by m.occurred_at desc,m.recorded_at desc limit 1) as last_milestone,
       case when exists(select 1 from office.invoice_void v where v.invoice_id=i.id) then 'VOIDED'
            when r.invoice_id is not null then 'RELEASED'
            when j.internal_state='DONE' then 'READY'
            else 'HELD' end as status
  from office.invoice i
  join work.job_current j on j.job_id=i.job_id
  left join office.invoice_release r on r.invoice_id=i.id;

drop function office.draft_invoice(uuid,text,text,text[],jsonb,uuid,jsonb,text,text[],integer,jsonb,uuid);

-- As in 028, plus p_flat [{"title","description","amount"}] and p_work_date
-- (used only when the job has no visit with hours). Labor may be empty when
-- FLAT lines carry the price; labor given must split the confirmed minutes.
create function office.draft_invoice(
  p_job_id uuid, p_case_key text, p_place text, p_billed_to text[], p_labor jsonb,
  p_source_event_id uuid, p_materials jsonb default '[]'::jsonb, p_reference text default null,
  p_notes text[] default array['Prices reflect labor, experience, tools, and warranty on workmanship.'],
  p_due_days integer default 15, p_charges jsonb default '[]'::jsonb, p_bill_to uuid default null,
  p_flat jsonb default '[]'::jsonb, p_work_date date default null
) returns uuid
language plpgsql security invoker set search_path='' as $body$
declare
  h record; j record; v_work date; v_case uuid; v_inv uuid; v_no integer; v_line integer:=0; l jsonb; v_sum integer;
  v_hours numeric[]; v_i integer:=0; c office.charge%rowtype; v_billed text[]; v_labor jsonb; v_flat jsonb;
  v_issued date:=(clock_timestamp() at time zone 'America/Chicago')::date;
begin
  perform office.require_event(p_source_event_id);
  select * into j from work.job_current where job_id=p_job_id;
  if not found then raise exception 'Unknown job' using errcode='22023'; end if;
  if exists(select 1 from office.invoice i where i.job_id=p_job_id and not office.invoice_is_voided(i.id)) then
    raise exception 'This job already has an invoice' using errcode='23505';
  end if;
  if exists(select 1 from office.invoice where job_id=p_job_id) then
    raise exception 'This job''s invoice was voided: correct it with office.reissue_invoice' using errcode='23505';
  end if;
  v_billed:=case when p_bill_to is not null then office.billed_to_block(p_bill_to) else p_billed_to end;
  if v_billed is null or cardinality(v_billed)=0 then
    raise exception 'Say who is billed: p_bill_to (Identity) or p_billed_to lines' using errcode='22023';
  end if;
  v_labor:=coalesce(p_labor,'[]'::jsonb); v_flat:=coalesce(p_flat,'[]'::jsonb);
  if jsonb_typeof(v_labor)<>'array' or jsonb_typeof(v_flat)<>'array'
     or jsonb_typeof(coalesce(p_materials,'[]'::jsonb))<>'array'
     or jsonb_typeof(coalesce(p_charges,'[]'::jsonb))<>'array' then
    raise exception 'Labor, flat, materials and charges must be lists' using errcode='22023';
  end if;
  if jsonb_array_length(v_labor)=0 and jsonb_array_length(v_flat)=0 then
    raise exception 'Labor lines (splitting the confirmed minutes) or FLAT lines are required' using errcode='22023';
  end if;
  if exists(select 1 from jsonb_array_elements(v_flat) x
             where nullif(btrim(x->>'title'),'') is null or coalesce((x->>'amount')::numeric,0)<=0) then
    raise exception 'Each FLAT line needs a title and an amount above 0' using errcode='22023';
  end if;
  if jsonb_array_length(v_labor)>0 then
    select * into h from work.job_hours(p_job_id);
    if h.job_id is null then
      raise exception 'This job has no visits with hours: bill it with FLAT lines, or record its hours' using errcode='22023';
    end if;
    if h.pending_marks>0 or h.incomplete_visits>0 then
      raise exception 'Hours are not confirmed yet: % mark(s) wait for the owner, % visit(s) incomplete',
        h.pending_marks,h.incomplete_visits using errcode='22023';
    end if;
    select sum((x->>'minutes')::integer) into v_sum from jsonb_array_elements(v_labor) x;
    if v_sum is distinct from h.counted_minutes then
      raise exception 'Labor lines split % minute(s), the job has % confirmed',v_sum,h.counted_minutes
        using errcode='22023';
    end if;
    v_hours:=office.billed_hours((select array_agg((x->>'minutes')::integer order by o)
                                    from jsonb_array_elements(v_labor) with ordinality t(x,o)));
    if 0=any(v_hours) then
      raise exception 'A labor line gets no 30-minute block after rounding the total; merge it into another line'
        using errcode='22023';
    end if;
  end if;
  if (select count(*) from jsonb_array_elements(coalesce(p_charges,'[]'::jsonb)) x
       where exists(select 1 from office.charge k where k.code=x->>'code' and k.kind='SERVICE_CALL'))>1 then
    raise exception 'One service call per job (normal, emergency or out of town, not two)' using errcode='22023';
  end if;
  select (max(arrival) at time zone 'America/Chicago')::date into v_work
    from work.visit_hours where job_id=p_job_id and hours_status='COMPLETE';
  v_work:=coalesce(v_work,p_work_date,v_issued);
  v_case:=office.open_case(p_case_key,'INVOICE','Invoice: '||p_place,p_source_event_id,
    'Invoice for job '||j.system||' '||j.ref,j.organization);
  update office.invoice_series set next_no=next_no+1 where prefix='INV-' returning next_no-1 into v_no;
  insert into office.invoice(case_id,job_id,number,place,billed_to,reference,issued_on,due_on,notes,work_date,
                             source_event_id,bill_to_entity_id)
  values (v_case,p_job_id,'INV-'||lpad(v_no::text,5,'0')||'-'||p_place,p_place,v_billed,p_reference,
          v_issued,v_issued+p_due_days,p_notes,v_work,p_source_event_id,p_bill_to)
  returning id into v_inv;
  for l in select * from jsonb_array_elements(coalesce(p_charges,'[]'::jsonb)) loop
    v_line:=v_line+1;
    c:=office.charge_on(l->>'code',v_work);
    insert into office.invoice_line(invoice_id,line_no,kind,charge_code,title,description,rate,quantity)
    values (v_inv,v_line,'CHARGE',c.code,c.label,l->>'description',c.amount,1);
  end loop;
  for l in select * from jsonb_array_elements(v_flat) loop
    v_line:=v_line+1;
    insert into office.invoice_line(invoice_id,line_no,kind,title,description,rate,quantity)
    values (v_inv,v_line,'FLAT',btrim(l->>'title'),l->>'description',(l->>'amount')::numeric,1);
  end loop;
  for l in select * from jsonb_array_elements(v_labor) loop
    v_line:=v_line+1; v_i:=v_i+1;
    insert into office.invoice_line(invoice_id,line_no,kind,work_type,title,description,minutes,rate,quantity)
    values (v_inv,v_line,'LABOR',l->>'work_type',l->>'title',l->>'description',(l->>'minutes')::integer,
            office.rate_on(l->>'work_type',v_work),v_hours[v_i]);
  end loop;
  for l in select * from jsonb_array_elements(coalesce(p_materials,'[]'::jsonb)) loop
    v_line:=v_line+1;
    insert into office.invoice_line(invoice_id,line_no,kind,title,description,rate,quantity,receipt_document_id)
    values (v_inv,v_line,'MATERIALS',l->>'title',l->>'description',(l->>'amount')::numeric,1,
            (l->>'receipt_document_id')::uuid);
  end loop;
  return v_inv;
end;
$body$;

-- A voided invoice is not released, charged or sent.
create or replace function office.release_invoice(p_invoice_id uuid, p_source_event_id uuid, p_owner_override_reason text default null)
returns text
language plpgsql security invoker set search_path='' as $body$
declare v_state text; v_mode text; v_open integer;
begin
  perform office.require_event(p_source_event_id);
  select j.internal_state into v_state from office.invoice i join work.job_current j on j.job_id=i.job_id
   where i.id=p_invoice_id;
  if v_state is null then raise exception 'Unknown invoice' using errcode='22023'; end if;
  if exists(select 1 from office.invoice_release where invoice_id=p_invoice_id) then return 'DUPLICATE'; end if;
  if office.invoice_is_voided(p_invoice_id) then
    raise exception 'This invoice is voided' using errcode='22023';
  end if;
  select count(*) into v_open from office.invoice_line l
   where l.invoice_id=p_invoice_id and l.kind='CHARGE'
     and not exists(select 1 from office.charge_decision d where d.invoice_id=l.invoice_id and d.line_no=l.line_no);
  if v_open>0 then
    raise exception '% proposed charge(s) wait for the owner''s answer',v_open using errcode='22023';
  end if;
  if v_state='DONE' then
    v_mode:='JOB_DONE';
  elsif p_owner_override_reason is not null then
    if not exists(select 1 from foundation.event e where e.id=p_source_event_id and e.source_kind='owner_confirmation') then
      raise exception 'Only the owner can release an invoice for a job that is not DONE (owner_confirmation event)'
        using errcode='22023';
    end if;
    v_mode:='OWNER_OVERRIDE';
  else
    raise exception 'The job is %, not DONE: the invoice stays a draft (rule O-03)',v_state using errcode='22023';
  end if;
  insert into office.invoice_release(invoice_id,mode,reason,source_event_id)
  values (p_invoice_id,v_mode,case when v_mode='OWNER_OVERRIDE' then p_owner_override_reason end,p_source_event_id);
  return v_mode;
end;
$body$;

create or replace function office.decide_charge(p_invoice_id uuid, p_line_no integer, p_decision text, p_source_event_id uuid)
returns text
language plpgsql security invoker set search_path='' as $body$
begin
  perform office.require_event(p_source_event_id);
  if not exists(select 1 from foundation.event e where e.id=p_source_event_id and e.source_kind='owner_confirmation') then
    raise exception 'Only the owner decides a charge (owner_confirmation event)' using errcode='22023';
  end if;
  if not exists(select 1 from office.invoice_line where invoice_id=p_invoice_id and line_no=p_line_no and kind='CHARGE') then
    raise exception 'No proposed charge at that line' using errcode='22023';
  end if;
  if office.invoice_is_voided(p_invoice_id) then
    raise exception 'This invoice is voided' using errcode='22023';
  end if;
  if exists(select 1 from office.invoice_release where invoice_id=p_invoice_id) then
    raise exception 'The invoice is already released' using errcode='22023';
  end if;
  insert into office.charge_decision(invoice_id,line_no,decision,source_event_id)
  values (p_invoice_id,p_line_no,p_decision,p_source_event_id) on conflict (invoice_id,line_no) do nothing;
  return case when found then p_decision else 'DUPLICATE' end;
end;
$body$;

-- Submitting an invoice case needs its current invoice released.
create or replace function office.record_milestone(
  p_case_id uuid, p_kind text, p_occurred_at timestamptz, p_source_event_id uuid,
  p_document_id uuid default null, p_version_no integer default null,
  p_outcome text default null, p_note text default null
) returns uuid
language plpgsql security invoker set search_path='' as $body$
declare v_ver uuid; v_id uuid;
begin
  perform office.require_event(p_source_event_id);
  if p_document_id is not null then
    select v.id into v_ver from office.document_version v
      join office.case_document cd on cd.document_id=v.document_id and cd.case_id=p_case_id
     where v.document_id=p_document_id and v.version_no=p_version_no;
    if v_ver is null then
      raise exception 'That version does not exist or its document is not in this case' using errcode='22023';
    end if;
  end if;
  if p_kind in ('PREPARED','SUBMITTED') and v_ver is null then
    raise exception '% needs the document version it refers to',p_kind using errcode='22023';
  end if;
  if p_kind='SUBMITTED' and not exists(select 1 from office.milestone m
       where m.case_id=p_case_id and m.kind='PREPARED' and m.document_version_id=v_ver) then
    raise exception 'Only a prepared version can be submitted' using errcode='22023';
  end if;
  if p_kind='SUBMITTED' and exists(select 1 from office.invoice i where i.case_id=p_case_id)
     and not exists(select 1 from office.invoice i join office.invoice_release r on r.invoice_id=i.id
                     where i.case_id=p_case_id and not office.invoice_is_voided(i.id)) then
    raise exception 'This invoice is not released (or it is voided): its job must be DONE or the owner must override (rule O-03)'
      using errcode='22023';
  end if;
  if p_kind='RESOLVED' and not exists(select 1 from office.milestone m
       where m.case_id=p_case_id and m.kind='SUBMITTED' and m.occurred_at<=p_occurred_at) then
    raise exception 'A case is resolved only after something was submitted' using errcode='22023';
  end if;
  insert into office.milestone(case_id,kind,document_version_id,outcome,note,occurred_at,source_event_id)
  values (p_case_id,p_kind,v_ver,p_outcome,p_note,p_occurred_at,p_source_event_id)
  returning id into v_id;
  return v_id;
end;
$body$;

create function office.void_invoice(p_invoice_id uuid, p_reason text, p_source_event_id uuid) returns text
language plpgsql security invoker set search_path='' as $body$
begin
  perform office.require_owner(p_source_event_id,'voids an invoice');
  perform 1 from office.invoice where id=p_invoice_id for update;
  if not found then raise exception 'Unknown invoice' using errcode='22023'; end if;
  if office.invoice_is_voided(p_invoice_id) then return 'DUPLICATE'; end if;
  if finance.invoice_paid(p_invoice_id)<>0 then
    raise exception 'This invoice has payments applied; void or move those allocations first' using errcode='22023';
  end if;
  insert into office.invoice_void(invoice_id,reason,source_event_id) values (p_invoice_id,btrim(p_reason),p_source_event_id);
  return 'VOIDED';
end;
$body$;

-- The replacement of a voided invoice, in the same case. p_changes keys:
-- reason (to void it now, if it is not voided yet), bill_to (Identity
-- uuid) or billed_to (lines), reference, notes, due_on. Lines, charge
-- decisions, release and recipients are carried over.
create function office.reissue_invoice(p_invoice_id uuid, p_changes jsonb, p_source_event_id uuid) returns uuid
language plpgsql security invoker set search_path='' as $body$
declare i office.invoice%rowtype; v_new uuid; v_sent boolean; v_number text; v_issued date; v_due date; v_no integer;
  v_billed text[]; v_entity uuid; v_bad text;
begin
  perform office.require_owner(p_source_event_id,'reissues an invoice');
  if jsonb_typeof(coalesce(p_changes,'{}'::jsonb))<>'object' then
    raise exception 'Changes must be an object' using errcode='22023';
  end if;
  select k into v_bad from jsonb_object_keys(coalesce(p_changes,'{}'::jsonb)) k
   where k not in ('reason','bill_to','billed_to','reference','notes','due_on') limit 1;
  if v_bad is not null then
    raise exception 'Unknown change %: use reason, bill_to, billed_to, reference, notes, due_on',v_bad using errcode='22023';
  end if;
  select * into i from office.invoice where id=p_invoice_id for update;
  if not found then raise exception 'Unknown invoice' using errcode='22023'; end if;
  select id into v_new from office.invoice where replaces_invoice_id=p_invoice_id;
  if found then
    if (select source_event_id from office.invoice where id=v_new)=p_source_event_id then return v_new; end if;
    raise exception 'This invoice was already reissued; correct the current one instead' using errcode='23505';
  end if;
  if not office.invoice_is_voided(p_invoice_id) then
    if nullif(btrim(p_changes->>'reason'),'') is null then
      raise exception 'Say why: changes.reason voids the original first' using errcode='22023';
    end if;
    perform office.void_invoice(p_invoice_id,p_changes->>'reason',p_source_event_id);
  end if;
  v_sent:=exists(select 1 from office.milestone m where m.case_id=i.case_id and m.kind='SUBMITTED');
  if v_sent then
    update office.invoice_series set next_no=next_no+1 where prefix='INV-' returning next_no-1 into v_no;
    v_number:='INV-'||lpad(v_no::text,5,'0')||'-'||i.place;
    v_issued:=(clock_timestamp() at time zone 'America/Chicago')::date;
    v_due:=coalesce((p_changes->>'due_on')::date,v_issued+(i.due_on-i.issued_on));
  else
    v_number:=i.number; v_issued:=i.issued_on; v_due:=coalesce((p_changes->>'due_on')::date,i.due_on);
  end if;
  if p_changes ? 'bill_to' then
    v_entity:=(p_changes->>'bill_to')::uuid; v_billed:=office.billed_to_block(v_entity);
  elsif p_changes ? 'billed_to' then
    v_entity:=null; v_billed:=array(select jsonb_array_elements_text(p_changes->'billed_to'));
  else
    v_entity:=i.bill_to_entity_id; v_billed:=i.billed_to;
  end if;
  insert into office.invoice(case_id,job_id,number,place,billed_to,reference,issued_on,due_on,notes,work_date,
                             source_event_id,bill_to_entity_id,replaces_invoice_id)
  values (i.case_id,i.job_id,v_number,i.place,v_billed,
          case when p_changes ? 'reference' then nullif(btrim(p_changes->>'reference'),'') else i.reference end,
          v_issued,v_due,
          case when p_changes ? 'notes' then array(select jsonb_array_elements_text(p_changes->'notes')) else i.notes end,
          i.work_date,p_source_event_id,v_entity,i.id)
  returning id into v_new;
  insert into office.invoice_line(invoice_id,line_no,kind,work_type,title,description,minutes,rate,quantity,
                                  receipt_document_id,charge_code)
  select v_new,l.line_no,l.kind,l.work_type,l.title,l.description,l.minutes,l.rate,l.quantity,l.receipt_document_id,l.charge_code
    from office.invoice_line l where l.invoice_id=i.id;
  insert into office.charge_decision(invoice_id,line_no,decision,source_event_id)
  select v_new,d.line_no,d.decision,p_source_event_id from office.charge_decision d where d.invoice_id=i.id;
  insert into office.invoice_release(invoice_id,mode,reason,source_event_id)
  select v_new,r.mode,r.reason,p_source_event_id from office.invoice_release r where r.invoice_id=i.id;
  insert into office.invoice_recipient(invoice_id,to_emails,cc_emails,rule_scope,rule_key,rule_version,source_event_id)
  select v_new,r.to_emails,r.cc_emails,r.rule_scope,r.rule_key,r.rule_version,p_source_event_id
    from office.invoice_recipient_current r where r.invoice_id=i.id;
  return v_new;
end;
$body$;

create function office.set_invoice_recipients(p_invoice_id uuid, p_to text[], p_cc text[], p_source_event_id uuid,
                                              p_rule_scope text default null, p_rule_key text default null)
returns text
language plpgsql security invoker set search_path='' as $body$
declare v_ver integer; v_cur office.invoice_recipient%rowtype; v_to text[]; v_cc text[];
begin
  perform office.require_event(p_source_event_id);
  if not exists(select 1 from office.invoice where id=p_invoice_id) then
    raise exception 'Unknown invoice' using errcode='22023';
  end if;
  v_to:=array(select lower(btrim(x)) from unnest(p_to) x);
  v_cc:=array(select lower(btrim(x)) from unnest(coalesce(p_cc,'{}')) x);
  if cardinality(v_to)=0 or exists(select 1 from unnest(v_to||v_cc) x where x !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$') then
    raise exception 'Recipients must be email addresses (at least one in to)' using errcode='22023';
  end if;
  if p_rule_key is not null then
    select version into v_ver from foundation.owner_rule_current
     where scope=p_rule_scope and rule_key=p_rule_key and body is not null;
    if v_ver is null then
      raise exception 'Unknown owner rule %/%',p_rule_scope,p_rule_key using errcode='22023';
    end if;
  end if;
  select * into v_cur from office.invoice_recipient_current where invoice_id=p_invoice_id;
  if found and v_cur.to_emails=v_to and v_cur.cc_emails=v_cc and v_cur.rule_key is not distinct from p_rule_key
     and v_cur.rule_version is not distinct from v_ver then
    return 'ALREADY_CURRENT';
  end if;
  insert into office.invoice_recipient(invoice_id,to_emails,cc_emails,rule_scope,rule_key,rule_version,source_event_id)
  values (p_invoice_id,v_to,v_cc,case when p_rule_key is not null then p_rule_scope end,p_rule_key,v_ver,p_source_event_id);
  return 'RECORDED';
end;
$body$;

-- Payload: a voided invoice says so. Nothing else changes.
create or replace function office.invoice_payload(p_invoice_id uuid) returns jsonb
language plpgsql stable security invoker set search_path='' as $body$
declare i office.invoice%rowtype; s office.issuer%rowtype; v_total numeric; v_paid numeric; v office.invoice_void%rowtype;
begin
  select * into i from office.invoice where id=p_invoice_id;
  if not found then raise exception 'Unknown invoice' using errcode='22023'; end if;
  select * into s from office.issuer order by recorded_at desc limit 1;
  if not found then
    raise exception 'No issuer block yet; set it with office.set_issuer(name, lines, event)' using errcode='22023';
  end if;
  select * into v from office.invoice_void where invoice_id=i.id;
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
    'released',exists(select 1 from office.invoice_release r where r.invoice_id=i.id))
  || case when v.invoice_id is not null then jsonb_build_object('voided',jsonb_strip_nulls(jsonb_build_object(
       'reason',v.reason,'at',v.recorded_at,
       'replaced_by',(select x.number from office.invoice x where x.replaces_invoice_id=i.id)))) else '{}'::jsonb end;
end;
$body$;

-- Finance: a voided invoice owes nothing and receives nothing.
create or replace function finance.invoice_balance(p_invoice_id uuid default null, p_as_of date default null)
returns table(invoice_id uuid, number text, place text, bill_to text, issued_on date, due_on date,
              total numeric, paid numeric, balance numeric, status text,
              days_outstanding integer, days_overdue integer)
language sql stable security invoker set search_path='' as $body$
with b as (
  select i.id,i.number,i.place,i.billed_to[1] as bill_to,i.issued_on,i.due_on,
         finance.invoice_total(i.id) as total,finance.invoice_paid(i.id) as paid,
         exists(select 1 from office.invoice_release r where r.invoice_id=i.id) as released,
         office.invoice_is_voided(i.id) as voided,
         (select max(a.received_on) from finance.allocation_live a where a.invoice_id=i.id) as last_paid,
         coalesce(p_as_of,finance.today()) as as_of
    from office.invoice i
   where p_invoice_id is null or i.id=p_invoice_id),
s as (
  select b.*,case when b.voided then 'VOIDED'
                  when not b.released then 'DRAFT'
                  when b.paid=0 then 'UNPAID'
                  when b.paid<b.total then 'PARTIAL'
                  when b.paid=b.total then 'PAID'
                  else 'OVERPAID' end as status
    from b)
select s.id,s.number,s.place,s.bill_to,s.issued_on,s.due_on,s.total,s.paid,
       case when s.status='VOIDED' then 0 else s.total-s.paid end,s.status,
       case when s.status in ('DRAFT','VOIDED') then null
            else (case when s.status in ('PAID','OVERPAID') then s.last_paid else s.as_of end)-s.issued_on end,
       case when s.status in ('DRAFT','VOIDED') then null
            else greatest(0,(case when s.status in ('PAID','OVERPAID') then s.last_paid else s.as_of end)-s.due_on) end
  from s
 order by s.issued_on,s.number;
$body$;

create or replace function finance.receivables_aging(p_as_of date default null)
returns table(bill_to text, open_invoices integer, open_balance numeric,
              d0_15 numeric, d16_30 numeric, d31_60 numeric, d60_plus numeric,
              paid_invoices integer, avg_days_to_pay numeric)
language sql stable security invoker set search_path='' as $body$
with b as (select * from finance.invoice_balance(null,p_as_of) where status not in ('DRAFT','VOIDED'))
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

create or replace function finance.allocate(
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
  if office.invoice_is_voided(p_invoice_id) then
    raise exception 'This invoice is voided; apply the payment to its replacement' using errcode='22023';
  end if;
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

create or replace function finance.record_check_for_invoice(
  p_invoice_id uuid, p_amount numeric, p_check_number text, p_received_on date, p_source_event_id uuid,
  p_evidence_document_id uuid default null
) returns table(payment_id uuid, receipt_status text)
language plpgsql security invoker set search_path='' as $body$
declare i office.invoice%rowtype; v_pay uuid; v_status text; v_alloc text;
begin
  select * into i from office.invoice where id=p_invoice_id;
  if not found then raise exception 'Unknown invoice' using errcode='22023'; end if;
  if office.invoice_is_voided(p_invoice_id) then
    raise exception 'This invoice is voided; record the check against its replacement' using errcode='22023';
  end if;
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

create function office.count_invoices() returns jsonb
language sql stable security invoker set search_path='' as $body$
select jsonb_build_object(
  'held',(select count(*) from office.invoice_status where status='HELD'),
  'ready',(select count(*) from office.invoice_status where status='READY'),
  'released',(select count(*) from office.invoice_status where status='RELEASED'),
  'voided',(select count(*) from office.invoice_status where status='VOIDED'));
$body$;

-- 3. New relation types.
alter table identity.relation_predicate add column source_event_id uuid references foundation.event(id),
  add column recorded_at timestamptz;
alter table identity.relation_predicate
  add constraint relation_predicate_name check (predicate ~ '^[a-z][a-z_]{2,39}$'),
  add constraint relation_predicate_kinds check (
    subject_kind ~ '^(site|unit|equipment|person|organization)(\|(site|unit|equipment|person|organization))*$'
    and object_kind ~ '^(site|unit|equipment|person|organization)(\|(site|unit|equipment|person|organization))*$'),
  add constraint relation_predicate_meaning check (length(btrim(meaning)) between 1 and 200);

create function identity.kind_fits(p_kind text, p_allowed text) returns boolean
language sql immutable security invoker set search_path='' as $body$
select coalesce(p_kind=any(string_to_array(p_allowed,'|')),false);
$body$;

create table identity.predicate_proposal (
  id uuid primary key default gen_random_uuid(),
  predicate text not null check (predicate ~ '^[a-z][a-z_]{2,39}$'),
  subject_kind text not null,
  object_kind text not null,
  meaning text not null check (length(btrim(meaning)) between 1 and 200),
  question text not null check (length(btrim(question)) between 1 and 500),
  source_event_id uuid not null references foundation.event(id),
  proposed_by text not null check (length(btrim(proposed_by)) between 1 and 80),
  opened_at timestamptz not null default clock_timestamp()
);
create table identity.predicate_decision (
  proposal_id uuid primary key references identity.predicate_proposal(id),
  decision text not null check (decision in ('ACCEPTED','REJECTED')),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp()
);
do $ao$
declare t text;
begin
  foreach t in array array['predicate_proposal','predicate_decision'] loop
    execute format('create trigger %I before update or delete on identity.%I
                      for each row execute function foundation.deny_canonical_mutation()',t||'_immutable',t);
    execute format('create trigger %I before truncate on identity.%I
                      for each statement execute function foundation.deny_canonical_mutation()',t||'_no_truncate',t);
  end loop;
end;
$ao$;

-- The owner said it (owner_confirmation): created. Inferred: OPEN.
create function identity.propose_predicate(
  p_predicate text, p_subject_kind text, p_object_kind text, p_meaning text,
  p_source_event_id uuid, p_proposed_by text
) returns table(proposal_id uuid, receipt_status text)
language plpgsql security invoker set search_path='' as $body$
declare v identity.relation_predicate%rowtype; v_id uuid; v_owner boolean;
begin
  perform identity.require_synthetic_event(p_source_event_id);
  if p_predicate !~ '^[a-z][a-z_]{2,39}$'
     or p_subject_kind !~ '^(site|unit|equipment|person|organization)(\|(site|unit|equipment|person|organization))*$'
     or p_object_kind !~ '^(site|unit|equipment|person|organization)(\|(site|unit|equipment|person|organization))*$'
     or nullif(btrim(p_meaning),'') is null or nullif(btrim(p_proposed_by),'') is null then
    raise exception 'A relation type needs a snake_case name, subject/object kinds (site|unit|equipment|person|organization, several with |) and a meaning'
      using errcode='22023';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('identity.predicate|'||p_predicate,0));
  select * into v from identity.relation_predicate where predicate=p_predicate;
  if found then
    if v.subject_kind=p_subject_kind and v.object_kind=p_object_kind then
      return query select null::uuid,'ALREADY_CURRENT'::text; return;
    end if;
    raise exception 'Relation type % already exists as % -> %',p_predicate,v.subject_kind,v.object_kind using errcode='23505';
  end if;
  v_owner:=exists(select 1 from foundation.event e where e.id=p_source_event_id
                   and e.source_kind='owner_confirmation' and nullif(btrim(e.raw_text),'') is not null);
  if v_owner then
    insert into identity.relation_predicate(predicate,subject_kind,object_kind,meaning,source_event_id,recorded_at)
    values (p_predicate,p_subject_kind,p_object_kind,btrim(p_meaning),p_source_event_id,clock_timestamp());
    update foundation.event_processing set technical_state='DONE',lease_until=null
     where event_id=p_source_event_id and technical_state in ('QUEUED','WAITING_INTERPRETATION');
    return query select null::uuid,'RECORDED'::text; return;
  end if;
  select p.id into v_id from identity.predicate_proposal p
   where p.predicate=p_predicate and not exists(select 1 from identity.predicate_decision d where d.proposal_id=p.id);
  if found then return query select v_id,'DUPLICATE'::text; return; end if;
  insert into identity.predicate_proposal(predicate,subject_kind,object_kind,meaning,question,source_event_id,proposed_by)
  values (p_predicate,p_subject_kind,p_object_kind,btrim(p_meaning),
          left(format('¿Creo el tipo de relación «%s» (%s → %s): %s?',p_predicate,p_subject_kind,p_object_kind,btrim(p_meaning)),500),
          p_source_event_id,btrim(p_proposed_by))
  returning id into v_id;
  return query select v_id,'OPENED'::text;
end;
$body$;

-- The owner's answer, captured with source_kind owner_confirmation and
-- raw_payload {"owner_confirmation":{"predicate_proposal_id":"<id>","answer":"YES"|"NO"}}.
create function identity.decide_predicate(p_proposal_id uuid, p_confirmation_event_id uuid) returns text
language plpgsql security invoker set search_path='' as $body$
declare p identity.predicate_proposal%rowtype; e foundation.event%rowtype; d identity.predicate_decision%rowtype; v_answer text;
begin
  select * into p from identity.predicate_proposal where id=p_proposal_id for update;
  if not found then raise exception 'Unknown relation type proposal' using errcode='22023'; end if;
  select * into e from foundation.event where id=p_confirmation_event_id;
  if not found or e.source_kind<>'owner_confirmation' or not foundation.event_admitted(e.raw_payload)
     or e.raw_payload #>> '{owner_confirmation,predicate_proposal_id}' is distinct from p_proposal_id::text
     or nullif(btrim(e.raw_text),'') is null then
    raise exception 'Decision needs an owner_confirmation event (verbatim answer) for this proposal' using errcode='22023';
  end if;
  select * into d from identity.predicate_decision where proposal_id=p_proposal_id;
  if found then
    if d.source_event_id=p_confirmation_event_id then return 'DUPLICATE'; end if;
    raise exception 'Proposal already decided with different evidence' using errcode='23505';
  end if;
  v_answer:=e.raw_payload #>> '{owner_confirmation,answer}';
  if v_answer is distinct from 'YES' and v_answer is distinct from 'NO' then
    raise exception 'Only a clear YES or NO decides; the proposal stays OPEN' using errcode='22023';
  end if;
  if v_answer='YES' then
    if exists(select 1 from identity.relation_predicate where predicate=p.predicate) then
      raise exception 'Relation type % was created meanwhile; the owner must decide again',p.predicate using errcode='23505';
    end if;
    insert into identity.relation_predicate(predicate,subject_kind,object_kind,meaning,source_event_id,recorded_at)
    values (p.predicate,p.subject_kind,p.object_kind,p.meaning,p_confirmation_event_id,clock_timestamp());
  end if;
  insert into identity.predicate_decision(proposal_id,decision,source_event_id)
  values (p_proposal_id,case v_answer when 'YES' then 'ACCEPTED' else 'REJECTED' end,p_confirmation_event_id);
  update foundation.event_processing set technical_state='DONE',lease_until=null
   where event_id=p_confirmation_event_id and technical_state in ('QUEUED','WAITING_INTERPRETATION');
  return case v_answer when 'YES' then 'ACCEPTED' else 'REJECTED' end;
end;
$body$;

-- Relations accept every kind listed by their type.
create or replace function identity.insert_relation(
  p_subject_id uuid, p_predicate text, p_object_id uuid, p_basis text,
  p_valid_from timestamptz, p_source_event_id uuid, p_proposal_id uuid
) returns table(relation_id uuid, receipt_status text)
language plpgsql security invoker set search_path=''
as $body$
declare v_rule identity.relation_predicate%rowtype; v_id uuid;
begin
  select * into v_rule from identity.relation_predicate where predicate=p_predicate;
  if not found
     or not identity.kind_fits((select kind from identity.entity where id=p_subject_id),v_rule.subject_kind)
     or not identity.kind_fits((select kind from identity.entity where id=p_object_id),v_rule.object_kind)
     or p_subject_id=p_object_id then
    raise exception 'Relation % does not fit its subject/object kinds',p_predicate
      using errcode='22023';
  end if;
  perform identity.require_synthetic_event(p_source_event_id);
  -- Serialize assertions about the same pair.
  perform pg_advisory_xact_lock(hashtextextended(
    p_subject_id::text||p_predicate||p_object_id::text,0));
  select r.id into v_id from identity.relation_current r
   where r.subject_id=p_subject_id and r.predicate=p_predicate
     and r.object_id=p_object_id;
  if v_id is not null then
    return query select v_id,'ALREADY_CURRENT'::text;
    return;
  end if;
  insert into identity.relation(subject_id,predicate,object_id,basis,valid_from,
                                source_event_id,proposal_id)
  values(p_subject_id,p_predicate,p_object_id,p_basis,p_valid_from,
         p_source_event_id,p_proposal_id)
  returning id into v_id;
  return query select v_id,'RECORDED'::text;
end;
$body$;

create or replace function identity.propose_relation(
  p_subject_id uuid, p_predicate text, p_object_id uuid,
  p_source_event_id uuid, p_proposed_by text,
  p_valid_from timestamptz default null, p_question text default null
) returns table(proposal_id uuid, relation_id uuid, receipt_status text)
language plpgsql security invoker set search_path=''
as $body$
declare v_rule identity.relation_predicate%rowtype; v_current uuid; v_id uuid;
        v_s text; v_o text;
begin
  perform identity.require_synthetic_event(p_source_event_id);
  select * into v_rule from identity.relation_predicate where predicate=p_predicate;
  select label into v_s from identity.entity where id=p_subject_id and identity.kind_fits(kind,v_rule.subject_kind);
  select label into v_o from identity.entity where id=p_object_id and identity.kind_fits(kind,v_rule.object_kind);
  if v_rule.predicate is null or v_s is null or v_o is null or p_subject_id=p_object_id then
    raise exception 'Relation proposal does not fit its subject/object kinds'
      using errcode='22023';
  end if;
  select r.id into v_current from identity.relation_current r
   where r.subject_id=p_subject_id and r.predicate=p_predicate and r.object_id=p_object_id;
  if v_current is not null then
    return query select null::uuid,v_current,'ALREADY_CURRENT'::text;
    return;
  end if;
  insert into identity.proposal(proposal_kind,subject_id,predicate,object_id,valid_from,
                                question,source_event_id,proposed_by)
  values('RELATION',p_subject_id,p_predicate,p_object_id,p_valid_from,
         left(coalesce(nullif(btrim(p_question),''),
           format('¿Confirmas que «%s» %s «%s»?',v_s,
             case p_predicate when 'tenant_of' then 'es inquilino(a) de'
                  when 'works_for' then 'trabaja para'
                  when 'coordinates_for' then 'coordina trabajos para'
                  when 'manages' then 'administra'
                  when 'above' then 'está arriba de'
                  when 'vendor_for' then 'es proveedor de'
                  else format('tiene la relación «%s» (%s) con',p_predicate,v_rule.meaning) end,v_o)),500),
         p_source_event_id,btrim(p_proposed_by))
  on conflict do nothing
  returning id into v_id;
  if v_id is null then
    select id into v_id from identity.proposal
     where status='OPEN' and proposal_kind='RELATION' and subject_id=p_subject_id
       and predicate=p_predicate and object_id=p_object_id;
    return query select v_id,null::uuid,'DUPLICATE'::text;
    return;
  end if;
  return query select v_id,null::uuid,'OPENED'::text;
end;
$body$;

-- 5. Registration: invoices get their own area; office.cases keeps the paper process.
update foundation.capability
   set detail_fns=array['office.case_timeline(uuid)']::regprocedure[],
       contract=(contract-'invoice')||jsonb_build_object('invoices','Invoices: see office.invoices.')
 where area='office.cases';
insert into foundation.capability(area,domain,sort_order,purpose,counter,list_fns,detail_fns,contract) values
('office.invoices','office',72,'Invoices: draft, charges, release, void and reissue; recipients.',
 'office.count_invoices()','{}',array['office.invoice_payload(uuid)']::regprocedure[],
 jsonb_build_object(
  'draft','office.draft_invoice(job, case_key, place, billed_to[] or null, labor[{work_type,minutes,title}], event[, materials[{title,amount}], reference, notes[], due_days, charges[{code}], bill_to, flat[{title,amount}], work_date]). bill_to: an Identity person/organization (office.suggest_bill_to(job), ask the owner). Labor splits the confirmed minutes, billed in 30-min blocks; rates from office.rate. FLAT lines are a fixed price: a job without hours is billed with FLAT (+ materials, charges). Charges from office.charge, one service call per job; the owner decides each: office.decide_charge(invoice, line, APPROVED|REJECTED, owner event).',
  'release','office.release_invoice(invoice, event[, owner override reason]): charges decided and the job DONE (O-03). PDF JSON: office.invoice_payload(invoice) for tools/office/invoice_pdf.py; payments and balance_due come from Finance.',
  'correct','Owner decisions (owner_confirmation event): office.void_invoice(invoice, reason, event); office.reissue_invoice(invoice, changes{reason, bill_to|billed_to, reference, notes, due_on}, event) voids it if needed and makes the replacement in the same case: same number if it was never SUBMITTED, a new number if it was. One current invoice per job. A voided invoice cannot take payments.',
  'send','office.set_invoice_recipients(invoice, to[], cc[], event[, rule_scope, rule_key]) records who receives it and which owner rule it follows (e.g. work/clearriver_invoice_email). The real sending still goes through Invoicer.',
  'data_policy','Real invoices under pilot W6 (raw_payload {"pilot":"W6"}).'));
insert into foundation.area_effect(from_area,to_area,why) values
('work.jobs','office.invoices','A job''s state decides when its invoice may go out.'),
('work.hours','office.invoices','Labor lines are built from confirmed hours.'),
('office.invoices','finance.payments','A released invoice is what a payment is applied to.'),
('finance.payments','office.invoices','Payments fill the invoice''s payments and balance due.');
update foundation.capability
   set contract=jsonb_set(contract,'{predicates}',to_jsonb(
  'Types: select * from identity.relation_predicate (tenant_of person->unit; works_for, coordinates_for person->organization; manages organization->site; above unit->unit; and the ones the owner adds). New type: identity.propose_predicate(predicate, subject_kind[|kind], object_kind, meaning, event, proposed_by): created with an owner_confirmation event, else OPEN until identity.decide_predicate(proposal, owner event).'::text))
 where area='identity';

revoke all on office.invoice_void, office.invoice_recipient, office.invoice_recipient_current, office.invoice_status,
  identity.predicate_proposal, identity.predicate_decision from public,anon,authenticated,service_role;
revoke all on all functions in schema office from public,anon,authenticated,service_role;
revoke all on all functions in schema finance from public,anon,authenticated,service_role;
revoke all on function identity.kind_fits(text,text), identity.propose_predicate(text,text,text,text,uuid,text),
  identity.decide_predicate(uuid,uuid), identity.insert_relation(uuid,text,uuid,text,timestamptz,uuid,uuid),
  identity.propose_relation(uuid,text,uuid,uuid,text,timestamptz,text)
  from public,anon,authenticated,service_role;
