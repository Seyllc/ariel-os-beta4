-- Canonical clean-build migration 034 / Ariel OS Beta 4.
-- Gate O8 (owner approved 2026-11-24 21:03 CST): editable draft invoices and
-- charge-only invoices. Source: docs/beta4/prompts/OFFICE_INVOICE_FEEDBACK_2026-11-24.md,
-- problems 1 and 2 (INV-00102 went out of draft_invoice without descriptions
-- and nothing could fix it; INV-00103 had only charges and had to fake one as FLAT).
--   * Owner's rule (2026-11-24): while an invoice has not been sent it is a
--     draft and can be edited; once sent it is never modified, only reissued.
--     "Sent" = a SUBMITTED milestone in its case recorded after the invoice
--     was created (office.invoice_sent). RELEASED does not lock: release
--     says the job allows billing, not that the client has it.
--   * office.edit_invoice(invoice, ops[], event): update a line's title,
--     description, amount (FLAT/MATERIALS) or charge code (CHARGE); remove a
--     line; add a CHARGE/FLAT/MATERIALS line; replace the labor split
--     (set_labor, same rules as draft_invoice). Text-only edits take any
--     admitted event; anything that changes money or lines needs the owner
--     (owner_confirmation). Charge amounts still come from office.charge
--     and labor from confirmed hours and office.rate.
--   * Traceability: every change is a row in office.invoice_line_change
--     (op, before, after, event). The line table holds the draft's current
--     state; its update/delete are refused except inside edit_invoice
--     (transaction-local flag), so nothing else can touch it.
--   * A charge whose code changes, or that is removed, loses its decision:
--     the owner decides it again (office.decide_charge, now allowed until
--     the invoice is sent; after release only a charge without an answer).
--     A text edit keeps the decision. SUBMITTED is refused while a charge
--     waits for its decision.
--   * draft_invoice accepts an invoice made only of charges (service call +
--     diagnostic): labor, FLAT or charges, at least one.

create table office.invoice_line_change (
  id uuid primary key default gen_random_uuid(),
  invoice_id uuid not null references office.invoice(id),
  line_no integer not null,
  op text not null check (op in ('ADD','UPDATE','REMOVE')),
  before jsonb,
  after jsonb,
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp(),
  check ((op='ADD')=(before is null) and (op='REMOVE')=(after is null))
);
create index invoice_line_change_invoice on office.invoice_line_change(invoice_id,source_event_id);
create trigger invoice_line_change_immutable before update or delete on office.invoice_line_change
  for each row execute function foundation.deny_canonical_mutation();
create trigger invoice_line_change_no_truncate before truncate on office.invoice_line_change
  for each statement execute function foundation.deny_canonical_mutation();

-- Lines and charge decisions change only inside office.edit_invoice.
create function office.invoice_line_guard() returns trigger
language plpgsql set search_path='' as $body$
begin
  if current_setting('office.invoice_edit',true) is distinct from old.invoice_id::text
     or (tg_op='UPDATE' and (new.invoice_id<>old.invoice_id or new.line_no<>old.line_no)) then
    raise exception 'Canonical event history is append-only: %.% (draft lines change only through office.edit_invoice)',
      tg_table_schema,tg_table_name using errcode='55000';
  end if;
  return case when tg_op='DELETE' then old else new end;
end;
$body$;
drop trigger invoice_line_immutable on office.invoice_line;
create trigger invoice_line_guarded before update or delete on office.invoice_line
  for each row execute function office.invoice_line_guard();
drop trigger charge_decision_immutable on office.charge_decision;
create trigger charge_decision_guarded before update or delete on office.charge_decision
  for each row execute function office.invoice_line_guard();

-- Sent: a SUBMITTED milestone in its case after the invoice was made.
create function office.invoice_sent(p_invoice_id uuid) returns boolean
language sql stable security invoker set search_path='' as $body$
select exists(select 1 from office.invoice i join office.milestone m on m.case_id=i.case_id
               where i.id=p_invoice_id and m.kind='SUBMITTED' and m.recorded_at>=i.recorded_at);
$body$;

create function office.edit_invoice(p_invoice_id uuid, p_ops jsonb, p_source_event_id uuid) returns jsonb
language plpgsql security invoker set search_path='' as $body$
declare
  i office.invoice%rowtype; l office.invoice_line%rowtype; n office.invoice_line%rowtype; c office.charge%rowtype;
  op jsonb; x jsonb; v_owner boolean; v_money boolean; v_before numeric; v_n integer:=0; v_no integer; v_bad text;
  v_dec jsonb; h record; v_sum integer; v_hours numeric[]; v_i integer;
begin
  perform office.require_event(p_source_event_id);
  select * into i from office.invoice where id=p_invoice_id for update;
  if not found then raise exception 'Unknown invoice' using errcode='22023'; end if;
  if office.invoice_is_voided(i.id) then raise exception 'This invoice is voided' using errcode='22023'; end if;
  if office.invoice_sent(i.id) then
    raise exception 'This invoice was already sent: it is not edited, it is reissued (office.reissue_invoice)' using errcode='22023';
  end if;
  if finance.invoice_paid(i.id)<>0 then
    raise exception 'This invoice has payments applied' using errcode='22023';
  end if;
  if jsonb_typeof(p_ops) is distinct from 'array' or jsonb_array_length(p_ops)=0 then
    raise exception 'Edits are a list of operations' using errcode='22023';
  end if;
  if exists(select 1 from office.invoice_line_change x where x.invoice_id=i.id and x.source_event_id=p_source_event_id) then
    return jsonb_build_object('status','DUPLICATE','total',finance.invoice_total(i.id));
  end if;
  v_owner:=exists(select 1 from foundation.event e where e.id=p_source_event_id
                   and e.source_kind='owner_confirmation' and nullif(btrim(e.raw_text),'') is not null);
  v_money:=exists(select 1 from jsonb_array_elements(p_ops) o
                   where o->>'op' in ('add','remove','set_labor') or o ? 'amount' or o ? 'code');
  if v_money and not v_owner then
    raise exception 'Changing amounts or lines is the owner''s decision (owner_confirmation event); text edits are not'
      using errcode='22023';
  end if;
  v_before:=finance.invoice_total(i.id);
  perform set_config('office.invoice_edit',i.id::text,true);
  for op in select value from jsonb_array_elements(p_ops) loop
    if op->>'op'='update' then
      select k into v_bad from jsonb_object_keys(op) k where k not in ('op','line','title','description','amount','code') limit 1;
      if v_bad is not null then raise exception 'update does not take %',v_bad using errcode='22023'; end if;
      select * into l from office.invoice_line where invoice_id=i.id and line_no=(op->>'line')::integer;
      if not found then raise exception 'No line % on this invoice',op->>'line' using errcode='22023'; end if;
      n:=l;
      if op ? 'title' then n.title:=nullif(btrim(op->>'title'),''); end if;
      if op ? 'description' then n.description:=nullif(btrim(op->>'description'),''); end if;
      if op ? 'amount' then
        if l.kind not in ('FLAT','MATERIALS') or coalesce((op->>'amount')::numeric,0)<=0 then
          raise exception 'Only FLAT and MATERIALS lines take an amount (above 0); charges take a code, labor its hours'
            using errcode='22023';
        end if;
        n.rate:=(op->>'amount')::numeric;
      end if;
      if op ? 'code' then
        if l.kind<>'CHARGE' then raise exception 'Only a CHARGE line takes a code' using errcode='22023'; end if;
        c:=office.charge_on(op->>'code',i.work_date);
        n.charge_code:=c.code; n.rate:=c.amount;
        if not op ? 'title' then n.title:=c.label; end if;
      end if;
      if n.title is null then raise exception 'A line needs a title' using errcode='22023'; end if;
      v_dec:=null;
      if l.kind='CHARGE' and n.charge_code is distinct from l.charge_code then
        select to_jsonb(d) into v_dec from office.charge_decision d where d.invoice_id=i.id and d.line_no=l.line_no;
        delete from office.charge_decision where invoice_id=i.id and line_no=l.line_no;
      end if;
      update office.invoice_line set title=n.title,description=n.description,rate=n.rate,charge_code=n.charge_code
       where invoice_id=i.id and line_no=l.line_no;
      insert into office.invoice_line_change(invoice_id,line_no,op,before,after,source_event_id)
      values (i.id,l.line_no,'UPDATE',to_jsonb(l)||jsonb_strip_nulls(jsonb_build_object('decision',v_dec)),to_jsonb(n),p_source_event_id);
      v_n:=v_n+1;
    elsif op->>'op'='remove' then
      select * into l from office.invoice_line where invoice_id=i.id and line_no=(op->>'line')::integer;
      if not found then raise exception 'No line % on this invoice',op->>'line' using errcode='22023'; end if;
      select to_jsonb(d) into v_dec from office.charge_decision d where d.invoice_id=i.id and d.line_no=l.line_no;
      delete from office.charge_decision where invoice_id=i.id and line_no=l.line_no;
      delete from office.invoice_line where invoice_id=i.id and line_no=l.line_no;
      insert into office.invoice_line_change(invoice_id,line_no,op,before,after,source_event_id)
      values (i.id,l.line_no,'REMOVE',to_jsonb(l)||jsonb_strip_nulls(jsonb_build_object('decision',v_dec)),null,p_source_event_id);
      v_n:=v_n+1;
    elsif op->>'op'='add' then
      select coalesce(max(line_no),0)+1 into v_no from office.invoice_line where invoice_id=i.id;
      v_no:=greatest(v_no,(select coalesce(max(line_no),0)+1 from office.invoice_line_change where invoice_id=i.id));
      if op->>'kind'='CHARGE' then
        c:=office.charge_on(op->>'code',i.work_date);
        insert into office.invoice_line(invoice_id,line_no,kind,charge_code,title,description,rate,quantity)
        values (i.id,v_no,'CHARGE',c.code,coalesce(nullif(btrim(op->>'title'),''),c.label),nullif(btrim(op->>'description'),''),c.amount,1)
        returning * into n;
      elsif op->>'kind' in ('FLAT','MATERIALS') then
        if nullif(btrim(op->>'title'),'') is null or coalesce((op->>'amount')::numeric,0)<=0 then
          raise exception 'A % line needs a title and an amount above 0',op->>'kind' using errcode='22023';
        end if;
        insert into office.invoice_line(invoice_id,line_no,kind,title,description,rate,quantity,receipt_document_id)
        values (i.id,v_no,op->>'kind',btrim(op->>'title'),nullif(btrim(op->>'description'),''),(op->>'amount')::numeric,1,
                case when op->>'kind'='MATERIALS' then (op->>'receipt_document_id')::uuid end)
        returning * into n;
      else
        raise exception 'add takes kind CHARGE (code), FLAT or MATERIALS (title, amount); labor goes through set_labor'
          using errcode='22023';
      end if;
      insert into office.invoice_line_change(invoice_id,line_no,op,before,after,source_event_id)
      values (i.id,v_no,'ADD',null,to_jsonb(n),p_source_event_id);
      v_n:=v_n+1;
    elsif op->>'op'='set_labor' then
      if jsonb_typeof(op->'labor') is distinct from 'array' then
        raise exception 'set_labor takes labor[{work_type,minutes,title,description}]' using errcode='22023';
      end if;
      if jsonb_array_length(op->'labor')>0 then
        select * into h from work.job_hours(i.job_id);
        if h.job_id is null then
          raise exception 'This job has no visits with hours: bill it with FLAT lines, or record its hours' using errcode='22023';
        end if;
        if h.pending_marks>0 or h.incomplete_visits>0 then
          raise exception 'Hours are not confirmed yet: % mark(s) wait for the owner, % visit(s) incomplete',
            h.pending_marks,h.incomplete_visits using errcode='22023';
        end if;
        select sum((y->>'minutes')::integer) into v_sum from jsonb_array_elements(op->'labor') y;
        if v_sum is distinct from h.counted_minutes then
          raise exception 'Labor lines split % minute(s), the job has % confirmed',v_sum,h.counted_minutes using errcode='22023';
        end if;
        v_hours:=office.billed_hours((select array_agg((y->>'minutes')::integer order by o)
                                        from jsonb_array_elements(op->'labor') with ordinality t(y,o)));
        if 0=any(v_hours) then
          raise exception 'A labor line gets no 30-minute block after rounding the total; merge it into another line'
            using errcode='22023';
        end if;
      end if;
      for l in select * from office.invoice_line where invoice_id=i.id and kind='LABOR' order by line_no loop
        delete from office.invoice_line where invoice_id=i.id and line_no=l.line_no;
        insert into office.invoice_line_change(invoice_id,line_no,op,before,after,source_event_id)
        values (i.id,l.line_no,'REMOVE',to_jsonb(l),null,p_source_event_id);
        v_n:=v_n+1;
      end loop;
      v_i:=0;
      for x in select value from jsonb_array_elements(op->'labor') loop
        v_i:=v_i+1;
        select greatest(coalesce((select max(line_no) from office.invoice_line where invoice_id=i.id),0),
                        coalesce((select max(line_no) from office.invoice_line_change where invoice_id=i.id),0))+1 into v_no;
        insert into office.invoice_line(invoice_id,line_no,kind,work_type,title,description,minutes,rate,quantity)
        values (i.id,v_no,'LABOR',x->>'work_type',x->>'title',nullif(btrim(x->>'description'),''),(x->>'minutes')::integer,
                office.rate_on(x->>'work_type',i.work_date),v_hours[v_i])
        returning * into n;
        insert into office.invoice_line_change(invoice_id,line_no,op,before,after,source_event_id)
        values (i.id,v_no,'ADD',null,to_jsonb(n),p_source_event_id);
        v_n:=v_n+1;
      end loop;
    else
      raise exception 'Unknown operation %: use update, remove, add, set_labor',op->>'op' using errcode='22023';
    end if;
  end loop;
  perform set_config('office.invoice_edit','',true);
  if not exists(select 1 from office.invoice_line_billed b where b.invoice_id=i.id) then
    raise exception 'An invoice needs at least one line' using errcode='22023';
  end if;
  if (select count(*) from office.invoice_line b join office.charge k on k.code=b.charge_code and k.kind='SERVICE_CALL'
       where b.invoice_id=i.id and k.effective_from=(select max(k2.effective_from) from office.charge k2
                                                     where k2.code=b.charge_code and k2.effective_from<=i.work_date))>1 then
    raise exception 'One service call per job (normal, emergency or out of town, not two)' using errcode='22023';
  end if;
  return jsonb_build_object('status','EDITED','changes',v_n,'total_before',v_before,'total_after',finance.invoice_total(i.id),
    'charges_waiting',(select count(*) from office.invoice_line b where b.invoice_id=i.id and b.kind='CHARGE'
                         and not exists(select 1 from office.charge_decision d where d.invoice_id=b.invoice_id and d.line_no=b.line_no)));
end;
$body$;

create or replace function office.draft_invoice(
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
  if jsonb_array_length(v_labor)=0 and jsonb_array_length(v_flat)=0
     and jsonb_array_length(coalesce(p_charges,'[]'::jsonb))=0 then
    raise exception 'An invoice needs at least one labor (confirmed minutes), FLAT or charge line' using errcode='22023';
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
  if office.invoice_sent(p_invoice_id) then
    raise exception 'The invoice was already sent; correct it with office.reissue_invoice' using errcode='22023';
  end if;
  -- After release only a charge with no answer yet (new or changed by an edit) can be decided.
  if exists(select 1 from office.invoice_release where invoice_id=p_invoice_id)
     and exists(select 1 from office.charge_decision d where d.invoice_id=p_invoice_id and d.line_no=p_line_no) then
    raise exception 'The invoice is already released' using errcode='22023';
  end if;
  insert into office.charge_decision(invoice_id,line_no,decision,source_event_id)
  values (p_invoice_id,p_line_no,p_decision,p_source_event_id) on conflict (invoice_id,line_no) do nothing;
  return case when found then p_decision else 'DUPLICATE' end;
end;
$body$;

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
  if p_kind='SUBMITTED' and exists(select 1 from office.invoice i join office.invoice_line l on l.invoice_id=i.id
       where i.case_id=p_case_id and not office.invoice_is_voided(i.id) and l.kind='CHARGE'
         and not exists(select 1 from office.charge_decision d where d.invoice_id=l.invoice_id and d.line_no=l.line_no)) then
    raise exception 'A charge on this invoice waits for the owner''s decision (office.decide_charge)' using errcode='22023';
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

-- Contract: same keys plus edit; shorter texts to stay under the R2 budget.
update foundation.capability
   set contract=jsonb_build_object(
  'draft','office.draft_invoice(job, case_key, place, billed_to[] or null, labor[{work_type,minutes,title,description}], event[, materials[{title,amount}], reference, notes[], due_days, charges[{code,description}], bill_to, flat[{title,description,amount}], work_date]). Always give descriptions. bill_to: Identity person/organization (office.suggest_bill_to(job), ask). Labor splits the confirmed minutes, 30-min blocks, rates from office.rate. No hours: FLAT lines or charges only. Charges from office.charge, one service call per job; the owner decides each: office.decide_charge(invoice, line, APPROVED|REJECTED, owner event).',
  'edit','Unsent (no SUBMITTED) = draft: office.edit_invoice(invoice, ops[], event). ops: {op:update,line,title,description,amount (FLAT/MATERIALS),code (CHARGE)}, {op:remove,line}, {op:add,kind:CHARGE,code | kind:FLAT|MATERIALS,title,amount}, {op:set_labor,labor[]}. Text: any event; money or lines: owner_confirmation. A changed or new charge is decided again. Log: office.invoice_line_change.',
  'release','office.release_invoice(invoice, event[, owner override reason]): charges decided, job DONE (O-03). PDF JSON: office.invoice_payload(invoice) for tools/office/invoice_pdf.py; payments and balance_due from Finance.',
  'correct','Sent invoices are never edited. Owner decisions (owner_confirmation): office.void_invoice(invoice, reason, event); office.reissue_invoice(invoice, changes{reason, bill_to|billed_to, reference, notes, due_on}, event): replacement in the same case, same number if never SUBMITTED, new number if it was. One current invoice per job; a voided one takes no payments.',
  'send','office.set_invoice_recipients(invoice, to[], cc[], event[, rule_scope, rule_key]) records who receives it and the owner rule it follows (work/clearriver_invoice_email).',
  'data_policy','Real invoices under pilot W6 (raw_payload {"pilot":"W6"}).')
 where area='office.invoices';

revoke all on office.invoice_line_change from public,anon,authenticated,service_role;
revoke all on all functions in schema office from public,anon,authenticated,service_role;
