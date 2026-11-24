-- Canonical clean-build migration 031 / Ariel OS Beta 4.
-- Gate O6, Office as the owner's personal administrative office (prompt
-- 2026-11-24 030-032; OFFICE_DOMAIN): personal, LLC, legal, government and
-- school paperwork. No real paperwork is pending today, so this gate is
-- designed and tested with hypothetical cases.
--   * Where the original lives: office.document_location. Originals live in
--     Google Drive (or on paper); Supabase keeps only the reference, the hash
--     and the extracted data. A version can have several locations; a new
--     one never erases the old one.
--   * What a document says: office.document_extract. Fields an agent
--     extracts stay unconfirmed until the owner confirms them, in another
--     row that points to the extract it confirms.
--   * A deadline now ends: office.deadline_outcome (MET, MISSED, MOVED,
--     CANCELLED). MOVED creates the new deadline linked to the old one.
--   * Renewals (licenses, vehicle registration, insurance, the LLC annual
--     report): office.recurrence says every how long and how early to warn.
--     When a RENEWAL or EXPIRATION deadline is MET, the next one is
--     PROPOSED, not created, until the owner confirms it.
--   * office.agenda(days): what is pending across OPEN and WAITING cases,
--     including renewal notices whose lead time has started. It is what an
--     agent reads to answer "what do I have pending?".
--   * office.case_brief(case_key): one case for an agent (state,
--     requirements, deadlines and their outcomes, documents with their
--     current version and location, the last 10 steps). It does not load
--     other cases (Progressive Retrieval).
-- Not in this gate: the real connection to Drive (only the locator is
-- stored), OCR, and automatic reminders to the phone.

-- 1. Where each version lives, and what it says.
create table office.document_location (
  id uuid primary key default gen_random_uuid(),
  document_version_id uuid not null references office.document_version(id),
  store text not null check (store in ('GDRIVE','SUPABASE_STORAGE','PHYSICAL','OTHER')),
  locator text not null check (length(btrim(locator)) between 1 and 500),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp(),
  unique (document_version_id,store,locator)
);

create table office.document_extract (
  id uuid primary key default gen_random_uuid(),
  document_version_id uuid not null references office.document_version(id),
  fields jsonb not null check (jsonb_typeof(fields)='object' and fields<>'{}'::jsonb and length(fields::text)<=4000),
  extracted_by text not null check (length(btrim(extracted_by)) between 1 and 80),
  confirmed boolean not null default false,
  confirms_extract_id uuid references office.document_extract(id),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp(),
  check (confirmed=(confirms_extract_id is not null))
);
create unique index document_extract_confirmed_once on office.document_extract(confirms_extract_id)
  where confirms_extract_id is not null;

-- 2. Deadlines end; a moved deadline links to the one it replaces; a
-- renewal links to the deadline it renews.
alter table office.deadline add column replaces_deadline_id uuid references office.deadline(id),
  add column renews_deadline_id uuid references office.deadline(id);
create unique index deadline_replaced_once on office.deadline(replaces_deadline_id) where replaces_deadline_id is not null;
create unique index deadline_renewed_once on office.deadline(renews_deadline_id) where renews_deadline_id is not null;

create table office.deadline_outcome (
  deadline_id uuid primary key references office.deadline(id),
  outcome text not null check (outcome in ('MET','MISSED','MOVED','CANCELLED')),
  new_due_at timestamptz,
  note text check (note is null or length(btrim(note)) between 1 and 300),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp(),
  check ((outcome='MOVED')=(new_due_at is not null))
);

-- 3. Recurrence, on a case or on one deadline; the latest one wins.
create table office.recurrence (
  id uuid primary key default gen_random_uuid(),
  case_id uuid references office.cases(id),
  deadline_id uuid references office.deadline(id),
  every interval not null check (every>=interval '1 day' and every<=interval '20 years'),
  lead_time interval not null check (lead_time>=interval '0' and lead_time<=interval '2 years'),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp(),
  check (num_nonnulls(case_id,deadline_id)=1)
);

-- The next renewal, proposed when one is MET; the owner decides.
create table office.renewal_proposal (
  id uuid primary key default gen_random_uuid(),
  deadline_id uuid not null unique references office.deadline(id),
  due_at timestamptz not null,
  source_event_id uuid not null references foundation.event(id),
  opened_at timestamptz not null default clock_timestamp()
);
create table office.renewal_decision (
  proposal_id uuid primary key references office.renewal_proposal(id),
  decision text not null check (decision in ('ACCEPTED','REJECTED')),
  result_deadline_id uuid references office.deadline(id),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp(),
  check ((decision='ACCEPTED')=(result_deadline_id is not null))
);

do $ao$
declare t text;
begin
  foreach t in array array['document_location','document_extract','deadline_outcome','recurrence',
                           'renewal_proposal','renewal_decision'] loop
    execute format('create trigger %I before update or delete on office.%I
                      for each row execute function foundation.deny_canonical_mutation()',t||'_immutable',t);
    execute format('create trigger %I before truncate on office.%I
                      for each statement execute function foundation.deny_canonical_mutation()',t||'_no_truncate',t);
  end loop;
end;
$ao$;

-- An owner decision needs his words (owner_confirmation event).
create function office.require_owner(p_event_id uuid, p_what text) returns void
language plpgsql stable security invoker set search_path='' as $body$
begin
  perform office.require_event(p_event_id);
  if not exists(select 1 from foundation.event e where e.id=p_event_id and e.source_kind='owner_confirmation'
                 and nullif(btrim(e.raw_text),'') is not null) then
    raise exception 'Only the owner %: owner_confirmation event with his words',p_what using errcode='22023';
  end if;
end;
$body$;

create function office.version_id(p_document_id uuid, p_version_no integer) returns uuid
language plpgsql stable security invoker set search_path='' as $body$
declare v uuid;
begin
  select id into v from office.document_version where document_id=p_document_id and version_no=p_version_no;
  if v is null then raise exception 'Unknown document version' using errcode='22023'; end if;
  return v;
end;
$body$;

-- Projections.
create view office.deadline_current as
select d.id as deadline_id,d.case_id,d.kind,d.label,d.due_at,d.replaces_deadline_id,d.renews_deadline_id,
       o.outcome,o.new_due_at,o.note,(o.deadline_id is null) as open,
       coalesce(o.source_event_id,d.source_event_id) as ref
  from office.deadline d
  left join office.deadline_outcome o on o.deadline_id=d.id;

create view office.document_extract_current as
select distinct on (x.document_version_id) x.document_version_id,x.id as extract_id,x.fields,x.extracted_by,
       x.confirmed,x.confirms_extract_id,x.source_event_id,x.recorded_at
  from office.document_extract x
 order by x.document_version_id,x.recorded_at desc,x.confirmed desc;

create or replace view office.case_current as
select c.id as case_id,c.case_key,c.kind,c.title,c.institution,c.sensitive,
       coalesce(st.state,'OPEN') as state,st.reason,
       (select count(*) from office.case_document d where d.case_id=c.id) as documents,
       (select count(*) from office.requirement r where r.case_id=c.id
          and not exists(select 1 from office.requirement_closure x where x.requirement_id=r.id)) as open_requirements,
       (select min(d.due_at) from office.deadline d where d.case_id=c.id and d.due_at>=clock_timestamp()
           and not exists(select 1 from office.deadline_outcome o where o.deadline_id=d.id)) as next_deadline,
       (select m.kind from office.milestone m where m.case_id=c.id order by m.occurred_at desc,m.recorded_at desc limit 1) as last_milestone,
       c.recorded_at as opened_at,
       greatest(c.recorded_at,st.recorded_at) as last_change,
       coalesce(st.source_event_id,c.opened_by_event_id) as ref
  from office.cases c
  left join lateral (select s.state,s.reason,s.recorded_at,s.source_event_id from office.case_state s
                      where s.case_id=c.id order by s.recorded_at desc,s.id desc limit 1) st on true;

create or replace function office.count_cases() returns jsonb
language sql stable security invoker set search_path='' as $body$
select jsonb_build_object(
  'open_cases',(select count(*) from office.case_current where state in ('OPEN','WAITING') and not sensitive),
  'sensitive_cases',(select count(*) from office.cases where sensitive),
  'open_requirements',(select coalesce(sum(open_requirements),0) from office.case_current where not sensitive),
  'deadlines_14d',(select count(*) from office.deadline_current d join office.cases c on c.id=d.case_id
                    where not c.sensitive and d.open and d.due_at between clock_timestamp() and clock_timestamp()+interval '14 days'),
  'invoices_held',(select count(*) from office.invoice_status where status='HELD'),
  'invoices_ready',(select count(*) from office.invoice_status where status='READY'));
$body$;

-- Writes.
create function office.add_location(p_document_id uuid, p_version_no integer, p_store text, p_locator text,
                                    p_source_event_id uuid) returns text
language plpgsql security invoker set search_path='' as $body$
declare v_ver uuid;
begin
  perform office.require_event(p_source_event_id);
  v_ver:=office.version_id(p_document_id,p_version_no);
  insert into office.document_location(document_version_id,store,locator,source_event_id)
  values (v_ver,p_store,btrim(p_locator),p_source_event_id)
  on conflict (document_version_id,store,locator) do nothing;
  return case when found then 'RECORDED' else 'ALREADY_RECORDED' end;
end;
$body$;

create function office.record_extract(p_document_id uuid, p_version_no integer, p_fields jsonb,
                                      p_extracted_by text, p_source_event_id uuid) returns uuid
language plpgsql security invoker set search_path='' as $body$
declare v_ver uuid; v_id uuid;
begin
  perform office.require_event(p_source_event_id);
  v_ver:=office.version_id(p_document_id,p_version_no);
  select id into v_id from office.document_extract
   where document_version_id=v_ver and not confirmed and fields=p_fields and source_event_id=p_source_event_id;
  if found then return v_id; end if;
  insert into office.document_extract(document_version_id,fields,extracted_by,source_event_id)
  values (v_ver,p_fields,btrim(p_extracted_by),p_source_event_id) returning id into v_id;
  return v_id;
end;
$body$;

-- The owner confirms what was extracted, as is or corrected.
create function office.confirm_extract(p_extract_id uuid, p_source_event_id uuid, p_fields jsonb default null)
returns uuid
language plpgsql security invoker set search_path='' as $body$
declare x office.document_extract%rowtype; v_id uuid;
begin
  perform office.require_owner(p_source_event_id,'confirms extracted data');
  select * into x from office.document_extract where id=p_extract_id;
  if not found or x.confirmed then
    raise exception 'Confirm an unconfirmed extract' using errcode='22023';
  end if;
  select id into v_id from office.document_extract where confirms_extract_id=p_extract_id;
  if found then return v_id; end if;
  insert into office.document_extract(document_version_id,fields,extracted_by,confirmed,confirms_extract_id,source_event_id)
  values (x.document_version_id,coalesce(p_fields,x.fields),'owner',true,p_extract_id,p_source_event_id)
  returning id into v_id;
  return v_id;
end;
$body$;

create function office.set_recurrence(p_every interval, p_lead_time interval, p_source_event_id uuid,
                                      p_case_id uuid default null, p_deadline_id uuid default null) returns uuid
language plpgsql security invoker set search_path='' as $body$
declare r office.recurrence%rowtype;
begin
  perform office.require_event(p_source_event_id);
  if num_nonnulls(p_case_id,p_deadline_id)<>1 then
    raise exception 'A recurrence belongs to a case or to one deadline' using errcode='22023';
  end if;
  select * into r from office.recurrence
   where case_id is not distinct from p_case_id and deadline_id is not distinct from p_deadline_id
   order by recorded_at desc,id desc limit 1;
  if found and r.every=p_every and r.lead_time=p_lead_time then return r.id; end if;
  insert into office.recurrence(case_id,deadline_id,every,lead_time,source_event_id)
  values (p_case_id,p_deadline_id,p_every,p_lead_time,p_source_event_id) returning id into r.id;
  return r.id;
end;
$body$;

-- The recurrence that applies to a deadline: its own, else the one of the
-- deadline it renews or replaces (up the chain), else its case's.
create function office.recurrence_for(p_deadline_id uuid) returns office.recurrence
language sql stable security invoker set search_path='' as $body$
with recursive chain(id,case_id,depth) as (
  select d.id,d.case_id,0 from office.deadline d where d.id=p_deadline_id
  union all
  select p.id,p.case_id,c.depth+1 from chain c join office.deadline d on d.id=c.id
    join office.deadline p on p.id=coalesce(d.renews_deadline_id,d.replaces_deadline_id)
   where c.depth<50)
select r.id,r.case_id,r.deadline_id,r.every,r.lead_time,r.source_event_id,r.recorded_at from (
  select x.*,c.depth from office.recurrence x join chain c on x.deadline_id=c.id
  union all
  select x.*,1000 from office.recurrence x where x.case_id=(select case_id from chain where depth=0)) r
 order by r.depth,r.recorded_at desc,r.id desc limit 1;
$body$;

-- How a deadline ended. MOVED creates the new one; a MET renewal with a
-- recurrence proposes the next one.
create function office.resolve_deadline(p_deadline_id uuid, p_outcome text, p_source_event_id uuid,
                                        p_new_due_at timestamptz default null, p_note text default null)
returns table(receipt_status text, new_deadline_id uuid, renewal_proposal_id uuid)
language plpgsql security invoker set search_path='' as $body$
declare d office.deadline%rowtype; o office.deadline_outcome%rowtype; r office.recurrence%rowtype;
  v_new uuid; v_prop uuid;
begin
  perform office.require_event(p_source_event_id);
  select * into d from office.deadline where id=p_deadline_id for update;
  if not found then raise exception 'Unknown deadline' using errcode='22023'; end if;
  select * into o from office.deadline_outcome where deadline_id=p_deadline_id;
  if found then
    if o.outcome=p_outcome and o.new_due_at is not distinct from p_new_due_at then
      return query select 'DUPLICATE'::text,(select x.id from office.deadline x where x.replaces_deadline_id=p_deadline_id),
                          (select x.id from office.renewal_proposal x where x.deadline_id=p_deadline_id);
      return;
    end if;
    raise exception 'This deadline already ended as %',o.outcome using errcode='23505';
  end if;
  if (p_outcome='MOVED')<>(p_new_due_at is not null) then
    raise exception 'MOVED needs the new due date, and only MOVED takes one' using errcode='22023';
  end if;
  insert into office.deadline_outcome(deadline_id,outcome,new_due_at,note,source_event_id)
  values (p_deadline_id,p_outcome,p_new_due_at,p_note,p_source_event_id);
  if p_outcome='MOVED' then
    insert into office.deadline(case_id,kind,label,due_at,source_event_id,replaces_deadline_id)
    values (d.case_id,d.kind,d.label,p_new_due_at,p_source_event_id,d.id) returning id into v_new;
  elsif p_outcome='MET' and d.kind in ('RENEWAL','EXPIRATION') then
    r:=office.recurrence_for(d.id);
    if r.id is not null then
      insert into office.renewal_proposal(deadline_id,due_at,source_event_id)
      values (d.id,d.due_at+r.every,p_source_event_id) returning id into v_prop;
    end if;
  end if;
  return query select 'RESOLVED'::text,v_new,v_prop;
end;
$body$;

create function office.decide_renewal(p_proposal_id uuid, p_decision text, p_source_event_id uuid)
returns table(receipt_status text, deadline_id uuid)
language plpgsql security invoker set search_path='' as $body$
declare p office.renewal_proposal%rowtype; d office.deadline%rowtype; x office.renewal_decision%rowtype; v_new uuid;
begin
  perform office.require_owner(p_source_event_id,'confirms the next renewal');
  if p_decision is null or p_decision not in ('ACCEPTED','REJECTED') then
    raise exception 'Decide ACCEPTED or REJECTED' using errcode='22023';
  end if;
  select * into p from office.renewal_proposal where id=p_proposal_id for update;
  if not found then raise exception 'Unknown renewal proposal' using errcode='22023'; end if;
  select * into x from office.renewal_decision where proposal_id=p_proposal_id;
  if found then
    if x.decision=p_decision then return query select 'DUPLICATE'::text,x.result_deadline_id; return; end if;
    raise exception 'This renewal was already %',x.decision using errcode='23505';
  end if;
  if p_decision='ACCEPTED' then
    select * into d from office.deadline where id=p.deadline_id;
    insert into office.deadline(case_id,kind,label,due_at,source_event_id,renews_deadline_id)
    values (d.case_id,d.kind,d.label,p.due_at,p_source_event_id,d.id) returning id into v_new;
  end if;
  insert into office.renewal_decision(proposal_id,decision,result_deadline_id,source_event_id)
  values (p_proposal_id,p_decision,v_new,p_source_event_id);
  return query select p_decision,v_new;
end;
$body$;

-- 4. The agenda: what is pending in OPEN and WAITING cases.
create function office.agenda(p_days integer default 30, p_include_sensitive boolean default false)
returns table(item text, case_key text, title text, institution text, kind text, label text,
              due_at timestamptz, days_left integer, overdue boolean, ref uuid)
language sql stable security invoker set search_path='' as $body$
with c as (
  select cc.* from office.case_current cc
   where cc.state in ('OPEN','WAITING') and (coalesce(p_include_sensitive,false) or not cc.sensitive)),
horizon as (select clock_timestamp()+make_interval(days=>greatest(coalesce(p_days,30),0)) as h,
                   (clock_timestamp() at time zone 'America/Chicago')::date as today),
x as (
  -- Open deadlines within the horizon (overdue ones included).
  select 'DEADLINE'::text as item,c.case_key,c.title,c.institution,d.kind,d.label,d.due_at,d.deadline_id as ref
    from office.deadline_current d join c on c.case_id=d.case_id, horizon
   where d.open and d.due_at<=horizon.h
  union all
  -- Renewals beyond the horizon whose warning time has started.
  select 'RENEWAL_NOTICE',c.case_key,c.title,c.institution,d.kind,d.label,d.due_at,d.deadline_id
    from office.deadline_current d join c on c.case_id=d.case_id, horizon
   where d.open and d.due_at>horizon.h and d.kind in ('RENEWAL','EXPIRATION')
     and d.due_at-(office.recurrence_for(d.deadline_id)).lead_time<=clock_timestamp()
  union all
  -- The next renewal, waiting for the owner.
  select 'RENEWAL_TO_CONFIRM',c.case_key,c.title,c.institution,d.kind,d.label,p.due_at,p.id
    from office.renewal_proposal p join office.deadline d on d.id=p.deadline_id join c on c.case_id=d.case_id
   where not exists(select 1 from office.renewal_decision x where x.proposal_id=p.id)
  union all
  -- Requirements not closed yet (with or without a date).
  select 'REQUIREMENT',c.case_key,c.title,c.institution,r.req_type,r.label,r.due_at,r.id
    from office.requirement r join c on c.case_id=r.case_id
   where not exists(select 1 from office.requirement_closure z where z.requirement_id=r.id))
select x.item,x.case_key,x.title,x.institution,x.kind,x.label,x.due_at,
       case when x.due_at is not null then ((x.due_at at time zone 'America/Chicago')::date-horizon.today) end,
       coalesce(x.due_at<clock_timestamp(),false),x.ref
  from x, horizon
 order by x.due_at nulls last,x.case_key,x.item;
$body$;

create function office.count_agenda() returns jsonb
language sql stable security invoker set search_path='' as $body$
select jsonb_build_object(
  'due_30d',(select count(*) from office.agenda(30) where item='DEADLINE' and not overdue),
  'overdue',(select count(*) from office.agenda(30) where overdue),
  'renewal_notices',(select count(*) from office.agenda(30) where item='RENEWAL_NOTICE'),
  'renewals_to_confirm',(select count(*) from office.agenda(30) where item='RENEWAL_TO_CONFIRM'),
  'unconfirmed_extracts',(select count(*) from office.document_extract_current where not confirmed),
  'sensitive_items',(select count(*) from office.agenda(30,true) a join office.cases c on c.case_key=a.case_key where c.sensitive));
$body$;

-- R4: one case in order, now with locations, extracts, outcomes and renewals.
create or replace function office.case_timeline(p_case_id uuid)
returns table(at timestamptz, what text, detail jsonb, source_event_id uuid)
language sql stable security invoker set search_path='' as $body$
select * from (
  select c.recorded_at,'OPENED',jsonb_build_object('kind',c.kind,'title',c.title,'institution',c.institution),c.opened_by_event_id
    from office.cases c where c.id=p_case_id
  union all
  select s.recorded_at,'STATE',jsonb_build_object('state',s.state,'reason',s.reason),s.source_event_id
    from office.case_state s where s.case_id=p_case_id
  union all
  select cd.recorded_at,'DOCUMENT',jsonb_build_object('doc_key',d.doc_key,'role',cd.role),cd.source_event_id
    from office.case_document cd join office.document d on d.id=cd.document_id where cd.case_id=p_case_id
  union all
  select v.recorded_at,'VERSION',jsonb_build_object('doc_key',d.doc_key,'version',v.version_no,'lifecycle',v.lifecycle,'file',v.file_name),v.source_event_id
    from office.document_version v join office.document d on d.id=v.document_id
   where v.document_id in (select document_id from office.case_document where case_id=p_case_id)
  union all
  select l.recorded_at,'LOCATION',jsonb_build_object('doc_key',d.doc_key,'version',v.version_no,'store',l.store,'locator',l.locator),l.source_event_id
    from office.document_location l join office.document_version v on v.id=l.document_version_id
    join office.document d on d.id=v.document_id
   where v.document_id in (select document_id from office.case_document where case_id=p_case_id)
  union all
  select x.recorded_at,case when x.confirmed then 'EXTRACT_CONFIRMED' else 'EXTRACT' end,
         jsonb_build_object('doc_key',d.doc_key,'version',v.version_no,'by',x.extracted_by,'fields',x.fields),x.source_event_id
    from office.document_extract x join office.document_version v on v.id=x.document_version_id
    join office.document d on d.id=v.document_id
   where v.document_id in (select document_id from office.case_document where case_id=p_case_id)
  union all
  select m.occurred_at,m.kind,jsonb_strip_nulls(jsonb_build_object('outcome',m.outcome,'note',m.note,
           'version',(select v.version_no from office.document_version v where v.id=m.document_version_id))),m.source_event_id
    from office.milestone m where m.case_id=p_case_id
  union all
  select r.recorded_at,'REQUIREMENT',jsonb_build_object('key',r.req_key,'type',r.req_type,'label',r.label,'due_at',r.due_at),r.source_event_id
    from office.requirement r where r.case_id=p_case_id
  union all
  select x.recorded_at,'REQUIREMENT_CLOSED',jsonb_build_object('key',r.req_key,'note',x.note),x.source_event_id
    from office.requirement_closure x join office.requirement r on r.id=x.requirement_id where r.case_id=p_case_id
  union all
  select d.recorded_at,'DEADLINE',jsonb_strip_nulls(jsonb_build_object('kind',d.kind,'label',d.label,'due_at',d.due_at,
           'replaces',d.replaces_deadline_id,'renews',d.renews_deadline_id)),d.source_event_id
    from office.deadline d where d.case_id=p_case_id
  union all
  select o.recorded_at,'DEADLINE_'||o.outcome,jsonb_strip_nulls(jsonb_build_object('label',d.label,'due_at',d.due_at,
           'new_due_at',o.new_due_at,'note',o.note)),o.source_event_id
    from office.deadline_outcome o join office.deadline d on d.id=o.deadline_id where d.case_id=p_case_id
  union all
  select x.recorded_at,'RECURRENCE',jsonb_strip_nulls(jsonb_build_object('every',x.every::text,'lead_time',x.lead_time::text,
           'deadline',x.deadline_id)),x.source_event_id
    from office.recurrence x where x.case_id=p_case_id
       or x.deadline_id in (select id from office.deadline where case_id=p_case_id)
  union all
  select p.opened_at,'RENEWAL_PROPOSED',jsonb_build_object('label',d.label,'due_at',p.due_at),p.source_event_id
    from office.renewal_proposal p join office.deadline d on d.id=p.deadline_id where d.case_id=p_case_id
  union all
  select x.recorded_at,'RENEWAL_'||x.decision,jsonb_build_object('label',d.label,'due_at',p.due_at),x.source_event_id
    from office.renewal_decision x join office.renewal_proposal p on p.id=x.proposal_id
    join office.deadline d on d.id=p.deadline_id where d.case_id=p_case_id
) t(at,what,detail,source_event_id) order by 1;
$body$;

-- 5. One case for an agent, without loading the others.
create function office.case_brief(p_case_key text) returns jsonb
language plpgsql stable security invoker set search_path='' as $body$
declare cc office.case_current%rowtype;
begin
  select * into cc from office.case_current where case_key=p_case_key;
  if not found then raise exception 'Unknown case %',p_case_key using errcode='22023'; end if;
  return jsonb_strip_nulls(jsonb_build_object(
    'level','R4','case_key',cc.case_key,'kind',cc.kind,'title',cc.title,'institution',cc.institution,
    'state',cc.state,'reason',cc.reason,'sensitive',case when cc.sensitive then true end,
    'requirements',jsonb_build_object(
      'open',(select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('key',r.req_key,'type',r.req_type,
                'label',r.label,'due_at',r.due_at)) order by r.due_at nulls last,r.req_key),'[]'::jsonb)
                from office.requirement r where r.case_id=cc.case_id
                 and not exists(select 1 from office.requirement_closure z where z.requirement_id=r.id)),
      'closed',(select coalesce(jsonb_agg(jsonb_build_object('key',r.req_key,'label',r.label) order by z.recorded_at),'[]'::jsonb)
                from office.requirement r join office.requirement_closure z on z.requirement_id=r.id
               where r.case_id=cc.case_id)),
    'deadlines',(select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('kind',d.kind,'label',d.label,'due_at',d.due_at,
                   'outcome',d.outcome,'new_due_at',d.new_due_at,
                   'renewal_to_confirm',(select p.due_at from office.renewal_proposal p where p.deadline_id=d.deadline_id
                      and not exists(select 1 from office.renewal_decision x where x.proposal_id=p.id)),
                   'every',(office.recurrence_for(d.deadline_id)).every::text)) order by d.due_at),'[]'::jsonb)
                 from office.deadline_current d where d.case_id=cc.case_id),
    'documents',(select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('doc_key',dc.doc_key,'type',dc.doc_type,
                   'title',dc.title,'role',cd.role,'version',dc.version_no,'lifecycle',dc.lifecycle,'file',dc.file_name,
                   'locations',(select jsonb_agg(jsonb_build_object('store',l.store,'locator',l.locator) order by l.recorded_at)
                                  from office.document_location l join office.document_version v on v.id=l.document_version_id
                                 where v.document_id=dc.document_id and v.version_no=dc.version_no),
                   'extract',(select jsonb_build_object('fields',x.fields,'confirmed',x.confirmed)
                                from office.document_extract_current x join office.document_version v on v.id=x.document_version_id
                               where v.document_id=dc.document_id and v.version_no=dc.version_no)))
                   order by cd.recorded_at),'[]'::jsonb)
                 from office.case_document cd join office.document_current dc on dc.document_id=cd.document_id
                where cd.case_id=cc.case_id),
    'last_steps',(select coalesce(jsonb_agg(jsonb_build_object('at',t.at,'what',t.what,'detail',t.detail,'ref',t.source_event_id)
                     order by t.at desc),'[]'::jsonb)
                    from (select * from office.case_timeline(cc.case_id) order by at desc limit 10) t)));
end;
$body$;

-- Registration: an area for what is pending.
insert into foundation.capability(area,domain,sort_order,purpose,counter,list_fns,detail_fns,contract) values
('office.agenda','office',75,'What is pending: deadlines, renewals, requirements; where files live.',
 'office.count_agenda()',array['office.agenda(integer,boolean)']::regprocedure[],
 array['office.case_brief(text)','office.case_timeline(uuid)']::regprocedure[],
 jsonb_build_object(
  'read','"What do I have pending?": office.agenda([days 30, include_sensitive false]) lists DEADLINE, RENEWAL_NOTICE (warning time started), RENEWAL_TO_CONFIRM and REQUIREMENT items of OPEN/WAITING cases by date, with days_left and overdue. One case: office.case_brief(case_key) (state, requirements, deadlines with outcomes, documents with version, location and extract, last 10 steps); it never loads other cases.',
  'write','Every write names its source event. Where the original lives: office.add_location(document, version_no, GDRIVE|SUPABASE_STORAGE|PHYSICAL|OTHER, locator, event). What it says: office.record_extract(document, version_no, fields{}, extracted_by, event); the owner confirms with office.confirm_extract(extract, owner event[, corrected fields]). How a deadline ended: office.resolve_deadline(deadline, MET|MISSED|MOVED|CANCELLED, event[, new_due_at, note]). Renewals: office.set_recurrence(every, lead_time, event, case | deadline); the owner decides the proposed next one with office.decide_renewal(proposal, ACCEPTED|REJECTED, owner event).',
  'rules','Originals live in Drive or on paper; here only the reference, the hash and the extracted fields. Agent extracts stay unconfirmed until the owner confirms. MOVED creates the new deadline linked to the old one. A MET RENEWAL or EXPIRATION with a recurrence proposes the next one; nothing is created until the owner accepts. Sensitive cases are left out of the agenda unless asked.',
  'data_policy','Real data under pilot W6 (raw_payload {"pilot":"W6"}). Not here yet: the Drive connection, OCR, phone reminders.'));
insert into foundation.area_effect(from_area,to_area,why) values
('office.cases','office.agenda','Cases, requirements and deadlines make the agenda.');

revoke all on office.document_location, office.document_extract, office.deadline_outcome, office.recurrence,
  office.renewal_proposal, office.renewal_decision, office.deadline_current, office.document_extract_current,
  office.case_current from public,anon,authenticated,service_role;
revoke all on all functions in schema office from public,anon,authenticated,service_role;
