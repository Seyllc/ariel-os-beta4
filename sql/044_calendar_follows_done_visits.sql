-- Canonical clean-build migration 044 / Ariel OS Beta 4.
-- Gate W9 (owner 2026-11-28 17:31 CST): the calendar is an output of the
-- database, never a source of truth. When a visit becomes DONE, its calendar
-- event moves to what really happened, so the owner's calendar stays a
-- personal record he can show someone. The backend does not read Calendar.
--
--   * A DONE visit whose latest calendar task is an UPSERT gets a new UPSERT
--     with the real window, if the window changed. The latest task is the
--     only one the queue shows, so an older, never-run UPSERT (the planned
--     time) is replaced instead of left hanging.
--   * A visit that never had a calendar task gets none when it is recorded
--     as DONE (history is not pushed to the calendar).
--   * Backfill: DONE visits already stuck behind an UPSERT with another
--     window get the corrected task.
--
-- apply_visit is patched in place from its live definition (036); the
-- replacement must match exactly once or the migration aborts.

do $m$
declare d text; f constant text:=$s$  if v_state='CONFIRMED'
     and (v_last.id is null or v_last.action='DELETE'$s$;
begin
  d:=pg_get_functiondef('work.apply_visit(uuid,uuid,uuid,jsonb,text)'::regprocedure);
  if (length(d)-length(replace(d,f,'')))/length(f)<>1 then
    raise exception '044: expected 1 match in work.apply_visit';
  end if;
  execute replace(d,f,$s$  -- 044: a DONE visit moves its event to the real window (calendar is an output).
  if (v_state='CONFIRMED'
      or (v_state='DONE' and v_last.action='UPSERT' and v_start is not null and v_end is not null))
     and (v_last.id is null or v_last.action='DELETE'$s$);
end;
$m$;

-- DONE visits whose latest calendar task is an UPSERT for another window get
-- the corrected UPSERT. Idempotent; returns how many tasks it queued. Run
-- once below (backfill); any agent may run it again after a repair.
create function work.realign_done_calendar() returns integer
language plpgsql security invoker set search_path='' as $body$
declare v_n integer;
begin
  insert into work.calendar_task(visit_id,visit_state_id,action,payload)
  select c.visit_id,
         (select s.id from work.visit_state s where s.visit_id=c.visit_id
           order by s.recorded_at desc,s.id desc limit 1),
         'UPSERT',
         l.payload||jsonb_build_object('start',c.window_start,'end',c.window_end)
    from work.visit_current c
    join lateral (select t.* from work.calendar_task t where t.visit_id=c.visit_id
                   order by t.created_at desc,t.id desc limit 1) l on true
   where c.state='DONE' and c.window_start is not null and c.window_end is not null
     and l.action='UPSERT'
     and ((l.payload->>'start')::timestamptz is distinct from c.window_start
          or (l.payload->>'end')::timestamptz is distinct from c.window_end)
  on conflict (visit_state_id) do nothing;
  get diagnostics v_n=row_count;
  return v_n;
end;
$body$;
revoke all on function work.realign_done_calendar() from public,anon,authenticated,service_role;

select work.realign_done_calendar();
