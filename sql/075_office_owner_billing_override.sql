-- Canonical migration 075 / Ariel OS Beta 4.
-- Scoped owner billing exceptions: actual allocation stays in minutes; the
-- existing quantity is exact billed hours. No changes to Work or Finance.
begin;
alter table office.invoice_line
  add column billing_override_event_id uuid references foundation.event(id),
  add constraint invoice_line_override_labor_only check
    (billing_override_event_id is null or kind='LABOR');

-- Shared quantity calculation, called only by the existing draft/edit paths.
-- A scoped event names the job (and existing invoice for edits), reason, and
-- exact ordered labor allocation: work_type, minutes, optional billed_hours.
-- An explicit quantity must be positive and fit quantity numeric(8,2).
-- Zero-charge work retains its existing FLAT 0 / waived path.
create function office.labor_billing_quantities(p_job_id uuid, p_invoice_id uuid,
  p_labor jsonb, p_event_id uuid) returns numeric[]
language plpgsql stable security invoker set search_path='' as $body$
declare
  v_event foundation.event%rowtype; v_scope jsonb; v_plan jsonb;
  v_hours numeric[]; v_has_override boolean; r record; v_quantity numeric;
begin
  if jsonb_typeof(p_labor) is distinct from 'array' then
    raise exception 'Labor must be a list' using errcode='22023';
  end if;
  select * into v_event from foundation.event where id=p_event_id;
  v_scope:=v_event.raw_payload#>'{owner_confirmation,billing_override}';
  select coalesce(bool_or(x ? 'billed_hours'),false),
         coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
           'work_type',x->'work_type','minutes',x->'minutes','billed_hours',x->'billed_hours')) order by o),'[]'::jsonb)
    into v_has_override,v_plan from jsonb_array_elements(p_labor) with ordinality t(x,o);
  if v_scope is not null and not v_has_override then
    raise exception 'A billing override confirmation must be used for its exact billing override' using errcode='22023';
  end if;
  if jsonb_array_length(p_labor)=0 then return '{}'::numeric[]; end if;
  if exists(select 1 from jsonb_array_elements(p_labor) x
      where jsonb_typeof(x) is distinct from 'object'
         or nullif(x->>'work_type','') is null
         or (x->>'minutes') is null or (x->>'minutes')::integer<=0) then
    raise exception 'Each labor line needs a type and positive actual minutes' using errcode='22023';
  end if;
  v_hours:=office.billed_hours((select array_agg((x->>'minutes')::integer order by o)
                                from jsonb_array_elements(p_labor) with ordinality t(x,o)));
  if v_has_override then
    perform office.require_owner(p_event_id,'chooses exact billed hours');
    if not coalesce(foundation.event_admitted(v_event.raw_payload),false)
       or jsonb_typeof(v_scope) is distinct from 'object'
       or v_scope->>'job_id' is distinct from p_job_id::text
       or v_scope->>'invoice_id' is distinct from p_invoice_id::text
       or v_scope->'labor' is distinct from v_plan
       or jsonb_typeof(v_scope->'reason') is distinct from 'string'
       or nullif(btrim(v_scope->>'reason'),'') is null
       or length(btrim(v_scope->>'reason'))>300 then
      raise exception 'Exact billed hours need an admitted owner_confirmation naming this job/invoice, exact labor and reason (billing_override)'
        using errcode='22023';
    end if;
    for r in select x,o from jsonb_array_elements(p_labor) with ordinality t(x,o)
             where x ? 'billed_hours' loop
      if jsonb_typeof(r.x->'billed_hours') is distinct from 'number' then
        raise exception 'billed_hours must be a number' using errcode='22023';
      end if;
      v_quantity:=(r.x->>'billed_hours')::numeric;
      if v_quantity<=0 or v_quantity>999999.99 or v_quantity<>round(v_quantity,2) then
        raise exception 'billed_hours must be positive, at most two decimals and fit the invoice quantity' using errcode='22023';
      end if;
      v_hours[r.o::integer]:=v_quantity;
    end loop;
  end if;
  if 0=any(v_hours) then
    raise exception 'A labor line gets no 30-minute block after rounding the total; merge it into another line or explicitly authorize its billed hours'
      using errcode='22023';
  end if;
  return v_hours;
end;
$body$;
revoke all on function office.labor_billing_quantities(uuid,uuid,jsonb,uuid) from public,anon,authenticated,service_role;

-- Patch exact live definitions (034, 039) without replacing their other logic.
-- Fail on drift rather than silently skipping a change, as in 039.
create function pg_temp.office_075_patch(p_fn regprocedure,p_edits text[][]) returns void
language plpgsql as $$
declare d text; n integer; k integer;
begin
  d:=pg_get_functiondef(p_fn);
  for k in 1..array_length(p_edits,1) loop
    n:=(length(d)-length(replace(d,p_edits[k][1],'')))/length(p_edits[k][1]);
    if n<>1 then
      raise exception '075: % expected 1 match of [%], found %',p_fn,p_edits[k][1],n;
    end if;
    d:=replace(d,p_edits[k][1],p_edits[k][2]);
  end loop;
  execute d;
end;
$$;
select pg_temp.office_075_patch('office.draft_invoice(uuid,text,text,text[],jsonb,uuid,jsonb,text,text[],integer,jsonb,uuid,jsonb,date)'::regprocedure, array[
  array[$s$    v_hours:=office.billed_hours((select array_agg((x->>'minutes')::integer order by o)
                                    from jsonb_array_elements(v_labor) with ordinality t(x,o)));
    if 0=any(v_hours) then
      raise exception 'A labor line gets no 30-minute block after rounding the total; merge it into another line'
        using errcode='22023';
    end if;
  end if;$s$,
        $s$  end if;
  v_hours:=office.labor_billing_quantities(p_job_id,null,v_labor,p_source_event_id);$s$],
  array[$s$    insert into office.invoice_line(invoice_id,line_no,kind,work_type,title,description,minutes,rate,quantity)
    values (v_inv,v_line,'LABOR',l->>'work_type',l->>'title',l->>'description',(l->>'minutes')::integer,
            office.rate_on(l->>'work_type',v_work),v_hours[v_i]);$s$,
        $s$    insert into office.invoice_line(invoice_id,line_no,kind,work_type,title,description,minutes,rate,quantity,billing_override_event_id)
    values (v_inv,v_line,'LABOR',l->>'work_type',l->>'title',l->>'description',(l->>'minutes')::integer,
            office.rate_on(l->>'work_type',v_work),v_hours[v_i],
            case when l ? 'billed_hours' then p_source_event_id end);$s$]
]);
select pg_temp.office_075_patch('office.edit_invoice(uuid,jsonb,uuid)'::regprocedure, array[
  array[$s$  if exists(select 1 from office.invoice_line_change x where x.invoice_id=i.id and x.source_event_id=p_source_event_id) then$s$,
        $s$  if exists(select 1 from foundation.event e where e.id=p_source_event_id
       and e.raw_payload#>'{owner_confirmation,billing_override}' is not null)
     and (jsonb_array_length(p_ops)<>1 or p_ops#>>'{0,op}' is distinct from 'set_labor') then
    raise exception 'A scoped billing_override event authorizes only one set_labor operation' using errcode='22023';
  end if;
  if exists(select 1 from office.invoice_line_change x where x.invoice_id=i.id and x.source_event_id=p_source_event_id) then$s$],
  array[$s$        v_hours:=office.billed_hours((select array_agg((y->>'minutes')::integer order by o)
                                        from jsonb_array_elements(op->'labor') with ordinality t(y,o)));
        if 0=any(v_hours) then
          raise exception 'A labor line gets no 30-minute block after rounding the total; merge it into another line'
            using errcode='22023';
        end if;
      end if;$s$,
        $s$      end if;
      v_hours:=office.labor_billing_quantities(i.job_id,i.id,op->'labor',p_source_event_id);$s$],
  array[$s$        insert into office.invoice_line(invoice_id,line_no,kind,work_type,title,description,minutes,rate,quantity)
        values (i.id,v_no,'LABOR',x->>'work_type',x->>'title',nullif(btrim(x->>'description'),''),(x->>'minutes')::integer,
                office.rate_on(x->>'work_type',i.work_date),v_hours[v_i])$s$,
        $s$        insert into office.invoice_line(invoice_id,line_no,kind,work_type,title,description,minutes,rate,quantity,billing_override_event_id)
        values (i.id,v_no,'LABOR',x->>'work_type',x->>'title',nullif(btrim(x->>'description'),''),(x->>'minutes')::integer,
                office.rate_on(x->>'work_type',i.work_date),v_hours[v_i],
                case when x ? 'billed_hours' then p_source_event_id end)$s$]
]);
select pg_temp.office_075_patch('office.reissue_invoice(uuid,jsonb,uuid)'::regprocedure, array[
  array[$s$                                  receipt_document_id,charge_code)
  select v_new,l.line_no,l.kind,l.work_type,l.title,l.description,l.minutes,l.rate,l.quantity,l.receipt_document_id,l.charge_code$s$,
        $s$                                  receipt_document_id,charge_code,billing_override_event_id)
  select v_new,l.line_no,l.kind,l.work_type,l.title,l.description,l.minutes,l.rate,l.quantity,l.receipt_document_id,l.charge_code,l.billing_override_event_id$s$]
]);

-- Compact known keys only: preserve other metadata and R2 budget.
update foundation.capability set contract=contract || '{"draft":"office.draft_invoice(job,case_key,place,billed_to[]|null,labor[{work_type,minutes,title,description,billed_hours?}],event[,materials[{title,amount}],reference,notes[],due_days,charges[{code,description}],bill_to,flat[{title,description,amount}],work_date]). Identity: office.suggest_bill_to(job). Confirmed minutes, 30-min total, office.rate. No hours: FLAT/charges. One service call/job; office.decide_charge(invoice,line,APPROVED|REJECTED,owner event).","edit":"office.edit_invoice(invoice,ops[],event), unsent only. {op:update,line,title,description,amount(FLAT/MATERIALS),code(CHARGE)}; {op:remove,line}; {op:add,kind,title,amount|code}; {op:set_labor,labor[]}. Money/lines: owner_confirmation; text: admitted event. New/changed charge redecide; invoice_line_change logs.","release":"office.release_invoice(invoice,event[,owner override reason]): charges decided, job DONE. PDF: office.invoice_payload(invoice); Finance balance/payments.","correct":"Owner event: office.void_invoice(invoice,reason,event); office.reissue_invoice(invoice,changes{reason,bill_to|billed_to,reference,notes,due_on},event). Sent never edited; new number if sent. Voided takes no payments.","send":"office.invoice_email(invoice): ready/problems,subject,to/cc,html,text,payload,pdf_filename,bundle_sha256. Verbatim bodies, same payload PDF; read saved MIME, verify bodies, recipients, subject, attachment bytes, current hash. Mismatch/missing PDF: incomplete. Owner sends; office.record_invoice_sent(invoice,sent_at,event[,sha256,message_id]); office.set_invoice_recipients(invoice,to[],cc[],event[,rule_scope,rule_key]).","billing_override":"minutes=actual; billed_hours (>0, max 2 decimals) bypasses rounding per line. Capture verbatim owner_confirmation, raw_payload.owner_confirmation.billing_override={job_id,invoice_id(edit only),labor:[{work_type,minutes,billed_hours?}],reason}; exact ordered split. Event to draft or single set_labor. No rate override; billing_override_event_id FK."}'::jsonb where area='office.invoices';
commit;
