-- Gate O5 acceptance: invoices billed to an Identity person; "Billed To"
-- built from Identity and frozen. Synthetic data only. Run after sql/028.
do $o5$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-00000000c017';
 v_site uuid; v_e uuid; v_e2 uuid; v_org uuid; v_mgr uuid; v_job uuid; v_inv uuid; v_p jsonb; v_s record;
begin
 select event_id into v_e from foundation.capture_event_internal('o5-chat','fictional:o5:contacts',
   'SYNTHETIC FICTION: bill the manager, not the company','{"synthetic":true}'::jsonb,null,v_agent);
 v_site:=identity.register('site','Fictional Aspen Way');
 perform identity.register('unit','7',v_site);
 select entity_id into v_org from identity.register_party('organization','Fictional Realty Co',
   '[{"kind":"email","value":"office@fictional-realty.test"}]','owner_stated',v_e);
 select entity_id into v_mgr from identity.register_party('person','Fictional Manager Ray',
   '[{"kind":"phone","value":"(555) 010-0123"},{"kind":"email","value":"ray@fictional-realty.test"}]','owner_stated',v_e);
 perform identity.assert_relation(v_org,'manages',v_site,'owner_stated',v_e);
 perform identity.assert_relation(v_mgr,'coordinates_for',v_org,'owner_stated',v_e);

 -- 1. Address: contact data of a person or organization; latest wins; never an identifier.
 if identity.set_address(v_mgr,array['10 Example Oaks','Austin, Texas','78701','United States'],v_e)<>'RECORDED'
    or identity.set_address(v_mgr,array['10 Example Oaks','Austin, Texas','78701','United States'],v_e)<>'ALREADY_CURRENT' then
   raise exception 'O5 FAIL: address';
 end if;
 begin perform identity.set_address(v_site,array['x'],v_e); raise exception 'O5 FAIL: address on a site';
 exception when sqlstate '22023' then null; end;
 begin perform identity.set_address(v_mgr,array[''],v_e); raise exception 'O5 FAIL: empty address line';
 exception when sqlstate '22023' then null; end;
 if office.billed_to_block(v_mgr)<>array['Fictional Manager Ray','10 Example Oaks','Austin, Texas','78701','United States',
                                         '(555) 010-0123','ray@fictional-realty.test']
    or exists(select 1 from identity.identifier where value_display like '%Example Oaks%') then
   raise exception 'O5 FAIL: billed-to block %',office.billed_to_block(v_mgr);
 end if;
 raise notice 'O5 ADDRESS PASS: an address for a person (not a site), replay-safe, not an identifier; Billed To = name, address, phone, email';

 -- 2. Suggestion: the coordinator first, then the organization.
 select event_id into v_e2 from foundation.capture_event_internal('o5-sms','fictional:o5:job',
   'SYNTHETIC FICTION: unit 7, 9 to 10','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e2,'fictional:o5:job:1','Agent I (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: job',
     'job',jsonb_build_object('system','portal','ref','o5-1','title','Faucet','site','Fictional Aspen Way','unit','7','state','{"state":"DONE"}'::jsonb),
     'visit',jsonb_build_object('key','v1','state','DONE','start','2027-06-01T09:00:00-05:00','end','2027-06-01T10:00:00-05:00'),
     'time_marks',jsonb_build_array(
       jsonb_build_object('visit_key','v1','kind','ARRIVAL','at','2027-06-01T09:00:00-05:00','origin','STATED'),
       jsonb_build_object('visit_key','v1','kind','DEPARTURE','at','2027-06-01T10:00:00-05:00','origin','STATED'))));
 select job_id into v_job from work.job_current where system='portal' and ref='o5-1';
 if (select array_agg(entity_id order by kind desc) from office.suggest_bill_to(v_job))<>array[v_mgr,v_org]
    or (select why from office.suggest_bill_to(v_job) where entity_id=v_mgr) not like 'coordinates for Fictional Realty Co%' then
   raise exception 'O5 FAIL: suggestion';
 end if;
 raise notice 'O5 SUGGEST PASS: for a site the organization manages, the coordinator and the organization are proposed, with why';

 -- 3. The invoice is billed to the person; the block is frozen.
 perform office.set_issuer('Fictional Contractor',array['1 Example St'],v_e);
 begin perform office.draft_invoice(v_job,'fictional-invoice-o5','700 Fictional Aspen 7',null,
         '[{"work_type":"plumbing","minutes":60,"title":"Faucet"}]',v_e2);
   raise exception 'O5 FAIL: no billed-to accepted';
 exception when sqlstate '22023' then null; end;
 begin perform office.draft_invoice(v_job,'fictional-invoice-o5','700 Fictional Aspen 7',null,
         '[{"work_type":"plumbing","minutes":60,"title":"Faucet"}]',v_e2,'[]',null,array['x'],15,'[]',v_site);
   raise exception 'O5 FAIL: billed to a site';
 exception when sqlstate '22023' then null; end;
 v_inv:=office.draft_invoice(v_job,'fictional-invoice-o5','700 Fictional Aspen 7',null,
   '[{"work_type":"plumbing","minutes":60,"title":"Faucet"}]',v_e2,'[]',null,
   array['Prices reflect labor, experience, tools, and warranty on workmanship.'],15,'[]',v_mgr);
 perform identity.set_address(v_mgr,array['99 New Address St'],v_e2);
 v_p:=office.invoice_payload(v_inv);
 if v_p->'billed_to'<>'["Fictional Manager Ray", "10 Example Oaks", "Austin, Texas", "78701", "United States", "(555) 010-0123", "ray@fictional-realty.test"]'::jsonb
    or (select bill_to_entity_id from office.invoice where id=v_inv)<>v_mgr
    or office.billed_to_block(v_mgr)<>array['Fictional Manager Ray','99 New Address St','(555) 010-0123','ray@fictional-realty.test'] then
   raise exception 'O5 FAIL: frozen block %',v_p->'billed_to';
 end if;
 raise notice 'O5 PASS: invoices billed to an Identity person - address as contact data, suggestion with why, block frozen on the invoice';
end;
$o5$;
