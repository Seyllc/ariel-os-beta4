-- Gate O1 acceptance: Office cases and documents. Synthetic data only.
-- Run after sql/024.
create or replace function pg_temp.browse_rows(r jsonb) returns setof jsonb language sql immutable as $f$
  select (select jsonb_object_agg(c.value #>> '{}',x.value->((c.ordinality-1)::int))
            from jsonb_array_elements(r->'cols') with ordinality c)||coalesce(r->'same','{}'::jsonb)
    from jsonb_array_elements(coalesce(r->'rows','[]'::jsonb)) x
$f$;
do $o1$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-00000000c013';
 v_e uuid; v_e2 uuid; v_e3 uuid; v_e4 uuid; v_real uuid; v_none uuid;
 v_case uuid; v_legal uuid; v_d1 uuid; v_d2 uuid; v_d3 uuid; v_d4 uuid; v_req uuid; v_n integer; v_r jsonb; v_t text;
 h1 constant text:=repeat('a',64); h2 constant text:=repeat('b',64); h3 constant text:=repeat('c',64);
begin
 -- 1. Registered where agents look.
 if not exists(select 1 from jsonb_array_elements(foundation.index()->'domains') d where d.value->>'domain'='office')
    or not exists(select 1 from jsonb_array_elements(foundation.index('office')->'areas') a where a.value->>'area'='office.cases')
    or foundation.index('office')#>>'{areas,0,browse}'<>'true'
    or not (foundation.contract('office.cases')->'affected_by' ?& array['work.jobs','work.hours'])
    or foundation.contract('office.cases')#>>'{contract,owner}' not like 'Office owns the paper process%' then
   raise exception 'O1 FAIL: registration';
 end if;
 raise notice 'O1 REGISTERED PASS: office domain in R1, counts in index(office), effects from work.jobs and work.hours in R2';

 -- 2. Evidence: synthetic or a pilot that covers office; W6 does not.
 select event_id into v_e from foundation.capture_event_internal('o1-note','fictional:o1:open',
   'SYNTHETIC FICTION: open a certification case','{"synthetic":true}'::jsonb,null,v_agent);
 select event_id into v_none from foundation.capture_event_internal('o1-note','fictional:o1:plain',
   'no marker','{}'::jsonb,null,v_agent);
 begin perform office.open_case('o1-bad','OTHER','x',v_none);
   raise exception 'O1 FAIL: unmarked evidence accepted';
 exception when sqlstate '22023' then null; end;
 if exists(select 1 from foundation.pilot where pilot='W6' and closed_at is null and not 'office'=any(domains)) then
   select event_id into v_real from foundation.capture_event_internal('o1-note','o1test:w6',
     'real-shaped','{"pilot":"W6"}'::jsonb,null,v_agent);
   begin perform office.open_case('o1-w6','OTHER','x',v_real);
     raise exception 'O1 FAIL: W6 (work + identity) event wrote to Office';
   exception when sqlstate '22023' then null; end;
 end if;
 raise notice 'O1 EVIDENCE PASS: an unmarked event and a W6 pilot event cannot write Office';

 -- 3. A case, three documents, versions by content; keys replay.
 v_case:=office.open_case('fictional-cert-epa608','CERTIFICATION','Fictional HVAC certification',v_e,
   'Get the fictional certification','Fictional Certifying Board');
 if office.open_case('fictional-cert-epa608','CERTIFICATION','Fictional HVAC certification',v_e)<>v_case then
   raise exception 'O1 FAIL: case key replay';
 end if;
 begin perform office.open_case('fictional-cert-epa608','OTHER','Another',v_e);
   raise exception 'O1 FAIL: case key reused';
 exception when sqlstate '23505' then null; end;
 v_d1:=office.add_document('fictional-cert-application','FORM','Application form',v_e);
 v_d2:=office.add_document('fictional-cert-training','CERTIFICATE','Training certificate',v_e);
 v_d3:=office.add_document('fictional-photo-id','PHOTO','Photo for the file',v_e);
 perform office.link_document(v_case,v_d1,'application',v_e);
 perform office.link_document(v_case,v_d2,'supporting evidence',v_e);
 perform office.link_document(v_case,v_d3,'supporting evidence',v_e);
 perform office.link_document(v_case,v_d3,'supporting evidence',v_e);
 if office.add_version(v_d1,h1,'application_v1.pdf','application/pdf','DRAFT',v_e)<>1
    or office.add_version(v_d1,h2,'application_v2.pdf','application/pdf','APPROVED',v_e)<>2
    or office.add_version(v_d1,h1,'application_v1_again.pdf','application/pdf','DRAFT',v_e)<>1
    or office.add_version(v_d2,h3,'training.pdf','application/pdf','SIGNED',v_e)<>1
    or (select documents from office.case_current where case_id=v_case)<>3
    or (select version_no from office.document_current where document_id=v_d1)<>2 then
   raise exception 'O1 FAIL: documents and versions';
 end if;
 begin perform office.add_version(v_d1,'not-a-hash','x.pdf','application/pdf','DRAFT',v_e);
   raise exception 'O1 FAIL: bad hash';
 exception when sqlstate '23514' then null; end;
 raise notice 'O1 DOCUMENTS PASS: 3 documents in one case, 2 versions; the same content is the same version; keys replay, reuse refused';

 -- 4. Prepared, submitted and resolved are different events.
 v_d4:=office.add_document('fictional-other-form','FORM','Not in this case',v_e);
 perform office.add_version(v_d4,h3,'other.pdf','application/pdf','DRAFT',v_e);
 begin perform office.record_milestone(v_case,'PREPARED','2026-12-01T10:00:00-06:00',v_e,v_d4,1);
   raise exception 'O1 FAIL: milestone with a document from another case';
 exception when sqlstate '22023' then null; end;
 begin perform office.record_milestone(v_case,'SUBMITTED','2026-12-02T10:00:00-06:00',v_e,v_d1,2);
   raise exception 'O1 FAIL: submitted without being prepared';
 exception when sqlstate '22023' then null; end;
 begin perform office.record_milestone(v_case,'RESOLVED','2026-12-02T10:00:00-06:00',v_e,null,null,'APPROVED');
   raise exception 'O1 FAIL: resolved before submitted';
 exception when sqlstate '22023' then null; end;
 perform office.record_milestone(v_case,'PREPARED','2026-12-01T10:00:00-06:00',v_e,v_d1,2);
 select event_id into v_e2 from foundation.capture_event_internal('o1-receipt','fictional:o1:submitted',
   'SYNTHETIC FICTION: submission receipt #123','{"synthetic":true}'::jsonb,'2026-12-02T10:00:00-06:00',v_agent);
 perform office.record_milestone(v_case,'SUBMITTED','2026-12-02T10:00:00-06:00',v_e2,v_d1,2,null,'receipt #123');
 if (select last_milestone from office.case_current where case_id=v_case)<>'SUBMITTED'
    or (select state from office.case_current where case_id=v_case)<>'OPEN' then
   raise exception 'O1 FAIL: submitted is not resolved';
 end if;
 begin perform office.record_milestone(v_case,'RESOLVED','2026-12-20T10:00:00-06:00',v_e2);
   raise exception 'O1 FAIL: resolved without an outcome';
 exception when sqlstate '23514' then null; end;
 raise notice 'O1 MILESTONES PASS: another case''s document, submit-before-prepare, resolve-before-submit and resolve-without-outcome refused; submitted stays open';

 -- 5. Requirements block closing; closing a requirement needs other evidence.
 v_req:=office.add_requirement(v_case,'exam-date','DOCUMENT','Confirmation of the exam date',v_e,'2026-12-15T00:00:00-06:00');
 perform office.add_deadline(v_case,'APPOINTMENT','Fictional exam','2027-01-10T09:00:00-06:00',v_e);
 if office.add_requirement(v_case,'exam-date','DOCUMENT','Confirmation of the exam date',v_e)<>v_req then
   raise exception 'O1 FAIL: requirement key replay';
 end if;
 begin perform office.set_case_state(v_case,'CLOSED',v_e2);
   raise exception 'O1 FAIL: closed with an open requirement';
 exception when sqlstate '22023' then null; end;
 begin perform office.close_requirement(v_req,v_e);
   raise exception 'O1 FAIL: requirement closed by its own evidence';
 exception when sqlstate '22023' then null; end;
 select event_id into v_e3 from foundation.capture_event_internal('o1-mail','fictional:o1:exam-date',
   'SYNTHETIC FICTION: exam on January 10','{"synthetic":true}'::jsonb,null,v_agent);
 if office.close_requirement(v_req,v_e3)<>'CLOSED' or office.close_requirement(v_req,v_e3)<>'DUPLICATE' then
   raise exception 'O1 FAIL: requirement closure';
 end if;
 perform office.record_milestone(v_case,'RESOLVED','2027-01-20T10:00:00-06:00',v_e3,null,null,'APPROVED','certificate issued');
 if office.set_case_state(v_case,'CLOSED',v_e3)<>'CLOSED' then raise exception 'O1 FAIL: close'; end if;
 begin perform office.set_case_state(v_case,'OPEN',v_e3);
   raise exception 'O1 FAIL: a closed case reopened';
 exception when sqlstate '22023' then null; end;
 raise notice 'O1 REQUIREMENTS PASS: an open requirement blocks closing; it closes with other evidence, once; a closed case stays closed';

 -- 6. Sensitive cases are counted, never listed; browse rows carry provenance.
 v_legal:=office.open_case('fictional-legal-1','LEGAL','Fictional legal matter',v_e);
 perform office.open_case('fictional-invoice-1','INVOICE','Fictional invoice case',v_e,null,'Fictional Client');
 perform office.set_case_state((select case_id from office.case_current where case_key='fictional-invoice-1'),
   'WAITING',v_e,'job not finished: tenant blocked access');
 v_r:=foundation.browse('office.cases');
 if v_r::text like '%fictional-legal-1%' or v_r::text like '%Fictional legal matter%'
    or not exists(select 1 from pg_temp.browse_rows(v_r) x where x->>'case_key'='fictional-invoice-1' and x->>'state'='WAITING')
    or exists(select 1 from pg_temp.browse_rows(v_r) x where x->>'case_key'='fictional-cert-epa608')
    or not (v_r->'prov' ?& array['origin','at','certainty','ref'])
    or (foundation.index('office')#>>'{areas,0,n,sensitive_cases}')::int<1
    or (select sensitive from office.cases where id=v_legal) is not true then
   raise exception 'O1 FAIL: sensitive or browse %',left(v_r::text,300);
 end if;
 raise notice 'O1 SENSITIVE PASS: a LEGAL case is counted but never listed; browse shows open cases (closed hidden by default) with provenance';

 -- 7. Append-only; the timeline tells the case in order.
 begin update office.cases set title='x' where id=v_case; raise exception 'O1 FAIL: case updated';
 exception when sqlstate '55000' then null; end;
 begin delete from office.document_version where document_id=v_d1; raise exception 'O1 FAIL: version deleted';
 exception when sqlstate '55000' then null; end;
 select string_agg(what,',' order by at) into v_t from office.case_timeline(v_case) where what in ('PREPARED','SUBMITTED','RESOLVED');
 if v_t<>'PREPARED,SUBMITTED,RESOLVED'
    or (select count(*) from office.case_timeline(v_case))<12 then
   raise exception 'O1 FAIL: timeline %',v_t;
 end if;
 raise notice 'O1 PASS: Office cases and documents - versions by content, prepared/submitted/resolved, requirements, sensitive cases, append-only';
end;
$o1$;
