-- Gate O9 acceptance (035): owner-controlled price list with history, and
-- the invoice email built in the database. Synthetic data only. Run after sql/035.
create or replace function pg_temp.o9_job(p_ref text)
returns uuid language plpgsql as $f$
declare v_agent constant uuid:='00000000-0000-4000-8000-00000000c090'; v_e uuid;
begin
  perform identity.register('site','Fictional Pine Hollow');
  perform identity.register('unit','P-'||p_ref,(select id from identity.entity where kind='site' and normalized_label='fictional pine hollow'));
  select event_id into v_e from foundation.capture_event_internal('o9-chat','fictional:o9:'||p_ref,
    'SYNTHETIC FICTION: job '||p_ref||' done','{"synthetic":true}'::jsonb,null,v_agent);
  perform foundation.submit_interpretation(v_e,'fictional:o9:'||p_ref||':1','Agent P (unverified)',
    jsonb_build_object('domain','work','summary','SYNTHETIC: o9 '||p_ref,
      'job',jsonb_build_object('system','portal','ref','o9-'||p_ref,'title','Fictional job '||p_ref,
            'site','Fictional Pine Hollow','unit','P-'||p_ref,'state','{"state":"DONE"}'::jsonb)));
  return (select job_id from work.job_current where system='portal' and ref='o9-'||p_ref);
end;
$f$;

do $o9$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-00000000c090';
 v_e uuid; v_own uuid; v_own2 uuid; v_org uuid; v_j1 uuid; v_j2 uuid; v_a uuid; v_b uuid;
 v_m jsonb; v_st text; r record; v_html text;
begin
 select event_id into v_e from foundation.capture_event_internal('o9-chat','fictional:o9:setup',
   'SYNTHETIC FICTION: prices and email','{"synthetic":true}'::jsonb,null,v_agent);
 select event_id into v_own from foundation.capture_event_internal('owner_confirmation','fictional:o9:owner-prices',
   'SYNTHETIC FICTION: el diagnóstico de cámara cuesta 90','{"synthetic":true}'::jsonb,null,v_agent);
 select event_id into v_own2 from foundation.capture_event_internal('owner_confirmation','fictional:o9:owner-raise',
   'SYNTHETIC FICTION: desde junio sube a 110','{"synthetic":true}'::jsonb,null,v_agent);
 if not exists(select 1 from office.issuer) then
   perform office.set_issuer('Fictional Contractor',array['1 Example St','Austin, Texas','5550100','me@fictional.test'],v_e);
 end if;

 -- 1. No direct inserts; only the owner sets a price; replays and same-date conflicts.
 begin insert into office.charge(code,kind,label,amount,effective_from,source)
       values ('fictional_cam','DIAGNOSTIC','x',1,'2027-01-01','hand'); raise exception 'O9 FAIL: direct charge insert';
 exception when sqlstate '55000' then null; end;
 begin insert into office.rate(work_type,label,hourly_rate,effective_from,source)
       values ('fictional_work','x',1,'2027-01-01','hand'); raise exception 'O9 FAIL: direct rate insert';
 exception when sqlstate '55000' then null; end;
 begin perform office.set_charge('fictional_cam','DIAGNOSTIC','Diagnostic - camera (fictional)',90,'2027-01-01',v_e);
   raise exception 'O9 FAIL: an agent set a price';
 exception when sqlstate '22023' then null; end;
 v_st:=office.set_charge('fictional_cam','DIAGNOSTIC','Diagnostic - camera (fictional)',90,'2027-01-01',v_own);
 v_st:=v_st||','||office.set_charge('fictional_cam','DIAGNOSTIC','Diagnostic - camera (fictional)',90,'2027-01-01',v_own);
 if v_st<>'RECORDED,ALREADY_CURRENT'
    or (select source_event_id from office.charge where code='fictional_cam' and effective_from='2027-01-01')<>v_own then
   raise exception 'O9 FAIL: set_charge %',v_st;
 end if;
 begin perform office.set_charge('fictional_cam','DIAGNOSTIC','Diagnostic - camera (fictional)',95,'2027-01-01',v_own);
   raise exception 'O9 FAIL: same-date price overwritten';
 exception when sqlstate '23505' then null; end;
 v_st:=office.set_rate('fictional_work','Fictional work (fictional)',60,'2027-01-01',v_own,'Fictional rate');
 if v_st<>'RECORDED' or office.rate_on('fictional_work','2027-02-01')<>60 then raise exception 'O9 FAIL: set_rate'; end if;
 raise notice 'O9 WRITE PASS: direct inserts refused; only the owner sets a price (event kept as a key); replay ALREADY_CURRENT; a date is never overwritten; rates too';

 -- 2. A change is a new row from a date; the list shows what is in force and what was before.
 perform office.set_charge('fictional_cam','DIAGNOSTIC','Diagnostic - camera (fictional)',110,'2027-06-01',v_own2);
 select * into r from office.price_list('2027-03-01') where code='fictional_cam';
 if r.amount<>90 or r.previous_amount is not null or r.kind<>'DIAGNOSTIC' or r.unit<>'each' then
   raise exception 'O9 FAIL: list before %',to_jsonb(r);
 end if;
 select * into r from office.price_list('2027-07-01') where code='fictional_cam';
 if r.amount<>110 or r.previous_amount is distinct from 90 or r.previous_from is distinct from '2027-01-01' or r.source not like '%event '||v_own2||'%' then
   raise exception 'O9 FAIL: list after %',to_jsonb(r);
 end if;
 if (select count(*) from office.price_list('2027-07-01','fictional_cam'))<>2
    or (select count(*) from office.price_list('2027-07-01','fictional_cam') where current)<>1
    or (office.charge_on('fictional_cam','2027-05-31')).amount<>90 or (office.charge_on('fictional_cam','2027-06-01')).amount<>110
    or not exists(select 1 from office.price_list('2027-07-01') where price_kind='RATE' and code='fictional_work' and unit='hour') then
   raise exception 'O9 FAIL: history';
 end if;
 perform office.note_price('CHARGE','fictional_cam','2027-01-01','Fictional: the camera rental was included',v_e);
 if (select notes[1] from office.price_list('2027-07-01','fictional_cam') where effective_from='2027-01-01')<>'Fictional: the camera rental was included' then
   raise exception 'O9 FAIL: note';
 end if;
 begin perform office.note_price('CHARGE','fictional_cam','2027-02-02','x',v_e); raise exception 'O9 FAIL: note on a missing row';
 exception when sqlstate '22023' then null; end;
 raise notice 'O9 HISTORY PASS: 90 until May, 110 from June (previous 90 shown); one code lists every version; charge_on follows the dates; notes attach to a row';

 -- 3. The email: built in the database, with what still blocks it.
 select entity_id into v_org from identity.register_party('organization','Fictional Pine Management',
   '[{"kind":"email","value":"books@fictional-pine.test"}]','owner_stated',v_e);
 perform identity.set_address(v_org,array['7 Example Way','Austin, Texas'],v_e);
 v_j1:=pg_temp.o9_job('1');
 v_a:=office.draft_invoice(v_j1,'fictional-invoice-o9-1','Fictional Pine 1',null,'[]',v_e,p_bill_to=>v_org,
   p_charges=>'[{"code":"service_call","description":"Trip to the unit (fictional)."},
                {"code":"fictional_cam","description":"Camera check of the drain <line> & trap (fictional)."}]',p_work_date=>'2027-03-02');
 v_m:=office.invoice_email(v_a);
 if (v_m->>'ready')::boolean or not (v_m->'problems')::text like '%NOT_RELEASED%' or not (v_m->'problems')::text like '%WAITING%'
    or not (v_m->'problems')::text like '%NO_RECIPIENTS%' or v_m ? 'suggested_recipients' then
   raise exception 'O9 FAIL: problems before %',v_m->'problems';
 end if;
 perform office.decide_charge(v_a,1,'APPROVED',v_own);
 perform office.decide_charge(v_a,2,'APPROVED',v_own);
 perform office.release_invoice(v_a,v_e);
 perform office.set_invoice_recipients(v_a,array['books@fictional-pine.test'],array['boss@fictional-pine.test'],v_e);
 v_m:=office.invoice_email(v_a);
 v_html:=v_m->>'html';
 if not (v_m->>'ready')::boolean or v_m->>'subject'<>'Invoice '||(select number from office.invoice where id=v_a)||' from '||(select name from office.issuer order by recorded_at desc limit 1)
    or v_m->'to'<>'["books@fictional-pine.test"]' or v_m->'cc'<>'["boss@fictional-pine.test"]'
    or v_html not like '%>UNPAID<%' or v_html not like '%$125.00%' or v_html not like '%Fictional Pine Management%'
    or v_html not like '%Camera check of the drain &lt;line&gt; &amp; trap (fictional).%' or v_html like '%<line>%'
    or v_html like '%Pay Now%' or v_m->>'text' not like '%Balance Due: $125.00%' or v_m->>'pdf_filename' not like 'INV-%.pdf' then
   raise exception 'O9 FAIL: email ready %',v_m-'html'-'text';
 end if;
 -- The next invoice to the same client suggests the same recipients.
 v_j2:=pg_temp.o9_job('2');
 v_b:=office.draft_invoice(v_j2,'fictional-invoice-o9-2','Fictional Pine 2',null,'[]',v_e,p_bill_to=>v_org,
   p_charges=>'[{"code":"service_call"}]',p_work_date=>'2027-03-03');
 if office.invoice_email(v_b)#>>'{suggested_recipients,to,0}' is distinct from 'books@fictional-pine.test' then
   raise exception 'O9 FAIL: suggested recipients';
 end if;
 raise notice 'O9 EMAIL PASS: not ready until released, charges decided and recipients set; then subject, to/cc, HTML (escaped, no Pay Now) and text; the next invoice to that client suggests the same recipients';

 -- 4. Sent in one step: the invoice closes.
 v_st:=office.record_invoice_sent(v_a,clock_timestamp()-interval '1 minute',v_e,repeat('a',64),'fictional-msg-1');
 v_st:=v_st||','||office.record_invoice_sent(v_a,clock_timestamp(),v_e);
 if v_st<>'SENT,DUPLICATE' or not office.invoice_sent(v_a)
    or not (office.invoice_email(v_a)->'problems')::text like '%ALREADY_SENT%'
    or (select string_agg(kind,',' order by occurred_at,kind) from office.milestone m join office.invoice i on i.case_id=m.case_id where i.id=v_a)<>'PREPARED,SUBMITTED' then
   raise exception 'O9 FAIL: record sent %',v_st;
 end if;
 begin perform office.edit_invoice(v_a,'[{"op":"update","line":1,"description":"late"}]',v_e);
   raise exception 'O9 FAIL: edited after sent';
 exception when sqlstate '22023' then null; end;
 begin perform office.record_invoice_sent(v_b,clock_timestamp(),v_e); raise exception 'O9 FAIL: sent unreleased';
 exception when sqlstate '22023' then null; end;
 if (foundation.index('office')->'areas' @> '[{"area":"office.prices"}]'::jsonb) is not true
    or length(foundation.contract('office.invoices')::text)>2500 or length(foundation.contract('office.prices')::text)>2500 then
   raise exception 'O9 FAIL: registration';
 end if;
 raise notice 'O9 SENT PASS: record_invoice_sent closes it (PREPARED + SUBMITTED, replay DUPLICATE); unreleased or undecided cannot be recorded as sent';
 raise notice 'O9 PASS: owner-controlled prices with history, invoice email from the database, sent in one step';
end;
$o9$;
