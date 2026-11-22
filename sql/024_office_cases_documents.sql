-- Canonical clean-build migration 024 / Ariel OS Beta 4.
-- Gate O1 (owner 2026-11-21 23:17 CST, OFFICE_V1 / DECISIONS O-01): the
-- Office domain's core. Office is the owner's personal administrative office:
-- cases (a purpose before an institution) and documents (pieces that can
-- back several cases), with versions fixed by their hash, the three distinct
-- events prepared / submitted / resolved, requirements and deadlines.
-- Office owns the paper process, not the facts the papers describe.
--   * Append-only, like Work. Every write names its source event
--     (provenance); the current view is a projection.
--   * A file lives in Google Drive (gate O2); here only its hash, name, type
--     and, once archived, its Drive id.
--   * Submitted != resolved: resolving needs an earlier submission;
--     submitting needs a version that exists.
--   * An open requirement blocks closing the case.
--   * Legal and government cases are SENSITIVE by default: counted, never
--     listed by browse.
--   * Real Office data needs a pilot that includes the office domain; pilot W6
--     covers work + identity only. Until the owner authorizes it, Office
--     takes synthetic events only.

create schema office;
revoke all on schema office from public,anon,authenticated,service_role;

-- An Office write's evidence: an admitted event, and if real, a pilot that
-- covers Office.
create function office.require_event(p_event_id uuid) returns void
language plpgsql stable security invoker set search_path='' as $body$
declare v_payload jsonb;
begin
  select e.raw_payload into v_payload from foundation.event e where e.id=p_event_id;
  if v_payload is null or not foundation.event_admitted(v_payload)
     or (v_payload ? 'pilot' and not exists(select 1 from foundation.pilot p
           where p.pilot=v_payload->>'pilot' and p.closed_at is null and 'office'=any(p.domains))) then
    raise exception 'Office evidence must be an admitted event (synthetic, or a pilot that covers office)'
      using errcode='22023';
  end if;
end;
$body$;

create table office.cases (
  id uuid primary key default gen_random_uuid(),
  case_key text not null unique check (case_key ~ '^[a-z0-9][a-z0-9._:-]{2,79}$'),
  kind text not null check (kind in ('INVOICE','GOVERNMENT','LEGAL','CERTIFICATION','CONTRACT','PERSONAL','OTHER')),
  title text not null check (length(btrim(title)) between 1 and 160),
  purpose text check (purpose is null or length(btrim(purpose)) between 1 and 400),
  institution text check (institution is null or length(btrim(institution)) between 1 and 160),
  sensitive boolean not null,
  opened_by_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp()
);

create table office.case_state (
  id uuid primary key default gen_random_uuid(),
  case_id uuid not null references office.cases(id),
  state text not null check (state in ('OPEN','WAITING','CLOSED','CANCELLED')),
  reason text check (reason is null or length(btrim(reason)) between 1 and 300),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp(),
  check (state<>'WAITING' or reason is not null)
);

create table office.document (
  id uuid primary key default gen_random_uuid(),
  doc_key text not null unique check (doc_key ~ '^[a-z0-9][a-z0-9._:-]{2,79}$'),
  doc_type text not null check (doc_type in ('WORD','PDF','FORM','CONTRACT','INVOICE','CERTIFICATE','RECEIPT','PHOTO','LETTER','OTHER')),
  title text not null check (length(btrim(title)) between 1 and 160),
  opened_by_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp()
);

create table office.case_document (
  case_id uuid not null references office.cases(id),
  document_id uuid not null references office.document(id),
  role text not null check (length(btrim(role)) between 1 and 80),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp(),
  primary key (case_id,document_id)
);

create table office.document_version (
  id uuid primary key default gen_random_uuid(),
  document_id uuid not null references office.document(id),
  version_no integer not null check (version_no>=1),
  content_sha256 text not null check (content_sha256 ~ '^[0-9a-f]{64}$'),
  file_name text not null check (length(btrim(file_name)) between 1 and 200),
  mime_type text not null check (mime_type ~ '^[a-z]+/[a-zA-Z0-9.+-]+$'),
  lifecycle text not null check (lifecycle in ('DRAFT','APPROVED','SIGNED')),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp(),
  unique (document_id,version_no),
  unique (document_id,content_sha256)
);

-- Prepared, submitted and resolved are different events with different evidence.
create table office.milestone (
  id uuid primary key default gen_random_uuid(),
  case_id uuid not null references office.cases(id),
  kind text not null check (kind in ('PREPARED','SUBMITTED','RESOLVED')),
  document_version_id uuid references office.document_version(id),
  outcome text check (outcome is null or outcome in ('APPROVED','DENIED','PARTIAL','OTHER')),
  note text check (note is null or length(btrim(note)) between 1 and 400),
  occurred_at timestamptz not null,
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp(),
  check ((kind='RESOLVED')=(outcome is not null)),
  check (kind='RESOLVED' or document_version_id is not null)
);

create table office.requirement (
  id uuid primary key default gen_random_uuid(),
  case_id uuid not null references office.cases(id),
  req_key text not null check (req_key ~ '^[a-z0-9][a-z0-9_-]{0,59}$'),
  req_type text not null check (req_type in ('VERIFY','DECISION','RESOURCE','DOCUMENT')),
  label text not null check (length(btrim(label)) between 1 and 200),
  due_at timestamptz,
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp(),
  unique (case_id,req_key)
);

create table office.requirement_closure (
  requirement_id uuid primary key references office.requirement(id),
  note text check (note is null or length(btrim(note)) between 1 and 300),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp()
);

create table office.deadline (
  id uuid primary key default gen_random_uuid(),
  case_id uuid not null references office.cases(id),
  kind text not null check (kind in ('FILING','HEARING','APPOINTMENT','EXPIRATION','RENEWAL','PAYMENT','OTHER')),
  label text not null check (length(btrim(label)) between 1 and 200),
  due_at timestamptz not null,
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp()
);

do $ao$
declare t text;
begin
  foreach t in array array['cases','case_state','document','case_document','document_version',
                           'milestone','requirement','requirement_closure','deadline'] loop
    execute format('create trigger %I before update or delete on office.%I
                      for each row execute function foundation.deny_canonical_mutation()',t||'_immutable',t);
    execute format('create trigger %I before truncate on office.%I
                      for each statement execute function foundation.deny_canonical_mutation()',t||'_no_truncate',t);
  end loop;
end;
$ao$;

-- Projections.
create view office.case_current as
select c.id as case_id,c.case_key,c.kind,c.title,c.institution,c.sensitive,
       coalesce(st.state,'OPEN') as state,st.reason,
       (select count(*) from office.case_document d where d.case_id=c.id) as documents,
       (select count(*) from office.requirement r where r.case_id=c.id
          and not exists(select 1 from office.requirement_closure x where x.requirement_id=r.id)) as open_requirements,
       (select min(d.due_at) from office.deadline d where d.case_id=c.id and d.due_at>=clock_timestamp()) as next_deadline,
       (select m.kind from office.milestone m where m.case_id=c.id order by m.occurred_at desc,m.recorded_at desc limit 1) as last_milestone,
       c.recorded_at as opened_at,
       greatest(c.recorded_at,st.recorded_at) as last_change,
       coalesce(st.source_event_id,c.opened_by_event_id) as ref
  from office.cases c
  left join lateral (select s.state,s.reason,s.recorded_at,s.source_event_id from office.case_state s
                      where s.case_id=c.id order by s.recorded_at desc,s.id desc limit 1) st on true;

create view office.document_current as
select d.id as document_id,d.doc_key,d.doc_type,d.title,
       v.version_no,v.lifecycle,v.content_sha256,v.file_name,v.mime_type,v.recorded_at as version_at,
       coalesce(v.source_event_id,d.opened_by_event_id) as ref
  from office.document d
  left join lateral (select x.* from office.document_version x where x.document_id=d.id
                      order by x.version_no desc limit 1) v on true;

-- What browse lists: never a sensitive case.
create view office.case_brief as
select cc.case_id,cc.case_key,cc.kind,cc.title,cc.institution,cc.state,cc.documents,
       cc.open_requirements,cc.next_deadline,cc.last_milestone,cc.last_change,cc.ref,
       e.source_kind as origin,'reported'::text as certainty
  from office.case_current cc join foundation.event e on e.id=cc.ref
 where not cc.sensitive;

-- Writes. Each names its source event; replays of the same key return the
-- existing row; the same key with other content is refused (23505).
create function office.open_case(
  p_case_key text, p_kind text, p_title text, p_source_event_id uuid,
  p_purpose text default null, p_institution text default null, p_sensitive boolean default null
) returns uuid
language plpgsql security invoker set search_path='' as $body$
declare v office.cases%rowtype; v_sens boolean;
begin
  perform office.require_event(p_source_event_id);
  v_sens:=coalesce(p_sensitive,p_kind in ('LEGAL','GOVERNMENT'));
  select * into v from office.cases where case_key=p_case_key;
  if found then
    if v.kind<>p_kind or v.title<>p_title or v.sensitive<>v_sens then
      raise exception 'Case key % already names another case',p_case_key using errcode='23505';
    end if;
    return v.id;
  end if;
  insert into office.cases(case_key,kind,title,purpose,institution,sensitive,opened_by_event_id)
  values (p_case_key,p_kind,p_title,p_purpose,p_institution,v_sens,p_source_event_id)
  returning id into v.id;
  return v.id;
end;
$body$;

create function office.set_case_state(p_case_id uuid, p_state text, p_source_event_id uuid, p_reason text default null)
returns text
language plpgsql security invoker set search_path='' as $body$
declare v_open integer; v_cur text;
begin
  perform office.require_event(p_source_event_id);
  select state into v_cur from office.case_current where case_id=p_case_id;
  if v_cur is null then raise exception 'Unknown case' using errcode='22023'; end if;
  if v_cur in ('CLOSED','CANCELLED') then
    raise exception 'Case is % and stays closed',v_cur using errcode='22023';
  end if;
  if p_state='CLOSED' then
    select open_requirements into v_open from office.case_current where case_id=p_case_id;
    if v_open>0 then
      raise exception 'Case has % open requirement(s); close them first',v_open using errcode='22023';
    end if;
  end if;
  insert into office.case_state(case_id,state,reason,source_event_id)
  values (p_case_id,p_state,p_reason,p_source_event_id);
  return p_state;
end;
$body$;

create function office.add_document(p_doc_key text, p_doc_type text, p_title text, p_source_event_id uuid)
returns uuid
language plpgsql security invoker set search_path='' as $body$
declare v office.document%rowtype;
begin
  perform office.require_event(p_source_event_id);
  select * into v from office.document where doc_key=p_doc_key;
  if found then
    if v.doc_type<>p_doc_type or v.title<>p_title then
      raise exception 'Document key % already names another document',p_doc_key using errcode='23505';
    end if;
    return v.id;
  end if;
  insert into office.document(doc_key,doc_type,title,opened_by_event_id)
  values (p_doc_key,p_doc_type,p_title,p_source_event_id) returning id into v.id;
  return v.id;
end;
$body$;

create function office.link_document(p_case_id uuid, p_document_id uuid, p_role text, p_source_event_id uuid)
returns void
language plpgsql security invoker set search_path='' as $body$
begin
  perform office.require_event(p_source_event_id);
  insert into office.case_document(case_id,document_id,role,source_event_id)
  values (p_case_id,p_document_id,p_role,p_source_event_id)
  on conflict (case_id,document_id) do nothing;
end;
$body$;

-- A version is its content: the same hash again returns the same version.
create function office.add_version(
  p_document_id uuid, p_content_sha256 text, p_file_name text, p_mime_type text,
  p_lifecycle text, p_source_event_id uuid
) returns integer
language plpgsql security invoker set search_path='' as $body$
declare v_no integer;
begin
  perform office.require_event(p_source_event_id);
  perform 1 from office.document where id=p_document_id for update;
  if not found then raise exception 'Unknown document' using errcode='22023'; end if;
  select version_no into v_no from office.document_version
   where document_id=p_document_id and content_sha256=p_content_sha256;
  if found then return v_no; end if;
  select coalesce(max(version_no),0)+1 into v_no from office.document_version where document_id=p_document_id;
  insert into office.document_version(document_id,version_no,content_sha256,file_name,mime_type,lifecycle,source_event_id)
  values (p_document_id,v_no,p_content_sha256,p_file_name,p_mime_type,p_lifecycle,p_source_event_id);
  return v_no;
end;
$body$;

create function office.record_milestone(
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

create function office.add_requirement(
  p_case_id uuid, p_req_key text, p_req_type text, p_label text, p_source_event_id uuid,
  p_due_at timestamptz default null
) returns uuid
language plpgsql security invoker set search_path='' as $body$
declare v office.requirement%rowtype;
begin
  perform office.require_event(p_source_event_id);
  select * into v from office.requirement where case_id=p_case_id and req_key=p_req_key;
  if found then return v.id; end if;
  insert into office.requirement(case_id,req_key,req_type,label,due_at,source_event_id)
  values (p_case_id,p_req_key,p_req_type,p_label,p_due_at,p_source_event_id) returning id into v.id;
  return v.id;
end;
$body$;

create function office.close_requirement(p_requirement_id uuid, p_source_event_id uuid, p_note text default null)
returns text
language plpgsql security invoker set search_path='' as $body$
declare v_src uuid;
begin
  perform office.require_event(p_source_event_id);
  select source_event_id into v_src from office.requirement where id=p_requirement_id;
  if v_src is null then raise exception 'Unknown requirement' using errcode='22023'; end if;
  if v_src=p_source_event_id then
    raise exception 'Closing a requirement needs evidence other than the one that opened it' using errcode='22023';
  end if;
  insert into office.requirement_closure(requirement_id,note,source_event_id)
  values (p_requirement_id,p_note,p_source_event_id) on conflict (requirement_id) do nothing;
  return case when found then 'CLOSED' else 'DUPLICATE' end;
end;
$body$;

create function office.add_deadline(p_case_id uuid, p_kind text, p_label text, p_due_at timestamptz, p_source_event_id uuid)
returns uuid
language plpgsql security invoker set search_path='' as $body$
declare v_id uuid;
begin
  perform office.require_event(p_source_event_id);
  insert into office.deadline(case_id,kind,label,due_at,source_event_id)
  values (p_case_id,p_kind,p_label,p_due_at,p_source_event_id) returning id into v_id;
  return v_id;
end;
$body$;

-- R4: one case in order, with each step's source event.
create function office.case_timeline(p_case_id uuid)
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
  select d.recorded_at,'DEADLINE',jsonb_build_object('kind',d.kind,'label',d.label,'due_at',d.due_at),d.source_event_id
    from office.deadline d where d.case_id=p_case_id
) t(at,what,detail,source_event_id) order by 1;
$body$;

create function office.count_cases() returns jsonb
language sql stable security invoker set search_path='' as $body$
select jsonb_build_object(
  'open_cases',(select count(*) from office.case_current where state in ('OPEN','WAITING') and not sensitive),
  'sensitive_cases',(select count(*) from office.cases where sensitive),
  'open_requirements',(select coalesce(sum(open_requirements),0) from office.case_current where not sensitive),
  'deadlines_14d',(select count(*) from office.deadline d join office.cases c on c.id=d.case_id
                    where not c.sensitive and d.due_at between clock_timestamp() and clock_timestamp()+interval '14 days'));
$body$;

-- Registration: a domain, an area, a browse source, effects.
insert into foundation.domain(domain,sort_order,purpose) values
('office',40,'Paperwork of the owner''s life: cases, documents, versions, deadlines.');
insert into foundation.capability(area,domain,sort_order,purpose,counter,list_fns,detail_fns,contract) values
('office.cases','office',70,'Cases and their documents: prepared, submitted, resolved.',
 'office.count_cases()','{}',array['office.case_timeline(uuid)']::regprocedure[],
 jsonb_build_object(
  'owner','Office owns the paper process, not the facts the papers describe (Work owns hours, Health medical facts, Finance money).',
  'write','Every write names its source event: office.open_case(case_key, kind, title, event[, purpose, institution, sensitive]); office.add_document(doc_key, doc_type, title, event); office.link_document(case, document, role, event); office.add_version(document, sha256, file_name, mime_type, DRAFT|APPROVED|SIGNED, event); office.record_milestone(case, PREPARED|SUBMITTED|RESOLVED, occurred_at, event[, document, version_no, outcome, note]); office.add_requirement(case, key, VERIFY|DECISION|RESOURCE|DOCUMENT, label, event[, due_at]); office.close_requirement(requirement, other event[, note]); office.add_deadline(case, kind, label, due_at, event); office.set_case_state(case, OPEN|WAITING|CLOSED|CANCELLED, event[, reason]).',
  'rules','Keys replay to the same row. A version is its content (sha256): the same file again is the same version. Submitted needs a prepared version; resolved needs a submission and an outcome. An open requirement blocks closing. LEGAL and GOVERNMENT cases are sensitive: counted, never listed.',
  'files','The file lives in Google Drive (gate O2); store only sha256, name and type here.',
  'data_policy','Synthetic only until the owner opens a pilot that covers office.'));
insert into foundation.browse_source(area,source,key_col,order_col,order_type,order_dir,row_cols,dims,default_filters,prov) values
('office.cases','office.case_brief','case_id','last_change','timestamptz','desc',
 array['case_id','case_key','kind','title','institution','state','documents','open_requirements','next_deadline','last_milestone','last_change','ref','origin','certainty'],
 '[{"name":"open","expr":"case when state in (''CLOSED'',''CANCELLED'') then ''no'' else ''yes'' end","group":false},
   {"name":"kind","expr":"kind"},
   {"name":"state","expr":"state"},
   {"name":"institution","expr":"institution"},
   {"name":"month","expr":"to_char(last_change at time zone ''America/Chicago'',''YYYY-MM'')"}]',
 '{"open":"yes"}',
 '{"origin":"origin","at":"last_change","certainty":"certainty","ref":"ref"}');
insert into foundation.area_effect(from_area,to_area,why) values
('work.jobs','office.cases','A job''s state decides when its invoice may go out.'),
('work.hours','office.cases','Invoices are built from confirmed hours.');

revoke all on all tables in schema office from public,anon,authenticated,service_role;
revoke all on all functions in schema office from public,anon,authenticated,service_role;
