-- Gate O10 acceptance (039): waived work billed as a FLAT line of 0, and an
-- invoice with no billed line no longer breaks the payload or the email.
-- A $0 invoice reads NO CHARGE, not PAID (040). Synthetic data only. Run after sql/040.
create or replace function pg_temp.o10_job(p_ref text) returns uuid language plpgsql as $f$
declare v_agent constant uuid:='00000000-0000-4000-8000-00000000c0a0'; v_e uuid;
begin
  perform identity.register('site','Fictional Birch Lane');
  perform identity.register('unit','B-'||p_ref,(select id from identity.entity where kind='site' and normalized_label='fictional birch lane'));
  select event_id into v_e from foundation.capture_event_internal('o10-chat','fictional:o10:'||p_ref,
    'SYNTHETIC FICTION: job '||p_ref||' done','{"synthetic":true}'::jsonb,null,v_agent);
  perform foundation.submit_interpretation(v_e,'fictional:o10:'||p_ref||':1','Agent V (unverified)',
    jsonb_build_object('domain','work','summary','SYNTHETIC: o10 '||p_ref,
      'job',jsonb_build_object('system','portal','ref','o10-'||p_ref,'title','Fictional job '||p_ref,
            'site','Fictional Birch Lane','unit','B-'||p_ref,'state','{"state":"DONE"}'::jsonb)));
  return (select job_id from work.job_current where system='portal' and ref='o10-'||p_ref);
end;
$f$;

create or replace function pg_temp.o10_owner(p_ref text) returns uuid language sql as $f$
  select event_id from foundation.capture_event_internal('owner_confirmation','fictional:o10:owner:'||p_ref,
    'SYNTHETIC FICTION: '||p_ref,'{"synthetic":true}'::jsonb,null,'00000000-0000-4000-8000-00000000c0a0'::uuid);
$f$;

do $o10$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-00000000c0a0';
 v_e uuid; v_own uuid; v_j1 uuid; v_j2 uuid; v_a uuid; v_b uuid; v_p jsonb; v_m jsonb;
begin
 select event_id into v_e from foundation.capture_event_internal('o10-chat','fictional:o10:setup',
   'SYNTHETIC FICTION: waived visit','{"synthetic":true}'::jsonb,null,v_agent);
 select event_id into v_own from foundation.capture_event_internal('owner_confirmation','fictional:o10:owner',
   'SYNTHETIC FICTION: factura en cero','{"synthetic":true}'::jsonb,null,v_agent);
 if not exists(select 1 from office.issuer) then
   perform office.set_issuer('Fictional Contractor',array['1 Example St','Austin, Texas'],v_e);
 end if;

 -- 1. A FLAT line of 0 is accepted; negative is refused.
 v_j1:=pg_temp.o10_job('1');
 begin perform office.draft_invoice(v_j1,'fictional-invoice-o10-1','Fictional Birch 1',array['x'],'[]',v_e,
         p_flat=>'[{"title":"Refund","amount":-5}]');
   raise exception 'O10 FAIL: negative flat line';
 exception when sqlstate '22023' then null; end;
 v_a:=office.draft_invoice(v_j1,'fictional-invoice-o10-1','Fictional Birch 1',array['Fictional Birch Mgmt'],'[]',v_e,
   p_flat=>'[{"title":"Pilot relight - service call waived","description":"No charge.","amount":0}]');
 v_p:=office.invoice_payload(v_a);
 if (v_p->>'total')::numeric<>0 or jsonb_array_length(v_p->'items')<>1 or (v_p#>>'{items,0,rate}')::numeric<>0 then
   raise exception 'O10 FAIL: zero flat payload %',v_p;
 end if;
 v_m:=office.invoice_email(v_a);
 if v_m->>'html' not like '%service call waived%' or v_m->>'html' not like '%NO CHARGE%' or v_m->>'html' like '%>PAID<%' then
   raise exception 'O10 FAIL: email body';
 end if;
 raise notice 'O10 ZERO FLAT PASS: FLAT 0 drafts, totals 0 and renders; negative refused';

 -- 2. edit_invoice: FLAT may be set to 0 or added at 0; MATERIALS still needs above 0.
 perform office.edit_invoice(v_a,'[{"op":"add","kind":"FLAT","title":"Courtesy check","amount":0}]',pg_temp.o10_owner('e1'));
 begin perform office.edit_invoice(v_a,'[{"op":"add","kind":"MATERIALS","title":"Part","amount":0}]',pg_temp.o10_owner('e2'));
   raise exception 'O10 FAIL: materials of 0';
 exception when sqlstate '22023' then null; end;
 perform office.edit_invoice(v_a,'[{"op":"add","kind":"MATERIALS","title":"Part","amount":12}]',pg_temp.o10_owner('e3'));
 begin perform office.edit_invoice(v_a,'[{"op":"update","line":3,"amount":0}]',pg_temp.o10_owner('e4'));
   raise exception 'O10 FAIL: materials updated to 0';
 exception when sqlstate '22023' then null; end;
 perform office.edit_invoice(v_a,'[{"op":"update","line":2,"amount":0}]',pg_temp.o10_owner('e5'));
 begin perform office.edit_invoice(v_a,'[{"op":"update","line":2,"amount":-1}]',pg_temp.o10_owner('e6'));
   raise exception 'O10 FAIL: flat updated below 0';
 exception when sqlstate '22023' then null; end;
 if (office.invoice_payload(v_a)->>'total')::numeric<>12 then raise exception 'O10 FAIL: edit totals'; end if;
 raise notice 'O10 EDIT PASS: FLAT add/update at 0; MATERIALS 0 and negatives refused';

 -- 3. Every charge rejected: payload items [] and total 0; the email still renders.
 v_j2:=pg_temp.o10_job('2');
 v_b:=office.draft_invoice(v_j2,'fictional-invoice-o10-2','Fictional Birch 2',array['x'],'[]',v_e,
   p_charges=>'[{"code":"service_call","description":"Waived."}]');
 perform office.decide_charge(v_b,1,'REJECTED',v_own);
 v_p:=office.invoice_payload(v_b);
 if v_p->'items'<>'[]'::jsonb or (v_p->>'total')::numeric<>0 then raise exception 'O10 FAIL: empty payload %',v_p; end if;
 v_m:=office.invoice_email(v_b);
 if v_m->>'subject' is null then raise exception 'O10 FAIL: empty email'; end if;
 raise notice 'O10 PASS: zero-amount FLAT lines and invoices with no billed line';
end;
$o10$;
