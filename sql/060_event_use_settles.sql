-- Canonical migration 060 / Ariel OS Beta 4 — EU1: using an event finishes it.
--
-- Real state, 2026-12-09: foundation.index('foundation') said needs_agent=134,
-- event_attention listed 18. The other 115 were already used: Therapy, Office,
-- Health, Personal, Identity, Finance or Foundation had written rows citing them
-- as source_event_id, and nothing moved the event out of WAITING_INTERPRETATION.
-- Only Work (process_event) and close_as_context ever set DONE, so every
-- non-Work pipeline ended one step short. 38 of the 115 were ChatGPT Therapy
-- captures from that same day: the noise grows with use (DECISIONS EU1-01).
--
-- Rule (owner 2026-12-09, «terminar los pipelines»):
--   1. A row written in any domain except Work and Identity that cites an event
--      closes it: DONE, with an event_note USED saying which tables used it.
--      Work keeps its own lifecycle (process_event); Identity is a step before
--      the domain write, not its end.
--   2. A capture that touches several domains may declare them in
--      raw_payload.domains (e.g. ["health","work"]). Then the event stays in
--      WAITING_INTERPRETATION until every declared domain except Foundation and
--      Identity has used it; Work closes itself when it applies. Without a
--      declaration, the first use closes it.
--   3. The needs_agent counter no longer counts events that a domain already
--      used (same criterion as event_attention, without the age window).
--   4. Reconciliation: every event in WAITING_INTERPRETATION that any domain
--      (Identity included, by the owner's call to clear that noise) already
--      used is set DONE with an event_note USED (noted_by
--      'canonical_060 reconcile'). Rows are added, none edited or deleted; each
--      change is in foundation.event_transition.
-- New tables: a migration that adds a table citing events in a non-Work,
-- non-Identity domain calls foundation.attach_event_use_triggers(); the EU1
-- test fails while any such table lacks the trigger.

alter table foundation.event_note drop constraint event_note_kind_check;
alter table foundation.event_note add constraint event_note_kind_check
  check (kind in ('CONTEXT_ONLY','REOPENED','USED'));

-- Domains whose writes do not finish an event.
create function foundation.event_use_exempt_domains()
returns text[]
language sql immutable set search_path='' as $f$
  select array['work','identity']::text[]
$f$;

-- Finish an event that a domain has used, unless a declared domain is missing.
create function foundation.settle_used_event(p_event_id uuid, p_noted_by text, p_include_exempt boolean default false)
returns text
language plpgsql set search_path='' as $f$
declare v_state text; v_payload jsonb; v_used text[]; v_tables text[]; v_missing text[];
begin
  select p.technical_state into v_state from foundation.event_processing p
   where p.event_id=p_event_id for update;
  if v_state is null then return 'UNKNOWN'; end if;
  if v_state<>'WAITING_INTERPRETATION' then return v_state; end if;

  select array_agg(distinct split_part(u.used_in,'.',1)), array_agg(distinct u.used_in)
    into v_used, v_tables
    from foundation.event_uses(p_event_id) u
   where p_include_exempt or split_part(u.used_in,'.',1)<>all(foundation.event_use_exempt_domains());
  if v_used is null then return v_state; end if;

  select e.raw_payload into v_payload from foundation.event e where e.id=p_event_id;
  if jsonb_typeof(v_payload->'domains')='array' then
    select array_agg(distinct d) into v_missing
      from (select lower(btrim(x.value)) as d
              from jsonb_array_elements_text(
                     jsonb_path_query_array(v_payload->'domains','$[*] ? (@.type() == "string")')) x) s
     where d not in ('foundation','identity') and d<>all(v_used);
    if v_missing is not null then return 'WAITING_DECLARED'; end if;
  end if;

  insert into foundation.event_note(event_id,kind,note,noted_by,detail)
  values (p_event_id,'USED','Used by '||array_to_string(v_used,', '),btrim(p_noted_by),
          jsonb_build_object('used_in',to_jsonb(v_tables)));
  update foundation.event_processing set technical_state='DONE', lease_until=null
   where event_id=p_event_id;
  return 'DONE';
end;
$f$;

create function foundation.event_use_settles()
returns trigger
language plpgsql set search_path='' as $f$
declare v_event uuid;
begin
  v_event:=(to_jsonb(new)->>tg_argv[0])::uuid;
  if v_event is not null then
    perform foundation.settle_used_event(v_event,'foundation (write in '||tg_table_schema||'.'||tg_table_name||')');
  end if;
  return null;
end;
$f$;

-- Idempotent: attaches the trigger to every table that cites an event in a
-- registered domain that is not exempt. Returns how many it attached now.
create function foundation.attach_event_use_triggers()
returns integer
language plpgsql set search_path='' as $f$
declare r record; n integer:=0;
begin
  for r in
    select c.table_schema s, c.table_name t, c.column_name col
      from information_schema.columns c
      join pg_namespace ns on ns.nspname=c.table_schema
      join pg_class k on k.relnamespace=ns.oid and k.relname=c.table_name and k.relkind='r'
     where c.column_name in ('source_event_id','opened_by_event_id','evidence_event_id')
       and c.data_type='uuid'
       and c.table_schema in (select d.domain from foundation.domain d)
       and c.table_schema<>all(foundation.event_use_exempt_domains())
       and not exists(select 1 from pg_trigger g where g.tgrelid=k.oid
                       and g.tgname='event_use_settles_'||c.column_name)
     order by 1,2,3
  loop
    execute format('create trigger %I after insert on %I.%I for each row execute function foundation.event_use_settles(%L)',
                   'event_use_settles_'||r.col, r.s, r.t, r.col);
    n:=n+1;
  end loop;
  return n;
end;
$f$;

select foundation.attach_event_use_triggers();

create or replace function foundation.count_events()
returns jsonb
language sql stable set search_path='' as $f$
select jsonb_build_object(
  'events',(select count(*) from foundation.event),
  'needs_agent',(select count(*) from foundation.event_processing p
                  where p.technical_state in ('QUEUED','WAITING_IDENTITY','AWAITING_CONFIRMATION','INCIDENT')
                     or (p.technical_state='WAITING_INTERPRETATION'
                         and not exists(select 1 from foundation.event_uses(p.event_id)))),
  'open_questions',(select count(*) from foundation.confirmation where status='OPEN'));
$f$;

-- Contract (R2 budget 2,500 chars, PR test): the old data_policy still said
-- «Work and Office» (W6 now covers every domain, R1 says so); it is shortened
-- and the occurred_at rule reworded, to make room for the new capture rule.
update foundation.capability
   set contract=jsonb_set(jsonb_set(jsonb_set(contract,
     '{technical_states,WAITING_INTERPRETATION}',
     to_jsonb('No Work interpretation. A write in another domain (not Identity) that cites it closes it; else foundation.close_as_context(event, note, agent).'::text)),
     '{capture,rules}',
     jsonb_build_array(
       contract#>'{capture,rules,0}',
       contract#>'{capture,rules,1}',
       'occurred_at = when it happened (e.g. the message time), not capture time; null if unknown.',
       'Several domains: raw_payload.domains ["health","work"] keeps it open until each one used it.')),
     '{data_policy}',
     to_jsonb('Real: raw_payload {"pilot":"W6"} (screenshot: text in raw_text, image_sha256, no image). Tests: {"synthetic":true}. Never both.'::text))
 where area='foundation.events';

-- Reconciliation of what was already used before this rule existed.
select count(*) as reconciled
  from (select foundation.settle_used_event(p.event_id,'canonical_060 reconcile',true) r
          from foundation.event_processing p
         where p.technical_state='WAITING_INTERPRETATION'
           and exists(select 1 from foundation.event_uses(p.event_id))
         order by p.event_id) s
 where s.r='DONE';

revoke all on function foundation.event_use_exempt_domains() from public, anon, authenticated, service_role;
revoke all on function foundation.settle_used_event(uuid,text,boolean) from public, anon, authenticated, service_role;
revoke all on function foundation.event_use_settles() from public, anon, authenticated, service_role;
revoke all on function foundation.attach_event_use_triggers() from public, anon, authenticated, service_role;
revoke all on function foundation.count_events() from public, anon, authenticated, service_role;
