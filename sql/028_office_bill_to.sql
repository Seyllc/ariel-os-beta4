-- Canonical clean-build migration 028 / Ariel OS Beta 4.
-- Gate O5 (owner 2026-11-22 10:44 CST): who an invoice is billed to comes
-- from Identity.
--   * Contacts live in Identity: people and organizations, phone and email
--     as identifiers (015), relations such as "coordinates_for". New: a
--     postal address per person or organization (identity.contact_address,
--     append-only, the latest one wins). An address is contact data, not an
--     identifier: it never merges two entities.
--   * An invoice is billed to an Identity entity (the owner bills a person,
--     not the company). The "Billed To" block is built from Identity and
--     frozen on the invoice, so later changes never rewrite an old invoice.
--   * office.suggest_bill_to(job) proposes who: the people who coordinate
--     for the organization that manages the job's site, or the job's own
--     organization. The agent proposes, the owner confirms (O-04 dynamic).

create table identity.contact_address (
  id uuid primary key default gen_random_uuid(),
  entity_id uuid not null references identity.entity(id),
  lines text[] not null check (cardinality(lines) between 1 and 5 and length(array_to_string(lines,'')) <= 400),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp()
);
create trigger contact_address_immutable before update or delete on identity.contact_address
  for each row execute function foundation.deny_canonical_mutation();
create trigger contact_address_no_truncate before truncate on identity.contact_address
  for each statement execute function foundation.deny_canonical_mutation();

create function identity.set_address(p_entity_id uuid, p_lines text[], p_source_event_id uuid)
returns text
language plpgsql security invoker set search_path='' as $body$
begin
  perform identity.require_synthetic_event(p_source_event_id);
  if exists(select 1 from unnest(p_lines) l where l is null or length(btrim(l)) not between 1 and 120) then
    raise exception 'Each address line has 1..120 characters' using errcode='22023';
  end if;
  if (select kind from identity.entity where id=p_entity_id) is distinct from 'person'
     and (select kind from identity.entity where id=p_entity_id) is distinct from 'organization' then
    raise exception 'An address belongs to a person or an organization' using errcode='22023';
  end if;
  if (select lines from identity.contact_address where entity_id=p_entity_id
       order by recorded_at desc,id desc limit 1) is not distinct from p_lines then
    return 'ALREADY_CURRENT';
  end if;
  insert into identity.contact_address(entity_id,lines,source_event_id) values (p_entity_id,p_lines,p_source_event_id);
  return 'RECORDED';
end;
$body$;

-- "Billed To": name, address lines, phones, emails, as the current layout shows them.
create function office.billed_to_block(p_entity_id uuid) returns text[]
language plpgsql stable security invoker set search_path='' as $body$
declare v_kind text; v_label text; v text[];
begin
  select kind,label into v_kind,v_label from identity.entity where id=p_entity_id;
  if v_kind is null or v_kind not in ('person','organization') then
    raise exception 'Bill to a person or an organization from Identity' using errcode='22023';
  end if;
  v:=array[v_label]
     ||coalesce((select a.lines from identity.contact_address a where a.entity_id=p_entity_id
                  order by a.recorded_at desc,a.id desc limit 1),'{}')
     ||coalesce((select array_agg(i.value_display order by i.recorded_at) from identity.identifier i
                  where i.entity_id=p_entity_id and i.kind='phone'),'{}')
     ||coalesce((select array_agg(i.value_display order by i.recorded_at) from identity.identifier i
                  where i.entity_id=p_entity_id and i.kind='email'),'{}');
  return v[1:8];
end;
$body$;

-- Who to bill, as a proposal: coordinators for the organization that
-- manages the site, then the job's organization itself.
create function office.suggest_bill_to(p_job_id uuid)
returns table(entity_id uuid, label text, kind text, why text)
language sql stable security invoker set search_path='' as $body$
with j as (select site_id,organization_id from work.job where id=p_job_id),
orgs as (
  select r.subject_id as org_id from identity.relation_current r, j
   where r.predicate='manages' and r.object_id=j.site_id
  union select organization_id from j where organization_id is not null)
select distinct on (e.id) e.id,e.label,e.kind,x.why from (
  select r.subject_id as id,'coordinates for '||o.label||', which manages or ordered this job' as why,1 as rank
    from identity.relation_current r join orgs on orgs.org_id=r.object_id
    join identity.entity o on o.id=orgs.org_id
   where r.predicate='coordinates_for'
  union all
  select org_id,'organization that manages or ordered this job',2 from orgs) x
join identity.entity e on e.id=x.id
order by e.id,x.rank;
$body$;

alter table office.invoice add column bill_to_entity_id uuid references identity.entity(id);

drop function office.draft_invoice(uuid,text,text,text[],jsonb,uuid,jsonb,text,text[],integer,jsonb);

-- As in 027, plus p_bill_to: an Identity person or organization. When it is
-- given, "Billed To" is built from Identity and p_billed_to may be null.
create function office.draft_invoice(
  p_job_id uuid, p_case_key text, p_place text, p_billed_to text[], p_labor jsonb,
  p_source_event_id uuid, p_materials jsonb default '[]'::jsonb, p_reference text default null,
  p_notes text[] default array['Prices reflect labor, experience, tools, and warranty on workmanship.'],
  p_due_days integer default 15, p_charges jsonb default '[]'::jsonb, p_bill_to uuid default null
) returns uuid
language plpgsql security invoker set search_path='' as $body$
declare
  h record; v_work date; v_case uuid; v_inv uuid; v_no integer; v_line integer:=0; l jsonb; v_sum integer;
  v_hours numeric[]; v_i integer:=0; c office.charge%rowtype; v_billed text[];
  v_issued date:=(clock_timestamp() at time zone 'America/Chicago')::date;
begin
  perform office.require_event(p_source_event_id);
  if exists(select 1 from office.invoice where job_id=p_job_id) then
    raise exception 'This job already has an invoice' using errcode='23505';
  end if;
  v_billed:=case when p_bill_to is not null then office.billed_to_block(p_bill_to) else p_billed_to end;
  if v_billed is null or cardinality(v_billed)=0 then
    raise exception 'Say who is billed: p_bill_to (Identity) or p_billed_to lines' using errcode='22023';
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
  insert into office.invoice(case_id,job_id,number,place,billed_to,reference,issued_on,due_on,notes,work_date,
                             source_event_id,bill_to_entity_id)
  values (v_case,p_job_id,'INV-'||lpad(v_no::text,5,'0')||'-'||p_place,p_place,v_billed,p_reference,
          v_issued,v_issued+p_due_days,p_notes,v_work,p_source_event_id,p_bill_to)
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

update foundation.capability
   set contract=jsonb_set(contract,'{invoice}',to_jsonb(
  'office.draft_invoice(job, case_key, place, billed_to[] or null, labor[{work_type,minutes,title}], event[, materials[{title,amount}], reference, notes[], due_days, charges[{code}], bill_to]): bill_to is an Identity person/organization; propose it with office.suggest_bill_to(job) and ask the owner. Labor splits the confirmed minutes; billed in 30-min blocks on the total; rates from office.rate, charges from office.charge (one service call per job). office.decide_charge(invoice, line, APPROVED|REJECTED, owner event). office.release_invoice needs charges decided and the job DONE (O-03). PDF JSON: office.invoice_payload(invoice).'::text))
 where area='office.cases';
update foundation.capability
   set contract=contract||jsonb_build_object('address','identity.set_address(entity, lines[], event): postal address of a person or organization; contact data, never an identifier.')
 where area='identity';

revoke all on identity.contact_address from public,anon,authenticated,service_role;
revoke all on function identity.set_address(uuid,text[],uuid), office.billed_to_block(uuid), office.suggest_bill_to(uuid)
  from public,anon,authenticated,service_role;
revoke all on all functions in schema office from public,anon,authenticated,service_role;
