-- Canonical migration 072 / Ariel OS Beta 4 — RV1: owner rules with validity.
-- Owner 2026-12-13 00:41-00:58 CST (chat with Claude, reviewed with ChatGPT; 🟢 to build).
--
-- First real implementation of the shared self-description contract
-- (DECISIONS RV1-01). Every projection that describes a component uses the
-- same six names: scope, authority, valid_from, valid_until, status, ref.
--   * status, official availability vocabulary: ACTIVE, EXPIRED, SUSPENDED,
--     RETIRED. Owner rules implement ACTIVE, EXPIRED and RETIRED only.
--     SCHEDULED is a documented future extension: valid_from can never be
--     later than the moment of registration in this phase.
--   * Availability never grants execution. authority (OWNER, SYSTEM, NONE)
--     and provenance (source, source_event_id) are separate concepts.
--   * EDL1's internal state machine (learned_rule_*) is untouched.
--
-- What changes for owner rules:
--   1. A rule version may carry valid_until (temporary rule). Empty = permanent.
--      At most 30 days after its registration; renewing is a new version.
--      Expiry needs no process: the view compares with the clock.
--   2. Temporary rules have no tier. Global temporary rules travel in the entry
--      index in their own block, with their own budget (3 rules, 600 chars);
--      the 1300 / CORE budgets count permanent rules only.
--   3. Expired rules stop applying everywhere and are counted in the entry
--      index for the owner to decide: renew, make permanent, or retire.
--   4. Domain temporary rules appear in index(domain) with "(vence AAAA-MM-DD)".
--   5. set_owner_rule takes p_valid_until (optional); the old 5-argument
--      signature is replaced, not overloaded.
-- office.set_invoice_recipients keeps reading "body is not null" (historic
-- reference to a rule version); no other reader changes behaviour.

alter table foundation.owner_rule
  add column valid_until timestamptz,
  add constraint owner_rule_valid_until check (
    valid_until is null
    or (body is not null and valid_until > recorded_at and valid_until <= recorded_at + interval '30 days')),
  add constraint owner_rule_temporary_untiered check (valid_until is null or tier is null);

create or replace view foundation.owner_rule_current as
select c.scope, c.rule_key, c.version, c.body, c.source, c.source_event_id, c.recorded_at,
       case when c.scope='global' and c.valid_until is null then coalesce(c.tier,'STANDARD') end as tier,
       c.why, c.retired_reason, c.valid_until,
       case when e.source_kind='owner_confirmation' then 'OWNER' else 'NONE' end as authority,
       c.recorded_at as valid_from,
       case when c.body is null then 'RETIRED'
            when c.valid_until is not null and c.valid_until <= clock_timestamp() then 'EXPIRED'
            else 'ACTIVE' end as status,
       c.scope||'/'||c.rule_key||'@v'||c.version as ref
  from (select distinct on (scope,rule_key) *
          from foundation.owner_rule
         order by scope,rule_key,version desc) c
  left join foundation.event e on e.id=c.source_event_id;

create or replace function foundation.check_rule_budget() returns void
language plpgsql stable security invoker set search_path='' as $body$
declare v_total integer; v_core integer; v_core_len integer; v_tmp integer; v_tmp_len integer;
begin
  select coalesce(sum(length(body)) filter (where valid_until is null),0),
         count(*) filter (where tier='CORE'),
         coalesce(sum(length(body)) filter (where tier='CORE'),0),
         count(*) filter (where valid_until is not null),
         coalesce(sum(length(body)) filter (where valid_until is not null),0)
    into v_total, v_core, v_core_len, v_tmp, v_tmp_len
    from foundation.owner_rule_current where scope='global' and status='ACTIVE';
  if v_total>1300 then
    raise exception 'Global rules would take % characters (max 1300); shorten, retire or move one to a domain',v_total
      using errcode='22023';
  end if;
  if v_core>6 or v_core_len>650 then
    raise exception 'CORE rules would be % rules and % characters (max 6 and 650); make one STANDARD',v_core,v_core_len
      using errcode='22023';
  end if;
  if v_tmp>3 or v_tmp_len>600 then
    raise exception 'Temporary global rules would be % rules and % characters (max 3 and 600); retire one or wait for one to expire',v_tmp,v_tmp_len
      using errcode='22023';
  end if;
end;
$body$;

drop function foundation.set_owner_rule(text,text,text,text,uuid);

-- Same behaviour as 052, plus an optional end of validity.
create function foundation.set_owner_rule(p_scope text, p_rule_key text, p_body text, p_source text,
  p_source_event_id uuid, p_valid_until timestamptz default null)
returns integer
language plpgsql security invoker set search_path='' as $body$
declare v_ver integer; v_cur foundation.owner_rule_current%rowtype;
begin
  perform foundation.require_owner_event(p_source_event_id);
  if p_scope<>'global' and not exists(select 1 from foundation.domain where domain=p_scope) then
    raise exception 'Unknown scope %; use global or a domain',p_scope using errcode='22023';
  end if;
  if p_valid_until is not null and p_body is null then
    raise exception 'A retirement has no validity; use retire_owner_rule' using errcode='22023';
  end if;
  if p_valid_until is not null and (p_valid_until<=clock_timestamp()
       or p_valid_until>clock_timestamp()+interval '30 days') then
    raise exception 'A temporary rule ends after now and within 30 days; renew it with a new version'
      using errcode='22023';
  end if;
  select coalesce(max(version),0) into v_ver from foundation.owner_rule where scope=p_scope and rule_key=p_rule_key;
  select * into v_cur from foundation.owner_rule_current where scope=p_scope and rule_key=p_rule_key;
  if v_ver>0 and v_cur.body is not distinct from p_body
     and v_cur.valid_until is not distinct from p_valid_until then return v_ver; end if;
  if v_ver=0 and p_body is null then
    raise exception 'Nothing to retire: rule %/% does not exist',p_scope,p_rule_key using errcode='22023';
  end if;
  insert into foundation.owner_rule(scope,rule_key,version,body,source,source_event_id,tier,why,valid_until)
  values (p_scope,p_rule_key,v_ver+1,p_body,p_source,p_source_event_id,
          case when p_scope='global' and p_valid_until is null then v_cur.tier end, v_cur.why, p_valid_until);
  perform foundation.check_rule_budget();
  return v_ver+1;
end;
$body$;

-- Same as 052; a temporary or non-active rule has no tier.
create or replace function foundation.set_rule_tier(p_rule_key text, p_tier text, p_source text, p_source_event_id uuid,
  p_why text default null) returns integer
language plpgsql security invoker set search_path='' as $body$
declare v_cur foundation.owner_rule_current%rowtype;
begin
  perform foundation.require_owner_event(p_source_event_id);
  select * into v_cur from foundation.owner_rule_current where scope='global' and rule_key=p_rule_key;
  if not found or v_cur.status<>'ACTIVE' then
    raise exception 'No current global rule %',p_rule_key using errcode='22023';
  end if;
  if v_cur.valid_until is not null then
    raise exception 'Rule % is temporary; make it permanent before giving it a tier',p_rule_key using errcode='22023';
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

create or replace function foundation.rules() returns jsonb
language sql stable security invoker set search_path='' as $body$
select jsonb_build_object('level','R1','tier','STANDARD',
  'when','Technical, operational or building conversation (work, office, finance, projects, knowledge, Ariel OS development). Not for a Therapy- or Personal-only conversation.',
  'owner_rules',coalesce((select jsonb_agg(r.body order by r.rule_key) from foundation.owner_rule_current r
                           where r.scope='global' and r.tier='STANDARD' and r.status='ACTIVE'),'[]'::jsonb));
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
                  where r.scope='global' and r.tier='CORE' and r.status='ACTIVE'),
  'temporary_rules',(select jsonb_agg(jsonb_build_object('rule',r.body,
                        'until',to_char(r.valid_until at time zone 'America/Chicago','YYYY-MM-DD HH24:MI'))
                        order by r.valid_until, r.rule_key)
                       from foundation.owner_rule_current r
                      where r.scope='global' and r.valid_until is not null and r.status='ACTIVE'),
  'expired_rules',(select case when count(*)>0 then jsonb_build_object('count',count(*),
                     'ask','Owner decides each one: renew, make permanent or retire') end
                     from foundation.owner_rule_current r where r.status='EXPIRED'),
  'more_rules',(select case when count(*)>0 then jsonb_build_object('count',count(*),
                  'read','foundation.rules() for technical or operational work') end
                  from foundation.owner_rule_current r
                 where r.scope='global' and r.tier='STANDARD' and r.status='ACTIVE'),
  'data_policy',coalesce((select 'Real: pilot '||string_agg(p.pilot||' ('||array_to_string(p.domains,', ')||')',', ')
                                 ||' open; real raw_payload {"pilot":"<pilot>"}, tests {"synthetic":true}.'
                            from foundation.pilot p where p.closed_at is null),
                         'SYNTHETIC ONLY: raw_payload {"synthetic":true}.'),
  'how','Follow owner_rules and temporary_rules; stop once answered. Open only the domain touched (open_when): foundation.index(domain). Then R3 browse(area), R2 contract(area) to write, R4 exact source; entity about(id).',
  'domains',(select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('domain',d.domain,
       'open_when',case when d.sensitivity='SENSITIVE' then null else d.open_when end,
       'areas',case when d.sensitivity='SENSITIVE' then to_jsonb('on request'::text) end))
       order by d.sort_order,d.domain),'[]'::jsonb)
     from foundation.domain d)));
$function$;

create or replace function foundation.index(p_domain text)
 returns jsonb language plpgsql stable set search_path to ''
as $function$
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
    'owner_rules',(select jsonb_agg(r.body||case when r.valid_until is not null
                     then ' (vence '||to_char(r.valid_until at time zone 'America/Chicago','YYYY-MM-DD')||')' else '' end
                     order by r.rule_key) from foundation.owner_rule_current r
                    where r.scope=p_domain and r.status='ACTIVE'),
    'areas',v_areas,
    'not_consulted',case when jsonb_array_length(v_not)>0 then v_not end));
end;
$function$;

revoke all on foundation.owner_rule, foundation.owner_rule_current from public,anon,authenticated,service_role;
revoke all on function foundation.check_rule_budget(),
  foundation.set_owner_rule(text,text,text,text,uuid,timestamptz), foundation.set_rule_tier(text,text,text,uuid,text),
  foundation.rules(), foundation.index(), foundation.index(text)
  from public,anon,authenticated,service_role;
