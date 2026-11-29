-- Gate W10 acceptance (sql/046): a tentative visit goes to the calendar as an
-- all-day event on its day, reserves no time, becomes timed when confirmed,
-- and is deleted when cancelled. Synthetic data only.
create or replace function pg_temp.w10_visit(p_job jsonb, p_key text, p_rev text, p_visit jsonb)
returns uuid language plpgsql as $f$
declare v_e uuid;
begin
  select event_id into v_e from foundation.capture_event_internal('w10-chat','fictional:w10:'||p_rev,
    'SYNTHETIC FICTION: '||p_rev,'{"synthetic":true}'::jsonb,null,'00000000-0000-4000-8000-00000000c046');
  perform foundation.submit_interpretation(v_e,'fictional:w10:'||p_rev||':1','Agent W10 (unverified)',
    jsonb_build_object('domain','work','summary','SYNTHETIC: '||p_rev,'job',p_job,
      'visit',p_visit||jsonb_build_object('key',p_key)));
  if (select technical_state from foundation.event_processing where event_id=v_e)<>'DONE' then
    raise exception 'W10 FAIL: setup % went to %',p_rev,
      (select technical_state from foundation.event_processing where event_id=v_e);
  end if;
  return (select c.visit_id from work.visit_current c where c.job_ref=p_job->>'ref' and c.visit_key=p_key);
end;
$f$;

do $w10$
declare
 v_site uuid; v_v uuid; v_w uuid; v_q record; v_n bigint;
 ja constant jsonb:='{"system":"internal","ref":"w10-a","title":"Fictional windows","site":"Fictional Birch Lane","unit":"A"}';
 jb constant jsonb:='{"system":"internal","ref":"w10-b","title":"Fictional inducer","site":"Fictional Birch Lane","unit":"B"}';
 jc constant jsonb:='{"system":"internal","ref":"w10-c","title":"Fictional faucet","site":"Fictional Birch Lane","unit":"C"}';
begin
 v_site:=identity.register('site','Fictional Birch Lane');
 perform identity.register('unit','A',v_site);
 perform identity.register('unit','B',v_site);
 perform identity.register('unit','C',v_site);

 -- 1. Tentative at ~08:00: an all-day UPSERT on that day, no booking.
 v_v:=pg_temp.w10_visit(ja,'v1','a1',jsonb_build_object('state','PROPOSED','start','2033-05-02T08:00:00-05:00'));
 select * into v_q from work.calendar_queue(200) q where q.visit_id=v_v;
 if v_q.action is distinct from 'UPSERT' or v_q.payload->>'all_day' is distinct from 'true'
    or v_q.payload->>'date' is distinct from '2033-05-02'
    or v_q.payload->>'title' is distinct from 'Tentativo · Fictional windows — A (~8:00)'
    or v_q.prior_calendar_event_id is not null
    or exists(select 1 from work.visit_booking where visit_id=v_v) then
   raise exception 'W10 FAIL: tentative visit is not an all-day event without booking (%)', to_jsonb(v_q);
 end if;
 raise notice 'W10 TENTATIVE PASS: a tentative visit queues an all-day event with its approximate time and reserves nothing';

 -- 2. The same tentative again queues nothing; a tentative visit does not
 --    block a confirmed one at the same hour.
 select count(*) into v_n from work.calendar_task where visit_id=v_v;
 perform pg_temp.w10_visit(ja,'v1','a2',jsonb_build_object('state','PROPOSED','start','2033-05-02T08:00:00-05:00'));
 if (select count(*) from work.calendar_task where visit_id=v_v)<>v_n then
   raise exception 'W10 FAIL: an unchanged tentative visit queued another task';
 end if;
 v_w:=pg_temp.w10_visit(jc,'v1','c1',jsonb_build_object('state','CONFIRMED',
        'start','2033-05-02T08:00:00-05:00','end','2033-05-02T09:00:00-05:00'));
 if (select state from work.visit_current where visit_id=v_w)<>'CONFIRMED' then
   raise exception 'W10 FAIL: a tentative visit blocked a confirmed one';
 end if;
 raise notice 'W10 NO-BLOCK PASS: unchanged tentative queues nothing; it does not block a confirmed visit';

 -- 3. Synced, then confirmed with a window: the same event becomes timed.
 perform work.record_calendar_receipt(v_q.task_id,'DONE','ev-w10-a','fictional-calendar');
 perform pg_temp.w10_visit(ja,'v1','a3',jsonb_build_object('state','CONFIRMED',
        'start','2033-05-02T10:00:00-05:00','end','2033-05-02T14:00:00-05:00'));
 select * into v_q from work.calendar_queue(200) q where q.visit_id=v_v;
 if v_q.action is distinct from 'UPSERT' or v_q.prior_calendar_event_id is distinct from 'ev-w10-a'
    or v_q.payload ? 'all_day' or v_q.payload->>'title' is distinct from 'Fictional windows — A'
    or (v_q.payload->>'end')::timestamptz<>'2033-05-02T14:00:00-05:00' then
   raise exception 'W10 FAIL: confirming did not turn the all-day event into a timed one (%)', to_jsonb(v_q);
 end if;
 raise notice 'W10 CONFIRM PASS: confirming updates the same event to a timed one';

 -- 4. Tentative with no time (midnight): no approximate time in the title;
 --    cancelled: the event is deleted.
 v_v:=pg_temp.w10_visit(jb,'v1','b1',jsonb_build_object('state','PROPOSED','start','2033-05-03T00:00:00-05:00'));
 select * into v_q from work.calendar_queue(200) q where q.visit_id=v_v;
 if v_q.payload->>'title' is distinct from 'Tentativo · Fictional inducer — B'
    or v_q.payload->>'date' is distinct from '2033-05-03' then
   raise exception 'W10 FAIL: tentative without time (%)', to_jsonb(v_q);
 end if;
 perform work.record_calendar_receipt(v_q.task_id,'DONE','ev-w10-b','fictional-calendar');
 perform pg_temp.w10_visit(jb,'v1','b2',jsonb_build_object('state','CANCELLED','reason','Fictional: tenant cancelled'));
 select * into v_q from work.calendar_queue(200) q where q.visit_id=v_v;
 if v_q.action is distinct from 'DELETE' or v_q.prior_calendar_event_id is distinct from 'ev-w10-b' then
   raise exception 'W10 FAIL: cancelling a tentative visit did not delete its event (%)', to_jsonb(v_q);
 end if;
 raise notice 'W10 CANCEL PASS: tentative without time has no approximate time; cancelling deletes the event';

 -- 5. Tentative, then done at the real time: a timed event at the real window.
 v_v:=pg_temp.w10_visit(jb,'v2','b3',jsonb_build_object('state','PROPOSED','start','2033-05-04T14:00:00-05:00'));
 perform pg_temp.w10_visit(jb,'v2','b4',jsonb_build_object('state','DONE',
        'start','2033-05-04T14:20:00-05:00','end','2033-05-04T16:05:00-05:00'));
 select * into v_q from work.calendar_queue(200) q where q.visit_id=v_v;
 if v_q.action is distinct from 'UPSERT' or v_q.payload ? 'all_day'
    or (v_q.payload->>'start')::timestamptz<>'2033-05-04T14:20:00-05:00' then
   raise exception 'W10 FAIL: a tentative visit done later is not a timed event at the real window (%)', to_jsonb(v_q);
 end if;
 raise notice 'W10 DONE PASS: a tentative visit that is done becomes a timed event at the real window';

 -- 6. Waiting for the tenant with no date: an existing event is deleted.
 v_v:=pg_temp.w10_visit(jc,'v2','c2',jsonb_build_object('state','PROPOSED','start','2033-05-05T09:00:00-05:00'));
 select * into v_q from work.calendar_queue(200) q where q.visit_id=v_v;
 perform work.record_calendar_receipt(v_q.task_id,'DONE','ev-w10-c','fictional-calendar');
 perform pg_temp.w10_visit(jc,'v2','c3',jsonb_build_object('state','AWAITING_TENANT','availability','Fictional: will tell us'));
 select * into v_q from work.calendar_queue(200) q where q.visit_id=v_v;
 if v_q.action is distinct from 'DELETE' then
   raise exception 'W10 FAIL: a visit that lost its date kept its event (%)', to_jsonb(v_q);
 end if;
 raise notice 'W10 NO-DATE PASS: a visit that loses its date deletes its event';

 raise notice 'W10 PASS: tentative visits are all-day calendar events';
end;
$w10$;
