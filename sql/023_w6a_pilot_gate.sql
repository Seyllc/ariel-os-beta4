-- Canonical clean-build migration 023 / Ariel OS Beta 4.
-- Gate W6a (owner 2026-11-21 21:44 CST: «Autorizado»; choices: the whole
-- Work domain, text + hash of screenshots, third-party data as given, W6 in
-- parts). The controlled real-data gate:
--   * foundation.pilot names each real-data pilot. W6 opens for Work and the
--     Identity it needs (sites, units, people, companies). Closing a pilot is
--     the kill switch: its events stop being processed.
--   * A real capture carries raw_payload {"pilot":"W6"}; synthetic tests keep
--     {"synthetic":true}. Both at once, an unknown or a closed pilot are
--     refused at capture. A capture with neither is kept but never processed
--     (unchanged).
--   * foundation.event_admitted(raw_payload) replaces the synthetic-only
--     predicate in the 16 functions that had it. The rewrite is mechanical
--     (pg_get_functiondef + one substitution) and checked: exactly 16
--     functions, and none keeps a synthetic-only predicate afterwards.
--   * Claims record their origin from their source event: synthetic or
--     pilot (assertion_basis agent_interpretation_of_pilot_source).
--   * identity.entity.synthetic stops being asserted on new rows (NULL): an
--     entity is shared by real and fictional evidence; its origin is the
--     events that back it.
-- Screenshots: the extracted text is raw_text and the image hash goes in
-- raw_payload (for example {"pilot":"W6","image_sha256":"..."}); no image is
-- stored (open question 3 of WORK_V1, resolved by the owner). Private
-- storage, addresses and travel, and extraction come in later W6 gates.

create table foundation.pilot (
  pilot text primary key check (pilot ~ '^W[0-9]+[a-z]?$'),
  domains text[] not null check (cardinality(domains) between 1 and 5),
  authorized_by text not null check (length(btrim(authorized_by)) between 1 and 200),
  opened_at timestamptz not null default clock_timestamp(),
  closed_at timestamptz,
  close_reason text,
  check ((closed_at is null)=(close_reason is null))
);
-- Only closing is allowed after insert (technical update, P-E2E-03a).
create function foundation.pilot_guard() returns trigger
language plpgsql security invoker set search_path='' as $body$
begin
  if tg_op='DELETE' or new.pilot<>old.pilot or new.domains<>old.domains
     or new.authorized_by<>old.authorized_by or new.opened_at<>old.opened_at
     or old.closed_at is not null then
    raise exception 'A pilot can only be closed, once' using errcode='55000';
  end if;
  return new;
end;
$body$;
create trigger pilot_close_only before update or delete on foundation.pilot
  for each row execute function foundation.pilot_guard();
insert into foundation.pilot(pilot,domains,authorized_by) values
('W6',array['work','identity'],'Owner in chat, 2026-11-21 21:44 CST: «Autorizado» (W6a: whole Work domain, text + hash, third parties as given).');

create function foundation.event_admitted(p_payload jsonb) returns boolean
language sql stable security invoker set search_path='' as $body$
select coalesce(p_payload @> '{"synthetic":true}'::jsonb
  or (jsonb_typeof(p_payload->'pilot')='string' and not p_payload ? 'synthetic'
      and exists(select 1 from foundation.pilot p
                  where p.pilot=p_payload->>'pilot' and p.closed_at is null)),false);
$body$;

create function foundation.check_capture_payload() returns trigger
language plpgsql security invoker set search_path='' as $body$
begin
  if new.raw_payload ? 'pilot'
     and (new.raw_payload ? 'synthetic' or not foundation.event_admitted(new.raw_payload)) then
    raise exception 'raw_payload.pilot must name an open pilot and cannot be mixed with synthetic'
      using errcode='22023';
  end if;
  return new;
end;
$body$;
create trigger event_check_payload before insert on foundation.event
  for each row execute function foundation.check_capture_payload();

-- A pilot event is interpreted only within the pilot's domains.
create function foundation.check_pilot_domain() returns trigger
language plpgsql security invoker set search_path='' as $body$
declare v_pilot text; v_domains text[];
begin
  select e.raw_payload->>'pilot' into v_pilot from foundation.event e where e.id=new.event_id;
  if v_pilot is not null then
    select p.domains into v_domains from foundation.pilot p where p.pilot=v_pilot and p.closed_at is null;
    if v_domains is null or not (coalesce(new.interpretation->>'domain','')=any(v_domains)) then
      raise exception 'Pilot % admits only domains %',v_pilot,coalesce(array_to_string(v_domains,', '),'(closed)')
        using errcode='22023';
    end if;
  end if;
  return new;
end;
$body$;
create trigger interpretation_pilot_domain before insert on foundation.interpretation
  for each row execute function foundation.check_pilot_domain();

-- The rewrite.
do $rw$
declare r record; v_def text; v_new text; v_n integer:=0;
begin
  for r in select p.oid,n.nspname||'.'||p.proname as fn
             from pg_proc p join pg_namespace n on n.oid=p.pronamespace
            where n.nspname in ('foundation','identity','work')
              and (p.prosrc like '%raw_payload @> ''{"synthetic":true}''::jsonb%'
                   or p.prosrc like '%raw_payload->>''synthetic''=''true''%')
              and p.proname<>'event_admitted'
            order by 2
  loop
    v_def:=pg_get_functiondef(r.oid);
    v_new:=regexp_replace(v_def,'(\m[a-z_]+\.)?raw_payload @> ''\{"synthetic":true\}''::jsonb',
                          'foundation.event_admitted(\1raw_payload)','g');
    v_new:=regexp_replace(v_new,'(\m[a-z_]+\.)?raw_payload->>''synthetic''=''true''',
                          'foundation.event_admitted(\1raw_payload)','g');
    if v_new=v_def then
      raise exception 'W6a rewrite: nothing replaced in %',r.fn;
    end if;
    execute v_new;
    v_n:=v_n+1;
  end loop;
  if v_n<>16 then
    raise exception 'W6a rewrite: expected 16 functions, rewrote %',v_n;
  end if;
  if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
             where n.nspname in ('foundation','identity','work') and p.proname<>'event_admitted'
               and (p.prosrc like '%"synthetic":true}''::jsonb%' or p.prosrc like '%->>''synthetic''%')) then
    raise exception 'W6a rewrite: a synthetic-only predicate remains';
  end if;
end;
$rw$;

-- Claims: origin from the source event.
alter table work.claim drop constraint claim_synthetic_check,
  drop constraint claim_assertion_basis_check;
alter table work.claim
  add constraint claim_assertion_basis_check check (assertion_basis in
    ('agent_interpretation_of_synthetic_source','agent_interpretation_of_pilot_source')),
  add constraint claim_origin_consistent check
    (synthetic=(assertion_basis='agent_interpretation_of_synthetic_source'));
create function work.claim_mark_origin() returns trigger
language plpgsql security invoker set search_path='' as $body$
begin
  select coalesce(e.raw_payload->'synthetic'='true'::jsonb,false) into new.synthetic
    from foundation.event e where e.id=new.source_event_id;
  new.synthetic:=coalesce(new.synthetic,false);
  new.assertion_basis:=case when new.synthetic then 'agent_interpretation_of_synthetic_source'
                            else 'agent_interpretation_of_pilot_source' end;
  return new;
end;
$body$;
create trigger claim_origin before insert on work.claim
  for each row execute function work.claim_mark_origin();

-- Entities: no longer asserted on the row.
alter table identity.entity drop constraint entity_synthetic_check;
alter table identity.entity alter column synthetic drop not null, alter column synthetic drop default;
comment on column identity.entity.synthetic is
  'true on rows created before W6a (all synthetic); NULL since: origin is in the events that back the entity.';

-- What agents read at R1 and R2.
update foundation.capability
   set contract=jsonb_set(contract,'{data_policy}',to_jsonb(
     'Pilot W6 open for Work: a real capture carries raw_payload {"pilot":"W6"} (a screenshot: extracted text in raw_text, image_sha256 in raw_payload; no image). Tests carry {"synthetic":true}. Never both.'::text))
 where area='foundation.events';

create or replace function foundation.index() returns jsonb
language sql stable security invoker set search_path=''
as $body$
select jsonb_build_object(
  'system','Ariel OS Beta 4','protocol','ariel-os','protocol_version',4,'level','R1',
  'owner_language','es',
  'data_policy',coalesce((select 'Real data: pilot '||string_agg(p.pilot||' ('||array_to_string(p.domains,', ')||')',', ')
                                 ||' open. Real capture raw_payload {"pilot":"<pilot>"}; tests {"synthetic":true}.'
                            from foundation.pilot p where p.closed_at is null),
                         'SYNTHETIC ONLY: raw_payload {"synthetic":true}.'),
  'how','Stop once you can answer. Open one domain: foundation.index(domain) for counts and pointers. R3 foundation.browse(area,filters). R2 foundation.contract(area) only to write. R4 only for exact source. Entity: foundation.about(id). Answers say what was not consulted.',
  'domains',(select coalesce(jsonb_agg(jsonb_build_object('domain',d.domain,'for',d.purpose,
       'areas',case when d.sensitivity='SENSITIVE' then to_jsonb('on request'::text)
                    else (select coalesce(jsonb_agg(c.area order by c.sort_order,c.area),'[]'::jsonb)
                            from foundation.capability c where c.domain=d.domain) end)
       order by d.sort_order,d.domain),'[]'::jsonb)
     from foundation.domain d));
$body$;

revoke all on foundation.pilot from public,anon,authenticated,service_role;
revoke all on function foundation.pilot_guard(), foundation.event_admitted(jsonb), foundation.check_pilot_domain(),
  foundation.check_capture_payload(), work.claim_mark_origin(), foundation.index()
  from public,anon,authenticated,service_role;
