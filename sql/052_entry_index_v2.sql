-- Canonical clean-build migration 052 / Ariel OS Beta 4.
-- Gate X2 (owner 2026-12-01 20:06-20:12 CST, X2_ENTRY_INDEX_V2 / DECISIONS X2-01):
-- the entry index (R1) becomes a router with a budget per section, so it can
-- grow to ~14 domains and the owner's rules can evolve.
--   * R1 lists each domain with its open_when line only (max 80 characters).
--     Areas live in foundation.index(domain). A SENSITIVE domain still says
--     "on request" and shows no open_when.
--   * Global rules have a tier. CORE rules travel in R1 (max 6, max 650
--     characters). STANDARD rules are read with foundation.rules() when the
--     conversation is technical, operational or building; R1 says how many
--     there are and when to read them.
--   * A rule can carry why it exists, and be retired with a reason. Only the
--     owner sets, re-tiers or retires a rule (owner_confirmation event).
--   * A new version keeps the tier and why of the version it replaces.
--   * Shorter header: owner without note, shorter how and data_policy.

alter table foundation.owner_rule
  add column tier text check (tier is null or tier in ('CORE','STANDARD')),
  add column why text check (why is null or length(btrim(why)) between 1 and 200),
  add column retired_reason text check (retired_reason is null or length(btrim(retired_reason)) between 1 and 200),
  add constraint owner_rule_tier_global check (tier is null or scope='global'),
  add constraint owner_rule_retired_reason check (retired_reason is null or body is null);

create or replace view foundation.owner_rule_current as
select distinct on (scope,rule_key) scope,rule_key,version,body,source,source_event_id,recorded_at,
       case when scope='global' then coalesce(tier,'STANDARD') end as tier, why, retired_reason
  from foundation.owner_rule
 order by scope,rule_key,version desc;

alter table foundation.domain add constraint domain_open_when_80
  check (open_when is null or length(btrim(open_when))<=80);

create function foundation.require_owner_event(p_source_event_id uuid) returns void
language plpgsql stable security invoker set search_path='' as $body$
begin
  if not exists(select 1 from foundation.event e where e.id=p_source_event_id
                 and e.source_kind='owner_confirmation' and foundation.event_admitted(e.raw_payload)
                 and nullif(btrim(e.raw_text),'') is not null) then
    raise exception 'Only the owner sets a rule: owner_confirmation event with his words' using errcode='22023';
  end if;
end;
$body$;

create function foundation.check_rule_budget() returns void
language plpgsql stable security invoker set search_path='' as $body$
declare v_total integer; v_core integer; v_core_len integer;
begin
  select coalesce(sum(length(body)),0),
         count(*) filter (where tier='CORE'),
         coalesce(sum(length(body)) filter (where tier='CORE'),0)
    into v_total, v_core, v_core_len
    from foundation.owner_rule_current where scope='global' and body is not null;
  if v_total>1300 then
    raise exception 'Global rules would take % characters (max 1300); shorten, retire or move one to a domain',v_total
      using errcode='22023';
  end if;
  if v_core>6 or v_core_len>650 then
    raise exception 'CORE rules would be % rules and % characters (max 6 and 650); make one STANDARD',v_core,v_core_len
      using errcode='22023';
  end if;
end;
$body$;

-- Same signature and behaviour as 029, plus: a new version keeps tier and why.
create or replace function foundation.set_owner_rule(p_scope text, p_rule_key text, p_body text, p_source text, p_source_event_id uuid)
returns integer
language plpgsql security invoker set search_path='' as $body$
declare v_ver integer; v_cur foundation.owner_rule_current%rowtype;
begin
  perform foundation.require_owner_event(p_source_event_id);
  if p_scope<>'global' and not exists(select 1 from foundation.domain where domain=p_scope) then
    raise exception 'Unknown scope %; use global or a domain',p_scope using errcode='22023';
  end if;
  select coalesce(max(version),0) into v_ver from foundation.owner_rule where scope=p_scope and rule_key=p_rule_key;
  select * into v_cur from foundation.owner_rule_current where scope=p_scope and rule_key=p_rule_key;
  if v_ver>0 and v_cur.body is not distinct from p_body then return v_ver; end if;
  if v_ver=0 and p_body is null then
    raise exception 'Nothing to retire: rule %/% does not exist',p_scope,p_rule_key using errcode='22023';
  end if;
  insert into foundation.owner_rule(scope,rule_key,version,body,source,source_event_id,tier,why)
  values (p_scope,p_rule_key,v_ver+1,p_body,p_source,p_source_event_id,
          case when p_scope='global' then v_cur.tier end, v_cur.why);
  perform foundation.check_rule_budget();
  return v_ver+1;
end;
$body$;

-- Move a global rule between CORE and STANDARD, optionally saying why it exists.
create function foundation.set_rule_tier(p_rule_key text, p_tier text, p_source text, p_source_event_id uuid,
  p_why text default null) returns integer
language plpgsql security invoker set search_path='' as $body$
declare v_cur foundation.owner_rule_current%rowtype;
begin
  perform foundation.require_owner_event(p_source_event_id);
  select * into v_cur from foundation.owner_rule_current where scope='global' and rule_key=p_rule_key;
  if not found or v_cur.body is null then
    raise exception 'No current global rule %',p_rule_key using errcode='22023';
  end if;
  if v_cur.tier=p_tier and v_cur.why is not distinct from coalesce(nullif(btrim(p_why),''),v_cur.why) then
    return v_cur.version;
  end if;
  insert into foundation.owner_rule(scope,rule_key,version,body,source,source_event_id,tier,why)
  values ('global',p_rule_key,v_cur.version+1,v_cur.body,p_source,p_source_event_id,p_tier,
          coalesce(nullif(btrim(p_why),''),v_cur.why));
  perform foundation.check_rule_budget();
  return v_cur.version+1;
end;
$body$;

-- Retire a rule with a reason; its history stays.
create function foundation.retire_owner_rule(p_scope text, p_rule_key text, p_reason text, p_source text,
  p_source_event_id uuid) returns integer
language plpgsql security invoker set search_path='' as $body$
declare v_cur foundation.owner_rule_current%rowtype;
begin
  perform foundation.require_owner_event(p_source_event_id);
  select * into v_cur from foundation.owner_rule_current where scope=p_scope and rule_key=p_rule_key;
  if not found then raise exception 'Nothing to retire: rule %/% does not exist',p_scope,p_rule_key using errcode='22023'; end if;
  if v_cur.body is null then return v_cur.version; end if;
  if nullif(btrim(p_reason),'') is null then raise exception 'Say why the rule is retired' using errcode='22023'; end if;
  insert into foundation.owner_rule(scope,rule_key,version,body,source,source_event_id,tier,why,retired_reason)
  values (p_scope,p_rule_key,v_cur.version+1,null,p_source,p_source_event_id,
          case when p_scope='global' then v_cur.tier end,v_cur.why,btrim(p_reason));
  return v_cur.version+1;
end;
$body$;

-- STANDARD global rules: read when the conversation is technical, operational or building.
create function foundation.rules() returns jsonb
language sql stable security invoker set search_path='' as $body$
select jsonb_build_object('level','R1','tier','STANDARD',
  'when','Technical, operational or building conversation (work, office, finance, projects, knowledge, Ariel OS development). Not for a Therapy- or Personal-only conversation.',
  'owner_rules',coalesce((select jsonb_agg(r.body order by r.rule_key) from foundation.owner_rule_current r
                           where r.scope='global' and r.tier='STANDARD' and r.body is not null),'[]'::jsonb));
$body$;

create or replace function foundation.index()
 returns jsonb language sql stable set search_path to ''
as $function$
select jsonb_strip_nulls(jsonb_build_object(
  'system','Ariel OS Beta 4','protocol','ariel-os','protocol_version',5,'level','R1',
  'owner_language','es',
  'owner',(select jsonb_build_object('entity_id',o.entity_id,'label',e.label)
             from foundation.owner_identity o join identity.entity e on e.id = o.entity_id
             order by o.recorded_at desc limit 1),
  'owner_rules',(select jsonb_agg(r.body order by r.rule_key) from foundation.owner_rule_current r
                  where r.scope='global' and r.tier='CORE' and r.body is not null),
  'more_rules',(select case when count(*)>0 then jsonb_build_object('count',count(*),
                  'read','foundation.rules() for technical or operational work') end
                  from foundation.owner_rule_current r
                 where r.scope='global' and r.tier='STANDARD' and r.body is not null),
  'data_policy',coalesce((select 'Real: pilot '||string_agg(p.pilot||' ('||array_to_string(p.domains,', ')||')',', ')
                                 ||' open; real raw_payload {"pilot":"<pilot>"}, tests {"synthetic":true}.'
                            from foundation.pilot p where p.closed_at is null),
                         'SYNTHETIC ONLY: raw_payload {"synthetic":true}.'),
  'how','Follow owner_rules; stop once answered. Open only the domain touched (open_when): foundation.index(domain). Then R3 browse(area), R2 contract(area) to write, R4 exact source; entity about(id).',
  'domains',(select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('domain',d.domain,
       'open_when',case when d.sensitivity='SENSITIVE' then null else d.open_when end,
       'areas',case when d.sensitivity='SENSITIVE' then to_jsonb('on request'::text) end))
       order by d.sort_order,d.domain),'[]'::jsonb)
     from foundation.domain d)));
$function$;

revoke all on foundation.owner_rule, foundation.owner_rule_current from public,anon,authenticated,service_role;
revoke all on function foundation.require_owner_event(uuid), foundation.check_rule_budget(),
  foundation.set_owner_rule(text,text,text,text,uuid), foundation.set_rule_tier(text,text,text,uuid,text),
  foundation.retire_owner_rule(text,text,text,text,uuid), foundation.rules(), foundation.index()
  from public,anon,authenticated,service_role;
