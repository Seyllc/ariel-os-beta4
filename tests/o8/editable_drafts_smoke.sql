-- Gate O8 acceptance (034): editable draft invoices and charge-only invoices.
-- Synthetic data only. Run after sql/034. Mirrors the 2026-11-24 feedback:
-- an invoice drafted without descriptions (INV-00102) and a charge-only job
-- billed as FLAT (INV-00103).
create or replace function pg_temp.o8_job(p_ref text, p_day date, p_minutes integer)
returns uuid language plpgsql as $f$
declare v_agent constant uuid:='00000000-0000-4000-8000-00000000c080';
  v_e uuid; v_start timestamptz; v_i jsonb;
begin
  perform identity.register('site','Fictional Elm Court');
  perform identity.register('unit','E-'||p_ref,(select id from identity.entity where kind='site' and normalized_label='fictional elm court'));
  v_start:=(p_day::text||' 08:00:00-06')::timestamptz;
  select event_id into v_e from foundation.capture_event_internal('o8-chat','fictional:o8:'||p_ref,
    'SYNTHETIC FICTION: job '||p_ref||' done','{"synthetic":true}'::jsonb,null,v_agent);
  v_i:=jsonb_build_object('domain','work','summary','SYNTHETIC: o8 '||p_ref,
    'job',jsonb_build_object('system','portal','ref','o8-'||p_ref,'title','Fictional job '||p_ref,
          'site','Fictional Elm Court','unit','E-'||p_ref,'state','{"state":"DONE"}'::jsonb));
  if p_minutes>0 then
    v_i:=v_i||jsonb_build_object(
      'visit',jsonb_build_object('key','v1','state','DONE','start',v_start,'end',v_start+make_interval(mins=>p_minutes)),
      'time_marks',jsonb_build_array(
        jsonb_build_object('visit_key','v1','kind','ARRIVAL','at',v_start,'origin','STATED'),
        jsonb_build_object('visit_key','v1','kind','DEPARTURE','at',v_start+make_interval(mins=>p_minutes),'origin','STATED')));
  end if;
  perform foundation.submit_interpretation(v_e,'fictional:o8:'||p_ref||':1','Agent E (unverified)',v_i);
  return (select job_id from work.job_current where system='portal' and ref='o8-'||p_ref);
end;
$f$;

do $o8$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-00000000c080';
 v_e uuid; v_e2 uuid; v_own uuid; v_own2 uuid; v_own3 uuid; v_own4 uuid; v_own5 uuid;
 v_j1 uuid; v_j2 uuid; v_j3 uuid; v_a uuid; v_b uuid; v_c uuid; v_case uuid; v_doc uuid; v_r jsonb; v_st text; v_p jsonb;
begin
 select event_id into v_e from foundation.capture_event_internal('o8-chat','fictional:o8:setup',
   'SYNTHETIC FICTION: invoices to fix','{"synthetic":true}'::jsonb,null,v_agent);
 select event_id into v_e2 from foundation.capture_event_internal('o8-chat','fictional:o8:text',
   'SYNTHETIC FICTION: add the descriptions','{"synthetic":true}'::jsonb,null,v_agent);
 select event_id into v_own from foundation.capture_event_internal('owner_confirmation','fictional:o8:owner-1',
   'SYNTHETIC FICTION: sí, cámbialo','{"synthetic":true}'::jsonb,null,v_agent);
 select event_id into v_own2 from foundation.capture_event_internal('owner_confirmation','fictional:o8:owner-2',
   'SYNTHETIC FICTION: apruebo el cargo','{"synthetic":true}'::jsonb,null,v_agent);
 select event_id into v_own3 from foundation.capture_event_internal('owner_confirmation','fictional:o8:owner-3',
   'SYNTHETIC FICTION: divide la mano de obra','{"synthetic":true}'::jsonb,null,v_agent);
 select event_id into v_own4 from foundation.capture_event_internal('owner_confirmation','fictional:o8:owner-4',
   'SYNTHETIC FICTION: quita todo','{"synthetic":true}'::jsonb,null,v_agent);
 select event_id into v_own5 from foundation.capture_event_internal('owner_confirmation','fictional:o8:owner-5',
   'SYNTHETIC FICTION: agrega otra visita','{"synthetic":true}'::jsonb,null,v_agent);
 if not exists(select 1 from office.issuer) then
   perform office.set_issuer('Fictional Contractor',array['1 Example St','Austin, Texas'],v_e);
 end if;
 -- A fictional diagnostic charge (the real ones live only in hosted). From 035 on,
 -- prices go only through office.set_charge (owner event).
 if to_regprocedure('office.set_charge(text,text,text,numeric,date,uuid,text)') is not null then
   execute 'select office.set_charge($1,$2,$3,$4,$5,$6,$7)' using 'fictional_diag_basic','OTHER','Diagnostic - Level 1 (fictional)',25::numeric,'2026-01-01'::date,v_own,'O8 fixture';
   execute 'select office.set_charge($1,$2,$3,$4,$5,$6,$7)' using 'fictional_diag_mid','OTHER','Diagnostic - Level 2 (fictional)',50::numeric,'2026-01-01'::date,v_own,'O8 fixture';
 else
   insert into office.charge(code,kind,label,amount,effective_from,source)
   values ('fictional_diag_basic','OTHER','Diagnostic - Level 1 (fictional)',25,'2026-01-01','O8 fixture'),
          ('fictional_diag_mid','OTHER','Diagnostic - Level 2 (fictional)',50,'2026-01-01','O8 fixture')
   on conflict do nothing;
 end if;

 -- 1. Charge-only invoice (service call + diagnostic, no hours): accepted. Nothing at all: refused.
 v_j1:=pg_temp.o8_job('1',null,0);
 begin perform office.draft_invoice(v_j1,'fictional-invoice-o8-1','Fictional Elm 1',array['x'],'[]',v_e);
   raise exception 'O8 FAIL: empty invoice';
 exception when sqlstate '22023' then null; end;
 v_a:=office.draft_invoice(v_j1,'fictional-invoice-o8-1','Fictional Elm 1',array['Fictional Manager'],'[]',v_e,
   p_charges=>'[{"code":"service_call"},{"code":"fictional_diag_basic"}]');
 if (select string_agg(kind||':'||charge_code||':'||rate,',' order by line_no) from office.invoice_line where invoice_id=v_a)
    <>'CHARGE:service_call:35.00,CHARGE:fictional_diag_basic:25.00' then
   raise exception 'O8 FAIL: charge-only draft';
 end if;
 raise notice 'O8 CHARGES ONLY PASS: service call + diagnostic, no hours, drafts with both as charges (codes kept); an empty invoice is refused';

 -- 2. Text edits (descriptions forgotten at draft time): any event; decisions kept; logged.
 perform office.decide_charge(v_a,1,'APPROVED',v_own);
 perform office.decide_charge(v_a,2,'APPROVED',v_own);
 v_r:=office.edit_invoice(v_a,'[{"op":"update","line":1,"description":"Trip to the unit (fictional)."},
                               {"op":"update","line":2,"description":"Visual check of the furnace (fictional)."}]',v_e2);
 v_p:=office.invoice_payload(v_a);
 if v_r->>'status'<>'EDITED' or (v_r->>'changes')::int<>2 or (v_r->>'total_after')::numeric<>60
    or v_p#>>'{items,1,description}'<>'Visual check of the furnace (fictional).'
    or (select count(*) from office.charge_decision where invoice_id=v_a)<>2
    or (select count(*) from office.invoice_line_change where invoice_id=v_a and op='UPDATE')<>2
    or (select before->>'description' from office.invoice_line_change where invoice_id=v_a and line_no=1) is not null then
   raise exception 'O8 FAIL: text edit %',v_r;
 end if;
 v_r:=office.edit_invoice(v_a,'[{"op":"update","line":1,"description":"other"}]',v_e2);
 if v_r->>'status'<>'DUPLICATE' or (select description from office.invoice_line where invoice_id=v_a and line_no=1)<>'Trip to the unit (fictional).' then
   raise exception 'O8 FAIL: replay';
 end if;
 raise notice 'O8 TEXT PASS: descriptions added with an agent event, decisions kept, before/after logged; the same event again is DUPLICATE';

 -- 3. Money edits need the owner. A charge with a new code loses its decision; nothing goes out until decided.
 begin perform office.edit_invoice(v_a,'[{"op":"update","line":2,"code":"fictional_diag_mid"}]',v_e);
   raise exception 'O8 FAIL: an agent changed money';
 exception when sqlstate '22023' then null; end;
 begin perform office.edit_invoice(v_a,'[{"op":"update","line":2,"amount":99}]',v_own);
   raise exception 'O8 FAIL: free amount on a charge';
 exception when sqlstate '22023' then null; end;
 v_r:=office.edit_invoice(v_a,'[{"op":"update","line":2,"code":"fictional_diag_mid"}]',v_own);
 if (v_r->>'total_after')::numeric<>85 or (v_r->>'charges_waiting')::int<>1
    or (select title from office.invoice_line where invoice_id=v_a and line_no=2)<>'Diagnostic - Level 2 (fictional)'
    or (select description from office.invoice_line where invoice_id=v_a and line_no=2)<>'Visual check of the furnace (fictional).'
    or exists(select 1 from office.charge_decision where invoice_id=v_a and line_no=2)
    or (select before->'decision'->>'decision' from office.invoice_line_change
         where invoice_id=v_a and line_no=2 and source_event_id=v_own)<>'APPROVED' then
   raise exception 'O8 FAIL: code change %',v_r;
 end if;
 begin perform office.release_invoice(v_a,v_e); raise exception 'O8 FAIL: released with an undecided charge';
 exception when sqlstate '22023' then null; end;
 perform office.decide_charge(v_a,2,'APPROVED',v_own2);
 if office.release_invoice(v_a,v_e)<>'JOB_DONE' then raise exception 'O8 FAIL: release after decision'; end if;
 raise notice 'O8 MONEY PASS: an agent cannot change money; charges take a code, not a free amount; a new code re-prices (85), keeps the description, drops the old decision (logged) and blocks release until decided';

 -- 4. Released but not sent: still a draft. Fix the INV-00103 case (diagnostic billed as FLAT -> charge).
 v_j2:=pg_temp.o8_job('2',null,0);
 v_b:=office.draft_invoice(v_j2,'fictional-invoice-o8-2','Fictional Elm 2',array['Fictional Manager'],'[]',v_e,
   p_charges=>'[{"code":"service_call"}]',p_flat=>'[{"title":"Diagnostic (fictional)","amount":25}]');
 perform office.decide_charge(v_b,1,'APPROVED',v_own);
 perform office.release_invoice(v_b,v_e);
 v_r:=office.edit_invoice(v_b,'[{"op":"remove","line":2},
                               {"op":"add","kind":"CHARGE","code":"fictional_diag_basic","description":"Visual check (fictional)."}]',v_own);
 if (v_r->>'total_after')::numeric<>60 or (v_r->>'charges_waiting')::int<>1
    or (select string_agg(kind||':'||line_no,',' order by line_no) from office.invoice_line where invoice_id=v_b)<>'CHARGE:1,CHARGE:3'
    or not exists(select 1 from office.invoice_release where invoice_id=v_b)
    or (select before->>'kind' from office.invoice_line_change where invoice_id=v_b and op='REMOVE')<>'FLAT' then
   raise exception 'O8 FAIL: released draft fix %',v_r;
 end if;
 -- Sending waits for the new charge's decision.
 select case_id into v_case from office.invoice where id=v_b;
 v_doc:=office.add_document('fictional-invoice-o8-2-pdf','INVOICE','Invoice PDF',v_e);
 perform office.link_document(v_case,v_doc,'invoice',v_e);
 perform office.add_version(v_doc,repeat('8',64),'INV-o8-2.pdf','application/pdf','APPROVED',v_e);
 perform office.record_milestone(v_case,'PREPARED','2027-07-01T12:00:00-06:00',v_e,v_doc,1);
 begin perform office.record_milestone(v_case,'SUBMITTED','2027-07-01T13:00:00-06:00',v_e,v_doc,1);
   raise exception 'O8 FAIL: sent with an undecided charge';
 exception when sqlstate '22023' then null; end;
 perform office.decide_charge(v_b,3,'APPROVED',v_own2);
 perform office.record_milestone(v_case,'SUBMITTED','2027-07-01T13:00:00-06:00',v_e,v_doc,1);
 raise notice 'O8 RELEASED PASS: a released, unsent invoice is still editable (FLAT diagnostic -> charge with its code, line numbers never reused); it cannot be sent while that charge waits';

 -- 5. Sent: never edited, not even text; decide_charge closed too; reissue still works.
 begin perform office.edit_invoice(v_b,'[{"op":"update","line":1,"description":"late"}]',v_e2);
   raise exception 'O8 FAIL: edited a sent invoice';
 exception when sqlstate '22023' then null; end;
 begin perform office.decide_charge(v_b,3,'REJECTED',v_own3); raise exception 'O8 FAIL: decided on a sent invoice';
 exception when sqlstate '22023' then null; end;
 v_c:=office.reissue_invoice(v_b,'{"reason":"Fictional: wrong reference","reference":"Diagnostic"}',v_own3);
 if v_c is null or not office.invoice_sent(v_b) or office.invoice_sent(v_c)
    or (select number from office.invoice where id=v_c)=(select number from office.invoice where id=v_b) then
   raise exception 'O8 FAIL: sent lock / reissue';
 end if;
 raise notice 'O8 SENT PASS: once SUBMITTED nothing is edited or decided; the reissue (new number) is a fresh draft';

 -- 6. Labor resplit with the same rules as draft_invoice.
 v_j3:=pg_temp.o8_job('3','2027-07-02',120);
 v_a:=office.draft_invoice(v_j3,'fictional-invoice-o8-3','Fictional Elm 3',array['Fictional Manager'],
   '[{"work_type":"general","minutes":120,"title":"General repair (Labor x hour)"}]',v_e);
 begin perform office.edit_invoice(v_a,'[{"op":"set_labor","labor":[{"work_type":"general","minutes":60,"title":"A"}]}]',v_own3);
   raise exception 'O8 FAIL: labor not matching the hours';
 exception when sqlstate '22023' then null; end;
 v_r:=office.edit_invoice(v_a,'[{"op":"set_labor","labor":[
     {"work_type":"general","minutes":60,"title":"General repair (Labor x hour)","description":"Patched drywall (fictional)."},
     {"work_type":"plumbing","minutes":60,"title":"Plumbing (Labor x hour)","description":"Replaced trap (fictional)."}]}]',v_own3);
 if (select string_agg(kind||':'||work_type||':'||quantity||':'||rate,',' order by line_no) from office.invoice_line where invoice_id=v_a)
    <>'LABOR:general:1.00:35.00,LABOR:plumbing:1.00:45.00' or (v_r->>'total_after')::numeric<>80 then
   raise exception 'O8 FAIL: set_labor %',v_r;
 end if;
 raise notice 'O8 LABOR PASS: labor is resplit only over the confirmed minutes, at office.rate (35 + 45 = 80)';

 -- 7. Guards: no empty invoice, one service call, no direct writes, voided closed.
 begin perform office.edit_invoice(v_a,'[{"op":"remove","line":2},{"op":"remove","line":3}]',v_own4);
   raise exception 'O8 FAIL: edited to an empty invoice';
 exception when sqlstate '22023' then null; end;
 begin perform office.edit_invoice(v_a,'[{"op":"add","kind":"CHARGE","code":"service_call"},
                                         {"op":"add","kind":"CHARGE","code":"service_call_emergency"}]',v_own5);
   raise exception 'O8 FAIL: two service calls';
 exception when sqlstate '22023' then null; end;
 begin update office.invoice_line set rate=1 where invoice_id=v_a; raise exception 'O8 FAIL: direct update';
 exception when sqlstate '55000' then null; end;
 begin delete from office.charge_decision where invoice_id=v_b; raise exception 'O8 FAIL: direct decision delete';
 exception when sqlstate '55000' then null; end;
 begin update office.invoice_line_change set op='ADD'; raise exception 'O8 FAIL: log updated';
 exception when sqlstate '55000' then null; end;
 begin perform office.edit_invoice(v_b,'[{"op":"update","line":1,"description":"x"}]',v_e);
   raise exception 'O8 FAIL: edited a voided invoice';
 exception when sqlstate '22023' then null; end;
 if not (foundation.contract('office.invoices')->'contract' ? 'edit')
    or length(foundation.contract('office.invoices')::text)>2500 then
   raise exception 'O8 FAIL: contract';
 end if;
 raise notice 'O8 GUARDS PASS: an edit cannot empty the invoice or add a second service call; direct writes to lines, decisions and the log are refused; voided is closed';
 raise notice 'O8 PASS: editable drafts until sent, owner decides money, every change logged, charge-only invoices';
end;
$o8$;
