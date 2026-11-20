-- Ariel OS Beta 4 F4: synthetic operational follow-ups.
-- Immutable open/closure evidence. All agents share this same contract.
-- Existing Foundation event, interpretation and Work claim stay untouched.
-- F4 is deliberately limited to synthetic pilot data. No identity creation.

create table work.pilot_pending (
    id uuid primary key default gen_random_uuid(),
    source_event_id uuid not null references foundation.event(id),
    source_interpretation_id uuid not null,
    pending_key text not null check (
      pending_key=lower(btrim(pending_key))
      and length(pending_key) between 1 and 80
    ),
    pending_label text not null check (length(btrim(pending_label)) between 1 and 80),
    site_label text,
    unit_label text,
    equipment_label text,
    opened_at timestamptz not null default clock_timestamp(),
    constraint pilot_pending_interpretation_event_fk
      foreign key (source_event_id,source_interpretation_id)
      references foundation.pilot_interpretation(event_id,id),
    constraint pilot_pending_source_key_unique unique(source_event_id,pending_key)
);

create index pilot_pending_by_scope
 on work.pilot_pending(site_label,unit_label,equipment_label,opened_at);
create index pilot_pending_source_event
 on work.pilot_pending(source_event_id);

create table work.pilot_pending_closure (
    id uuid primary key default gen_random_uuid(),
    pending_id uuid not null unique references work.pilot_pending(id),
    resolution_event_id uuid not null references foundation.event(id),
    resolution_interpretation_id uuid not null,
    resolution_summary text not null check(length(btrim(resolution_summary)) between 1 and 1000),
    closed_at timestamptz not null default clock_timestamp(),
    constraint pilot_pending_closure_interpretation_fk
      foreign key (resolution_event_id,resolution_interpretation_id)
      references foundation.pilot_interpretation(event_id,id)
);
create index pilot_pending_closure_source
 on work.pilot_pending_closure(resolution_event_id);

-- A failed automatic dispatch must not erase the interpretation or the
-- original event. Store an independent diagnosis to avoid misrepresenting
-- a completed Work claim as a Foundation INCIDENT.
create table work.pilot_pending_failure (
    source_interpretation_id uuid primary key
      references foundation.pilot_interpretation(id),
    sqlstate text not null check(sqlstate ~ '^[A-Z0-9]{5}$'),
    error_message text not null check(length(error_message)<=500),
    recorded_at timestamptz not null default clock_timestamp()
);

create function work.pilot_resolve_pending(
    p_pending_id uuid,
    p_resolution_interpretation_id uuid
) returns table(resolution_id uuid,receipt_status text)
language plpgsql security invoker set search_path=''
as $body$
declare
  v_pending work.pilot_pending%rowtype;
  v_interpretation foundation.pilot_interpretation%rowtype;
  v_previous work.pilot_pending_closure%rowtype;
  v_new uuid;
begin
  select * into v_pending from work.pilot_pending
   where id=p_pending_id;
  if not found then
    raise exception 'Unknown pilot pending' using errcode='22023';
  end if;
  select * into v_interpretation from foundation.pilot_interpretation
   where id=p_resolution_interpretation_id;
  if not found
     or v_interpretation.interpretation->>'domain'<>'work'
     or v_interpretation.event_id=v_pending.source_event_id
     or not exists(select 1 from foundation.event e
       where e.id=v_interpretation.event_id
         and e.raw_payload @> '{"synthetic":true}'::jsonb)
     or jsonb_typeof(v_interpretation.interpretation->'resolved_pending_ids')
       is distinct from 'array'
     or not (
       v_interpretation.interpretation->'resolved_pending_ids'
         @> jsonb_build_array(p_pending_id::text)
     )
  then
    raise exception 'Closure requires another synthetic Work event and explicit pending id'
      using errcode='22023';
  end if;

  insert into work.pilot_pending_closure(
    pending_id,resolution_event_id,resolution_interpretation_id,resolution_summary
  ) values(
    p_pending_id,v_interpretation.event_id,v_interpretation.id,
    v_interpretation.interpretation->>'summary'
  )
  on conflict(pending_id) do nothing
  returning id into v_new;
  if v_new is not null then
    return query select v_new,'RESOLVED'::text;
    return;
  end if;
  select * into v_previous from work.pilot_pending_closure
   where pending_id=p_pending_id;
  if v_previous.id is null then
    raise exception 'Concurrent resolution requires retry' using errcode='40001';
  end if;
  if v_previous.resolution_interpretation_id is distinct from
      p_resolution_interpretation_id then
    raise exception 'Already resolved with different evidence'
      using errcode='23505';
  end if;
  return query select v_previous.id,'DUPLICATE'::text;
end;
$body$;

create function work.pilot_process_pending_interpretation(
    p_interpretation_id uuid
) returns table(new_pending_count integer,new_resolution_count integer)
language plpgsql security invoker set search_path=''
as $body$
declare
  v_interp foundation.pilot_interpretation%rowtype;
  v_origin foundation.event%rowtype;
  v_raw jsonb;
  v_item jsonb;
  v_text text;
  v_key text;
  v_count integer:=0;
  v_closed integer:=0;
  v_resolution_id uuid;
  v_receipt text;
begin
  select * into v_interp from foundation.pilot_interpretation
   where id=p_interpretation_id;
  if not found then
    raise exception 'Unknown versioned interpretation' using errcode='22023';
  end if;
  select * into v_origin from foundation.event
   where id=v_interp.event_id and raw_payload @> '{"synthetic":true}'::jsonb;
  if not found then
    raise exception 'Pending pilot requires synthetic Foundation event'
      using errcode='22023';
  end if;
  if v_interp.interpretation->>'domain'<>'work' then
    return query select 0,0;
    return;
  end if;

  v_raw:=v_interp.interpretation->'pending';
  if v_raw is not null then
    if jsonb_typeof(v_raw)<>'array' or jsonb_array_length(v_raw)>25 then
      raise exception 'Invalid pending list (requires array <=25)'
        using errcode='22023';
    end if;
    for v_item in select value from jsonb_array_elements(v_raw)
    loop
      if jsonb_typeof(v_item)<>'string' then
        raise exception 'Pending entries must be strings' using errcode='22023';
      end if;
      v_text:=btrim(v_item #>> '{}');
      v_key:=lower(v_text);
      if length(v_key) not between 1 and 80 then
        raise exception 'Invalid pending key length' using errcode='22023';
      end if;
      insert into work.pilot_pending(
        source_event_id,source_interpretation_id,pending_key,pending_label,
        site_label,unit_label,equipment_label
      ) values (
        v_interp.event_id,v_interp.id,v_key,v_text,
        nullif(btrim(v_interp.interpretation #>> '{facts,site}'),''),
        nullif(btrim(v_interp.interpretation #>> '{facts,unit}'),''),
        nullif(btrim(v_interp.interpretation #>> '{facts,equipment}'),'')
      ) on conflict(source_event_id,pending_key) do nothing;
      if found then v_count:=v_count+1; end if;
    end loop;
  end if;

  v_raw:=v_interp.interpretation->'resolved_pending_ids';
  if v_raw is not null then
    if jsonb_typeof(v_raw)<>'array' or jsonb_array_length(v_raw)>25 then
      raise exception 'Invalid resolved_pending_ids list (requires array <=25)'
        using errcode='22023';
    end if;
    for v_item in select value from jsonb_array_elements(v_raw)
    loop
      if jsonb_typeof(v_item)<>'string' then
        raise exception 'Resolution identifiers must be UUID strings'
          using errcode='22023';
      end if;
      select r.resolution_id,r.receipt_status
        into v_resolution_id,v_receipt
        from work.pilot_resolve_pending(
          (v_item #>> '{}')::uuid,v_interp.id
        ) r;
      if v_receipt='RESOLVED' then v_closed:=v_closed+1; end if;
    end loop;
  end if;
  return query select v_count,v_closed;
end;
$body$;

create function work.pilot_on_interpretation_insert()
returns trigger
language plpgsql security invoker set search_path=''
as $body$
declare
  v_state text;
  v_message text;
begin
  begin
    perform work.pilot_process_pending_interpretation(new.id);
  exception when others then
    get stacked diagnostics v_state=returned_sqlstate,v_message=message_text;
    begin
      insert into work.pilot_pending_failure(
        source_interpretation_id,sqlstate,error_message
      ) values(new.id,v_state,left(v_message,500))
      on conflict(source_interpretation_id) do nothing;
    exception when others then
      -- Do not lose the newly submitted interpretation.
      null;
    end;
  end;
  return null;
end;
$body$;

create trigger pilot_followups_after_interpretation
after insert on foundation.pilot_interpretation
for each row execute function work.pilot_on_interpretation_insert();

create function work.pilot_pending_list(
    p_status text default 'OPEN',
    p_site text default null,
    p_unit text default null,
    p_equipment text default null
) returns table(
    pending_id uuid,
    pending_key text,
    pending_label text,
    status text,
    site text,
    unit text,
    equipment text,
    source_event_id uuid,
    source_interpretation_id uuid,
    opened_at timestamptz,
    resolution_event_id uuid,
    resolution_interpretation_id uuid,
    closed_at timestamptz
)
language plpgsql stable security invoker set search_path=''
as $body$
begin
 if p_status is not null and p_status not in ('OPEN','RESOLVED','ALL') then
   raise exception 'Status must be OPEN, RESOLVED or ALL'
      using errcode='22023';
 end if;
 return query
   select q.id,q.pending_key,q.pending_label,
     case when c.id is null then 'OPEN'::text else 'RESOLVED'::text end,
     q.site_label,q.unit_label,q.equipment_label,
     q.source_event_id,q.source_interpretation_id,q.opened_at,
     c.resolution_event_id,c.resolution_interpretation_id,c.closed_at
   from work.pilot_pending q
   left join work.pilot_pending_closure c on c.pending_id=q.id
   where (
     p_status is null or p_status='ALL'
     or (p_status='OPEN' and c.id is null)
     or (p_status='RESOLVED' and c.id is not null)
   )
   and (p_site is null or lower(btrim(q.site_label))=lower(btrim(p_site)))
   and (p_unit is null or lower(btrim(q.unit_label))=lower(btrim(p_unit)))
   and (p_equipment is null
        or lower(btrim(q.equipment_label))=lower(btrim(p_equipment)))
   order by q.opened_at,q.id limit 200;
end;
$body$;

-- Old F3 interpretations (including Claude's synthetic Faro Azul item)
-- were written before the F4 insert trigger existed.
-- One-shot bounded reconciliation, idempotent by (event_id, pending_key).
create function work.pilot_reconcile_pending(p_limit integer default 25)
returns table(source_interpretation_id uuid,added integer,closed integer)
language plpgsql security invoker set search_path=''
as $body$
declare v_id uuid; v_a integer; v_b integer;
begin
 if p_limit is null or p_limit not between 1 and 100 then
   raise exception 'Limit must be 1..100' using errcode='22023';
 end if;
 for v_id in
   select i.id from foundation.pilot_interpretation i
   where i.interpretation->>'domain'='work'
     and jsonb_typeof(i.interpretation->'pending')='array'
     and exists(
       select 1 from jsonb_array_elements_text(i.interpretation->'pending') t(key)
       where not exists(
         select 1 from work.pilot_pending q
         where q.source_event_id=i.event_id
           and q.pending_key=lower(btrim(t.key))
       )
     )
   order by i.recorded_at,i.id
   limit p_limit
 loop
   source_interpretation_id:=v_id;
   select r.new_pending_count,r.new_resolution_count into v_a,v_b
     from work.pilot_process_pending_interpretation(v_id) r;
   added:=v_a;closed:=v_b;
   return next;
 end loop;
end;
$body$;

-- Append-only source and closure records; historical resolution evidence
-- is never overwritten by later reports.
create trigger pilot_pending_immutable
 before update or delete on work.pilot_pending
 for each row execute function foundation.deny_canonical_mutation();
create trigger pilot_pending_no_truncate
 before truncate on work.pilot_pending
 for each statement execute function foundation.deny_canonical_mutation();
create trigger pilot_pending_closure_immutable
 before update or delete on work.pilot_pending_closure
 for each row execute function foundation.deny_canonical_mutation();
create trigger pilot_pending_closure_no_truncate
 before truncate on work.pilot_pending_closure
 for each statement execute function foundation.deny_canonical_mutation();
create trigger pilot_pending_failure_immutable
 before update or delete on work.pilot_pending_failure
 for each row execute function foundation.deny_canonical_mutation();
create trigger pilot_pending_failure_no_truncate
 before truncate on work.pilot_pending_failure
 for each statement execute function foundation.deny_canonical_mutation();

alter table work.pilot_pending enable row level security;
alter table work.pilot_pending force row level security;
alter table work.pilot_pending_closure enable row level security;
alter table work.pilot_pending_closure force row level security;
alter table work.pilot_pending_failure enable row level security;
alter table work.pilot_pending_failure force row level security;

revoke all on work.pilot_pending,work.pilot_pending_closure,
 work.pilot_pending_failure from public,anon,authenticated,service_role;
revoke all on function work.pilot_resolve_pending(uuid,uuid)
 from public,anon,authenticated,service_role;
revoke all on function work.pilot_process_pending_interpretation(uuid)
 from public,anon,authenticated,service_role;
revoke all on function work.pilot_on_interpretation_insert()
 from public,anon,authenticated,service_role;
revoke all on function work.pilot_pending_list(text,text,text,text)
 from public,anon,authenticated,service_role;
revoke all on function work.pilot_reconcile_pending(integer)
 from public,anon,authenticated,service_role;
