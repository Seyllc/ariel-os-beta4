-- Gate O6 acceptance (031): Office as the personal administrative office.
-- Hypothetical cases only (synthetic): a vehicle registration, an LLC annual
-- report, an insurance policy and a school form. Run after sql/031.
do $o6$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-00000000c060';
 v_e uuid; v_e2 uuid; v_own uuid;
 v_car uuid; v_llc uuid; v_ins uuid; v_sch uuid;
 v_doc uuid; v_x uuid; v_x2 uuid; v_d uuid; v_d2 uuid; v_dl uuid; v_di uuid; v_da uuid; v_prop uuid; v_next uuid;
 v_r record; v_b jsonb; v_st text; v_now timestamptz:=clock_timestamp(); v_keys text[];
begin
 select event_id into v_e from foundation.capture_event_internal('o6-chat','fictional:o6:setup',
   'SYNTHETIC FICTION: my paperwork','{"synthetic":true}'::jsonb,null,v_agent);
 select event_id into v_e2 from foundation.capture_event_internal('o6-chat','fictional:o6:later',
   'SYNTHETIC FICTION: an update on my paperwork','{"synthetic":true}'::jsonb,null,v_agent);
 select event_id into v_own from foundation.capture_event_internal('owner_confirmation','fictional:o6:owner',
   'SYNTHETIC FICTION: sí, así es','{"synthetic":true}'::jsonb,null,v_agent);
 v_car:=office.open_case('fictional-o6-car','PERSONAL','Vehicle registration (fictional)',v_e,null,'Fictional County Tax Office');
 v_llc:=office.open_case('fictional-o6-llc','GOVERNMENT','LLC annual report (fictional)',v_e,null,'Fictional Secretary of State');
 v_ins:=office.open_case('fictional-o6-ins','CONTRACT','Truck insurance (fictional)',v_e,null,'Fictional Insurer');
 v_sch:=office.open_case('fictional-o6-school','OTHER','Course enrollment form (fictional)',v_e,null,'Fictional College');

 -- 1. Where the original lives: several locations per version, nothing erased.
 v_doc:=office.add_document('fictional-o6-car-card','CERTIFICATE','Registration card (fictional)',v_e);
 perform office.link_document(v_car,v_doc,'current registration',v_e);
 perform office.add_version(v_doc,repeat('a',64),'registration.pdf','application/pdf','SIGNED',v_e);
 v_st:=office.add_location(v_doc,1,'GDRIVE','drive:fictional-file-id-001',v_e);
 v_st:=v_st||','||office.add_location(v_doc,1,'PHYSICAL','glove box',v_e2);
 v_st:=v_st||','||office.add_location(v_doc,1,'GDRIVE','drive:fictional-file-id-001',v_e2);
 if v_st<>'RECORDED,RECORDED,ALREADY_RECORDED'
    or (select count(*) from office.document_location l join office.document_version v on v.id=l.document_version_id
         where v.document_id=v_doc)<>2 then
   raise exception 'O6 FAIL: locations %',v_st;
 end if;
 begin perform office.add_location(v_doc,2,'GDRIVE','drive:x',v_e); raise exception 'O6 FAIL: location for a missing version';
 exception when sqlstate '22023' then null; end;
 raise notice 'O6 LOCATION PASS: one version in Drive and in the glove box; the same locator replays; a missing version is refused';

 -- 2. What it says: an agent extract stays unconfirmed until the owner confirms (here, correcting it).
 v_x:=office.record_extract(v_doc,1,'{"plate":"FICT-123","expires":"2027-06-30"}','Agent O (unverified)',v_e);
 if office.record_extract(v_doc,1,'{"plate":"FICT-123","expires":"2027-06-30"}','Agent O (unverified)',v_e)<>v_x
    or (select confirmed from office.document_extract_current x join office.document_version v on v.id=x.document_version_id
         where v.document_id=v_doc) then
   raise exception 'O6 FAIL: unconfirmed extract';
 end if;
 begin perform office.confirm_extract(v_x,v_e2); raise exception 'O6 FAIL: an agent confirmed an extract';
 exception when sqlstate '22023' then null; end;
 v_x2:=office.confirm_extract(v_x,v_own,'{"plate":"FICT-128","expires":"2027-06-30"}');
 if office.confirm_extract(v_x,v_own)<>v_x2
    or (select fields->>'plate'||'/'||confirmed from office.document_extract_current x
          join office.document_version v on v.id=x.document_version_id where v.document_id=v_doc)<>'FICT-128/true'
    or (select fields->>'plate' from office.document_extract where id=v_x)<>'FICT-123' then
   raise exception 'O6 FAIL: confirm extract';
 end if;
 raise notice 'O6 EXTRACT PASS: agent extract unconfirmed; an agent cannot confirm; the owner confirms with a correction; the original row stays';

 -- 3. A deadline moves: the new one links to the old one; replays are DUPLICATE; a second outcome conflicts.
 v_dl:=office.add_deadline(v_llc,'FILING','Annual report (fictional)',v_now+interval '10 days',v_e);
 v_da:=office.add_deadline(v_sch,'APPOINTMENT','Advisor meeting (fictional)',v_now+interval '1 day',v_e);
 begin perform office.resolve_deadline(v_da,'MOVED',v_e2); raise exception 'O6 FAIL: MOVED without a date';
 exception when sqlstate '22023' then null; end;
 select new_deadline_id into v_d2 from office.resolve_deadline(v_da,'MOVED',v_e2,v_now-interval '2 days','Fictional: moved earlier, then missed');
 select receipt_status into v_st from office.resolve_deadline(v_da,'MOVED',v_e2,v_now-interval '2 days');
 if v_d2 is null or v_st<>'DUPLICATE'
    or (select replaces_deadline_id from office.deadline where id=v_d2)<>v_da
    or (select open from office.deadline_current where deadline_id=v_da)
    or not (select open from office.deadline_current where deadline_id=v_d2) then
   raise exception 'O6 FAIL: moved deadline';
 end if;
 begin perform office.resolve_deadline(v_da,'MET',v_e2); raise exception 'O6 FAIL: second outcome accepted';
 exception when sqlstate '23505' then null; end;
 raise notice 'O6 MOVED PASS: MOVED needs a date, creates the linked deadline, replays as DUPLICATE; a second outcome is a conflict';

 -- 4. A renewal is met: the next one is proposed, not created, until the owner accepts.
 perform office.set_recurrence(interval '1 year',interval '30 days',v_e,v_car);
 v_d:=office.add_deadline(v_car,'RENEWAL','Registration renewal (fictional)',v_now+interval '20 days',v_e);
 select renewal_proposal_id into v_prop from office.resolve_deadline(v_d,'MET',v_e2,null,'Fictional: renewed online');
 if v_prop is null or (select due_at from office.renewal_proposal where id=v_prop)<>v_now+interval '20 days'+interval '1 year'
    or exists(select 1 from office.deadline where renews_deadline_id=v_d) then
   raise exception 'O6 FAIL: renewal proposal';
 end if;
 begin perform office.decide_renewal(v_prop,'ACCEPTED',v_e2); raise exception 'O6 FAIL: an agent accepted a renewal';
 exception when sqlstate '22023' then null; end;
 if not exists(select 1 from office.agenda(400) where case_key='fictional-o6-car' and item='RENEWAL_TO_CONFIRM') then
   raise exception 'O6 FAIL: renewal to confirm not in the agenda';
 end if;
 select deadline_id into v_next from office.decide_renewal(v_prop,'ACCEPTED',v_own);
 select receipt_status into v_st from office.decide_renewal(v_prop,'ACCEPTED',v_own);
 if v_next is null or v_st<>'DUPLICATE' or (select renews_deadline_id from office.deadline where id=v_next)<>v_d
    or (office.recurrence_for(v_next)).every<>interval '1 year'
    or exists(select 1 from office.agenda(400) where case_key='fictional-o6-car' and item='RENEWAL_TO_CONFIRM') then
   raise exception 'O6 FAIL: accepted renewal';
 end if;
 -- A MET filing without a recurrence proposes nothing.
 select renewal_proposal_id into v_prop from office.resolve_deadline(v_dl,'MET',v_e2);
 if v_prop is not null then raise exception 'O6 FAIL: proposal without a recurrence'; end if;
 v_dl:=office.add_deadline(v_llc,'FILING','Annual report, next year (fictional)',v_now+interval '12 days',v_e2);
 raise notice 'O6 RENEWAL PASS: MET renewal -> next one PROPOSED (+1 year), listed to confirm; only the owner accepts; it inherits the recurrence; no recurrence, no proposal';

 -- 5. The agenda: by date, overdue flagged, renewal notice inside its lead time, sensitive only on request.
 v_di:=office.add_deadline(v_ins,'EXPIRATION','Policy expires (fictional)',v_now+interval '90 days',v_e);
 perform office.set_recurrence(interval '1 year',interval '120 days',v_e,null,v_di);
 perform office.add_requirement(v_sch,'transcript','DOCUMENT','Send the transcript (fictional)',v_e);
 perform office.add_requirement(v_sch,'photo-id','DOCUMENT','Copy of a photo ID (fictional)',v_e,v_now+interval '5 days');
 select array_agg(item||':'||case_key order by due_at nulls last,case_key,item) into v_keys
   from office.agenda(30) where case_key like 'fictional-o6-%';
 if v_keys<>array['DEADLINE:fictional-o6-school','REQUIREMENT:fictional-o6-school','RENEWAL_NOTICE:fictional-o6-ins',
                  'REQUIREMENT:fictional-o6-school'] then
   raise exception 'O6 FAIL: agenda %',v_keys;
 end if;
 select * into v_r from office.agenda(30) where case_key='fictional-o6-school' and item='DEADLINE';
 if not v_r.overdue or v_r.days_left>=0 then raise exception 'O6 FAIL: overdue flag %',to_jsonb(v_r); end if;
 if not exists(select 1 from office.agenda(30,true) where case_key='fictional-o6-llc' and item='DEADLINE')
    or (foundation.index('office')->'areas' @> '[{"area":"office.agenda"}]'::jsonb) is not true
    or ((select x.value from jsonb_array_elements(foundation.index('office')->'areas') x
          where x.value->>'area'='office.agenda')#>>'{n,sensitive_items}')::int<1 then
   raise exception 'O6 FAIL: sensitive on request / registration';
 end if;
 raise notice 'O6 AGENDA PASS: overdue meeting first, then the requirement due in 5 days, the insurance notice (lead time started), the undated requirement; the LLC filing only with include_sensitive';

 -- 6. One case for an agent: everything about it, nothing about the others.
 perform office.add_requirement(v_car,'insurance-card','DOCUMENT','Proof of insurance (fictional)',v_e);
 v_b:=office.case_brief('fictional-o6-car');
 if v_b->>'state'<>'OPEN' or jsonb_array_length(v_b#>'{requirements,open}')<>1
    or jsonb_array_length(v_b->'deadlines')<>2
    or (select count(*) from jsonb_array_elements(v_b->'deadlines') x where x.value->>'outcome'='MET')<>1
    or v_b#>>'{documents,0,extract,fields,plate}'<>'FICT-128' or (v_b#>>'{documents,0,extract,confirmed}')::boolean is not true
    or jsonb_array_length(v_b#>'{documents,0,locations}')<>2
    or jsonb_array_length(v_b->'last_steps')<>10
    or v_b::text like '%fictional-o6-llc%' or v_b::text like '%fictional-o6-ins%' or v_b::text like '%Policy expires%'
    or v_b->>'level'<>'R4' then
   raise exception 'O6 FAIL: case brief %',v_b;
 end if;
 if not exists(select 1 from office.case_timeline(v_car) where what='RENEWAL_ACCEPTED')
    or not exists(select 1 from office.case_timeline(v_sch) where what='DEADLINE_MOVED')
    or not exists(select 1 from office.case_timeline(v_car) where what='EXTRACT_CONFIRMED') then
   raise exception 'O6 FAIL: timeline';
 end if;
 begin update office.deadline_outcome set outcome='MET'; raise exception 'O6 FAIL: outcome updated';
 exception when sqlstate '55000' then null; end;
 raise notice 'O6 BRIEF PASS: case_brief has state, requirements, deadlines with outcomes, documents with location and confirmed extract, the last 10 steps, and no other case';
 raise notice 'O6 PASS: Office personal - locations, extracts the owner confirms, deadline outcomes, proposed renewals, agenda, case brief';
end;
$o6$;
