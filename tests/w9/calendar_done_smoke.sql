-- Gate W9 acceptance (sql/044): the calendar is an output. A DONE visit moves
-- its event to the real window; history without a calendar task stays out of
-- the calendar; a stuck UPSERT is realigned. Synthetic data only.
create or replace function pg_temp.w9_visit(p_job jsonb, p_key text, p_rev text, p_visit jsonb)
returns uuid language plpgsql as $f$
declare v_e uuid;
begin
  select event_id into v_e from foundation.capture_event_internal('w9-chat','fictional:w9:'||p_rev,
    'SYNTHETIC FICTION: '||p_rev,'{"synthetic":true}'::jsonb,null,'00000000-0000-4000-8000-00000000c044');
  perform foundation.submit_interpretation(v_e,'fictional:w9:'||p_rev||':1','Agent W9 (unverified)',
    jsonb_build_object('domain','work','summary','SYNTHETIC: '||p_rev,'job',p_job,
      'visit',p_visit||jsonb_build_object('key',p_key)));
  if (select technical_state from foundation.event_processing where event_id=v_e)<>'DONE' then
    raise exception 'W9 FAIL: setup % went to %',p_rev,
      (select technical_state from foundation.event_processing where event_id=v_e);
  end if;
  return (select c.visit_id from work.visit_current c where c.job_ref=p_job->>'ref' and c.visit_key=p_key);
end;
$f$;

do $w9$
declare
 v_site uuid; v_v uuid; v_task uuid; v_q record; v_n bigint;
 ja constant jsonb:='{"system":"internal","ref":"w9-a","title":"Fictional heater","site":"Fictional Cedar Court","unit":"A"}';
 jb constant jsonb:='{"system":"internal","ref":"w9-b","title":"Fictional leak","site":"Fictional Cedar Court","unit":"B"}';
 jc constant jsonb:='{"system":"internal","ref":"w9-c","title":"Fictional door","site":"Fictional Cedar Court","unit":"C"}';
begin
 v_site:=identity.register('site','Fictional Cedar Court');
 perform identity.register('unit','A',v_site);
 perform identity.register('unit','B',v_site);
 perform identity.register('unit','C',v_site);

 -- 1. Confirmed 17:00-19:00, never synced, then DONE 17:03-17:24: the queue
 --    shows a create with the real window, not the planned one.
 v_v:=pg_temp.w9_visit(ja,'v1','a1',jsonb_build_object('state','CONFIRMED',
        'start','2032-03-01T17:00:00-06:00','end','2032-03-01T19:00:00-06:00'));
 perform pg_temp.w9_visit(ja,'v1','a2',jsonb_build_object('state','DONE',
        'start','2032-03-01T17:03:00-06:00','end','2032-03-01T17:24:00-06:00'));
 select * into v_q from work.calendar_queue(200) q where q.visit_id=v_v;
 if v_q.action is distinct from 'UPSERT' or v_q.prior_calendar_event_id is not null
    or (v_q.payload->>'start')::timestamptz<>'2032-03-01T17:03:00-06:00'
    or (v_q.payload->>'end')::timestamptz<>'2032-03-01T17:24:00-06:00'
    or v_q.payload->>'title' is distinct from 'Fictional heater — A' then
   raise exception 'W9 FAIL: DONE did not replace the planned window (%)', to_jsonb(v_q);
 end if;
 raise notice 'W9 CREATE PASS: a never-synced visit done at other times queues its real window';

 -- 2. Confirmed and synced as ev-w9-b, then DONE later than planned: an
 --    update of the same event. A replay of DONE queues nothing new.
 v_v:=pg_temp.w9_visit(jb,'v1','b1',jsonb_build_object('state','CONFIRMED',
        'start','2032-03-02T09:00:00-06:00','end','2032-03-02T10:00:00-06:00'));
 select task_id into v_task from work.calendar_queue(200) q where q.visit_id=v_v;
 perform work.record_calendar_receipt(v_task,'DONE','ev-w9-b','fictional-calendar');
 perform pg_temp.w9_visit(jb,'v1','b2',jsonb_build_object('state','DONE',
        'start','2032-03-02T09:10:00-06:00','end','2032-03-02T11:40:00-06:00'));
 select * into v_q from work.calendar_queue(200) q where q.visit_id=v_v;
 if v_q.action is distinct from 'UPSERT' or v_q.prior_calendar_event_id is distinct from 'ev-w9-b'
    or (v_q.payload->>'end')::timestamptz<>'2032-03-02T11:40:00-06:00' then
   raise exception 'W9 FAIL: a synced event was not moved to the real window (%)', to_jsonb(v_q);
 end if;
 perform work.record_calendar_receipt(v_q.task_id,'DONE','ev-w9-b','fictional-calendar');
 select count(*) into v_n from work.calendar_task where visit_id=v_v;
 perform work.realign_done_calendar();
 if (select count(*) from work.calendar_task where visit_id=v_v)<>v_n
    or exists(select 1 from work.calendar_queue(200) q where q.visit_id=v_v) then
   raise exception 'W9 FAIL: an aligned DONE visit was queued again';
 end if;
 raise notice 'W9 UPDATE PASS: a synced event moves to the real window once; realign leaves an aligned visit alone';

 -- 3. DONE without times keeps the agreed window: nothing to move.
 v_v:=pg_temp.w9_visit(jc,'v1','c1',jsonb_build_object('state','CONFIRMED',
        'start','2032-03-03T09:00:00-06:00','end','2032-03-03T10:00:00-06:00'));
 select count(*) into v_n from work.calendar_task where visit_id=v_v;
 perform pg_temp.w9_visit(jc,'v1','c2',jsonb_build_object('state','DONE'));
 if (select count(*) from work.calendar_task where visit_id=v_v)<>v_n then
   raise exception 'W9 FAIL: DONE without times queued a calendar task';
 end if;
 -- 4. History recorded directly as DONE gets no calendar task.
 v_v:=pg_temp.w9_visit(jc,'v2','c3',jsonb_build_object('state','DONE',
        'start','2032-03-04T09:00:00-06:00','end','2032-03-04T09:30:00-06:00'));
 if exists(select 1 from work.calendar_task where visit_id=v_v) then
   raise exception 'W9 FAIL: a visit recorded as DONE was pushed to the calendar';
 end if;
 raise notice 'W9 HISTORY PASS: DONE without times or without a prior task leaves the calendar alone';

 -- 5. Realign: the pre-044 state (how 036 left Teasley). A CONFIRMED visit
 --    queued its planned window; a DONE state with other times was added
 --    without a task. Realign queues the real window, once.
 perform work.realign_done_calendar();  -- drain anything other tests left
 v_v:=pg_temp.w9_visit(jc,'v3','c5',jsonb_build_object('state','CONFIRMED',
        'start','2032-03-05T08:00:00-06:00','end','2032-03-05T10:00:00-06:00'));
 insert into work.visit_state(visit_id,state,window_start,window_end,travel_buffer_minutes,admission,
                              source_event_id,source_interpretation_id)
 select s.visit_id,'DONE','2032-03-05T09:00:00-06:00','2032-03-05T09:45:00-06:00',s.travel_buffer_minutes,'DIRECT',
        s.source_event_id,(select i.id from foundation.interpretation i where i.id<>s.source_interpretation_id
                            order by i.id limit 1)
   from work.visit_state s where s.visit_id=v_v;
 if (select (payload->>'end')::timestamptz from work.calendar_queue(200) q where q.visit_id=v_v)
    <>'2032-03-05T10:00:00-06:00' then
   raise exception 'W9 FAIL: setup of the stuck state';
 end if;
 if work.realign_done_calendar()<>1 or work.realign_done_calendar()<>0 then
   raise exception 'W9 FAIL: realign is not exactly once';
 end if;
 select * into v_q from work.calendar_queue(200) q where q.visit_id=v_v;
 if v_q.action<>'UPSERT' or (v_q.payload->>'start')::timestamptz<>'2032-03-05T09:00:00-06:00'
    or (v_q.payload->>'end')::timestamptz<>'2032-03-05T09:45:00-06:00'
    or v_q.payload->>'title' is distinct from 'Fictional door — C' then
   raise exception 'W9 FAIL: realign did not queue the real window (%)', to_jsonb(v_q);
 end if;
 raise notice 'W9 REALIGN PASS: a stuck UPSERT is replaced by the real window, once';

 raise notice 'W9 PASS: the calendar follows DONE visits; the database never reads it';
end;
$w9$;
