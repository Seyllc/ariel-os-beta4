-- Canonical clean-build migration 015 / Ariel OS Beta 4.
-- Synthetic acceptance only until owner authorizes real data.
-- W2 (docs/beta4/WORK_V1.md, DECISIONS W2-01): people, organizations,
-- strong identifiers, asserted relations, owner-confirmed proposals and a
-- disposable graph projection.
--
-- Canonical vs. projection (CORE 5.3, B4-D10, C06, P-2A-02):
--   * NODES (canonical, Identity): site, unit, equipment, person, organization.
--   * STRUCTURE stays as foreign keys (unit->site, equipment->unit); never
--     duplicated as edges.
--   * IDENTIFIERS (phone, email) are strong keys of a person/organization,
--     not nodes and not edges. Contact names stay weak aliases.
--   * ASSERTED RELATIONS (tenant_of, works_for, coordinates_for, manages,
--     above) are canonical, append-only, each backed by a Foundation event,
--     with basis and validity. Ending one appends an end record.
--   * Agent inferences never become relations or entities directly: they
--     are PROPOSALS. The owner's clear YES (captured as its own event) is
--     sufficient evidence; NO rejects; anything else keeps it open.
--   * The GRAPH is a view over FKs + current relations, rebuildable.
-- People and organizations are NOT unique by name (homonyms exist); their
-- identity comes from identifiers or from an explicit owner decision.

-- 1. Node kinds. Name uniqueness now applies to places only.
alter table identity.entity drop constraint entity_kind_check;
alter table identity.entity
  add constraint entity_kind_check
  check (kind in ('site','unit','equipment','person','organization'));
alter table identity.entity drop constraint entity_parent_shape;
alter table identity.entity
  add constraint entity_parent_shape check (
    (kind in ('site','person','organization') and parent_id is null) or
    (kind in ('unit','equipment') and parent_id is not null)
  );
alter table identity.entity drop constraint entity_scoped_unique;
create unique index entity_scoped_unique
  on identity.entity(kind,parent_id,normalized_label) nulls not distinct
  where kind in ('site','unit','equipment');

-- Only the conflict target changes; people/organizations use register_party.
create or replace function identity.register(
    p_kind text, p_label text, p_parent_id uuid default null
) returns uuid
language plpgsql security invoker set search_path = ''
as $body$
declare v_parent_kind text; v_id uuid;
begin
    if p_kind is null or p_kind not in ('site','unit','equipment')
       or p_label is null or length(btrim(p_label)) not between 1 and 120 then
        raise exception 'Invalid synthetic identity label/kind' using errcode='22023';
    end if;
    if p_kind='site' then
        if p_parent_id is not null then
            raise exception 'Site cannot have a parent' using errcode='22023';
        end if;
    else
        select kind into v_parent_kind from identity.entity where id=p_parent_id;
        if (p_kind='unit' and v_parent_kind is distinct from 'site')
           or (p_kind='equipment' and v_parent_kind is distinct from 'unit') then
            raise exception 'Invalid or missing parent for synthetic %',p_kind
              using errcode='22023';
        end if;
    end if;

    insert into identity.entity(kind,label,parent_id)
      values (p_kind,btrim(p_label),p_parent_id)
      on conflict (kind,parent_id,normalized_label)
        where kind in ('site','unit','equipment') do nothing
      returning id into v_id;

    if v_id is null then
        select id into v_id from identity.entity
         where kind=p_kind and parent_id is not distinct from p_parent_id
           and normalized_label=lower(btrim(p_label));
    end if;
    if v_id is null then
        raise exception 'Concurrent identity registration needs retry'
          using errcode='40001';
    end if;
    return v_id;
end;
$body$;

-- 2. Strong identifiers.
create function identity.normalize_identifier(p_kind text, p_value text)
returns text
language plpgsql immutable security invoker set search_path=''
as $body$
declare v_digits text; v_email text;
begin
  if p_value is null then return null; end if;
  if p_kind='phone' then
    v_digits:=regexp_replace(p_value,'[^0-9]','','g');
    if length(v_digits)=10 then return '+1'||v_digits; end if;
    if length(v_digits)=11 and left(v_digits,1)='1' then return '+'||v_digits; end if;
    if length(v_digits) between 8 and 15 and btrim(p_value) like '+%' then
      return '+'||v_digits;
    end if;
    return null;
  elsif p_kind='email' then
    v_email:=lower(btrim(p_value));
    if v_email ~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$'
       and length(v_email)<=254 then
      return v_email;
    end if;
    return null;
  end if;
  return null;
end;
$body$;

create table identity.identifier (
  id uuid primary key default gen_random_uuid(),
  entity_id uuid not null references identity.entity(id),
  kind text not null check (kind in ('phone','email')),
  value_normalized text not null,
  value_display text not null check (length(btrim(value_display)) between 1 and 254),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp(),
  constraint identifier_normalized check (
    value_normalized=identity.normalize_identifier(kind,value_display)),
  constraint identifier_one_owner unique (kind,value_normalized)
);
create index identifier_entity on identity.identifier(entity_id);
create trigger identifier_immutable before update or delete on identity.identifier
  for each row execute function foundation.deny_canonical_mutation();
create trigger identifier_no_truncate before truncate on identity.identifier
  for each statement execute function foundation.deny_canonical_mutation();

create function identity.resolve_identifier(p_kind text, p_value text)
returns table(entity_id uuid, entity_kind text, label text, value_normalized text)
language sql stable security invoker set search_path=''
as $body$
select e.id,e.kind,e.label,i.value_normalized
  from identity.identifier i
  join identity.entity e on e.id=i.entity_id
 where i.kind=p_kind
   and i.value_normalized=identity.normalize_identifier(p_kind,p_value);
$body$;

create function identity.require_synthetic_event(p_event_id uuid)
returns void
language plpgsql stable security invoker set search_path=''
as $body$
begin
  if p_event_id is null or not exists(
       select 1 from foundation.event e
        where e.id=p_event_id and e.raw_payload @> '{"synthetic":true}'::jsonb) then
    raise exception 'Identity evidence must be an existing synthetic Foundation event'
      using errcode='22023';
  end if;
end;
$body$;

-- 3. People and organizations, resolved by strong identifiers.
-- Internal: attach identifiers to an entity; refuses an identifier that
-- already belongs to a different entity.
create function identity.attach_identifiers(
  p_entity_id uuid, p_identifiers jsonb, p_source_event_id uuid
) returns integer
language plpgsql security invoker set search_path=''
as $body$
declare v_item jsonb; v_kind text; v_norm text; v_owner uuid; v_added integer:=0;
begin
  if p_identifiers is null then return 0; end if;
  for v_item in select x.value from jsonb_array_elements(p_identifiers) x
  loop
    v_kind:=v_item->>'kind';
    v_norm:=identity.normalize_identifier(v_kind,v_item->>'value');
    select entity_id into v_owner from identity.identifier
     where kind=v_kind and value_normalized=v_norm;
    if v_owner is null then
      insert into identity.identifier(entity_id,kind,value_normalized,value_display,source_event_id)
      values(p_entity_id,v_kind,v_norm,btrim(v_item->>'value'),p_source_event_id);
      v_added:=v_added+1;
    elsif v_owner<>p_entity_id then
      raise exception 'Identifier % already belongs to another entity',v_norm
        using errcode='23505';
    end if;
  end loop;
  return v_added;
end;
$body$;

-- Validates [{"kind":"phone"|"email","value":"..."}] and returns the set of
-- existing entities those identifiers point to.
create function identity.identifier_owners(p_identifiers jsonb)
returns uuid[]
language plpgsql stable security invoker set search_path=''
as $body$
declare v_item jsonb; v_norm text; v_owners uuid[]:='{}'; v_owner uuid;
begin
  if p_identifiers is null then return v_owners; end if;
  if jsonb_typeof(p_identifiers)<>'array' or jsonb_array_length(p_identifiers)>10 then
    raise exception 'identifiers must be an array of <=10 objects' using errcode='22023';
  end if;
  for v_item in select x.value from jsonb_array_elements(p_identifiers) x
  loop
    v_norm:=identity.normalize_identifier(v_item->>'kind',v_item->>'value');
    if jsonb_typeof(v_item)<>'object' or v_norm is null then
      raise exception 'Invalid identifier %',v_item using errcode='22023';
    end if;
    select entity_id into v_owner from identity.identifier
     where kind=v_item->>'kind' and value_normalized=v_norm;
    if v_owner is not null and not v_owner=any(v_owners) then
      v_owners:=v_owners||v_owner;
    end if;
  end loop;
  return v_owners;
end;
$body$;

-- Direct registration from strong evidence (a ticket/document, or the owner
-- stating it). Requires at least one identifier: a bare name is never enough
-- to create or match a person; that path is a proposal the owner decides.
create function identity.register_party(
  p_kind text,
  p_label text,
  p_identifiers jsonb,
  p_basis text,
  p_source_event_id uuid
) returns table(entity_id uuid, receipt_status text)
language plpgsql security invoker set search_path=''
as $body$
declare v_owners uuid[]; v_id uuid; v_kind text; v_label text;
begin
  if p_kind not in ('person','organization')
     or p_label is null or length(btrim(p_label)) not between 1 and 120
     or p_basis not in ('source_document','owner_stated') then
    raise exception 'register_party needs person|organization, a label and basis source_document|owner_stated'
      using errcode='22023';
  end if;
  perform identity.require_synthetic_event(p_source_event_id);
  if p_identifiers is null or jsonb_typeof(p_identifiers)<>'array'
     or jsonb_array_length(p_identifiers)=0 then
    raise exception 'A party without phone/email must go through identity.propose_entity'
      using errcode='22023';
  end if;
  v_owners:=identity.identifier_owners(p_identifiers);
  if cardinality(v_owners)>1 then
    raise exception 'Identifiers point to different existing entities; owner must decide'
      using errcode='23505';
  end if;
  if cardinality(v_owners)=1 then
    v_id:=v_owners[1];
    select kind,label into v_kind,v_label from identity.entity where id=v_id;
    if v_kind<>p_kind then
      raise exception 'Identifier belongs to a % not a %',v_kind,p_kind using errcode='23505';
    end if;
    perform identity.attach_identifiers(v_id,p_identifiers,p_source_event_id);
    if lower(btrim(v_label))<>lower(btrim(p_label)) then
      -- Weak alias: the name seen in this source.
      perform identity.add_alias(v_id,btrim(p_label),p_source_event_id);
      return query select v_id,'MATCHED_LABEL_DIFFERS'::text;
    else
      return query select v_id,'MATCHED'::text;
    end if;
    return;
  end if;
  insert into identity.entity(kind,label) values(p_kind,btrim(p_label))
  returning id into v_id;
  perform identity.attach_identifiers(v_id,p_identifiers,p_source_event_id);
  return query select v_id,'CREATED'::text;
end;
$body$;

-- 4. Asserted relations.
create table identity.relation_predicate (
  predicate text primary key,
  subject_kind text not null,
  object_kind text not null,
  meaning text not null
);
insert into identity.relation_predicate values
 ('tenant_of','person','unit','person lives in / rents the unit'),
 ('works_for','person','organization','person is employed by or works for the organization'),
 ('coordinates_for','person','organization','person manages/dispatches work on behalf of the organization'),
 ('manages','organization','site','organization manages the property'),
 ('above','unit','unit','subject unit is directly above the object unit');
create trigger relation_predicate_immutable before update or delete on identity.relation_predicate
  for each row execute function foundation.deny_canonical_mutation();

create table identity.relation (
  id uuid primary key default gen_random_uuid(),
  subject_id uuid not null references identity.entity(id),
  predicate text not null references identity.relation_predicate(predicate),
  object_id uuid not null references identity.entity(id),
  basis text not null check (basis in ('source_document','owner_stated','owner_confirmed')),
  valid_from timestamptz,
  source_event_id uuid not null references foundation.event(id),
  proposal_id uuid,
  recorded_at timestamptz not null default clock_timestamp(),
  check (subject_id<>object_id)
);
create index relation_subject on identity.relation(subject_id,predicate);
create index relation_object on identity.relation(object_id,predicate);
create trigger relation_immutable before update or delete on identity.relation
  for each row execute function foundation.deny_canonical_mutation();
create trigger relation_no_truncate before truncate on identity.relation
  for each statement execute function foundation.deny_canonical_mutation();

create table identity.relation_end (
  relation_id uuid primary key references identity.relation(id),
  valid_to timestamptz not null,
  reason text not null check (length(btrim(reason)) between 1 and 300),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp()
);
create trigger relation_end_immutable before update or delete on identity.relation_end
  for each row execute function foundation.deny_canonical_mutation();

create view identity.relation_current as
select r.* from identity.relation r
 where not exists(select 1 from identity.relation_end x where x.relation_id=r.id);

-- Internal insert shared by direct assertions and accepted proposals.
create function identity.insert_relation(
  p_subject_id uuid, p_predicate text, p_object_id uuid, p_basis text,
  p_valid_from timestamptz, p_source_event_id uuid, p_proposal_id uuid
) returns table(relation_id uuid, receipt_status text)
language plpgsql security invoker set search_path=''
as $body$
declare v_rule identity.relation_predicate%rowtype; v_id uuid;
begin
  select * into v_rule from identity.relation_predicate where predicate=p_predicate;
  if not found
     or (select kind from identity.entity where id=p_subject_id) is distinct from v_rule.subject_kind
     or (select kind from identity.entity where id=p_object_id) is distinct from v_rule.object_kind
     or p_subject_id=p_object_id then
    raise exception 'Relation % does not fit its subject/object kinds',p_predicate
      using errcode='22023';
  end if;
  perform identity.require_synthetic_event(p_source_event_id);
  -- Serialize assertions about the same pair.
  perform pg_advisory_xact_lock(hashtextextended(
    p_subject_id::text||p_predicate||p_object_id::text,0));
  select r.id into v_id from identity.relation_current r
   where r.subject_id=p_subject_id and r.predicate=p_predicate
     and r.object_id=p_object_id;
  if v_id is not null then
    return query select v_id,'ALREADY_CURRENT'::text;
    return;
  end if;
  insert into identity.relation(subject_id,predicate,object_id,basis,valid_from,
                                source_event_id,proposal_id)
  values(p_subject_id,p_predicate,p_object_id,p_basis,p_valid_from,
         p_source_event_id,p_proposal_id)
  returning id into v_id;
  return query select v_id,'RECORDED'::text;
end;
$body$;

create function identity.assert_relation(
  p_subject_id uuid, p_predicate text, p_object_id uuid, p_basis text,
  p_source_event_id uuid, p_valid_from timestamptz default null
) returns table(relation_id uuid, receipt_status text)
language plpgsql security invoker set search_path=''
as $body$
begin
  if p_basis not in ('source_document','owner_stated') then
    raise exception 'Direct assertions need basis source_document|owner_stated; inferences use identity.propose_relation'
      using errcode='22023';
  end if;
  return query select * from identity.insert_relation(
    p_subject_id,p_predicate,p_object_id,p_basis,p_valid_from,p_source_event_id,null);
end;
$body$;

create function identity.end_relation(
  p_relation_id uuid, p_valid_to timestamptz, p_reason text, p_source_event_id uuid
) returns text
language plpgsql security invoker set search_path=''
as $body$
declare v_prev identity.relation_end%rowtype;
begin
  perform identity.require_synthetic_event(p_source_event_id);
  if p_valid_to is null or p_reason is null then
    raise exception 'end_relation needs valid_to and reason' using errcode='22023';
  end if;
  insert into identity.relation_end(relation_id,valid_to,reason,source_event_id)
  values(p_relation_id,p_valid_to,btrim(p_reason),p_source_event_id)
  on conflict (relation_id) do nothing;
  if found then return 'ENDED'; end if;
  select * into v_prev from identity.relation_end where relation_id=p_relation_id;
  if v_prev.source_event_id<>p_source_event_id then
    raise exception 'Relation already ended by different evidence' using errcode='23505';
  end if;
  return 'DUPLICATE';
end;
$body$;

-- 5. Proposals the owner decides. The decision is technical state on the
-- proposal row (OPEN -> ACCEPTED/REJECTED, once); the evidence is the
-- immutable owner-confirmation event it points to.
create table identity.proposal (
  id uuid primary key default gen_random_uuid(),
  proposal_kind text not null check (proposal_kind in ('ENTITY','RELATION')),
  entity_kind text,
  label text,
  parent_id uuid references identity.entity(id),
  identifiers jsonb,
  subject_id uuid references identity.entity(id),
  predicate text references identity.relation_predicate(predicate),
  object_id uuid references identity.entity(id),
  valid_from timestamptz,
  question text not null check (length(btrim(question)) between 1 and 500),
  source_event_id uuid not null references foundation.event(id),
  proposed_by text not null check (length(btrim(proposed_by)) between 1 and 80),
  status text not null default 'OPEN' check (status in ('OPEN','ACCEPTED','REJECTED')),
  decided_by_event_id uuid references foundation.event(id),
  decided_at timestamptz,
  result_entity_id uuid references identity.entity(id),
  result_relation_id uuid references identity.relation(id),
  opened_at timestamptz not null default clock_timestamp(),
  check (
    (proposal_kind='ENTITY' and entity_kind in ('site','unit','equipment','person','organization')
       and label is not null and length(btrim(label)) between 1 and 120
       and subject_id is null and predicate is null and object_id is null)
    or (proposal_kind='RELATION' and subject_id is not null and predicate is not null
       and object_id is not null and entity_kind is null and label is null)
  ),
  check ((status='OPEN')=(decided_by_event_id is null and decided_at is null))
);
create unique index proposal_one_open_place
  on identity.proposal(entity_kind,parent_id,lower(btrim(label))) nulls not distinct
  where status='OPEN' and proposal_kind='ENTITY'
    and entity_kind in ('site','unit','equipment');
create unique index proposal_one_open_relation
  on identity.proposal(subject_id,predicate,object_id)
  where status='OPEN' and proposal_kind='RELATION';
create trigger proposal_no_delete before delete on identity.proposal
  for each row execute function foundation.deny_canonical_mutation();
create trigger proposal_no_truncate before truncate on identity.proposal
  for each statement execute function foundation.deny_canonical_mutation();

-- Only OPEN -> decided, exactly once; every other column is frozen.
create function identity.guard_proposal_update()
returns trigger
language plpgsql security invoker set search_path=''
as $body$
begin
  if old.status<>'OPEN' or new.status='OPEN'
     or (to_jsonb(new)-'{status,decided_by_event_id,decided_at,result_entity_id,result_relation_id}'::text[])
        <>(to_jsonb(old)-'{status,decided_by_event_id,decided_at,result_entity_id,result_relation_id}'::text[]) then
    raise exception 'Proposals are decided once and are otherwise immutable'
      using errcode='55000';
  end if;
  return new;
end;
$body$;
create trigger proposal_guard before update on identity.proposal
  for each row execute function identity.guard_proposal_update();

create function identity.propose_entity(
  p_kind text, p_label text, p_parent_id uuid, p_identifiers jsonb,
  p_source_event_id uuid, p_proposed_by text, p_question text default null
) returns table(proposal_id uuid, entity_id uuid, receipt_status text)
language plpgsql security invoker set search_path=''
as $body$
declare v_existing uuid; v_owners uuid[]; v_id uuid; v_parent_label text;
        v_homonyms bigint; v_question text;
begin
  perform identity.require_synthetic_event(p_source_event_id);
  if p_kind not in ('site','unit','equipment','person','organization')
     or p_label is null or length(btrim(p_label)) not between 1 and 120 then
    raise exception 'Invalid entity proposal' using errcode='22023';
  end if;
  if p_kind in ('site','unit','equipment') then
    if (p_kind='site' and p_parent_id is not null)
       or (p_kind='unit' and (select kind from identity.entity where id=p_parent_id) is distinct from 'site')
       or (p_kind='equipment' and (select kind from identity.entity where id=p_parent_id) is distinct from 'unit')
       or p_identifiers is not null then
      raise exception 'Invalid parent or identifiers for a % proposal',p_kind using errcode='22023';
    end if;
    select id into v_existing from identity.entity
     where kind=p_kind and parent_id is not distinct from p_parent_id
       and normalized_label=lower(btrim(p_label));
    if v_existing is not null then
      return query select null::uuid,v_existing,'ALREADY_EXISTS'::text;
      return;
    end if;
  else
    if p_parent_id is not null then
      raise exception 'People and organizations have no parent' using errcode='22023';
    end if;
    v_owners:=identity.identifier_owners(p_identifiers);
    if cardinality(v_owners)>0 then
      return query select null::uuid,v_owners[1],
        case when cardinality(v_owners)=1 then 'ALREADY_EXISTS' else 'IDENTIFIER_CONFLICT' end;
      return;
    end if;
  end if;
  select label into v_parent_label from identity.entity where id=p_parent_id;
  select count(*) into v_homonyms from identity.entity
   where kind=p_kind and normalized_label=lower(btrim(p_label));
  v_question:=coalesce(nullif(btrim(p_question),''),
    format('¿Registro %s «%s»%s?%s',
      case p_kind when 'site' then 'el sitio' when 'unit' then 'la unidad'
                  when 'equipment' then 'el equipo' when 'person' then 'a la persona'
                  else 'la organización' end,
      btrim(p_label),
      case when v_parent_label is not null then format(' en «%s»',v_parent_label) else '' end,
      case when v_homonyms>0 then format(' Ya existe(n) %s con ese nombre: sería otra distinta.',v_homonyms) else '' end));
  insert into identity.proposal(proposal_kind,entity_kind,label,parent_id,identifiers,
                                question,source_event_id,proposed_by)
  values('ENTITY',p_kind,btrim(p_label),p_parent_id,p_identifiers,
         left(v_question,500),p_source_event_id,btrim(p_proposed_by))
  on conflict do nothing
  returning id into v_id;
  if v_id is null then
    select id into v_id from identity.proposal
     where status='OPEN' and proposal_kind='ENTITY' and entity_kind=p_kind
       and parent_id is not distinct from p_parent_id
       and lower(btrim(label))=lower(btrim(p_label));
    return query select v_id,null::uuid,'DUPLICATE'::text;
    return;
  end if;
  return query select v_id,null::uuid,'OPENED'::text;
end;
$body$;

create function identity.propose_relation(
  p_subject_id uuid, p_predicate text, p_object_id uuid,
  p_source_event_id uuid, p_proposed_by text,
  p_valid_from timestamptz default null, p_question text default null
) returns table(proposal_id uuid, relation_id uuid, receipt_status text)
language plpgsql security invoker set search_path=''
as $body$
declare v_rule identity.relation_predicate%rowtype; v_current uuid; v_id uuid;
        v_s text; v_o text;
begin
  perform identity.require_synthetic_event(p_source_event_id);
  select * into v_rule from identity.relation_predicate where predicate=p_predicate;
  select label into v_s from identity.entity where id=p_subject_id and kind=v_rule.subject_kind;
  select label into v_o from identity.entity where id=p_object_id and kind=v_rule.object_kind;
  if v_rule.predicate is null or v_s is null or v_o is null or p_subject_id=p_object_id then
    raise exception 'Relation proposal does not fit its subject/object kinds'
      using errcode='22023';
  end if;
  select r.id into v_current from identity.relation_current r
   where r.subject_id=p_subject_id and r.predicate=p_predicate and r.object_id=p_object_id;
  if v_current is not null then
    return query select null::uuid,v_current,'ALREADY_CURRENT'::text;
    return;
  end if;
  insert into identity.proposal(proposal_kind,subject_id,predicate,object_id,valid_from,
                                question,source_event_id,proposed_by)
  values('RELATION',p_subject_id,p_predicate,p_object_id,p_valid_from,
         left(coalesce(nullif(btrim(p_question),''),
           format('¿Confirmas que «%s» %s «%s»?',v_s,
             case p_predicate when 'tenant_of' then 'es inquilino(a) de'
                  when 'works_for' then 'trabaja para'
                  when 'coordinates_for' then 'coordina trabajos para'
                  when 'manages' then 'administra'
                  else 'está arriba de' end,v_o)),500),
         p_source_event_id,btrim(p_proposed_by))
  on conflict do nothing
  returning id into v_id;
  if v_id is null then
    select id into v_id from identity.proposal
     where status='OPEN' and proposal_kind='RELATION' and subject_id=p_subject_id
       and predicate=p_predicate and object_id=p_object_id;
    return query select v_id,null::uuid,'DUPLICATE'::text;
    return;
  end if;
  return query select v_id,null::uuid,'OPENED'::text;
end;
$body$;

-- The owner's answer is captured as its own synthetic event:
--   source_kind 'owner_confirmation', raw_text = verbatim answer,
--   raw_payload {"synthetic":true,"owner_confirmation":
--                {"proposal_id":"<uuid>","answer":"YES"|"NO"|"UNSURE"}}
-- Only a clear YES accepts and a clear NO rejects; UNSURE keeps it open.
create function identity.decide_proposal(p_proposal_id uuid, p_confirmation_event_id uuid)
returns table(receipt_status text, entity_id uuid, relation_id uuid)
language plpgsql security invoker set search_path=''
as $body$
declare v_p identity.proposal%rowtype; v_e foundation.event%rowtype; v_answer text;
        v_entity uuid; v_relation uuid; v_r text;
begin
  select * into v_p from identity.proposal where id=p_proposal_id for update;
  if not found then
    raise exception 'Unknown proposal' using errcode='22023';
  end if;
  select * into v_e from foundation.event where id=p_confirmation_event_id;
  if not found or v_e.source_kind<>'owner_confirmation'
     or not (v_e.raw_payload @> '{"synthetic":true}'::jsonb)
     or v_e.raw_payload #>> '{owner_confirmation,proposal_id}' is distinct from p_proposal_id::text
     or nullif(btrim(v_e.raw_text),'') is null then
    raise exception 'Decision needs an owner_confirmation event (verbatim answer) for this proposal'
      using errcode='22023';
  end if;
  if v_p.status<>'OPEN' then
    if v_p.decided_by_event_id=p_confirmation_event_id then
      return query select 'DUPLICATE'::text,v_p.result_entity_id,v_p.result_relation_id;
      return;
    end if;
    raise exception 'Proposal already decided with different evidence' using errcode='23505';
  end if;
  v_answer:=v_e.raw_payload #>> '{owner_confirmation,answer}';
  if v_answer is distinct from 'YES' and v_answer is distinct from 'NO' then
    raise exception 'Only a clear YES or NO decides; the proposal stays OPEN'
      using errcode='22023';
  end if;

  if v_answer='YES' then
    if v_p.proposal_kind='ENTITY' then
      if v_p.entity_kind in ('site','unit','equipment') then
        v_entity:=identity.register(v_p.entity_kind,v_p.label,v_p.parent_id);
      else
        if cardinality(identity.identifier_owners(v_p.identifiers))>0 then
          raise exception 'An identifier of this proposal now belongs to an existing entity; owner must decide again'
            using errcode='23505';
        end if;
        insert into identity.entity(kind,label) values(v_p.entity_kind,v_p.label)
        returning id into v_entity;
        perform identity.attach_identifiers(v_entity,v_p.identifiers,p_confirmation_event_id);
      end if;
    else
      select x.relation_id into v_relation from identity.insert_relation(
        v_p.subject_id,v_p.predicate,v_p.object_id,'owner_confirmed',
        v_p.valid_from,p_confirmation_event_id,v_p.id) x;
    end if;
  end if;

  update identity.proposal
     set status=case v_answer when 'YES' then 'ACCEPTED' else 'REJECTED' end,
         decided_by_event_id=p_confirmation_event_id,decided_at=clock_timestamp(),
         result_entity_id=v_entity,result_relation_id=v_relation
   where id=v_p.id;
  -- The confirmation event needs no interpretation once applied (technical,
  -- journaled transition of the projection).
  update foundation.event_processing
     set technical_state='DONE',lease_until=null
   where event_id=p_confirmation_event_id
     and technical_state in ('QUEUED','WAITING_INTERPRETATION');
  v_r:=case v_answer when 'YES' then 'ACCEPTED' else 'REJECTED' end;
  return query select v_r,v_entity,v_relation;
end;
$body$;

create function identity.proposal_inbox(p_status text default 'OPEN')
returns table(proposal_id uuid, proposal_kind text, question text, entity_kind text,
              label text, parent_label text, identifiers jsonb, subject_label text,
              predicate text, object_label text, source_event_id uuid,
              proposed_by text, status text, opened_at timestamptz,
              decided_at timestamptz, result_entity_id uuid, result_relation_id uuid)
language plpgsql stable security invoker set search_path=''
as $body$
begin
  if p_status is not null and p_status not in ('OPEN','ACCEPTED','REJECTED') then
    raise exception 'Status must be OPEN, ACCEPTED, REJECTED or NULL' using errcode='22023';
  end if;
  return query
  select p.id,p.proposal_kind,p.question,p.entity_kind,p.label,par.label,p.identifiers,
         s.label,p.predicate,o.label,p.source_event_id,p.proposed_by,p.status,
         p.opened_at,p.decided_at,p.result_entity_id,p.result_relation_id
    from identity.proposal p
    left join identity.entity par on par.id=p.parent_id
    left join identity.entity s on s.id=p.subject_id
    left join identity.entity o on o.id=p.object_id
   where p_status is null or p.status=p_status
   order by p.opened_at,p.id;
end;
$body$;

-- Server-side: a Work scope that misses a registered place (and is not a
-- shared alias) opens a proposal for the first missing level, so the
-- waiting event is never mute. Unique aliases are NOT auto-resolved.
create function identity.propose_missing_scope(p_scope jsonb, p_source_event_id uuid)
returns uuid
language plpgsql security invoker set search_path=''
as $body$
declare v_site text; v_unit text; v_eq text; v_site_id uuid; v_unit_id uuid;
        v_kind text; v_label text; v_parent uuid; v_res record;
begin
  if jsonb_typeof(p_scope) is distinct from 'object' then return null; end if;
  v_site:=nullif(btrim(p_scope->>'site'),'');
  v_unit:=nullif(btrim(p_scope->>'unit'),'');
  v_eq:=nullif(btrim(p_scope->>'equipment'),'');
  if v_site is null or v_unit is null then return null; end if;
  select id into v_site_id from identity.entity
   where kind='site' and parent_id is null and normalized_label=lower(v_site);
  if v_site_id is null then
    v_kind:='site'; v_label:=v_site; v_parent:=null;
  else
    select id into v_unit_id from identity.entity
     where kind='unit' and parent_id=v_site_id and normalized_label=lower(v_unit);
    if v_unit_id is null then
      v_kind:='unit'; v_label:=v_unit; v_parent:=v_site_id;
    elsif v_eq is not null and not exists(select 1 from identity.entity
        where kind='equipment' and parent_id=v_unit_id and normalized_label=lower(v_eq)) then
      v_kind:='equipment'; v_label:=v_eq; v_parent:=v_unit_id;
    else
      return null;
    end if;
  end if;
  -- An alias that already names something at that level is not "new".
  if exists(select 1 from identity.entity e
             join identity.entity_alias a on a.entity_id=e.id
            where e.kind=v_kind and e.parent_id is not distinct from v_parent
              and a.normalized_alias=lower(v_label)) then
    return null;
  end if;
  select * into v_res from identity.propose_entity(
    v_kind,v_label,v_parent,null,p_source_event_id,'server:missing-scope');
  return v_res.proposal_id;
end;
$body$;

-- 7. Work queue: unknown scope -> identity proposal (adds to 013's version).
create or replace function foundation.route_confirmation()
returns trigger
language plpgsql security invoker set search_path=''
as $body$
declare
  v_interp foundation.interpretation%rowtype;
  v_facts jsonb;
  v_candidates jsonb;
  v_question text;
  v_detected_by text;
  v_open foundation.confirmation%rowtype;
  v_item jsonb;
begin
  if old.technical_state is distinct from 'PROCESSING'
     or new.technical_state not in
        ('WAITING_INTERPRETATION','WAITING_IDENTITY','DONE') then
    return new;
  end if;

  -- Only versioned interpretations can open or answer a question.
  select * into v_interp from foundation.interpretation i
   where i.event_id=new.event_id
   order by i.revision desc limit 1;
  if not found then return new; end if;

  select * into v_open from foundation.confirmation c
   where c.event_id=new.event_id and c.status='OPEN'
   for update;

  v_facts:=v_interp.interpretation->'facts';
  if jsonb_typeof(v_facts)='object'
     and v_facts->>'scope_status'='AMBIGUOUS' then
    -- Envelope already validated by foundation.validate_ambiguity().
    if new.technical_state<>'WAITING_INTERPRETATION' then
      raise exception 'Ambiguous interpretation must not carry a resolvable scope'
        using errcode='22023';
    end if;
    v_detected_by:='AGENT';
    v_candidates:=v_facts->'scope_candidates';
    v_question:=coalesce(
      nullif(btrim(v_facts->>'confirmation_question'),''),
      'Alcance ambiguo: elegir uno de los candidatos'
    );
  elsif new.technical_state='WAITING_IDENTITY'
        and jsonb_typeof(v_interp.interpretation->'items')='array' then
    -- W1: the first item whose scope is a shared alias raises the question.
    for v_item in select x.value
                    from jsonb_array_elements(v_interp.interpretation->'items') x
    loop
      select d.question,d.candidates into v_question,v_candidates
        from foundation.detect_scope_ambiguity(v_item) d;
      if v_candidates is not null then
        v_question:=left(format('[%s] %s',v_item->>'key',v_question),500);
        v_detected_by:='SERVER';
        exit;
      end if;
    end loop;
  elsif new.technical_state='WAITING_IDENTITY' then
    select d.question,d.candidates into v_question,v_candidates
      from foundation.detect_scope_ambiguity(v_facts) d;
    if v_candidates is not null then v_detected_by:='SERVER'; end if;
  end if;

  if v_detected_by is not null then
    if v_open.id is not null
       and v_open.opened_by_interpretation_id<>v_interp.id then
      update foundation.confirmation
         set status='SUPERSEDED',closed_by_interpretation_id=v_interp.id,
             closed_at=clock_timestamp()
       where id=v_open.id;
    end if;
    insert into foundation.confirmation(
      event_id,opened_by_interpretation_id,question,candidates,detected_by
    ) values (new.event_id,v_interp.id,v_question,v_candidates,v_detected_by)
    on conflict (opened_by_interpretation_id) do nothing;

    new.technical_state:='AWAITING_CONFIRMATION';
    return new;
  end if;

  -- W2: an unknown scope (not a shared alias) opens an identity proposal
  -- for the first missing level, so WAITING_IDENTITY is never mute.
  if new.technical_state='WAITING_IDENTITY' then
    if jsonb_typeof(v_interp.interpretation->'items')='array' then
      for v_item in select x.value
                      from jsonb_array_elements(v_interp.interpretation->'items') x
      loop
        perform identity.propose_missing_scope(v_item,new.event_id);
      end loop;
    else
      perform identity.propose_missing_scope(v_facts,new.event_id);
    end if;
  end if;

  -- Latest revision raises no question: it answers any older open one.
  if v_open.id is not null
     and v_open.opened_by_interpretation_id<>v_interp.id then
    update foundation.confirmation
       set status='ANSWERED',closed_by_interpretation_id=v_interp.id,
           closed_at=clock_timestamp()
     where id=v_open.id;
  end if;
  return new;
end;
$body$;

-- 6. Graph: a disposable projection. Structure comes from foreign keys,
-- relations from current assertions. Nothing canonical lives only here.
create view identity.graph_edge as
select e.id as src_id,'part_of'::text as predicate,e.parent_id as dst_id,
       'structure'::text as origin,null::text as basis,
       null::uuid as evidence_event_id,null::timestamptz as valid_from
  from identity.entity e where e.parent_id is not null
union all
select r.subject_id,r.predicate,r.object_id,'relation',r.basis,
       r.source_event_id,r.valid_from
  from identity.relation_current r;

-- Bounded traversal for Progressive Retrieval. Edges are walked in both
-- directions; `direction` says whether the step followed or reversed it.
create function identity.neighbors(
  p_entity_id uuid, p_depth integer default 1, p_predicates text[] default null
) returns table(entity_id uuid, kind text, label text, depth integer,
                via_predicate text, direction text, path uuid[])
language plpgsql stable security invoker set search_path=''
as $body$
begin
  if p_depth is null or p_depth not between 1 and 3 then
    raise exception 'Depth must be 1..3' using errcode='22023';
  end if;
  return query
  with recursive walk(node,depth,via,dir,path) as (
    select p_entity_id,0,null::text,null::text,array[p_entity_id]
    union all
    select nxt.node,w.depth+1,nxt.predicate,nxt.dir,w.path||nxt.node
      from walk w
      cross join lateral (
        select g.dst_id as node,g.predicate,'out'::text as dir
          from identity.graph_edge g where g.src_id=w.node
        union all
        select g.src_id,g.predicate,'in'
          from identity.graph_edge g where g.dst_id=w.node
      ) nxt
     where w.depth<p_depth
       and not nxt.node=any(w.path)
       and (p_predicates is null or nxt.predicate=any(p_predicates))
  )
  select distinct on (w.node) w.node,e.kind,e.label,w.depth,w.via,w.dir,w.path
    from walk w join identity.entity e on e.id=w.node
   where w.depth>0
   order by w.node,w.depth,w.path;
end;
$body$;

-- 8. Bootstrap: identity contract and open proposals.
create or replace function foundation.bootstrap()
returns jsonb
language plpgsql stable security invoker set search_path=''
as $body$
declare
  v_contract jsonb;
  v_state jsonb;
begin
  v_contract:=jsonb_build_object(
    'owner_language','es',
    'data_policy','SYNTHETIC ONLY until the owner authorizes gate W6. Every capture must include raw_payload {"synthetic":true}.',
    'capture',jsonb_build_object(
      'call','select * from foundation.capture_event_internal(p_source_kind, p_source_ref, p_raw_text, p_raw_payload, p_occurred_at, p_verified_agent_id);',
      'rules',jsonb_build_array(
        'Capture the original text exactly; never put your interpretation inside the capture.',
        '(verified_agent_id, source_kind, source_ref) is the idempotency key: a replay returns DUPLICATE, different content under the same ref is refused (23505).',
        'occurred_at = when it happened (for example the message time), not when you capture it; null if unknown.')),
    'interpret',jsonb_build_object(
      'call','select * from foundation.submit_interpretation(p_event_id, p_submission_ref, p_reported_agent, p_interpretation jsonb);',
      'rules',jsonb_build_array(
        'Interpretations are append-only revisions that point to the event; never edit the event.',
        'submission_ref is your idempotency key for that revision.',
        'Several facts in one capture: use items (v2). One fact: facts (v1) is still accepted.',
        'Never invent a site, unit or equipment. If the scope is ambiguous, declare it (v1 facts.scope_status=AMBIGUOUS with scope_candidates) or name the alias; the server asks the owner.',
        'Do not add pending to an ambiguous revision; add them in the revision that names the scope.'),
      'v2_items_example',jsonb_build_object(
        'domain','work','summary','Short summary of the whole capture',
        'items',jsonb_build_array(
          jsonb_build_object('key','symptom-hot-water','category','plumbing','action','report_symptom',
            'summary','Water does not get hot enough','site','Fictional Site','unit','9Z','equipment','Water heater',
            'pending',jsonb_build_array('measure_outlet_temperature')),
          jsonb_build_object('key','thermostat-raised','category','plumbing','action','adjust_thermostat',
            'summary','Thermostat raised yesterday','site','Fictional Site','unit','9Z','equipment','Water heater'))),
      'v1_ambiguous_example',jsonb_build_object(
        'domain','work','summary','Heater filter changed, scope unclear',
        'facts',jsonb_build_object('category','plumbing','action','replace_filter','scope_status','AMBIGUOUS',
          'scope_candidates',jsonb_build_array('Site / Unit / Heater A','Site / Unit / Heater B'),
          'confirmation_question','Which heater?')),
      'close_pending','Add "resolved_pending_ids": ["<pending uuid>"] in a revision of a DIFFERENT event that evidences the closure.'),
    'read',jsonb_build_array(
      'select * from foundation.confirmation_inbox(''OPEN'');  -- questions waiting for the owner',
      'select * from work.pending_list(''OPEN'', site, unit, equipment);',
      'select * from work.current_claims(site, unit, equipment);',
      'select * from work.history(site, unit, equipment);',
      'select * from work.operational_receipts(event_id, 200);',
      'select * from work.claim_state_at(root_claim_id, as_of);',
      'select * from foundation.interpretation_history(event_id);',
      'select * from identity.resolve_mention(kind, mention, site, unit);'),
    'identity',jsonb_build_object(
      'nodes','site, unit, equipment, person, organization. Places are unique by name within their parent; people and organizations are NOT (homonyms): they are identified by phone/email.',
      'resolve',jsonb_build_array(
        'select * from identity.resolve_identifier(''phone'', value);  -- strongest key',
        'select * from identity.resolve_mention(kind, mention, site, unit);  -- names and aliases (weak)',
        'select * from identity.neighbors(entity_id, depth, predicates);  -- graph, depth 1..3'),
      'write',jsonb_build_array(
        'identity.register_party(kind, label, identifiers, basis, source_event_id)  -- needs >=1 phone/email; basis source_document|owner_stated',
        'identity.assert_relation(subject, predicate, object, basis, source_event_id, valid_from)  -- basis source_document|owner_stated',
        'identity.propose_entity(kind, label, parent, identifiers, source_event_id, proposed_by)  -- anything inferred or without identifiers',
        'identity.propose_relation(subject, predicate, object, source_event_id, proposed_by, valid_from)  -- anything inferred',
        'identity.decide_proposal(proposal_id, owner_confirmation_event_id)',
        'identity.end_relation(relation_id, valid_to, reason, source_event_id)'),
      'predicates','tenant_of person->unit; works_for person->organization; coordinates_for person->organization; manages organization->site; above unit->unit',
      'owner_confirmation','Ask the owner the proposal question. Capture the verbatim answer with source_kind owner_confirmation and raw_payload {"synthetic":true,"owner_confirmation":{"proposal_id":"<id>","answer":"YES|NO|UNSURE"}}; then call decide_proposal. Only a clear YES/NO decides; UNSURE keeps it open. The owner''s clear YES is sufficient evidence.',
      'proposals_inbox','select * from identity.proposal_inbox(''OPEN'');'),
    'technical_states',jsonb_build_object(
      'WAITING_INTERPRETATION','No usable interpretation yet: interpret it.',
      'WAITING_IDENTITY','Scope not registered: do not invent it; tell the owner.',
      'AWAITING_CONFIRMATION','Question open in confirmation_inbox: ask the owner, then submit a revision with the answer.',
      'INCIDENT','Technical failure; see incident_reason. Never mark it REJECTED.',
      'DONE','Applied.')
  );

  select jsonb_build_object(
    'generated_at',clock_timestamp(),
    'events_by_state',coalesce((
      select jsonb_object_agg(s.technical_state,s.n)
        from (select technical_state,count(*) n
                from foundation.event_processing group by 1) s),'{}'::jsonb),
    'totals',jsonb_build_object(
      'events',(select count(*) from foundation.event),
      'work_claims',(select count(*) from work.claim),
      'open_pending',(select count(*) from work.pending p
                       where not exists(select 1 from work.pending_closure c
                                         where c.pending_id=p.id)),
      'open_confirmations',(select count(*) from foundation.confirmation
                             where status='OPEN'),
      'open_proposals',(select count(*) from identity.proposal where status='OPEN'),
      'needs_agent',(select count(*) from foundation.event_processing
                      where technical_state in ('QUEUED','WAITING_INTERPRETATION',
                        'WAITING_IDENTITY','AWAITING_CONFIRMATION','INCIDENT'))),
    'lists_note','Lists are capped: open_confirmations and open_proposals 50 oldest first; open_pending 50 newest first; needs_agent 20 newest first. Compare with totals.',
    'open_proposals',coalesce((
      select jsonb_agg(to_jsonb(p) order by p.opened_at)
        from (select proposal_id,proposal_kind,question,source_event_id,proposed_by,opened_at
                from identity.proposal_inbox('OPEN') limit 50) p),'[]'::jsonb),
    'open_confirmations',coalesce((
      select jsonb_agg(to_jsonb(c) order by c.opened_at)
        from (select confirmation_id,event_id,source_ref,question,candidates,
                     detected_by,opened_revision,opened_at
                from foundation.confirmation_inbox('OPEN') limit 50) c),'[]'::jsonb),
    'open_pending',coalesce((
      select jsonb_agg(to_jsonb(p) order by p.opened_at desc)
        from (select l.pending_id,l.pending_key,l.site,l.unit,l.equipment,
                     l.source_event_id,l.opened_at
                from work.pending_list('OPEN') l
               order by l.opened_at desc limit 50) p),'[]'::jsonb),
    'needs_agent',coalesce((
      select jsonb_agg(to_jsonb(x) order by x.recorded_at desc)
        from (select e.id event_id,e.source_kind,e.source_ref,e.recorded_at,
                     p.technical_state,p.attempts,p.incident_reason,
                     (select max(i.revision) from foundation.interpretation i
                       where i.event_id=e.id) latest_revision,
                     left(e.raw_text,300) text_excerpt
                from foundation.event e
                join foundation.event_processing p on p.event_id=e.id
               where p.technical_state in ('QUEUED','WAITING_INTERPRETATION',
                       'WAITING_IDENTITY','AWAITING_CONFIRMATION','INCIDENT')
               order by e.recorded_at desc limit 20) x),'[]'::jsonb),
    'recent_events',coalesce((
      select jsonb_agg(to_jsonb(r) order by r.recorded_at desc)
        from (select e.id event_id,e.source_kind,e.source_ref,e.recorded_at,
                     p.technical_state,
                     (select count(*) from work.claim c
                       where c.source_event_id=e.id) work_claims
                from foundation.event e
                join foundation.event_processing p on p.event_id=e.id
               order by e.recorded_at desc limit 10) r),'[]'::jsonb)
  ) into v_state;

  return jsonb_build_object(
    'system','Ariel OS Beta 4','protocol','ariel-os','protocol_version',2,
    'contract',v_contract,'state',v_state);
end;
$body$;

revoke all on identity.identifier, identity.relation_predicate, identity.relation,
  identity.relation_end, identity.relation_current, identity.proposal,
  identity.graph_edge
  from public,anon,authenticated,service_role;
revoke all on function identity.register(text,text,uuid)
  from public,anon,authenticated,service_role;
revoke all on function identity.normalize_identifier(text,text)
  from public,anon,authenticated,service_role;
revoke all on function identity.resolve_identifier(text,text)
  from public,anon,authenticated,service_role;
revoke all on function identity.require_synthetic_event(uuid)
  from public,anon,authenticated,service_role;
revoke all on function identity.attach_identifiers(uuid,jsonb,uuid)
  from public,anon,authenticated,service_role;
revoke all on function identity.identifier_owners(jsonb)
  from public,anon,authenticated,service_role;
revoke all on function identity.register_party(text,text,jsonb,text,uuid)
  from public,anon,authenticated,service_role;
revoke all on function identity.insert_relation(uuid,text,uuid,text,timestamptz,uuid,uuid)
  from public,anon,authenticated,service_role;
revoke all on function identity.assert_relation(uuid,text,uuid,text,uuid,timestamptz)
  from public,anon,authenticated,service_role;
revoke all on function identity.end_relation(uuid,timestamptz,text,uuid)
  from public,anon,authenticated,service_role;
revoke all on function identity.guard_proposal_update()
  from public,anon,authenticated,service_role;
revoke all on function identity.propose_entity(text,text,uuid,jsonb,uuid,text,text)
  from public,anon,authenticated,service_role;
revoke all on function identity.propose_relation(uuid,text,uuid,uuid,text,timestamptz,text)
  from public,anon,authenticated,service_role;
revoke all on function identity.decide_proposal(uuid,uuid)
  from public,anon,authenticated,service_role;
revoke all on function identity.proposal_inbox(text)
  from public,anon,authenticated,service_role;
revoke all on function identity.propose_missing_scope(jsonb,uuid)
  from public,anon,authenticated,service_role;
revoke all on function foundation.route_confirmation()
  from public,anon,authenticated,service_role;
revoke all on function identity.neighbors(uuid,integer,text[])
  from public,anon,authenticated,service_role;
revoke all on function foundation.bootstrap()
  from public,anon,authenticated,service_role;
