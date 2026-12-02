-- Gate X1 acceptance (051): one message that touches several domains.
-- Fictional: "went to the unit, back pain carrying the portable AC, two units
-- of a fictional item in the afternoon". Synthetic data only. Run after 051.
--   1. The visit and its hours land in Work.
--   2. The pain and the use land in Health, linked to each other through the
--      same source event (and to the visit the same way).
--   3. Nothing from Health reaches the invoice or its email.
--   4. Only the domains the message touches are written.
--   5. R1 stays under 3,000 characters and routes by open_when.
do $x1$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-0000000071e1';
 v_e uuid; v_s uuid; v_job uuid; v_pain uuid; v_use uuid; v_inv uuid; v_txt text; v_dom text[]; v_top jsonb;
 ja constant jsonb:='{"system":"internal","ref":"x1-1","title":"Fictional heat and AC","site":"Fictional Juniper Court","unit":"2C"}';
begin
 -- Everything runs inside a block that rolls back, so X1 leaves no invoice,
 -- job or Health row behind for later tests (the invoice tools parity test
 -- enumerates invoices).
 begin
 v_s:=identity.register('site','Fictional Juniper Court');
 perform identity.register('unit','2C',v_s);
 select event_id into v_e from foundation.capture_event_internal('x1-chat','fictional:x1:mixed',
   'SYNTHETIC FICTION: went to Juniper 2C from 10 to 11, hurt my lower back carrying the portable AC, two units of the fictional item at 3pm',
   '{"synthetic":true}'::jsonb,'2033-06-01T17:00:00Z',v_agent);

 -- 1. Work: the visit and its hours.
 perform foundation.submit_interpretation(v_e,'fictional:x1:mixed:work','Agent X1 (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: visit','job',ja,
     'visit',jsonb_build_object('key','v1','state','DONE','start','2033-06-01T10:00:00-05:00','end','2033-06-01T11:00:00-05:00'),
     'time_marks',jsonb_build_array(
       jsonb_build_object('visit_key','v1','kind','ARRIVAL','at','2033-06-01T10:00:00-05:00','origin','STATED'),
       jsonb_build_object('visit_key','v1','kind','DEPARTURE','at','2033-06-01T11:00:00-05:00','origin','STATED'))));
 select job_id into v_job from work.job_current where system='internal' and ref='x1-1';
 if v_job is null or (select counted_minutes from work.job_hours(v_job))<>60 then
   raise exception 'X1 FAIL: the visit or its hours did not land in Work';
 end if;

 -- 2. Health: pain and use from the same event.
 perform health.add_item('fictional-x1','Fictional X1 item','SUBSTANCE','unit',v_e);
 v_pain:=health.log_pain('lower back','2033-06-01T10:30:00-05:00',v_e,6::smallint,p_context=>array['work','lifting']);
 v_use:=health.log_use('fictional-x1',2,'2033-06-01T15:00:00-05:00',v_e,p_context=>array['pain']);
 if (select source_event_id from health.pain_record where id=v_pain)<>v_e
    or (select source_event_id from health.use_record where id=v_use)<>v_e
    or not exists(select 1 from foundation.event_uses(v_e) u where u.used_in like 'work.%')
    or not exists(select 1 from foundation.event_uses(v_e) u where u.used_in like 'health.%') then
   raise exception 'X1 FAIL: pain, use and visit are not linked through the event';
 end if;
 raise notice 'X1 ROUTE PASS: the visit and hours in Work; pain and use in Health; all three linked through one event';

 -- 3. The invoice and its email carry nothing from Health.
 perform office.set_issuer('Fictional Contractor',array['1 Example St','Austin, Texas'],v_e);
 v_inv:=office.draft_invoice(v_job,'fictional-invoice-x1-1','Fictional Juniper 2C',array['Fictional Manager'],
   '[{"work_type":"hvac","minutes":60,"title":"HVAC Diagnostic (Labor x hour)"}]',v_e);
 v_txt:=lower(office.invoice_payload(v_inv)::text||office.invoice_email(v_inv)::text);
 if v_txt ~ '(fictional-x1|fictional x1 item|lower back|lifting|craving|pain)' then
   raise exception 'X1 FAIL: Health leaked into the invoice or its email';
 end if;
 raise notice 'X1 OUTPUT PASS: the invoice and its email carry only Work';

 -- 4. Only the touched domains were written.
 select array_agg(distinct split_part(u.used_in,'.',1)) into v_dom from foundation.event_uses(v_e) u;
 if not (v_dom <@ array['foundation','identity','work','office','health'])
    or v_dom && array['therapy','personal','finance'] then
   raise exception 'X1 FAIL: the message wrote outside the domains it touches (%)',v_dom;
 end if;
 raise notice 'X1 SCOPE PASS: written in %, nothing in Therapy, Personal or Finance',v_dom;

 -- 5. R1: small, routes by open_when, purpose only at the domain level.
 v_top:=foundation.index();
 if length(v_top::text)>3000
    or exists(select 1 from jsonb_array_elements(v_top->'domains') d
               where d.value ? 'for' or (d.value->>'areas'<>'on request' and not d.value ? 'open_when'))
    or foundation.index('health')->>'for' is null then
   raise exception 'X1 FAIL: R1 shape or size (% chars)',length(v_top::text);
 end if;
 raise notice 'X1 PASS: mixed message routed by domain, linked by event, no leak to the invoice, R1 % chars (051)',length(v_top::text);
 raise exception 'X1_ROLLBACK';
 exception when others then
   if sqlerrm<>'X1_ROLLBACK' then raise; end if;
 end;
 if exists(select 1 from work.job where ref='x1-1') or exists(select 1 from health.item where item_key='fictional-x1') then
   raise exception 'X1 FAIL: fixtures left behind';
 end if;
end;
$x1$;
