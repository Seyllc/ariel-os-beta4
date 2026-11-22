-- Gate O3 acceptance: an invoice from Work's confirmed hours, the rate card
-- and rule O-03. Synthetic data only. Run after sql/026.
do $o3$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-00000000c015';
 v_s uuid; v_e uuid; v_e2 uuid; v_own uuid; v_job uuid; v_job2 uuid; v_job3 uuid;
 v_inv uuid; v_inv3 uuid; v_doc uuid; v_case uuid; v_p jsonb; v_bad jsonb; v_r text; v_before bigint;
 ja jsonb;
begin
 v_s:=identity.register('site','Fictional Elm Court');
 perform identity.register('unit','4B',v_s);
 select event_id into v_e from foundation.capture_event_internal('o3-chat','fictional:o3:job1',
   'SYNTHETIC FICTION: fixed the sink and a cabinet door, 9 to 11:30','{"synthetic":true}'::jsonb,null,v_agent);
 ja:=jsonb_build_object('system','portal','ref','o3-1','title','Sink and cabinet','site','Fictional Elm Court','unit','4B');
 perform foundation.submit_interpretation(v_e,'fictional:o3:job1:1','Agent I (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: job 1','job',ja||'{"state":{"state":"IN_PROGRESS"}}',
     'visit',jsonb_build_object('key','v1','state','DONE','start','2027-04-03T09:00:00-06:00','end','2027-04-03T11:30:00-06:00'),
     'time_marks',jsonb_build_array(
       jsonb_build_object('visit_key','v1','kind','ARRIVAL','at','2027-04-03T09:00:00-06:00','origin','STATED'),
       jsonb_build_object('visit_key','v1','kind','DEPARTURE','at','2027-04-03T11:30:00-06:00','origin','STATED'))));
 select job_id into v_job from work.job_current where system='portal' and ref='o3-1';
 select counted_minutes into v_before from work.job_hours(v_job);
 if v_before<>150 then raise exception 'O3 FAIL: setup hours %',v_before; end if;

 -- 1. The rate card is the owner's decision; append-only.
 if office.rate_on('hvac','2027-04-03')<>50 or office.rate_on('plumbing','2027-04-03')<>45
    or office.rate_on('general','2027-04-03')<>35 or (select count(*) from office.rate)<>6 then
   raise exception 'O3 FAIL: rate card';
 end if;
 begin perform office.rate_on('hvac','2026-10-01'); raise exception 'O3 FAIL: rate guessed before the card';
 exception when sqlstate '22023' then null; end;
 begin update office.rate set hourly_rate=99 where work_type='hvac'; raise exception 'O3 FAIL: rate updated';
 exception when sqlstate '55000' then null; end;
 raise notice 'O3 RATES PASS: 6 rates from O-02; none before the card (asked, not guessed); append-only';

 -- 2. The draft splits exactly the confirmed minutes; the rate is never typed.
 perform office.set_issuer('Fictional Contractor',array['1 Example St','Austin, Texas, 78701, United States','5550000000','contractor@example.test'],v_e);
 foreach v_bad in array array[
   '[{"work_type":"plumbing","minutes":90,"title":"Sink"}]',
   '[{"work_type":"plumbing","minutes":90,"title":"Sink"},{"work_type":"general","minutes":90,"title":"Door"}]',
   '[{"work_type":"roofing_typo","minutes":150,"title":"Sink"}]',
   '[]']::jsonb[] loop
   begin
     perform office.draft_invoice(v_job,'fictional-invoice-o3-1','100 Fictional Elm 4B',array['Fictional Manager'],v_bad,v_e);
     raise exception 'O3 FAIL: bad labor accepted %',v_bad;
   exception when sqlstate '22023' then null; end;
 end loop;
 v_inv:=office.draft_invoice(v_job,'fictional-invoice-o3-1','100 Fictional Elm 4B',array['Fictional Manager','2 Example Rd'],
   '[{"work_type":"plumbing","minutes":90,"title":"Plumbing Repair Service (Labor x hour)","description":"Replaced the P-trap."},
     {"work_type":"general","minutes":60,"title":"Cabinet Door Repair (Labor x hour)","rate":999}]',v_e,
   '[{"title":"Materials & Supplies","description":"P-trap and hinges.","amount":38.40}]','Sink and cabinet');
 v_p:=office.invoice_payload(v_inv);
 if v_p->>'number' not like 'INV-_____-100 Fictional Elm 4B' or v_p->>'title'<>'100 FICTIONAL ELM 4B'
    or (v_p->>'total')::numeric<>140.90
    or v_p#>'{items,0}'<>'{"qty": 1.50, "rate": 45.00, "title": "Plumbing Repair Service (Labor x hour)", "description": "Replaced the P-trap."}'::jsonb
    or (v_p#>>'{items,1,rate}')::numeric<>35
    or v_p->'issuer'->>'name'<>'Fictional Contractor' or (v_p->>'released')::boolean then
   raise exception 'O3 FAIL: payload %',v_p;
 end if;
 if (select counted_minutes from work.job_hours(v_job))<>v_before
    or (select internal_state from work.job_current where job_id=v_job)<>'IN_PROGRESS' then
   raise exception 'O3 FAIL: Work changed by Office';
 end if;
 begin perform office.draft_invoice(v_job,'fictional-invoice-o3-1b','x',array['x'],
         '[{"work_type":"plumbing","minutes":150,"title":"x"}]',v_e);
   raise exception 'O3 FAIL: second invoice for the same job';
 exception when sqlstate '23505' then null; end;
 raise notice 'O3 DRAFT PASS: labor must split the 150 confirmed minutes; unknown type refused; typed rate ignored (45 and 35 from the card); total 140.90; Work unchanged';

 -- 3. Unconfirmed hours stop the draft.
 select event_id into v_e2 from foundation.capture_event_internal('o3-sms','fictional:o3:job2',
   'SYNTHETIC FICTION: [10:05] here | [12:10] done','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e2,'fictional:o3:job2:1','Agent I (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: job 2',
     'job',jsonb_build_object('system','portal','ref','o3-2','title','Outlet','site','Fictional Elm Court','unit','4B','state','{"state":"DONE"}'::jsonb),
     'visit',jsonb_build_object('key','v1','state','DONE','start','2027-04-04T10:00:00-06:00','end','2027-04-04T12:30:00-06:00'),
     'time_marks',jsonb_build_array(
       jsonb_build_object('visit_key','v1','kind','ARRIVAL','at','2027-04-04T10:05:00-06:00','origin','MESSAGE_TIME','basis','"here"'),
       jsonb_build_object('visit_key','v1','kind','DEPARTURE','at','2027-04-04T12:10:00-06:00','origin','MESSAGE_TIME','basis','"done"'))));
 select job_id into v_job2 from work.job_current where system='portal' and ref='o3-2';
 -- An earlier visit of the same job has stated (counted) hours: 60 minutes.
 select event_id into v_e2 from foundation.capture_event_internal('o3-chat','fictional:o3:job2-v0',
   'SYNTHETIC FICTION: first visit 8 to 9','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e2,'fictional:o3:job2-v0:1','Agent I (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: job 2 first visit',
     'job',jsonb_build_object('system','portal','ref','o3-2','site','Fictional Elm Court','unit','4B'),
     'visit',jsonb_build_object('key','v0','state','DONE','start','2027-04-02T08:00:00-06:00','end','2027-04-02T09:00:00-06:00'),
     'time_marks',jsonb_build_array(
       jsonb_build_object('visit_key','v0','kind','ARRIVAL','at','2027-04-02T08:00:00-06:00','origin','STATED'),
       jsonb_build_object('visit_key','v0','kind','DEPARTURE','at','2027-04-02T09:00:00-06:00','origin','STATED'))));
 if (select counted_minutes from work.job_hours(v_job2))<>60 then raise exception 'O3 FAIL: job 2 setup'; end if;
 -- Labor matches the 60 counted minutes, but another visit still waits: refused.
 begin perform office.draft_invoice(v_job2,'fictional-invoice-o3-2','x',array['x'],
         '[{"work_type":"electrical","minutes":60,"title":"Outlet"}]',v_e2);
   raise exception 'O3 FAIL: draft with unconfirmed hours';
 exception when sqlstate '22023' then null; end;
 -- The owner answers; nothing stays waiting for other tests.
 for v_r in select time_mark_id::text from work.time_mark_inbox() t join work.visit_current c on c.visit_id=t.visit_id
              where c.job_id=v_job2 loop
   select event_id into v_own from foundation.capture_event_internal('owner_confirmation','fictional:o3:conf-'||v_r,
     'sí',jsonb_build_object('synthetic',true,'owner_confirmation',jsonb_build_object('time_mark_id',v_r,'answer','YES')),null,v_agent);
   perform work.decide_time_mark(v_r::uuid,v_own);
 end loop;
 if (select pending_marks from work.job_hours(v_job2))<>0 then raise exception 'O3 FAIL: confirmations'; end if;
 raise notice 'O3 UNCONFIRMED PASS: message-time marks waiting for the owner stop the draft; once confirmed they count';

 -- 4. Rule O-03: not sent until the job is DONE (or the owner overrides).
 select office_doc into v_doc from (select office.add_document('fictional-invoice-o3-1-pdf','INVOICE','Invoice PDF',v_e) office_doc) t;
 select case_id into v_case from office.invoice where id=v_inv;
 perform office.link_document(v_case,v_doc,'invoice',v_e);
 perform office.add_version(v_doc,repeat('e',64),'INV-00101.pdf','application/pdf','APPROVED',v_e);
 perform office.record_milestone(v_case,'PREPARED','2027-04-05T10:00:00-06:00',v_e,v_doc,1);
 if (select status from office.invoice_status where invoice_id=v_inv)<>'HELD'
    or (foundation.index('office')#>>'{areas,0,n,invoices_held}')::int<1 then
   raise exception 'O3 FAIL: held invoice not visible';
 end if;
 begin perform office.release_invoice(v_inv,v_e); raise exception 'O3 FAIL: released before DONE';
 exception when sqlstate '22023' then null; end;
 begin perform office.release_invoice(v_inv,v_e,'agent says so'); raise exception 'O3 FAIL: override without the owner';
 exception when sqlstate '22023' then null; end;
 begin perform office.record_milestone(v_case,'SUBMITTED','2027-04-05T11:00:00-06:00',v_e,v_doc,1);
   raise exception 'O3 FAIL: sent before release';
 exception when sqlstate '22023' then null; end;
 select event_id into v_e from foundation.capture_event_internal('o3-chat','fictional:o3:job1-done',
   'SYNTHETIC FICTION: job finished','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e,'fictional:o3:job1-done:1','Agent I (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: done','job',ja||'{"state":{"state":"DONE"}}'));
 if office.release_invoice(v_inv,v_e)<>'JOB_DONE' or office.release_invoice(v_inv,v_e)<>'DUPLICATE' then
   raise exception 'O3 FAIL: release after DONE';
 end if;
 perform office.record_milestone(v_case,'SUBMITTED','2027-04-05T11:00:00-06:00',v_e,v_doc,1,null,'Gmail draft sent by the owner');
 if (select status||'/'||last_milestone from office.invoice_status where invoice_id=v_inv)<>'RELEASED/SUBMITTED' then
   raise exception 'O3 FAIL: status after sending';
 end if;
 -- The owner may override for an unfinished job, with a reason.
 select event_id into v_e2 from foundation.capture_event_internal('o3-chat','fictional:o3:job3',
   'SYNTHETIC FICTION: first stage done','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e2,'fictional:o3:job3:1','Agent I (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: job 3',
     'job',jsonb_build_object('system','portal','ref','o3-3','title','Fence','site','Fictional Elm Court','unit','4B','state','{"state":"WAITING","reason":"tenant blocked access"}'::jsonb),
     'visit',jsonb_build_object('key','v1','state','DONE','start','2027-04-06T08:00:00-06:00','end','2027-04-06T09:00:00-06:00'),
     'time_marks',jsonb_build_array(
       jsonb_build_object('visit_key','v1','kind','ARRIVAL','at','2027-04-06T08:00:00-06:00','origin','STATED'),
       jsonb_build_object('visit_key','v1','kind','DEPARTURE','at','2027-04-06T09:00:00-06:00','origin','STATED'))));
 select job_id into v_job3 from work.job_current where system='portal' and ref='o3-3';
 v_inv3:=office.draft_invoice(v_job3,'fictional-invoice-o3-3','300 Fictional Elm',array['Fictional Manager'],
   '[{"work_type":"general","minutes":60,"title":"Fence repair, stage 1"}]',v_e2);
 select event_id into v_own from foundation.capture_event_internal('owner_confirmation','fictional:o3:override',
   'sí, cóbrale la primera etapa','{"synthetic":true}'::jsonb,null,v_agent);
 if office.release_invoice(v_inv3,v_own,'Stage 1 agreed with the manager')<>'OWNER_OVERRIDE'
    or (select reason from office.invoice_release where invoice_id=v_inv3)<>'Stage 1 agreed with the manager' then
   raise exception 'O3 FAIL: owner override';
 end if;
 raise notice 'O3 RULE PASS: held while the job is not DONE (no release, no override by an agent, no sending); DONE releases once; the owner can override with a reason';
 raise notice 'O3 PASS: invoice from Work - rate card, confirmed hours only, client layout payload, rule O-03';
end;
$o3$;
