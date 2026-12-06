-- 054 — Agent judgment: locks only on real ambiguity (owner decision 2026-12-04 21:25 CST)
--
-- Owner: "Los candados deberían estar para cuando la gente no lo tiene tan claro o
-- detecta cierta ambigüedad... un trabajo conjunto, no candados aquí y asegurándose allá."
--
-- 1. A Work interpretation with nothing to apply (no items, job, visit, hypothesis
--    or facts) is the agent's judgment that the event is context: it closes (DONE).
-- 2. foundation.close_as_context (036) now closes the event (DONE) instead of only
--    noting CONTEXT_ONLY; close_many_as_context does it for several events at once.
--    Events already noted CONTEXT_ONLY are closed.
-- 3. identity.register_clear: an agent registers a site/unit/equipment/party without
--    a proposal when nothing similar exists. identity.similar_entities flags real
--    ambiguity (same house number with a similar street, similar names, same unit
--    designator); then the agent asks the owner (propose_entity path).
--    Every autonomous registration is logged in identity.agent_registration.
--    This is the "regla previamente autorizada" of AGENTS.md for autonomous creation.
--
-- Hosted: applied 2026-12-05 as three migrations, renamed 2026-12-06 in the hosted history:
--   canonical_054_agent_judgment_part1_context_close_and_clear_identity,
--   canonical_054_agent_judgment_part2_similar_entities_number_aware,
--   canonical_054_agent_judgment_part3_context_close_reconcile.
-- This file is their consolidated final state (same live schema; see
-- docs/beta4/evidence/2026-12-06-hosted-history-reconcile.md).

-- 1. process_event: summary-only Work interpretation closes ---------------------
do $mig$
declare d text; old_s text; new_s text;
begin
  d := pg_get_functiondef('foundation.process_event'::regproc);
  old_s := $s$      elsif jsonb_typeof(v_payload) is distinct from 'object' then
        v_result := 'WAITING_INTERPRETATION';$s$;
  new_s := $s$      elsif jsonb_typeof(v_payload) is distinct from 'object' then
        -- Agent judgment (owner 2026-12-04): a work interpretation with nothing
        -- to apply means the event is context already covered elsewhere.
        v_result := case when v_interpretation_id is not null
                              and v_interpretation->>'domain'='work'
                         then 'DONE' else 'WAITING_INTERPRETATION' end;$s$;
  if position(new_s in d)>0 then
    return; -- already applied
  end if;
  if position(old_s in d)=0 then
    raise exception 'process_event snippet not found; migration aborted';
  end if;
  execute replace(d, old_s, new_s);
end $mig$;

-- 2. Context close actually closes -----------------------------------------------
drop function if exists foundation.close_as_context(uuid[], text, text);

create or replace function foundation.close_as_context(p_event_id uuid, p_note text, p_noted_by text)
returns text
language plpgsql security invoker set search_path='' as $body$
declare v_state text;
begin
  select technical_state into v_state from foundation.event_processing where event_id=p_event_id;
  if v_state is null then raise exception 'Unknown event' using errcode='22023'; end if;
  if v_state='DONE' then return 'DUPLICATE'; end if;
  if v_state<>'WAITING_INTERPRETATION' then
    raise exception 'Only a WAITING_INTERPRETATION event can be closed as context (state %)',v_state
      using errcode='22023';
  end if;
  if not exists(select 1 from foundation.event_note where event_id=p_event_id and kind='CONTEXT_ONLY'
                 and note=btrim(p_note)) then
    insert into foundation.event_note(event_id,kind,note,noted_by)
    values (p_event_id,'CONTEXT_ONLY',btrim(p_note),btrim(p_noted_by));
  end if;
  update foundation.event_processing set technical_state='DONE', lease_until=null
   where event_id=p_event_id;
  return 'CLOSED';
end;
$body$;

create or replace function foundation.close_many_as_context(p_event_ids uuid[], p_note text, p_noted_by text)
returns table(event_id uuid, result text)
language sql security invoker set search_path='' as $body$
  select x.id, foundation.close_as_context(x.id, p_note, p_noted_by)
    from unnest(p_event_ids) as x(id);
$body$;

update foundation.event_processing p set technical_state='DONE', lease_until=null
 where p.technical_state='WAITING_INTERPRETATION'
   and exists (select 1 from foundation.event_note n where n.event_id=p.event_id and n.kind='CONTEXT_ONLY');

-- 3. Identity: create when clear, ask when ambiguous ------------------------------
-- Supabase already has this schema; a blank PostgreSQL (CI) does not.
create schema if not exists extensions;
create extension if not exists pg_trgm with schema extensions;

create table if not exists identity.agent_registration (
  id uuid primary key default gen_random_uuid(),
  entity_id uuid not null references identity.entity(id),
  source_event_id uuid not null references foundation.event(id),
  agent text not null,
  checked_against jsonb not null default '[]'::jsonb,
  recorded_at timestamptz not null default clock_timestamp()
);
alter table identity.agent_registration enable row level security;

create or replace function identity.similar_entities(p_kind text, p_label text, p_parent_id uuid default null)
returns table(entity_id uuid, label text, score real)
language sql stable set search_path to ''
as $f$
  -- Different house numbers are different properties, not ambiguity.
  -- Units compare on the bare designator ("Unit B" = "#B" = "B").
  with names as (
    select e.id, e.label, e.normalized_label n from identity.entity e
     where e.kind=p_kind and e.parent_id is not distinct from p_parent_id
    union all
    select e.id, e.label, a.normalized_alias from identity.entity_alias a
      join identity.entity e on e.id=a.entity_id
     where e.kind=p_kind and e.parent_id is not distinct from p_parent_id
  ), q as (select lower(btrim(p_label)) n),
  scored as (
    select names.id, names.label, names.n, q.n qn,
           extensions.similarity(names.n, q.n) sim,
           substring(names.n from '^([0-9]+)') num_a, substring(q.n from '^([0-9]+)') num_b
      from names, q
  )
  select id, max(label), max(sim)::real
    from scored
   where case
           when p_kind='unit' then
             regexp_replace(n,'^(unit|apt|apartment|#)\s*','')=regexp_replace(qn,'^(unit|apt|apartment|#)\s*','')
           when num_a is not null and num_b is not null then
             num_a=num_b and sim>=0.25
           else sim>=0.35
         end
   group by id
   order by 3 desc
   limit 5;
$f$;

create or replace function identity.register_clear(p_kind text, p_label text, p_parent_id uuid,
  p_identifiers jsonb, p_source_event_id uuid, p_agent text)
returns table(entity_id uuid, receipt_status text, candidates jsonb)
language plpgsql set search_path to ''
as $f$
declare v_id uuid; v_c jsonb; v_r text;
begin
  perform identity.require_synthetic_event(p_source_event_id);
  select e.id into v_id from identity.entity e
   where e.kind=p_kind and e.parent_id is not distinct from p_parent_id
     and e.normalized_label=lower(btrim(p_label));
  if v_id is null then
    select a.entity_id into v_id from identity.entity_alias a join identity.entity e on e.id=a.entity_id
     where e.kind=p_kind and e.parent_id is not distinct from p_parent_id
       and a.normalized_alias=lower(btrim(p_label)) limit 1;
  end if;
  if v_id is not null then
    return query select v_id,'EXISTING'::text,'[]'::jsonb; return;
  end if;
  if p_kind in ('person','organization') and jsonb_typeof(p_identifiers)='array'
     and jsonb_array_length(p_identifiers)>0 then
    select r.entity_id, r.receipt_status into v_id, v_r
      from identity.register_party(p_kind,p_label,p_identifiers,'source_document',p_source_event_id) r;
    if v_r='CREATED' then
      insert into identity.agent_registration(entity_id,source_event_id,agent)
      values (v_id,p_source_event_id,coalesce(p_agent,'agent'));
    end if;
    return query select v_id,v_r,'[]'::jsonb; return;
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('entity_id',s.entity_id,'label',s.label,'score',s.score)),'[]'::jsonb)
    into v_c from identity.similar_entities(p_kind,p_label,p_parent_id) s;
  if jsonb_array_length(v_c)>0 then
    return query select null::uuid,'AMBIGUOUS'::text,v_c; return;
  end if;
  if p_kind in ('site','unit','equipment') then
    v_id:=identity.register(p_kind,p_label,p_parent_id);
  elsif p_kind in ('person','organization') then
    insert into identity.entity(kind,label) values(p_kind,btrim(p_label)) returning id into v_id;
  else
    raise exception 'Unsupported kind %',p_kind using errcode='22023';
  end if;
  insert into identity.agent_registration(entity_id,source_event_id,agent,checked_against)
  values (v_id,p_source_event_id,coalesce(p_agent,'agent'),v_c);
  return query select v_id,'CREATED'::text,'[]'::jsonb;
end $f$;
