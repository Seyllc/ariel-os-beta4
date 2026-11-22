-- Canonical clean-build migration 027 / Ariel OS Beta 4.
-- Gate O4 (owner 2026-11-22, DECISIONS O-04): fixed charges and billing in
-- 30-minute blocks.
--   * Fixed-charge catalog (office.charge), like the rate card: amount,
--     date it applies from, source. An agent picks a charge; it never types
--     the amount.
--   * Every charge is optional and is proposed: the agent adds it to the
--     draft, the owner approves or rejects it (owner_confirmation event).
--     An invoice is not released while a charge waits for that answer;
--     a rejected charge is not shown and not counted.
--   * One service call per job, and only one kind (normal, emergency or
--     out of town). It covers the commute and is charged on top of the hours.
--   * Billing rounds the job's labor total up to 30-minute blocks (40 min ->
--     1 h). Blocks are shared among the labor lines by largest remainder, so
--     splitting by type of work never adds time. Work keeps the exact
--     minutes (W5-01); only the invoice rounds.

create table office.charge (
  code text not null check (code ~ '^[a-z][a-z_]{1,39}$'),
  kind text not null check (kind in ('SERVICE_CALL','TRIP','DISPOSAL','OTHER')),
  label text not null check (length(btrim(label)) between 1 and 120),
  amount numeric(8,2) not null check (amount>0),
  effective_from date not null,
  source text not null check (length(btrim(source)) between 1 and 200),
  recorded_at timestamptz not null default clock_timestamp(),
  primary key (code,effective_from)
);
create trigger charge_immutable before update or delete on office.charge
  for each row execute function foundation.deny_canonical_mutation();
create trigger charge_no_truncate before truncate on office.charge
  for each statement execute function foundation.deny_canonical_mutation();

insert into office.charge(code,kind,label,amount,effective_from,source) values
('service_call','SERVICE_CALL','Service Call',35,'2026-11-22','Owner decision O-04, 2026-11-22'),
('service_call_emergency','SERVICE_CALL','Emergency / After-Hours Service Call',50,'2026-11-22','Owner decision O-04, 2026-11-22'),
('service_call_out_of_town','SERVICE_CALL','Out-of-Town Service Call',50,'2026-11-22','Owner decision O-04, 2026-11-22'),
('material_trip','TRIP','Tool & Material Retrieval Trip',35,'2026-11-22','Owner decision O-04, 2026-11-22'),
('follow_up_visit','OTHER','Follow-up Service Visit',20,'2026-11-22','Owner decision O-04, 2026-11-22'),
('disposal_stove','DISPOSAL','Stove Removal & Haul-Away',35,'2026-11-22','Owner decision O-04, 2026-11-22'),
('disposal_toilet','DISPOSAL','Toilet Removal & Haul-Away',40,'2026-11-22','Owner decision O-04, 2026-11-22'),
('disposal_refrigerator','DISPOSAL','Refrigerator Removal & Haul-Away',90,'2026-11-22','Owner decision O-04, 2026-11-22');

create function office.charge_on(p_code text, p_on date) returns office.charge
language plpgsql stable security invoker set search_path='' as $body$
declare v office.charge%rowtype;
begin
  select * into v from office.charge where code=p_code and effective_from<=p_on
   order by effective_from desc limit 1;
  if not found then
    raise exception 'No charge % on %; ask the owner (catalog: office.charge)',p_code,p_on using errcode='22023';
  end if;
  return v;
end;
$body$;

-- Invoice lines: CHARGE joins LABOR and MATERIALS; labor keeps its real
-- minutes and its billed quantity.
alter table office.invoice_line drop constraint invoice_line_kind_check,
  drop constraint invoice_line_check;
alter table office.invoice_line add column charge_code text,
  add constraint invoice_line_kind_check check (kind in ('LABOR','MATERIALS','CHARGE')),
  add constraint invoice_line_labor_check check ((kind='LABOR')=(work_type is not null and minutes is not null)),
  add constraint invoice_line_charge_check check ((kind='CHARGE')=(charge_code is not null));

create table office.charge_decision (
  invoice_id uuid not null,
  line_no integer not null,
  decision text not null check (decision in ('APPROVED','REJECTED')),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp(),
  primary key (invoice_id,line_no),
  foreign key (invoice_id,line_no) references office.invoice_line(invoice_id,line_no)
);
create trigger charge_decision_immutable before update or delete on office.charge_decision
  for each row execute function foundation.deny_canonical_mutation();
create trigger charge_decision_no_truncate before truncate on office.charge_decision
  for each statement execute function foundation.deny_canonical_mutation();

-- Lines that count: everything except rejected charges.
create view office.invoice_line_billed as
select l.* from office.invoice_line l
 where not exists(select 1 from office.charge_decision d
                   where d.invoice_id=l.invoice_id and d.line_no=l.line_no and d.decision='REJECTED');

-- 30-minute blocks on the labor total, shared by largest remainder.
-- p_minutes: the lines' real minutes, in order. Returns billed hours per line.
create function office.billed_hours(p_minutes integer[]) returns numeric[]
language plpgsql immutable security invoker set search_path='' as $body$
declare v_blocks integer; v_base integer[]; v_left integer; i integer; r record;
begin
  v_blocks:=ceil(coalesce((select sum(m) from unnest(p_minutes) m),0)/30.0)::integer;
  select array_agg(m/30 order by o) into v_base from unnest(p_minutes) with ordinality t(m,o);
  v_left:=v_blocks-(select sum(b) from unnest(v_base) b);
  for r in select o from unnest(p_minutes) with ordinality t(m,o)
            order by m%30 desc, m desc, o limit greatest(v_left,0) loop
    v_base[r.o]:=v_base[r.o]+1;
  end loop;
  return (select array_agg(round(b*0.5,2) order by o) from unnest(v_base) with ordinality t(b,o));
end;
$body$;

drop function office.draft_invoice(uuid,text,text,text[],jsonb,uuid,jsonb,text,text[],integer);

-- p_labor: [{"work_type","minutes","title","description"}], exactly the
-- job's confirmed minutes; p_materials: [{"title","description","amount",
-- "receipt_document_id"}]; p_charges: [{"code","description"}], proposed
-- for the owner's approval.
create function office.draft_invoice(
  p_job_id uuid, p_case_key text, p_place text, p_billed_to text[], p_labor jsonb,
  p_source_event_id uuid, p_materials jsonb default '[]'::jsonb, p_reference text default null,
  p_notes text[] default array['Prices reflect labor, experience, tools, and warranty on workmanship.'],
  p_due_days integer default 15, p_charges jsonb default '[]'::jsonb
) returns uuid
language plpgsql security invoker set search_path='' as $body$
declare
  h record; v_work date; v_case uuid; v_inv uuid; v_no integer; v_line integer:=0; l jsonb; v_sum integer;
  v_hours numeric[]; v_i integer:=0; c office.charge%rowtype;
  v_issued date:=(clock_timestamp() at time zone 'America/Chicago')::date;
begin
  perform office.require_event(p_source_event_id);
  if exists(select 1 from office.invoice where job_id=p_job_id) then
    raise exception 'This job already has an invoice' using errcode='23505';
  end if;
  select * into h from work.job_hours(p_job_id);
  if h.job_id is null then
    raise exception 'Unknown job, or it has no visits with hours' using errcode='22023';
  end if;
  if h.pending_marks>0 or h.incomplete_visits>0 then
    raise exception 'Hours are not confirmed yet: % mark(s) wait for the owner, % visit(s) incomplete',
      h.pending_marks,h.incomplete_visits using errcode='22023';
  end if;
  if jsonb_typeof(p_labor) is distinct from 'array' or jsonb_array_length(p_labor)=0
     or jsonb_typeof(coalesce(p_materials,'[]'::jsonb))<>'array'
     or jsonb_typeof(coalesce(p_charges,'[]'::jsonb))<>'array' then
    raise exception 'Labor lines are required; materials and charges must be lists' using errcode='22023';
  end if;
  select sum((x->>'minutes')::integer) into v_sum from jsonb_array_elements(p_labor) x;
  if v_sum is distinct from h.counted_minutes then
    raise exception 'Labor lines split % minute(s), the job has % confirmed',v_sum,h.counted_minutes
      using errcode='22023';
  end if;
  v_hours:=office.billed_hours((select array_agg((x->>'minutes')::integer order by o)
                                  from jsonb_array_elements(p_labor) with ordinality t(x,o)));
  if 0=any(v_hours) then
    raise exception 'A labor line gets no 30-minute block after rounding the total; merge it into another line'
      using errcode='22023';
  end if;
  if (select count(*) from jsonb_array_elements(coalesce(p_charges,'[]'::jsonb)) x
       where exists(select 1 from office.charge k where k.code=x->>'code' and k.kind='SERVICE_CALL'))>1 then
    raise exception 'One service call per job (normal, emergency or out of town, not two)' using errcode='22023';
  end if;
  select (max(arrival) at time zone 'America/Chicago')::date into v_work
    from work.visit_hours where job_id=p_job_id and hours_status='COMPLETE';
  v_case:=office.open_case(p_case_key,'INVOICE','Invoice: '||p_place,p_source_event_id,
    'Invoice for job '||h.job_system||' '||h.job_ref,h.organization);
  update office.invoice_series set next_no=next_no+1 where prefix='INV-' returning next_no-1 into v_no;
  insert into office.invoice(case_id,job_id,number,place,billed_to,reference,issued_on,due_on,notes,work_date,source_event_id)
  values (v_case,p_job_id,'INV-'||lpad(v_no::text,5,'0')||'-'||p_place,p_place,p_billed_to,p_reference,
          v_issued,v_issued+p_due_days,p_notes,v_work,p_source_event_id)
  returning id into v_inv;
  for l in select * from jsonb_array_elements(coalesce(p_charges,'[]'::jsonb)) loop
    v_line:=v_line+1;
    c:=office.charge_on(l->>'code',v_work);
    insert into office.invoice_line(invoice_id,line_no,kind,charge_code,title,description,rate,quantity)
    values (v_inv,v_line,'CHARGE',c.code,c.label,l->>'description',c.amount,1);
  end loop;
  for l in select * from jsonb_array_elements(p_labor) loop
    v_line:=v_line+1; v_i:=v_i+1;
    insert into office.invoice_line(invoice_id,line_no,kind,work_type,title,description,minutes,rate,quantity)
    values (v_inv,v_line,'LABOR',l->>'work_type',l->>'title',l->>'description',(l->>'minutes')::integer,
            office.rate_on(l->>'work_type',v_work),v_hours[v_i]);
  end loop;
  for l in select * from jsonb_array_elements(coalesce(p_materials,'[]'::jsonb)) loop
    v_line:=v_line+1;
    insert into office.invoice_line(invoice_id,line_no,kind,title,description,rate,quantity,receipt_document_id)
    values (v_inv,v_line,'MATERIALS',l->>'title',l->>'description',(l->>'amount')::numeric,1,
            (l->>'receipt_document_id')::uuid);
  end loop;
  return v_inv;
end;
$body$;

-- The owner approves or rejects each proposed charge.
create function office.decide_charge(p_invoice_id uuid, p_line_no integer, p_decision text, p_source_event_id uuid)
returns text
language plpgsql security invoker set search_path='' as $body$
begin
  perform office.require_event(p_source_event_id);
  if not exists(select 1 from foundation.event e where e.id=p_source_event_id and e.source_kind='owner_confirmation') then
    raise exception 'Only the owner decides a charge (owner_confirmation event)' using errcode='22023';
  end if;
  if not exists(select 1 from office.invoice_line where invoice_id=p_invoice_id and line_no=p_line_no and kind='CHARGE') then
    raise exception 'No proposed charge at that line' using errcode='22023';
  end if;
  if exists(select 1 from office.invoice_release where invoice_id=p_invoice_id) then
    raise exception 'The invoice is already released' using errcode='22023';
  end if;
  insert into office.charge_decision(invoice_id,line_no,decision,source_event_id)
  values (p_invoice_id,p_line_no,p_decision,p_source_event_id) on conflict (invoice_id,line_no) do nothing;
  return case when found then p_decision else 'DUPLICATE' end;
end;
$body$;

-- Release also needs every proposed charge decided.
create or replace function office.release_invoice(p_invoice_id uuid, p_source_event_id uuid, p_owner_override_reason text default null)
returns text
language plpgsql security invoker set search_path='' as $body$
declare v_state text; v_mode text; v_open integer;
begin
  perform office.require_event(p_source_event_id);
  select j.internal_state into v_state from office.invoice i join work.job_current j on j.job_id=i.job_id
   where i.id=p_invoice_id;
  if v_state is null then raise exception 'Unknown invoice' using errcode='22023'; end if;
  if exists(select 1 from office.invoice_release where invoice_id=p_invoice_id) then return 'DUPLICATE'; end if;
  select count(*) into v_open from office.invoice_line l
   where l.invoice_id=p_invoice_id and l.kind='CHARGE'
     and not exists(select 1 from office.charge_decision d where d.invoice_id=l.invoice_id and d.line_no=l.line_no);
  if v_open>0 then
    raise exception '% proposed charge(s) wait for the owner''s answer',v_open using errcode='22023';
  end if;
  if v_state='DONE' then
    v_mode:='JOB_DONE';
  elsif p_owner_override_reason is not null then
    if not exists(select 1 from foundation.event e where e.id=p_source_event_id and e.source_kind='owner_confirmation') then
      raise exception 'Only the owner can release an invoice for a job that is not DONE (owner_confirmation event)'
        using errcode='22023';
    end if;
    v_mode:='OWNER_OVERRIDE';
  else
    raise exception 'The job is %, not DONE: the invoice stays a draft (rule O-03)',v_state using errcode='22023';
  end if;
  insert into office.invoice_release(invoice_id,mode,reason,source_event_id)
  values (p_invoice_id,v_mode,case when v_mode='OWNER_OVERRIDE' then p_owner_override_reason end,p_source_event_id);
  return v_mode;
end;
$body$;

create or replace function office.invoice_payload(p_invoice_id uuid) returns jsonb
language plpgsql stable security invoker set search_path='' as $body$
declare i office.invoice%rowtype; s office.issuer%rowtype;
begin
  select * into i from office.invoice where id=p_invoice_id;
  if not found then raise exception 'Unknown invoice' using errcode='22023'; end if;
  select * into s from office.issuer order by recorded_at desc limit 1;
  if not found then
    raise exception 'No issuer block yet; set it with office.set_issuer(name, lines, event)' using errcode='22023';
  end if;
  return jsonb_build_object(
    'title',upper(i.place),
    'issuer',jsonb_build_object('name',s.name,'lines',to_jsonb(s.lines)),
    'billed_to',to_jsonb(i.billed_to),
    'date_issued',trim(to_char(i.issued_on,'FMMonth DD, YYYY')),
    'due_date',trim(to_char(i.due_on,'FMMonth DD, YYYY')),
    'number',i.number,
    'reference',i.reference,
    'items',(select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('title',l.title,'description',l.description,
               'rate',l.rate,'qty',l.quantity)) order by l.line_no)
               from office.invoice_line_billed l where l.invoice_id=i.id),
    'payments','[]'::jsonb,
    'notes',to_jsonb(i.notes),
    'attachments','[]'::jsonb,
    'total',(select sum(l.rate*l.quantity) from office.invoice_line_billed l where l.invoice_id=i.id),
    'charges_waiting',(select count(*) from office.invoice_line l where l.invoice_id=i.id and l.kind='CHARGE'
                         and not exists(select 1 from office.charge_decision d where d.invoice_id=l.invoice_id and d.line_no=l.line_no)),
    'released',exists(select 1 from office.invoice_release r where r.invoice_id=i.id));
end;
$body$;

create or replace view office.invoice_status as
select i.id as invoice_id,i.number,i.place,i.issued_on,i.work_date,
       (select sum(l.rate*l.quantity) from office.invoice_line_billed l where l.invoice_id=i.id) as total,
       j.internal_state as job_state,j.internal_reason as job_reason,
       r.mode as release_mode,
       (select m.kind from office.milestone m where m.case_id=i.case_id order by m.occurred_at desc,m.recorded_at desc limit 1) as last_milestone,
       case when r.invoice_id is not null then 'RELEASED'
            when j.internal_state='DONE' then 'READY'
            else 'HELD' end as status
  from office.invoice i
  join work.job_current j on j.job_id=i.job_id
  left join office.invoice_release r on r.invoice_id=i.id;

update foundation.capability
   set contract=contract||jsonb_build_object('invoice',
  'office.draft_invoice(job, case_key, place, billed_to[], labor[{work_type,minutes,title}], event[, materials[{title,amount}], reference, notes[], due_days, charges[{code}]]): labor splits the job''s confirmed minutes; billed in 30-min blocks on the total; rates from office.rate, charges from office.charge (one service call per job, on top of hours). Ask the owner about each charge: office.decide_charge(invoice, line, APPROVED|REJECTED, owner event). office.release_invoice needs charges decided and the job DONE (O-03). PDF JSON: office.invoice_payload(invoice).')
 where area='office.cases';

revoke all on office.charge, office.charge_decision, office.invoice_line_billed from public,anon,authenticated,service_role;
revoke all on all functions in schema office from public,anon,authenticated,service_role;
