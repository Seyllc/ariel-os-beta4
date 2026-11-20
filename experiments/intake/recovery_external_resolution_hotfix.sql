-- Hosted hotfix for 20261120 Beta 4 synthetic recovery migration.
-- Fix PL/pgSQL output variable ambiguity on externally-resolved path.
-- No historical event or Work data is modified.
create or replace function intake.pilot_recovery_discover(p_limit integer default 25)
returns table(
  ticket_id uuid,
  recovery_kind text,
  source_event_id uuid,
  source_interpretation_id uuid,
  recovery_status text
)
language plpgsql security invoker set search_path=''
as $body$
declare
  v record;
  v_status text;
  v_ticket intake.pilot_recovery_ticket%rowtype;
  v_latest text;
begin
 if p_limit is null or p_limit not between 1 and 100 then
   raise exception 'Recovery discovery limit must be 1..100'
     using errcode='22023';
 end if;
 for v in
   select 'FOUNDATION'::text as kind,p.event_id,
          null::uuid as interpretation_id,
          (p.incident_reason->>'sqlstate')::text as sqlstate
   from foundation.event_processing p
   join foundation.event e on e.id=p.event_id
   where p.technical_state in ('WAITING_IDENTITY','WAITING_INTERPRETATION','INCIDENT')
     and e.raw_payload @> '{"synthetic":true}'::jsonb
     and (
       p.technical_state='INCIDENT'
       or exists(select 1 from foundation.pilot_interpretation i
                 where i.event_id=p.event_id)
     )
   union all
   select 'WORK_PENDING'::text,i.event_id,
          f.source_interpretation_id,f.sqlstate
   from work.pilot_pending_failure f
   join foundation.pilot_interpretation i
     on i.id=f.source_interpretation_id
   join foundation.event e on e.id=i.event_id
   where e.raw_payload @> '{"synthetic":true}'::jsonb
   union all
   select 'WORK_REVIEW'::text,i.event_id,
          f.review_interpretation_id,f.sqlstate
   from work.pilot_claim_review_failure f
   join foundation.pilot_interpretation i
     on i.id=f.review_interpretation_id
   join foundation.event e on e.id=i.event_id
   where e.raw_payload @> '{"synthetic":true}'::jsonb
   order by event_id,kind,interpretation_id
   limit p_limit
 loop
   if v.kind='FOUNDATION' then
     if (select p.technical_state from foundation.event_processing p
         where p.event_id=v.event_id)='INCIDENT' then
       -- F2 refuses to re-enter INCIDENT; operator review is safer than
       -- resetting Foundation technical status speculatively.
       v_status:='REVIEW_REQUIRED';
     elsif intake.pilot_foundation_ready(v.event_id) then
       v_status:='RETRYABLE';
     else
       v_status:='WAITING_DEPENDENCY';
     end if;
   elsif intake.pilot_retryable_sqlstate(v.sqlstate) then
      v_status:='RETRYABLE';
   else
      v_status:='REVIEW_REQUIRED';
   end if;

   insert into intake.pilot_recovery_ticket(
      recovery_kind,source_event_id,source_interpretation_id,
      status,source_sqlstate,last_result_code,
      next_attempt_at
   ) values(
      v.kind,v.event_id,v.interpretation_id,v_status,
      v.sqlstate,'DISCOVERED',
      case when v_status='RETRYABLE' then clock_timestamp()
           else null end
   )
   on conflict on constraint pilot_recovery_case_unique
     do update set
       status=case
         when intake.pilot_recovery_ticket.status in
           ('RETRYABLE','WAITING_DEPENDENCY')
           then excluded.status
         else intake.pilot_recovery_ticket.status end,
       next_attempt_at=case
         when intake.pilot_recovery_ticket.status='WAITING_DEPENDENCY'
           and excluded.status='RETRYABLE'
           then clock_timestamp()
         when intake.pilot_recovery_ticket.status='RETRYABLE'
           and excluded.status='WAITING_DEPENDENCY' then null
         else intake.pilot_recovery_ticket.next_attempt_at end,
       updated_at=clock_timestamp()
   returning * into v_ticket;
   ticket_id:=v_ticket.id;
   recovery_kind:=v_ticket.recovery_kind;
   source_event_id:=v_ticket.source_event_id;
   source_interpretation_id:=v_ticket.source_interpretation_id;
   recovery_status:=v_ticket.status;
   return next;
 end loop;

 -- When an existing F3 Identity trigger already recovered Foundation,
 -- update the ticket without making an additional attempt or false claim
 -- that the manual recovery runner did it.
 for v_ticket in
   select t.* from intake.pilot_recovery_ticket t
   join foundation.event_processing p on p.event_id=t.source_event_id
   where t.recovery_kind='FOUNDATION'
      and t.status in ('WAITING_DEPENDENCY','RETRYABLE')
      and p.technical_state='DONE'
   for update of t
 loop
   update intake.pilot_recovery_ticket t
      set status='RECOVERED',last_result_code='EXTERNALLY_RESOLVED',
          next_attempt_at=null,updated_at=clock_timestamp()
    where t.id=v_ticket.id;
   insert into intake.pilot_recovery_attempt(
      ticket_id,attempt_number,operation_result,result_code
   ) values(v_ticket.id,0,'EXTERNALLY_RESOLVED','FOUNDATION_DONE_OUTSIDE_RUN')
   on conflict on constraint pilot_recovery_attempt_unique do nothing;
 end loop;
end;
$body$;
