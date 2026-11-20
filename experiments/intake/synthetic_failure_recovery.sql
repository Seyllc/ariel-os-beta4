-- Ariel OS Beta4: durable, bounded, manually driven recovery for synthetic
-- Foundation WAITING_IDENTITY and Work F4/F5 transient failures.
-- Preserve immutable source events and original failure observations.
-- Never blindly retry semantic rejections (22023,23505), and never invent
-- identity or dispatch Personal/Health/Therapy content into Work.
-- NO background scheduler/daemon is installed by this migration.
-- Private SECURITY INVOKER, no individual AI-agent authentication gate.

create table intake.pilot_recovery_ticket (
  id uuid primary key default gen_random_uuid(),
  recovery_kind text not null check(
    recovery_kind in ('FOUNDATION','WORK_PENDING','WORK_REVIEW')
  ),
  source_event_id uuid not null references foundation.event(id),
  source_interpretation_id uuid,
  status text not null check(
    status in ('WAITING_DEPENDENCY','RETRYABLE','REVIEW_REQUIRED',
               'RECOVERED','EXHAUSTED')
  ),
  attempts integer not null default 0 check(attempts between 0 and 3),
  max_attempts integer not null default 3 check(max_attempts between 1 and 3),
  next_attempt_at timestamptz,
  source_sqlstate text,
  last_result_code text,
  created_at timestamptz not null default clock_timestamp(),
  updated_at timestamptz not null default clock_timestamp(),
  constraint pilot_recovery_identity_fk
    foreign key(source_event_id,source_interpretation_id)
    references foundation.pilot_interpretation(event_id,id),
  constraint pilot_recovery_kind_valid check(
    (recovery_kind='FOUNDATION' and source_interpretation_id is null)
    or (recovery_kind in ('WORK_PENDING','WORK_REVIEW')
        and source_interpretation_id is not null)
  ),
  constraint pilot_recovery_case_unique
    unique nulls not distinct (recovery_kind,source_event_id,source_interpretation_id)
);
create index pilot_recovery_claim_queue
 on intake.pilot_recovery_ticket(status,next_attempt_at,created_at,id);

create table intake.pilot_recovery_attempt (
  id bigint generated always as identity primary key,
  ticket_id uuid not null references intake.pilot_recovery_ticket(id),
  attempt_number integer not null check(attempt_number between 0 and 3),
  operation_result text not null check(
    operation_result in ('RECOVERED','EXTERNALLY_RESOLVED',
                         'STILL_WAITING','RETRY_FAILED',
                         'REVIEW_REQUIRED','EXHAUSTED')
  ),
  result_code text not null,
  sqlstate text,
  recorded_at timestamptz not null default clock_timestamp(),
  constraint pilot_recovery_attempt_unique unique(ticket_id,attempt_number)
);

create function intake.pilot_retryable_sqlstate(p_code text)
returns boolean language sql immutable security invoker set search_path=''
as $body$
 select p_code in ('40001','40P01','55P03','57014','08000',
                   '08001','08003','08006','53300');
$body$;

create function intake.pilot_foundation_ready(p_event_id uuid)
returns boolean language sql stable security invoker set search_path=''
as $body$
 select exists (
   select 1
   from foundation.event e
   join foundation.pilot_interpretation i on i.event_id=e.id
   join identity.pilot_entity site on site.kind='site'
      and site.parent_id is null
      and site.normalized_label =
          lower(btrim(i.interpretation #>> '{facts,site}'))
   join identity.pilot_entity unit on unit.kind='unit'
      and unit.parent_id=site.id
      and unit.normalized_label =
          lower(btrim(i.interpretation #>> '{facts,unit}'))
   where e.id=p_event_id
     and e.raw_payload @> '{"synthetic":true}'::jsonb
     and i.interpretation->>'domain'='work'
     and nullif(btrim(i.interpretation #>> '{facts,action}'),'') is not null
     and nullif(btrim(i.interpretation->>'summary'),'') is not null
     and (
       nullif(btrim(i.interpretation #>> '{facts,equipment}'),'') is null
       or exists(
        select 1 from identity.pilot_entity equip
        where equip.kind='equipment' and equip.parent_id=unit.id
          and equip.normalized_label=
            lower(btrim(i.interpretation #>> '{facts,equipment}'))
       )
     )
     and i.revision=(select max(last_i.revision)
       from foundation.pilot_interpretation last_i
       where last_i.event_id=e.id)
 );
$body$;

create function intake.pilot_recovery_discover(p_limit integer default 25)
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
   on conflict(ticket_id,attempt_number) do nothing;
 end loop;
end;
$body$;

create function intake.pilot_recovery_run(p_limit integer default 10, p_event_id uuid default null)
returns table(
  ticket_id uuid,
  recovery_kind text,
  operation_result text,
  recovery_status text,
  attempt_number integer
)
language plpgsql security invoker set search_path=''
as $body$
declare
 v intake.pilot_recovery_ticket%rowtype;
 v_next_status text;
 v_op text;
 v_code text;
 v_retry_code text;
 v_receipt text;
 v_sqlstate text;
 v_new_attempts integer;
 v_outcome text;
 v_wait timestamptz;
begin
 if p_limit is null or p_limit not between 1 and 25 then
   raise exception 'Recovery runner limit must be 1..25'
     using errcode='22023';
 end if;
 for v in
   select t.* from intake.pilot_recovery_ticket t
   where t.status='RETRYABLE'
     and (p_event_id is null or t.source_event_id=p_event_id)
     and t.attempts<t.max_attempts
     and t.next_attempt_at<=clock_timestamp()
   order by t.created_at,t.id limit p_limit
   for update skip locked
 loop
   v_new_attempts:=v.attempts+1;
   v_sqlstate:=null;
   v_code:=null;
   v_op:='RETRY_FAILED';
   v_next_status:='REVIEW_REQUIRED';
   begin
     if v.recovery_kind='FOUNDATION' then
        v_receipt:=foundation.pilot_process_event(v.source_event_id);
        v_code:=coalesce(v_receipt,'NO_FOUNDATION_RECEIPT');
        if v_receipt='DONE' then
           v_op:='RECOVERED';v_next_status:='RECOVERED';
        elsif v_receipt in ('WAITING_INTERPRETATION','WAITING_IDENTITY') then
           v_op:='STILL_WAITING';v_next_status:='WAITING_DEPENDENCY';
        else
           v_op:='REVIEW_REQUIRED';v_next_status:='REVIEW_REQUIRED';
        end if;
     elsif v.recovery_kind='WORK_PENDING' then
        perform * from work.pilot_process_pending_interpretation(
          v.source_interpretation_id
        );
        v_code:='PENDING_PROCESS_COMPLETED';
        v_op:='RECOVERED';v_next_status:='RECOVERED';
     elsif v.recovery_kind='WORK_REVIEW' then
        select q.receipt_status into v_receipt
          from work.pilot_apply_claim_review(v.source_interpretation_id) q;
        v_code:=coalesce(v_receipt,'NO_REVIEW_RECEIPT');
        if v_receipt in ('RECORDED','DUPLICATE') then
           v_op:='RECOVERED';v_next_status:='RECOVERED';
        elsif v_receipt='WAITING_WORK' then
           v_op:='STILL_WAITING';v_next_status:='WAITING_DEPENDENCY';
        else
           v_op:='REVIEW_REQUIRED';v_next_status:='REVIEW_REQUIRED';
        end if;
     end if;
   exception when others then
     get stacked diagnostics v_sqlstate=returned_sqlstate;
     v_code:=coalesce(v_sqlstate,'UNKNOWN_ERROR');
     if intake.pilot_retryable_sqlstate(v_sqlstate) then
       if v_new_attempts>=v.max_attempts then
         v_op:='EXHAUSTED';v_next_status:='EXHAUSTED';
       else
         v_op:='RETRY_FAILED';v_next_status:='RETRYABLE';
       end if;
     else
       v_op:='REVIEW_REQUIRED';v_next_status:='REVIEW_REQUIRED';
     end if;
   end;
   v_wait:=case when v_next_status='RETRYABLE'
       then clock_timestamp() + make_interval(mins => power(2,v_new_attempts)::integer)
       else null::timestamptz end;
   update intake.pilot_recovery_ticket t
      set attempts=v_new_attempts,
          status=v_next_status,
          next_attempt_at=v_wait,
          last_result_code=v_code,
          updated_at=clock_timestamp()
    where t.id=v.id;
   insert into intake.pilot_recovery_attempt(
      ticket_id,attempt_number,operation_result,result_code,sqlstate
   ) values(v.id,v_new_attempts,v_op,coalesce(v_code,'UNKNOWN'),v_sqlstate);
   ticket_id:=v.id;
   recovery_kind:=v.recovery_kind;
   operation_result:=v_op;
   recovery_status:=v_next_status;
   attempt_number:=v_new_attempts;
   return next;
 end loop;
end;
$body$;

create function intake.pilot_recovery_status(p_event_id uuid default null)
returns table(
 ticket_id uuid,recovery_kind text,source_event_id uuid,
 source_interpretation_id uuid,recovery_status text,
 attempts integer,max_attempts integer,next_attempt_at timestamptz,
 source_sqlstate text,last_result_code text
)
language sql stable security invoker set search_path=''
as $body$
 select t.id,t.recovery_kind,t.source_event_id,t.source_interpretation_id,
  t.status,t.attempts,t.max_attempts,t.next_attempt_at,
  t.source_sqlstate,t.last_result_code
 from intake.pilot_recovery_ticket t
 where p_event_id is null or t.source_event_id=p_event_id
 order by t.created_at,t.id limit 200;
$body$;

-- Operational read of rejected-after-success legacy pilot receipts.
-- Preserve original REJECTED diagnostic and require a proven Work row
-- before treating a RETRIED interpretation as applied.
create function intake.pilot_effective_receipt(p_event_id uuid)
returns table(
 event_id uuid,interpretation_id uuid,
 technical_state text,original_domain_status text,
 effective_domain_status text,
 domain_effect text,
 historical_error_sqlstate text,
 recovery_status text
)
language sql stable security invoker set search_path=''
as $body$
 select r.event_id,r.interpretation_id,r.technical_state,
        r.domain_status,
        case when r.domain_status='REJECTED'
          and t.status='RECOVERED'
          and (
           (t.recovery_kind='WORK_REVIEW' and exists(
             select 1 from work.pilot_claim_review cr
             where cr.review_interpretation_id=r.interpretation_id
           ))
           or (t.recovery_kind='WORK_PENDING' and
             (exists(select 1 from work.pilot_pending p
               where p.source_interpretation_id=r.interpretation_id)
              or exists(select 1 from work.pilot_pending_closure c
               where c.resolution_interpretation_id=r.interpretation_id)))
          )
          then 'APPLIED_AFTER_RECOVERY'::text
          else r.domain_status end,
        r.domain_effect,r.error_sqlstate,
        t.status
 from work.pilot_operational_receipts(p_event_id,200) r
 left join lateral (
   select q.status,q.recovery_kind from intake.pilot_recovery_ticket q
   where q.source_interpretation_id=r.interpretation_id
     and q.status='RECOVERED'
   order by q.updated_at desc limit 1
 ) t on true;
$body$;

create trigger pilot_recovery_ticket_no_delete before delete
 on intake.pilot_recovery_ticket for each row
 execute function foundation.deny_canonical_mutation();
create trigger pilot_recovery_ticket_no_truncate before truncate
 on intake.pilot_recovery_ticket for each statement
 execute function foundation.deny_canonical_mutation();
create trigger pilot_recovery_attempt_immutable before update or delete
 on intake.pilot_recovery_attempt for each row
 execute function foundation.deny_canonical_mutation();
create trigger pilot_recovery_attempt_no_truncate before truncate
 on intake.pilot_recovery_attempt for each statement
 execute function foundation.deny_canonical_mutation();

alter table intake.pilot_recovery_ticket enable row level security;
alter table intake.pilot_recovery_ticket force row level security;
alter table intake.pilot_recovery_attempt enable row level security;
alter table intake.pilot_recovery_attempt force row level security;
revoke all on intake.pilot_recovery_ticket,intake.pilot_recovery_attempt
  from public,anon,authenticated,service_role;
revoke all on function intake.pilot_retryable_sqlstate(text)
  from public,anon,authenticated,service_role;
revoke all on function intake.pilot_foundation_ready(uuid)
  from public,anon,authenticated,service_role;
revoke all on function intake.pilot_recovery_discover(integer)
  from public,anon,authenticated,service_role;
revoke all on function intake.pilot_recovery_run(integer,uuid)
  from public,anon,authenticated,service_role;
revoke all on function intake.pilot_recovery_status(uuid)
  from public,anon,authenticated,service_role;
revoke all on function intake.pilot_effective_receipt(uuid)
  from public,anon,authenticated,service_role;
