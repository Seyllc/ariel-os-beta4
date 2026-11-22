-- Canonical clean-build migration 026 / Ariel OS Beta 4.
-- Gate O3 (owner 2026-11-21 23:36 CST): an invoice built from Work.
--   * Rate card (DECISIONS O-02): one hourly rate per type of work, with the
--     date it applies from; an invoice uses the rate in force on the date of
--     the work. A labor line's rate is never typed by an agent.
--   * Hours come from Work: the labor lines of an invoice split exactly the
--     job's confirmed minutes (work.job_hours). Unconfirmed marks or
--     incomplete visits stop the draft and say why. Work is read, never
--     changed.
--   * Materials are their own lines, at the given amount (the receipt can be
--     an Office document).
--   * Rule O-03: a draft can be made at any time; marking the invoice as
--     sent needs its job DONE, or the owner's override with a reason.
--   * The PDF keeps the client's current layout: office.invoice_payload()
--     returns the JSON that tools/office/invoice_pdf.py renders. The issuer
--     block is set at run time (office.set_issuer), never in Git.
--   * Numbering continues the owner's series: INV-<5 digits>-<place>.

create table office.rate (
  work_type text not null check (work_type ~ '^[a-z][a-z_]{1,39}$'),
  label text not null check (length(btrim(label)) between 1 and 120),
  hourly_rate numeric(8,2) not null check (hourly_rate>0),
  effective_from date not null,
  source text not null check (length(btrim(source)) between 1 and 200),
  recorded_at timestamptz not null default clock_timestamp(),
  primary key (work_type,effective_from)
);

create table office.issuer (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(btrim(name)) between 1 and 120),
  lines text[] not null check (cardinality(lines) between 1 and 8),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp()
);

-- Technical counter (P-E2E-03a): the next number of the series.
create table office.invoice_series (
  prefix text primary key,
  next_no integer not null check (next_no>=1)
);

create table office.invoice (
  id uuid primary key default gen_random_uuid(),
  case_id uuid not null unique references office.cases(id),
  job_id uuid not null unique references work.job(id),
  number text not null unique,
  place text not null check (length(btrim(place)) between 1 and 80),
  billed_to text[] not null check (cardinality(billed_to) between 1 and 8),
  reference text check (reference is null or length(btrim(reference)) between 1 and 120),
  issued_on date not null,
  due_on date not null check (due_on>=issued_on),
  notes text[] not null default '{}',
  work_date date not null,
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp()
);

create table office.invoice_line (
  invoice_id uuid not null references office.invoice(id),
  line_no integer not null check (line_no>=1),
  kind text not null check (kind in ('LABOR','MATERIALS')),
  work_type text,
  title text not null check (length(btrim(title)) between 1 and 120),
  description text check (description is null or length(btrim(description)) between 1 and 600),
  minutes integer check (minutes is null or minutes>0),
  rate numeric(8,2) not null check (rate>=0),
  quantity numeric(8,2) not null check (quantity>0),
  receipt_document_id uuid references office.document(id),
  primary key (invoice_id,line_no),
  check ((kind='LABOR')=(work_type is not null and minutes is not null))
);

-- O-03: the record that lets an invoice go out.
create table office.invoice_release (
  invoice_id uuid primary key references office.invoice(id),
  mode text not null check (mode in ('JOB_DONE','OWNER_OVERRIDE')),
  reason text check (reason is null or length(btrim(reason)) between 1 and 300),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp(),
  check ((mode='OWNER_OVERRIDE')=(reason is not null))
);

do $ao$
declare t text;
begin
  foreach t in array array['rate','issuer','invoice','invoice_line','invoice_release'] loop
    execute format('create trigger %I before update or delete on office.%I
                      for each row execute function foundation.deny_canonical_mutation()',t||'_immutable',t);
    execute format('create trigger %I before truncate on office.%I
                      for each statement execute function foundation.deny_canonical_mutation()',t||'_no_truncate',t);
  end loop;
end;
$ao$;

-- O-02, owner decision 2026-11-21 («unifícalo»). Applies from that date;
-- older work has no rate and is asked about, never guessed.
insert into office.invoice_series values ('INV-',101);
insert into office.rate(work_type,label,hourly_rate,effective_from,source) values
('general','General, drywall, carpentry, flooring, hauling, simple installs',35,'2026-11-21','Owner decision O-02, 2026-11-21'),
('appliance','Appliance installation',40,'2026-11-21','Owner decision O-02, 2026-11-21'),
('plumbing','Plumbing and roofing (water heater pilot included)',45,'2026-11-21','Owner decision O-02, 2026-11-21'),
('hvac','HVAC diagnosis, repair and heating inspection',50,'2026-11-21','Owner decision O-02, 2026-11-21'),
('locksmith','Locks',65,'2026-11-21','Owner decision O-02, 2026-11-21'),
('electrical','Electrical',75,'2026-11-21','Owner decision O-02, 2026-11-21');

create function office.rate_on(p_work_type text, p_on date) returns numeric
language plpgsql stable security invoker set search_path='' as $body$
declare v numeric;
begin
  select hourly_rate into v from office.rate
   where work_type=p_work_type and effective_from<=p_on order by effective_from desc limit 1;
  if v is null then
    raise exception 'No rate for % on %; ask the owner (rate card: office.rate)',p_work_type,p_on
      using errcode='22023';
  end if;
  return v;
end;
$body$;

create function office.set_issuer(p_name text, p_lines text[], p_source_event_id uuid) returns uuid
language plpgsql security invoker set search_path='' as $body$
declare v_id uuid;
begin
  perform office.require_event(p_source_event_id);
  insert into office.issuer(name,lines,source_event_id) values (p_name,p_lines,p_source_event_id) returning id into v_id;
  return v_id;
end;
$body$;

-- A draft from the job's confirmed hours. p_labor: [{"work_type","minutes",
-- "title","description"}] splitting exactly the confirmed minutes;
-- p_materials: [{"title","description","amount","receipt_document_id"}].
create function office.draft_invoice(
  p_job_id uuid, p_case_key text, p_place text, p_billed_to text[], p_labor jsonb,
  p_source_event_id uuid, p_materials jsonb default '[]'::jsonb, p_reference text default null,
  p_notes text[] default array['Prices reflect labor, experience, tools, and warranty on workmanship.'],
  p_due_days integer default 15
) returns uuid
language plpgsql security invoker set search_path='' as $body$
declare
  h record; v_work date; v_case uuid; v_inv uuid; v_no integer; v_line integer:=0; l jsonb; v_sum integer;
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
     or jsonb_typeof(coalesce(p_materials,'[]'::jsonb))<>'array' then
    raise exception 'Labor lines are required; materials must be a list' using errcode='22023';
  end if;
  select sum((x->>'minutes')::integer) into v_sum from jsonb_array_elements(p_labor) x;
  if v_sum is distinct from h.counted_minutes then
    raise exception 'Labor lines split % minute(s), the job has % confirmed',v_sum,h.counted_minutes
      using errcode='22023';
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
  for l in select * from jsonb_array_elements(p_labor) loop
    v_line:=v_line+1;
    insert into office.invoice_line(invoice_id,line_no,kind,work_type,title,description,minutes,rate,quantity)
    values (v_inv,v_line,'LABOR',l->>'work_type',l->>'title',l->>'description',(l->>'minutes')::integer,
            office.rate_on(l->>'work_type',v_work),round((l->>'minutes')::numeric/60,2));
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

-- O-03: the job must be DONE, or the owner overrides with a reason.
create function office.release_invoice(p_invoice_id uuid, p_source_event_id uuid, p_owner_override_reason text default null)
returns text
language plpgsql security invoker set search_path='' as $body$
declare v_state text; v_mode text;
begin
  perform office.require_event(p_source_event_id);
  select j.internal_state into v_state from office.invoice i join work.job_current j on j.job_id=i.job_id
   where i.id=p_invoice_id;
  if v_state is null then raise exception 'Unknown invoice' using errcode='22023'; end if;
  if exists(select 1 from office.invoice_release where invoice_id=p_invoice_id) then return 'DUPLICATE'; end if;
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

-- Submitting an invoice case needs its release (O-03), on the generic path too.
create or replace function office.record_milestone(
  p_case_id uuid, p_kind text, p_occurred_at timestamptz, p_source_event_id uuid,
  p_document_id uuid default null, p_version_no integer default null,
  p_outcome text default null, p_note text default null
) returns uuid
language plpgsql security invoker set search_path='' as $body$
declare v_ver uuid; v_id uuid;
begin
  perform office.require_event(p_source_event_id);
  if p_document_id is not null then
    select v.id into v_ver from office.document_version v
      join office.case_document cd on cd.document_id=v.document_id and cd.case_id=p_case_id
     where v.document_id=p_document_id and v.version_no=p_version_no;
    if v_ver is null then
      raise exception 'That version does not exist or its document is not in this case' using errcode='22023';
    end if;
  end if;
  if p_kind in ('PREPARED','SUBMITTED') and v_ver is null then
    raise exception '% needs the document version it refers to',p_kind using errcode='22023';
  end if;
  if p_kind='SUBMITTED' and not exists(select 1 from office.milestone m
       where m.case_id=p_case_id and m.kind='PREPARED' and m.document_version_id=v_ver) then
    raise exception 'Only a prepared version can be submitted' using errcode='22023';
  end if;
  if p_kind='SUBMITTED' and exists(select 1 from office.invoice i where i.case_id=p_case_id)
     and not exists(select 1 from office.invoice i join office.invoice_release r on r.invoice_id=i.id
                     where i.case_id=p_case_id) then
    raise exception 'This invoice is not released: its job must be DONE or the owner must override (rule O-03)'
      using errcode='22023';
  end if;
  if p_kind='RESOLVED' and not exists(select 1 from office.milestone m
       where m.case_id=p_case_id and m.kind='SUBMITTED' and m.occurred_at<=p_occurred_at) then
    raise exception 'A case is resolved only after something was submitted' using errcode='22023';
  end if;
  insert into office.milestone(case_id,kind,document_version_id,outcome,note,occurred_at,source_event_id)
  values (p_case_id,p_kind,v_ver,p_outcome,p_note,p_occurred_at,p_source_event_id)
  returning id into v_id;
  return v_id;
end;
$body$;

-- The JSON tools/office/invoice_pdf.py renders, in the client's layout.
create function office.invoice_payload(p_invoice_id uuid) returns jsonb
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
               from office.invoice_line l where l.invoice_id=i.id),
    'payments','[]'::jsonb,
    'notes',to_jsonb(i.notes),
    'attachments','[]'::jsonb,
    'total',(select sum(l.rate*l.quantity) from office.invoice_line l where l.invoice_id=i.id),
    'released',exists(select 1 from office.invoice_release r where r.invoice_id=i.id));
end;
$body$;

-- R3/R4 support: what is held back and why.
create view office.invoice_status as
select i.id as invoice_id,i.number,i.place,i.issued_on,i.work_date,
       (select sum(l.rate*l.quantity) from office.invoice_line l where l.invoice_id=i.id) as total,
       j.internal_state as job_state,j.internal_reason as job_reason,
       r.mode as release_mode,
       (select m.kind from office.milestone m where m.case_id=i.case_id order by m.occurred_at desc,m.recorded_at desc limit 1) as last_milestone,
       case when r.invoice_id is not null then 'RELEASED'
            when j.internal_state='DONE' then 'READY'
            else 'HELD' end as status
  from office.invoice i
  join work.job_current j on j.job_id=i.job_id
  left join office.invoice_release r on r.invoice_id=i.id;

create or replace function office.count_cases() returns jsonb
language sql stable security invoker set search_path='' as $body$
select jsonb_build_object(
  'open_cases',(select count(*) from office.case_current where state in ('OPEN','WAITING') and not sensitive),
  'sensitive_cases',(select count(*) from office.cases where sensitive),
  'open_requirements',(select coalesce(sum(open_requirements),0) from office.case_current where not sensitive),
  'deadlines_14d',(select count(*) from office.deadline d join office.cases c on c.id=d.case_id
                    where not c.sensitive and d.due_at between clock_timestamp() and clock_timestamp()+interval '14 days'),
  'invoices_held',(select count(*) from office.invoice_status where status='HELD'),
  'invoices_ready',(select count(*) from office.invoice_status where status='READY'));
$body$;

update foundation.capability
   set detail_fns=array['office.case_timeline(uuid)','office.invoice_payload(uuid)']::regprocedure[],
       contract=contract||jsonb_build_object('invoice',
  'office.draft_invoice(job, case_key, place, billed_to[], labor[{work_type,minutes,title,description}], event[, materials[{title,description,amount,receipt_document_id}], reference, notes[], due_days]): labor minutes must split exactly the job''s confirmed minutes; each labor rate comes from office.rate on the work date (types: general, appliance, plumbing, hvac, locksmith, electrical). office.release_invoice(invoice, event[, owner override reason]) needs the job DONE (rule O-03). office.invoice_payload(invoice) gives the JSON for tools/office/invoice_pdf.py; register the PDF as a document version, then PREPARED and SUBMITTED milestones. Status: office.invoice_status (HELD / READY / RELEASED).')
 where area='office.cases';

revoke all on office.rate, office.issuer, office.invoice_series, office.invoice, office.invoice_line,
  office.invoice_release, office.invoice_status from public,anon,authenticated,service_role;
revoke all on all functions in schema office from public,anon,authenticated,service_role;
