-- Gate EU1 (060): using an event finishes it. Synthetic data only; everything
-- rolls back. Fails without 060.
--   1. A write in a non-Work, non-Identity domain closes the event (DONE) with
--      an event_note USED that names the table.
--   2. An Identity write alone does not close it.
--   3. A capture that declares raw_payload.domains stays open until every
--      declared domain used it; Work closes itself when it applies.
--   4. needs_agent counts neither used nor closed events.
--   5. Every table that cites an event in a non-exempt domain has the trigger,
--      and none in Work or Identity does.
do $eu1$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-0000000e0e01';
 v_a uuid; v_b uuid; v_c uuid; v_d uuid; v_n0 int; v_n1 int; v_missing text; v_extra text;
begin
 if to_regprocedure('foundation.settle_used_event(uuid,text,boolean)') is null then
   raise exception 'EU1 FAIL: 060 not applied (foundation.settle_used_event missing)';
 end if;
 begin
 v_n0:=(foundation.count_events()->>'needs_agent')::int;

 -- 1. Health use closes it.
 select event_id into v_a from foundation.capture_event_internal('eu1-chat','fictional:eu1:a',
   'SYNTHETIC FICTION: my lower back hurts','{"synthetic":true}'::jsonb,'2033-07-01T15:00:00Z',v_agent);
 if (foundation.count_events()->>'needs_agent')::int<>v_n0+1 then
   raise exception 'EU1 FAIL: a fresh unused capture is not counted';
 end if;
 perform health.log_pain('lower back','2033-07-01T10:00:00-05:00',v_a,5::smallint);
 if (select technical_state from foundation.event_processing where event_id=v_a)<>'DONE'
    or not exists(select 1 from foundation.event_note where event_id=v_a and kind='USED'
                   and detail->'used_in' ? 'health.pain_record') then
   raise exception 'EU1 FAIL: a Health write did not finish its event';
 end if;
 raise notice 'EU1 USE PASS: a Health write closes its event with a USED note';

 -- 2. Identity alone does not.
 select event_id into v_b from foundation.capture_event_internal('eu1-chat','fictional:eu1:b',
   'SYNTHETIC FICTION: new place Fictional Larch Way','{"synthetic":true}'::jsonb,null,v_agent);
 perform identity.add_alias(identity.register('site','Fictional Larch Way EU1'),'Larch EU1',v_b);
 if (select technical_state from foundation.event_processing where event_id=v_b)<>'WAITING_INTERPRETATION' then
   raise exception 'EU1 FAIL: an Identity write closed the event';
 end if;
 raise notice 'EU1 IDENTITY PASS: Identity is a step, not the end';

 -- 3. Declared domains: Health first keeps it open for Work; Work closes it.
 select event_id into v_c from foundation.capture_event_internal('eu1-chat','fictional:eu1:c',
   'SYNTHETIC FICTION: hurt my back at the job','{"synthetic":true,"domains":["health","work"]}'::jsonb,null,v_agent);
 perform health.log_pain('lower back','2033-07-02T10:00:00-05:00',v_c,4::smallint);
 if (select technical_state from foundation.event_processing where event_id=v_c)<>'WAITING_INTERPRETATION' then
   raise exception 'EU1 FAIL: a declared Work part was dropped by the first use';
 end if;
 perform foundation.submit_interpretation(v_c,'fictional:eu1:c:work','Agent EU1 (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: nothing to apply'));
 if (select technical_state from foundation.event_processing where event_id=v_c)<>'DONE' then
   raise exception 'EU1 FAIL: Work did not close a declared event';
 end if;
 -- Declared Health + Personal: both must use it.
 select event_id into v_d from foundation.capture_event_internal('eu1-chat','fictional:eu1:d',
   'SYNTHETIC FICTION: pain and a new goal','{"synthetic":true,"domains":["Health","personal"]}'::jsonb,null,v_agent);
 perform health.log_pain('neck','2033-07-03T10:00:00-05:00',v_d,3::smallint);
 if (select technical_state from foundation.event_processing where event_id=v_d)<>'WAITING_INTERPRETATION' then
   raise exception 'EU1 FAIL: closed before Personal used it';
 end if;
 perform personal.set_goal('eu1-fictional-goal','Fictional goal EU1',v_d);
 if (select technical_state from foundation.event_processing where event_id=v_d)<>'DONE' then
   raise exception 'EU1 FAIL: not closed after every declared domain used it';
 end if;
 raise notice 'EU1 DECLARED PASS: a mixed capture waits for each declared domain';

 -- 4. The counter: only v_b (identity only, unused by any finishing domain)
 --    is still waiting, and it is used, so it is not counted either.
 v_n1:=(foundation.count_events()->>'needs_agent')::int;
 if v_n1<>v_n0 then
   raise exception 'EU1 FAIL: needs_agent % after, % before',v_n1,v_n0;
 end if;
 raise notice 'EU1 COUNT PASS: needs_agent counts only what nobody used';

 -- 5. Coverage of the trigger.
 select string_agg(c.table_schema||'.'||c.table_name,', ') into v_missing
   from information_schema.columns c
   join pg_namespace ns on ns.nspname=c.table_schema
   join pg_class k on k.relnamespace=ns.oid and k.relname=c.table_name and k.relkind='r'
  where c.column_name in ('source_event_id','opened_by_event_id','evidence_event_id') and c.data_type='uuid'
    and c.table_schema in (select domain from foundation.domain)
    and c.table_schema<>all(foundation.event_use_exempt_domains())
    and not exists(select 1 from pg_trigger g where g.tgrelid=k.oid and g.tgname='event_use_settles_'||c.column_name);
 select string_agg(n.nspname||'.'||k.relname,', ') into v_extra
   from pg_trigger g join pg_class k on k.oid=g.tgrelid join pg_namespace n on n.oid=k.relnamespace
  where g.tgname like 'event_use_settles_%' and n.nspname=any(foundation.event_use_exempt_domains());
 if v_missing is not null or v_extra is not null then
   raise exception 'EU1 FAIL: trigger missing on [%] or present on exempt [%]',v_missing,v_extra;
 end if;
 raise notice 'EU1 PASS: a domain write finishes its event; declared mixed captures wait; counter honest; every table covered (060)';
 raise exception 'EU1_ROLLBACK';
 exception when others then
   if sqlerrm<>'EU1_ROLLBACK' then raise; end if;
 end;
 if exists(select 1 from foundation.event where source_ref like 'fictional:eu1:%') then
   raise exception 'EU1 FAIL: fixtures left behind';
 end if;
end;
$eu1$;
