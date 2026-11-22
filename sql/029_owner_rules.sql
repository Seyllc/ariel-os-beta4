-- Canonical clean-build migration 029 / Ariel OS Beta 4.
-- Gate P4 (owner 2026-11-22): how to work with the owner, written once in
-- the database and read by every agent, whatever its platform.
--   * foundation.owner_rule: the owner's standing rules for agents, by scope:
--     'global' (travels with the R1 entry index) or a domain (travels with
--     foundation.index(domain), so a mode only loads when its domain does).
--     Versioned and append-only: the latest version of a key wins; an empty
--     body retires it.
--   * Only the owner writes them: every change needs an owner_confirmation
--     event (his words as the source). Agents read, never edit.
--   * Budget: global rules stay within 1,300 characters in total, so the entry
--     never saturates; each rule is at most 240 characters.
--   * Each domain says when to open it (foundation.domain.open_when), so an
--     agent can tell from the conversation which rules apply (a screenshot of
--     a work chat opens Work).
--   * R0 points to the rules: read the index first and follow its rules.
-- The rule texts are owner data, set at run time, never in Git.
-- Rules are guidance; what must never break is enforced as a database lock.

create table foundation.owner_rule (
  id uuid primary key default gen_random_uuid(),
  scope text not null check (scope='global' or scope ~ '^[a-z]+$'),
  rule_key text not null check (rule_key ~ '^[a-z][a-z0-9_]{1,39}$'),
  version integer not null check (version>=1),
  body text check (body is null or length(btrim(body)) between 1 and 240),
  source text not null check (length(btrim(source)) between 1 and 300),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp(),
  unique (scope,rule_key,version)
);
create trigger owner_rule_immutable before update or delete on foundation.owner_rule
  for each row execute function foundation.deny_canonical_mutation();
create trigger owner_rule_no_truncate before truncate on foundation.owner_rule
  for each statement execute function foundation.deny_canonical_mutation();

create view foundation.owner_rule_current as
select distinct on (scope,rule_key) scope,rule_key,version,body,source,source_event_id,recorded_at
  from foundation.owner_rule
 order by scope,rule_key,version desc;

create function foundation.set_owner_rule(p_scope text, p_rule_key text, p_body text, p_source text, p_source_event_id uuid)
returns integer
language plpgsql security invoker set search_path='' as $body$
declare v_ver integer; v_cur text; v_total integer;
begin
  if not exists(select 1 from foundation.event e where e.id=p_source_event_id
                 and e.source_kind='owner_confirmation' and foundation.event_admitted(e.raw_payload)
                 and nullif(btrim(e.raw_text),'') is not null) then
    raise exception 'Only the owner sets a rule: owner_confirmation event with his words' using errcode='22023';
  end if;
  if p_scope<>'global' and not exists(select 1 from foundation.domain where domain=p_scope) then
    raise exception 'Unknown scope %; use global or a domain',p_scope using errcode='22023';
  end if;
  select coalesce(max(version),0) into v_ver from foundation.owner_rule where scope=p_scope and rule_key=p_rule_key;
  select body into v_cur from foundation.owner_rule_current where scope=p_scope and rule_key=p_rule_key;
  if v_ver>0 and v_cur is not distinct from p_body then return v_ver; end if;
  if v_ver=0 and p_body is null then
    raise exception 'Nothing to retire: rule %/% does not exist',p_scope,p_rule_key using errcode='22023';
  end if;
  insert into foundation.owner_rule(scope,rule_key,version,body,source,source_event_id)
  values (p_scope,p_rule_key,v_ver+1,p_body,p_source,p_source_event_id);
  if p_scope='global' then
    select coalesce(sum(length(body)),0) into v_total from foundation.owner_rule_current where scope='global' and body is not null;
    if v_total>1300 then
      raise exception 'Global rules would take % characters (max 1300); shorten or move one to a domain',v_total
        using errcode='22023';
    end if;
  end if;
  return v_ver+1;
end;
$body$;

-- When to open each domain.
alter table foundation.domain add column open_when text
  check (open_when is null or length(btrim(open_when)) between 1 and 160);
update foundation.domain set open_when='The owner''s pending questions; a new capture (message, screenshot, dictation).' where domain='foundation';
update foundation.domain set open_when='A person, company, property, unit or piece of equipment is named.' where domain='identity';
update foundation.domain set open_when='A ticket, job, visit, schedule, hours, or a screenshot of a chat with tenants, managers or clients.' where domain='work';
update foundation.domain set open_when='An invoice, a document, a form, a certification or any paperwork or deadline.' where domain='office';

-- R1, entry: now with the owner's global rules and when to open each domain.
create or replace function foundation.index() returns jsonb
language sql stable security invoker set search_path=''
as $body$
select jsonb_strip_nulls(jsonb_build_object(
  'system','Ariel OS Beta 4','protocol','ariel-os','protocol_version',5,'level','R1',
  'owner_language','es',
  'owner_rules',(select jsonb_agg(r.body order by r.rule_key) from foundation.owner_rule_current r
                  where r.scope='global' and r.body is not null),
  'data_policy',coalesce((select 'Real data: pilot '||string_agg(p.pilot||' ('||array_to_string(p.domains,', ')||')',', ')
                                 ||' open. Real capture raw_payload {"pilot":"<pilot>"}; tests {"synthetic":true}.'
                            from foundation.pilot p where p.closed_at is null),
                         'SYNTHETIC ONLY: raw_payload {"synthetic":true}.'),
  'how','Follow owner_rules. Stop once you can answer. Open the domain the conversation touches (open_when): foundation.index(domain) for counts, pointers and that domain''s rules. R3 foundation.browse(area,filters). R2 foundation.contract(area) only to write. R4 only for exact source. Entity: foundation.about(id).',
  'domains',(select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('domain',d.domain,'for',d.purpose,
       'open_when',case when d.sensitivity='SENSITIVE' then null else d.open_when end,
       'areas',case when d.sensitivity='SENSITIVE' then to_jsonb('on request'::text)
                    else (select coalesce(jsonb_agg(c.area order by c.sort_order,c.area),'[]'::jsonb)
                            from foundation.capability c where c.domain=d.domain) end))
       order by d.sort_order,d.domain),'[]'::jsonb)
     from foundation.domain d)));
$body$;

-- R1, one domain: plus that domain's rules (its "mode").
create or replace function foundation.index(p_domain text) returns jsonb
language plpgsql stable security invoker set search_path=''
as $body$
declare v_d foundation.domain%rowtype; v_areas jsonb:='[]'::jsonb; c foundation.capability%rowtype;
  v_n jsonb; v_s boolean; v_not jsonb:='[]'::jsonb;
begin
  select * into v_d from foundation.domain where domain=p_domain;
  if not found then
    raise exception 'Unknown domain %; see foundation.index()',p_domain using errcode='22023';
  end if;
  for c in select * from foundation.capability where domain=p_domain order by sort_order,area
  loop
    v_n:=null;
    v_s:=foundation.area_sensitive(c.area);
    if v_s then
      v_not:=v_not||to_jsonb(c.area);
    elsif c.counter is not null then
      execute format('select %s()',c.counter::oid::regproc) into v_n;
    end if;
    v_areas:=v_areas||jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
      'area',c.area,'for',c.purpose,
      'n',case when v_s then to_jsonb('on request'::text) else v_n end,
      'v',left(md5(c.contract::text),8),
      'browse',case when not v_s and exists(select 1 from foundation.browse_source s where s.area=c.area)
                    then 'true'::jsonb end,
      'r3',case when not v_s and cardinality(c.list_fns)>0 then
             (select jsonb_agg(f::oid::regproc::text) from unnest(c.list_fns) f) end,
      'r4',case when not v_s and cardinality(c.detail_fns)>0 then
             (select jsonb_agg(f::oid::regproc::text) from unnest(c.detail_fns) f) end)));
  end loop;
  return jsonb_strip_nulls(jsonb_build_object('level','R1','domain',v_d.domain,'for',v_d.purpose,
    'owner_rules',(select jsonb_agg(r.body order by r.rule_key) from foundation.owner_rule_current r
                    where r.scope=p_domain and r.body is not null),
    'areas',v_areas,
    'not_consulted',case when jsonb_array_length(v_not)>0 then v_not end));
end;
$body$;

create or replace function public.ariel_os_probe()
returns jsonb
language sql stable security invoker set search_path=''
as $body$
select jsonb_build_object(
  'system','Ariel OS Beta 4',
  'protocol','ariel-os',
  'protocol_version',5,
  'role','persistent-continuity-backend',
  'index','select foundation.index();',
  'first','Read the index before anything else and follow its owner_rules.'
);
$body$;

revoke all on foundation.owner_rule, foundation.owner_rule_current from public,anon,authenticated,service_role;
revoke all on function foundation.set_owner_rule(text,text,text,text,uuid), foundation.index(), foundation.index(text),
  public.ariel_os_probe() from public,anon,authenticated,service_role;
