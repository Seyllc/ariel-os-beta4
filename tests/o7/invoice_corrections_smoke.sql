-- Gate O7 acceptance (032): void and reissue, FLAT lines, new relation
-- types, invoice recipients. Synthetic data only. Run after sql/032.
create or replace function pg_temp.o7_job(p_ref text, p_day date, p_minutes integer)
returns uuid language plpgsql as $f$
declare v_agent constant uuid:='00000000-0000-4000-8000-00000000c070';
  v_e uuid; v_start timestamptz; v_i jsonb;
begin
  perform identity.register('site','Fictional Cedar Loop');
  perform identity.register('unit','C-'||p_ref,(select id from identity.entity where kind='site' and normalized_label='fictional cedar loop'));
  v_start:=(p_day::text||' 08:00:00-06')::timestamptz;
  select event_id into v_e from foundation.capture_event_internal('o7-chat','fictional:o7:'||p_ref,
    'SYNTHETIC FICTION: job '||p_ref||' done','{"synthetic":true}'::jsonb,null,v_agent);
  v_i:=jsonb_build_object('domain','work','summary','SYNTHETIC: o7 '||p_ref,
    'job',jsonb_build_object('system','portal','ref','o7-'||p_ref,'title','Fictional job '||p_ref,
          'site','Fictional Cedar Loop','unit','C-'||p_ref,'state','{"state":"DONE"}'::jsonb));
  if p_minutes>0 then
    v_i:=v_i||jsonb_build_object(
      'visit',jsonb_build_object('key','v1','state','DONE','start',v_start,'end',v_start+make_interval(mins=>p_minutes)),
      'time_marks',jsonb_build_array(
        jsonb_build_object('visit_key','v1','kind','ARRIVAL','at',v_start,'origin','STATED'),
        jsonb_build_object('visit_key','v1','kind','DEPARTURE','at',v_start+make_interval(mins=>p_minutes),'origin','STATED')));
  end if;
  perform foundation.submit_interpretation(v_e,'fictional:o7:'||p_ref||':1','Agent V (unverified)',v_i);
  return (select job_id from work.job_current where system='portal' and ref='o7-'||p_ref);
end;
$f$;

do $o7$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-00000000c070';
 v_e uuid; v_own uuid; v_own2 uuid; v_j1 uuid; v_j2 uuid; v_j3 uuid; v_j4 uuid;
 v_a uuid; v_b uuid; v_c uuid; v_d uuid; v_f uuid; v_g uuid; v_org uuid; v_vendor uuid; v_site uuid; v_doc uuid; v_case uuid;
 v_p jsonb; v_st text; v_prop uuid; v_pay uuid; v_num text;
begin
 select event_id into v_e from foundation.capture_event_internal('o7-chat','fictional:o7:setup',
   'SYNTHETIC FICTION: invoices to correct','{"synthetic":true}'::jsonb,null,v_agent);
 select event_id into v_own from foundation.capture_event_internal('owner_confirmation','fictional:o7:owner',
   'SYNTHETIC FICTION: pásala a la empresa','{"synthetic":true}'::jsonb,null,v_agent);
 if not exists(select 1 from office.issuer) then
   perform office.set_issuer('Fictional Contractor',array['1 Example St','Austin, Texas'],v_e);
 end if;
 select entity_id into v_org from identity.register_party('organization','Fictional Cedar Management',
   '[{"kind":"email","value":"books@fictional-cedar.test"}]','owner_stated',v_e);
 perform identity.set_address(v_org,array['9 Example Oaks','Austin, Texas','78701'],v_e);

 -- 1. Never sent: void + reissue keeps the number; the original stays, VOIDED, with its reason.
 v_j1:=pg_temp.o7_job('1','2027-06-07',120);
 v_a:=office.draft_invoice(v_j1,'fictional-invoice-o7-1','Fictional Cedar 1',array['Fictional Coordinator Ann'],
   '[{"work_type":"general","minutes":120,"title":"General repair (Labor x hour)"}]',v_e);
 perform office.release_invoice(v_a,v_e);
 begin perform office.void_invoice(v_a,'wrong client',v_e); raise exception 'O7 FAIL: an agent voided an invoice';
 exception when sqlstate '22023' then null; end;
 begin perform office.reissue_invoice(v_a,'{"bill_to":"00000000-0000-0000-0000-000000000000"}',v_own);
   raise exception 'O7 FAIL: reissue without a reason for an unvoided invoice';
 exception when sqlstate '22023' then null; end;
 begin perform office.reissue_invoice(v_a,'{"reason":"x","lines":[]}',v_own); raise exception 'O7 FAIL: unknown change accepted';
 exception when sqlstate '22023' then null; end;
 v_b:=office.reissue_invoice(v_a,jsonb_build_object('reason','Fictional: bill the company, not the coordinator','bill_to',v_org),v_own);
 if office.reissue_invoice(v_a,jsonb_build_object('reason','again','bill_to',v_org),v_own)<>v_b then
   raise exception 'O7 FAIL: reissue replay';
 end if;
 v_p:=office.invoice_payload(v_b);
 if (select number from office.invoice where id=v_b)<>(select number from office.invoice where id=v_a)
    or (select issued_on from office.invoice where id=v_b)<>(select issued_on from office.invoice where id=v_a)
    or (select case_id from office.invoice where id=v_b)<>(select case_id from office.invoice where id=v_a)
    or v_p->'billed_to'<>to_jsonb(office.billed_to_block(v_org)) or (v_p->>'total')::numeric<>70
    or not (v_p->>'released')::boolean or v_p ? 'voided'
    or (select status from office.invoice_status where invoice_id=v_a)<>'VOIDED'
    or (select status from office.invoice_status where invoice_id=v_b)<>'RELEASED'
    or office.invoice_payload(v_a)#>>'{voided,reason}'<>'Fictional: bill the company, not the coordinator'
    or office.invoice_payload(v_a)#>>'{voided,replaced_by}'<>(v_p->>'number')
    or office.invoice_payload(v_a)->'billed_to'<>'["Fictional Coordinator Ann"]'
    or (select status from finance.invoice_balance(v_a))<>'VOIDED'
    or (select status from finance.invoice_balance(v_b))<>'UNPAID' then
   raise exception 'O7 FAIL: reissue unsent %',v_p;
 end if;
 raise notice 'O7 SAME NUMBER PASS: never sent -> the replacement keeps number, date and case, billed to the company; the original stays VOIDED with its reason; only the owner voids';

 -- One current invoice per job: a new draft is refused; payments go to the replacement only.
 begin perform office.draft_invoice(v_j1,'fictional-invoice-o7-1b','x',array['x'],
         '[{"work_type":"general","minutes":120,"title":"x"}]',v_e);
   raise exception 'O7 FAIL: second current invoice';
 exception when sqlstate '23505' then null; end;
 select payment_id into v_pay from finance.record_payment('Fictional Cedar Management',70,finance.today(),v_e,'CHECK','7001');
 begin perform finance.allocate(v_pay,v_a,70,v_e); raise exception 'O7 FAIL: payment applied to a voided invoice';
 exception when sqlstate '22023' then null; end;
 v_st:=finance.allocate(v_pay,v_b,70,v_e);
 begin perform office.void_invoice(v_b,'Fictional: paid, cannot void',v_own); raise exception 'O7 FAIL: voided a paid invoice';
 exception when sqlstate '22023' then null; end;
 if v_st<>'ALLOCATED' or (select status from finance.invoice_balance(v_b))<>'PAID' then raise exception 'O7 FAIL: replacement payment'; end if;
 raise notice 'O7 CURRENT PASS: one current invoice per job; a voided invoice refuses payments; a paid invoice cannot be voided';

 -- 2. Already sent: the replacement gets a new number.
 v_j2:=pg_temp.o7_job('2','2027-06-08',60);
 v_c:=office.draft_invoice(v_j2,'fictional-invoice-o7-2','Fictional Cedar 2',array['Fictional Coordinator Ann'],
   '[{"work_type":"general","minutes":60,"title":"General repair (Labor x hour)"}]',v_e);
 perform office.release_invoice(v_c,v_e);
 select case_id into v_case from office.invoice where id=v_c;
 v_doc:=office.add_document('fictional-invoice-o7-2-pdf','INVOICE','Invoice PDF',v_e);
 perform office.link_document(v_case,v_doc,'invoice',v_e);
 perform office.add_version(v_doc,repeat('7',64),'INV-o7-2.pdf','application/pdf','APPROVED',v_e);
 perform office.record_milestone(v_case,'PREPARED','2027-06-08T12:00:00-06:00',v_e,v_doc,1);
 perform office.record_milestone(v_case,'SUBMITTED','2027-06-08T13:00:00-06:00',v_e,v_doc,1,null,'Fictional: sent');
 v_num:=(select number from office.invoice where id=v_c);
 v_d:=office.reissue_invoice(v_c,jsonb_build_object('reason','Fictional: sent to the wrong client','bill_to',v_org),v_own);
 if (select number from office.invoice where id=v_d)=v_num
    or (select number from office.invoice where id=v_d) not like 'INV-_____-Fictional Cedar 2'
    or (select issued_on from office.invoice where id=v_d)<>finance.today()
    or (select replaces_invoice_id from office.invoice where id=v_d)<>v_c then
   raise exception 'O7 FAIL: reissue sent';
 end if;
 raise notice 'O7 NEW NUMBER PASS: sent (SUBMITTED) -> the replacement takes a new number and today''s date; it points to the original';

 -- 3. FLAT lines: a job without hours is billed with a fixed price; LABOR without hours is still refused.
 v_j3:=pg_temp.o7_job('3',null,0);
 begin perform office.draft_invoice(v_j3,'fictional-invoice-o7-3','Fictional Cedar 3',array['x'],
         '[{"work_type":"general","minutes":60,"title":"Labor"}]',v_e);
   raise exception 'O7 FAIL: labor without hours';
 exception when sqlstate '22023' then null; end;
 begin perform office.draft_invoice(v_j3,'fictional-invoice-o7-3','Fictional Cedar 3',array['x'],'[]',v_e);
   raise exception 'O7 FAIL: invoice with no lines';
 exception when sqlstate '22023' then null; end;
 begin perform office.draft_invoice(v_j3,'fictional-invoice-o7-3','Fictional Cedar 3',array['x'],'[]',v_e,
         p_flat=>'[{"title":"Cleanout","amount":-1}]');
   raise exception 'O7 FAIL: negative flat line';
 exception when sqlstate '22023' then null; end;
 v_f:=office.draft_invoice(v_j3,'fictional-invoice-o7-3','Fictional Cedar 3',null,'[]',v_e,
   '[{"title":"Disposal fee","amount":25}]',p_bill_to=>v_org,
   p_flat=>'[{"title":"Apartment Cleanout (fixed price)","description":"Emptied the unit.","amount":250}]',
   p_work_date=>'2027-06-09');
 v_st:=office.release_invoice(v_f,v_e);
 v_p:=office.invoice_payload(v_f);
 if v_st<>'JOB_DONE' or (v_p->>'total')::numeric<>275 or v_p#>>'{items,0,title}'<>'Apartment Cleanout (fixed price)'
    or (v_p#>>'{items,0,qty}')::numeric<>1 or (select work_date from office.invoice where id=v_f)<>'2027-06-09'
    or (select string_agg(kind,',' order by line_no) from office.invoice_line where invoice_id=v_f)<>'FLAT,MATERIALS' then
   raise exception 'O7 FAIL: flat-only %',v_p;
 end if;
 -- With hours, FLAT and LABOR mix.
 v_j4:=pg_temp.o7_job('4','2027-06-10',90);
 v_g:=office.draft_invoice(v_j4,'fictional-invoice-o7-4','Fictional Cedar 4',array['x'],
   '[{"work_type":"plumbing","minutes":90,"title":"Plumbing (Labor x hour)"}]',v_e,
   p_flat=>'[{"title":"Water heater install (fixed)","amount":300}]');
 if (select string_agg(kind||':'||(rate*quantity)::numeric(8,2),',' order by line_no) from office.invoice_line where invoice_id=v_g)
    <>'FLAT:300.00,LABOR:67.50' then
   raise exception 'O7 FAIL: flat + labor';
 end if;
 raise notice 'O7 FLAT PASS: no hours -> FLAT 250 + materials 25 = 275 accepted (work date given); LABOR without hours, empty and zero lines refused; FLAT + LABOR mix';

 -- 4. New relation types: inferred stays OPEN; the owner's words create it; kinds are checked.
 select entity_id into v_vendor from identity.register_party('person','Fictional Vendor Max',
   '[{"kind":"phone","value":"(555) 010-0777"}]','owner_stated',v_e);
 select proposal_id,receipt_status into v_prop,v_st from identity.propose_predicate('supplies_for','person|organization','organization',
   'subject sells or supplies services to the organization (fictional)',v_e,'Agent V (unverified)');
 if v_st<>'OPENED' or exists(select 1 from identity.relation_predicate where predicate='supplies_for') then
   raise exception 'O7 FAIL: inferred type not OPEN';
 end if;
 begin perform identity.assert_relation(v_vendor,'supplies_for',v_org,'owner_stated',v_e);
   raise exception 'O7 FAIL: relation with an undecided type';
 exception when sqlstate '22023' or sqlstate '23503' then null; end;
 select event_id into v_own2 from foundation.capture_event_internal('owner_confirmation','fictional:o7:predicate-yes',
   'SYNTHETIC FICTION: sí, créalo',jsonb_build_object('synthetic',true,'owner_confirmation',
     jsonb_build_object('predicate_proposal_id',v_prop,'answer','YES')),null,v_agent);
 begin perform identity.decide_predicate(v_prop,v_e); raise exception 'O7 FAIL: agent decided a type';
 exception when sqlstate '22023' then null; end;
 v_st:=identity.decide_predicate(v_prop,v_own2);
 v_st:=v_st||','||identity.decide_predicate(v_prop,v_own2);
 if v_st<>'ACCEPTED,DUPLICATE' then raise exception 'O7 FAIL: decide type %',v_st; end if;
 select receipt_status into v_st from identity.assert_relation(v_vendor,'supplies_for',v_org,'owner_stated',v_e);
 if v_st<>'RECORDED' then raise exception 'O7 FAIL: relation with the new type'; end if;
 select entity_id into v_site from identity.register_party('organization','Fictional Parts Supplier',
   '[{"kind":"email","value":"parts@fictional-supplier.test"}]','owner_stated',v_e);
 select receipt_status into v_st from identity.assert_relation(v_site,'supplies_for',v_org,'owner_stated',v_e);
 if v_st<>'RECORDED' then raise exception 'O7 FAIL: organization as subject'; end if;
 begin perform identity.assert_relation((select id from identity.entity where kind='site' and normalized_label='fictional cedar loop'),
         'supplies_for',v_org,'owner_stated',v_e);
   raise exception 'O7 FAIL: a site as subject';
 exception when sqlstate '22023' then null; end;
 -- Said by the owner: created at once; the same again is ALREADY_CURRENT; other kinds conflict.
 select receipt_status into v_st from identity.propose_predicate('cleans_for','person','organization','fictional cleaning crew',v_own,'Agent V (unverified)');
 if v_st<>'RECORDED' then raise exception 'O7 FAIL: owner type %',v_st; end if;
 select receipt_status into v_st from identity.propose_predicate('cleans_for','person','organization','fictional cleaning crew',v_e,'Agent V (unverified)');
 if v_st<>'ALREADY_CURRENT' then raise exception 'O7 FAIL: type replay %',v_st; end if;
 begin perform identity.propose_predicate('cleans_for','organization','site','x',v_own,'Agent V (unverified)');
   raise exception 'O7 FAIL: type redefined';
 exception when sqlstate '23505' then null; end;
 select proposal_id into v_prop from identity.propose_relation(v_vendor,'cleans_for',v_org,v_e,'Agent V (unverified)');
 if (select question from identity.proposal where id=v_prop) not like '%tiene la relación «cleans_for»%' then
   raise exception 'O7 FAIL: generic question for a new type';
 end if;
 raise notice 'O7 TYPES PASS: inferred type OPEN until the owner says YES; person|organization subjects; a site refused; owner words create it; redefinition refused; questions name new types';

 -- 5. Recipients, with the owner rule they follow; replays are ALREADY_CURRENT; reissue carries them.
 perform foundation.set_owner_rule('work','fictional_invoice_email','Fictional: invoices to books@, copy to Ann.','Fictional owner rule',v_own);
 v_st:=office.set_invoice_recipients(v_f,array['Books@Fictional-Cedar.test'],array['ann@fictional-cedar.test'],v_e,'work','fictional_invoice_email');
 v_st:=v_st||','||office.set_invoice_recipients(v_f,array['books@fictional-cedar.test'],array['ann@fictional-cedar.test'],v_e,'work','fictional_invoice_email');
 if v_st<>'RECORDED,ALREADY_CURRENT'
    or (select rule_version from office.invoice_recipient_current where invoice_id=v_f)<>1 then
   raise exception 'O7 FAIL: recipients %',v_st;
 end if;
 begin perform office.set_invoice_recipients(v_f,array['not-an-email'],null,v_e); raise exception 'O7 FAIL: bad email';
 exception when sqlstate '22023' then null; end;
 begin perform office.set_invoice_recipients(v_f,array['a@b.test'],null,v_e,'work','no_such_rule'); raise exception 'O7 FAIL: unknown rule';
 exception when sqlstate '22023' then null; end;
 v_b:=office.reissue_invoice(v_f,'{"reason":"Fictional: new reference","reference":"Cleanout"}',v_own);
 if (select to_emails from office.invoice_recipient_current where invoice_id=v_b)<>array['books@fictional-cedar.test']
    or (select reference from office.invoice where id=v_b)<>'Cleanout' then
   raise exception 'O7 FAIL: reissue carries recipients';
 end if;
 raise notice 'O7 RECIPIENTS PASS: to/cc recorded with the rule version, normalized, replay-safe; bad email and unknown rule refused; a reissue carries them';

 -- Registration: office.invoices holds the invoice contract; office.cases keeps the paper process.
 if not (foundation.contract('office.invoices')->'contract' ?& array['draft','release','correct','send'])
    or foundation.contract('office.cases')->'contract' ? 'invoice'
    or not (foundation.contract('office.invoices')->'affects' ? 'finance.payments')
    or (foundation.index('office')->'areas' @> '[{"area":"office.invoices"}]'::jsonb) is not true then
   raise exception 'O7 FAIL: registration';
 end if;
 begin update office.invoice_void set reason='x'; raise exception 'O7 FAIL: void updated';
 exception when sqlstate '55000' then null; end;
 raise notice 'O7 PASS: invoice corrections - void/reissue (same or new number), one current per job, FLAT lines, owner-made relation types, recipients';
end;
$o7$;
