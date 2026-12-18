-- Regression for 075; synthetic jobs only. Run after O8 fixture helper.
create function pg_temp.billing_confirmation(p_ref text,p_job uuid,p_invoice uuid,p_labor jsonb,
  p_reason text default 'Fictional owner chooses a different billable quantity') returns uuid
language plpgsql as $$
declare v uuid;
begin
  select event_id into v from foundation.capture_event_internal('owner_confirmation',
    'fictional:billing-override:'||p_ref,'SYNTHETIC FICTION: owner explicitly chooses billable hours '||p_labor::text,
    jsonb_build_object('synthetic',true,'owner_confirmation',jsonb_build_object('billing_override',
      jsonb_strip_nulls(jsonb_build_object('job_id',p_job,'invoice_id',p_invoice,'reason',p_reason,'labor',p_labor)))),
    null,'00000000-0000-4000-8000-00000000c080'::uuid);
  return v;
end $$;

do $test$
declare
  v_agent constant uuid:='00000000-0000-4000-8000-00000000c080';
  ordinary uuid; generic_owner uuid; reset_event uuid; e_create uuid; e_edit uuid; e_bad uuid;
  j1 uuid; j2 uuid; inv1 uuid; inv2 uuid; replacement uuid; result jsonb;
  default_labor constant jsonb:='[{"work_type":"general","minutes":211,"title":"Fictional labor","description":"Fictional repair"}]';
  create_labor constant jsonb:='[{"work_type":"general","minutes":211,"title":"Fictional labor","description":"Fictional repair","billed_hours":3.25}]';
  edit_labor constant jsonb:='[{"work_type":"general","minutes":211,"title":"Fictional labor","description":"Fictional repair","billed_hours":2.75}]';
  create_scope constant jsonb:='[{"work_type":"general","minutes":211,"billed_hours":3.25}]';
  edit_scope constant jsonb:='[{"work_type":"general","minutes":211,"billed_hours":2.75}]';
  wrong_labor jsonb;
begin
  select event_id into ordinary from foundation.capture_event_internal('o8-chat','fictional:billing-override:ordinary',
    'SYNTHETIC FICTION: invoice setup','{"synthetic":true}'::jsonb,null,v_agent);
  select event_id into generic_owner from foundation.capture_event_internal('owner_confirmation','fictional:billing-override:generic',
    'SYNTHETIC FICTION: unrelated owner decision','{"synthetic":true}'::jsonb,null,v_agent);
  select event_id into reset_event from foundation.capture_event_internal('owner_confirmation','fictional:billing-override:reset',
    'SYNTHETIC FICTION: use the normal rounding again','{"synthetic":true}'::jsonb,null,v_agent);
  j1:=pg_temp.o8_job('override-default','2026-11-23',211);
  j2:=pg_temp.o8_job('override-create','2026-11-23',211);
  inv1:=office.draft_invoice(j1,'fictional-override-1','Fictional billing 1',array['Fictional client'],default_labor,ordinary);
  if finance.invoice_total(inv1) is distinct from 140.00
     or not exists(select 1 from office.invoice_line where invoice_id=inv1 and minutes=211 and quantity=4 and billing_override_event_id is null) then
    raise exception 'Billing override: default rounding changed';
  end if;
  begin
    perform office.draft_invoice(j2,'fictional-override-2','Fictional billing 2',array['Fictional client'],create_labor,ordinary);
    raise exception 'Billing override: ordinary event accepted';
  exception when sqlstate '22023' then null; end;
  begin
    perform office.draft_invoice(j2,'fictional-override-2','Fictional billing 2',array['Fictional client'],create_labor,generic_owner);
    raise exception 'Billing override: unscoped owner event accepted';
  exception when sqlstate '22023' then null; end;
  e_bad:=pg_temp.billing_confirmation('wrong-job',j1,null,create_scope);
  begin
    perform office.draft_invoice(j2,'fictional-override-2','Fictional billing 2',array['Fictional client'],create_labor,e_bad);
    raise exception 'Billing override: other job accepted';
  exception when sqlstate '22023' then null; end;
  e_create:=pg_temp.billing_confirmation('create',j2,null,create_scope);
  begin
    perform office.draft_invoice(j2,'fictional-override-2','Fictional billing 2',array['Fictional client'],
      jsonb_set(create_labor,'{0,billed_hours}','3.5'),e_create);
    raise exception 'Billing override: changed quantity accepted';
  exception when sqlstate '22023' then null; end;
  inv2:=office.draft_invoice(j2,'fictional-override-2','Fictional billing 2',array['Fictional client'],create_labor,e_create);
  if finance.invoice_total(inv2) is distinct from 113.75
     or not exists(select 1 from office.invoice_line where invoice_id=inv2 and minutes=211 and quantity=3.25
          and rate=35 and billing_override_event_id=e_create)
     or (office.invoice_payload(inv2)#>>'{items,0,qty}')::numeric is distinct from 3.25 then
    raise exception 'Billing override: explicit creation amount/provenance';
  end if;

  -- A valid scoped event cannot falsify actual minutes.
  wrong_labor:=jsonb_set(edit_labor,'{0,minutes}','210');
  e_bad:=pg_temp.billing_confirmation('wrong-minutes',j1,inv1,jsonb_set(edit_scope,'{0,minutes}','210'));
  begin
    perform office.edit_invoice(inv1,jsonb_build_array(jsonb_build_object('op','set_labor','labor',wrong_labor)),e_bad);
    raise exception 'Billing override: wrong actual minutes accepted';
  exception when sqlstate '22023' then null; end;
  e_bad:=pg_temp.billing_confirmation('invalid-quantity',j1,inv1,jsonb_set(edit_scope,'{0,billed_hours}','0'));
  begin
    perform office.edit_invoice(inv1,jsonb_build_array(jsonb_build_object('op','set_labor','labor',jsonb_set(edit_labor,'{0,billed_hours}','0'))),e_bad);
    raise exception 'Billing override: zero hourly quantity accepted';
  exception when sqlstate '22023' then null; end;

  e_edit:=pg_temp.billing_confirmation('edit',j1,inv1,edit_scope);
  begin
    perform office.edit_invoice(inv2,jsonb_build_array(jsonb_build_object('op','set_labor','labor',edit_labor)),e_edit);
    raise exception 'Billing override: cross invoice replay accepted';
  exception when sqlstate '22023' then null; end;
  begin
    perform office.edit_invoice(inv1,jsonb_build_array(jsonb_build_object('op','set_labor','labor',edit_labor),
      '{"op":"add","kind":"FLAT","title":"Extra","amount":12}'::jsonb),e_edit);
    raise exception 'Billing override: scoped confirmation used for another operation';
  exception when sqlstate '22023' then null; end;
  result:=office.edit_invoice(inv1,jsonb_build_array(jsonb_build_object('op','set_labor','labor',edit_labor)),e_edit);
  if result->>'status' is distinct from 'EDITED' or (result->>'total_after')::numeric is distinct from 96.25
     or not exists(select 1 from office.invoice_line where invoice_id=inv1 and minutes=211 and quantity=2.75
           and rate=35 and billing_override_event_id=e_edit)
     or not exists(select 1 from office.invoice_line_change where invoice_id=inv1 and source_event_id=e_edit
           and op='ADD' and after->>'billing_override_event_id'=e_edit::text)
     or (select counted_minutes from work.job_hours(j1)) is distinct from 211
     or (select counted_minutes from work.job_hours(j2)) is distinct from 211 then
    raise exception 'Billing override: edit amount, audit, or Work changed';
  end if;
  result:=office.edit_invoice(inv1,jsonb_build_array(jsonb_build_object('op','set_labor','labor',edit_labor)),e_edit);
  if result->>'status' is distinct from 'DUPLICATE' or finance.invoice_total(inv1) is distinct from 96.25 then
    raise exception 'Billing override: replay';
  end if;
  -- Sent invoices stay immutable; the existing reissue path preserves source.
  perform office.release_invoice(inv1,ordinary);
  perform office.set_invoice_recipients(inv1,array['client@example.test'],array[]::text[],ordinary);
  perform office.record_invoice_sent(inv1,clock_timestamp(),ordinary);
  begin
    perform office.edit_invoice(inv1,jsonb_build_array(jsonb_build_object('op','set_labor','labor',edit_labor)),e_edit);
    raise exception 'Billing override: sent invoice edited';
  exception when sqlstate '22023' then null; end;
  replacement:=office.reissue_invoice(inv1,'{"reason":"Fictional correction to recipient"}',generic_owner);
  if not exists(select 1 from office.invoice_line where invoice_id=replacement and quantity=2.75 and minutes=211
                and billing_override_event_id=e_edit) then
    raise exception 'Billing override: reissue lost owner provenance';
  end if;
  perform office.edit_invoice(replacement,jsonb_build_array(jsonb_build_object('op','set_labor','labor',default_labor)),reset_event);
  if finance.invoice_total(replacement) is distinct from 140
     or not exists(select 1 from office.invoice_line where invoice_id=replacement and quantity=4 and billing_override_event_id is null)
     or not exists(select 1 from office.invoice_line_change where invoice_id=replacement and op='REMOVE'
                   and before->>'billing_override_event_id'=e_edit::text) then
    raise exception 'Billing override: reverting to default or audit failed';
  end if;
  if length(foundation.contract('office.invoices')::text)>2500 then
    raise exception 'Billing override: contract exceeds R2 budget';
  end if;
  raise notice 'OFFICE BILLING OVERRIDE PASS';
end;
$test$;
