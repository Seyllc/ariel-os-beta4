-- Canonical migration 073 / Ariel OS Beta 4 — RV1.1: corrections to 072 after
-- the critical review of PR #137 (ChatGPT, 2026-12-13 01:20 CST). Additive:
-- 072 is deployed and is not edited or re-applied.
--
-- P1 — leaving out the end of validity no longer promotes by accident.
--   set_owner_rule gains p_permanent (default false). Validity is kept when a
--   temporary rule is edited without a date; it is renewed only with an explicit
--   p_valid_until and made permanent only with p_permanent => true. Editing an
--   EXPIRED rule without either is rejected: the owner decides renew or promote.
--   An identical replay returns the current version.
-- P1 — the budget no longer blocks storage of temporary rules.
--   check_rule_budget keeps the permanent budgets (1300 / CORE 6 and 650) and
--   drops the temporary cap. The cap moves to presentation: R1 shows at most 3
--   active global temporary rules and 600 characters of text, nearest expiry
--   first; when some are left out, R1 says how many and where to read them all,
--   and that they must be read before acting.
-- P2 — indicators have a discoverable route.
--   foundation.owner_rule_list(status, scope) lists rules by availability with
--   their versioned ref and validity; texts of a SENSITIVE domain are returned
--   only when that scope is asked for. expired_rules and the temporary overflow
--   point to it. It is in foundation.connector_extra.
-- P2 — Office: citing a rule for new recipients is a present use, so
--   set_invoice_recipients now requires the rule to be ACTIVE. Recipients already
--   recorded keep their rule version (history is untouched).
-- valid_until is an instant. When the owner names a day, agents send the end of
-- that day in America/Chicago (23:59:59); "N days" is now + N days.

drop function foundation.set_owner_rule(text,text,text,text,uuid,timestamptz);

create function foundation.set_owner_rule(p_scope text, p_rule_key text, p_body text, p_source text,
  p_source_event_id uuid, p_valid_until timestamptz default null, p_permanent boolean default false)
returns integer
language plpgsql security invoker set search_path='' as $body$
declare v_ver integer; v_cur foundation.owner_rule_current%rowtype; v_until timestamptz; v_found boolean;
begin
  perform foundation.require_owner_event(p_source_event_id);
  if p_scope<>'global' and not exists(select 1 from foundation.domain where domain=p_scope) then
    raise exception 'Unknown scope %; use global or a domain',p_scope using errcode='22023';
  end if;
  if p_body is null and (p_valid_until is not null or coalesce(p_permanent,false)) then
    raise exception 'A retirement has no validity; use retire_owner_rule' using errcode='22023';
  end if;
  if p_valid_until is not null and coalesce(p_permanent,false) then
    raise exception 'Either an end of validity or permanent, not both' using errcode='22023';
  end if;
  if p_valid_until is not null and (p_valid_until<=clock_timestamp()
       or p_valid_until>clock_timestamp()+interval '30 days') then
    raise exception 'A temporary rule ends after now and within 30 days; renew it with a new version'
      using errcode='22023';
  end if;
  select coalesce(max(version),0) into v_ver from foundation.owner_rule where scope=p_scope and rule_key=p_rule_key;
  select * into v_cur from foundation.owner_rule_current where scope=p_scope and rule_key=p_rule_key;
  v_found:=found;
  if v_ver=0 and p_body is null then
    raise exception 'Nothing to retire: rule %/% does not exist',p_scope,p_rule_key using errcode='22023';
  end if;
  -- Validity of the new version: explicit date, explicit promotion, or kept.
  if p_body is null or coalesce(p_permanent,false) then
    v_until:=null;
  elsif p_valid_until is not null then
    v_until:=p_valid_until;
  elsif v_found and v_cur.valid_until is not null and v_cur.status='ACTIVE' then
    v_until:=v_cur.valid_until;
  elsif v_found and v_cur.valid_until is not null then
    raise exception 'Rule %/% expired; renew it with p_valid_until or make it permanent with p_permanent',
      p_scope,p_rule_key using errcode='22023';
  else
    v_until:=null;
  end if;
  if v_ver>0 and v_cur.body is not distinct from p_body
     and v_cur.valid_until is not distinct from v_until then return v_ver; end if;
  insert into foundation.owner_rule(scope,rule_key,version,body,source,source_event_id,tier,why,valid_until)
  values (p_scope,p_rule_key,v_ver+1,p_body,p_source,p_source_event_id,
          case when p_scope='global' and v_until is null then
            (select r.tier from foundation.owner_rule r where r.scope=p_scope and r.rule_key=p_rule_key
              order by r.version desc limit 1) end,
          v_cur.why, v_until);
  perform foundation.check_rule_budget();
  return v_ver+1;
end;
$body$;

-- Storage budget: permanent rules only. Presentation of temporary rules is
-- limited in foundation.index().
create or replace function foundation.check_rule_budget() returns void
language plpgsql stable security invoker set search_path='' as $body$
declare v_total integer; v_core integer; v_core_len integer;
begin
  select coalesce(sum(length(body)),0),
         count(*) filter (where tier='CORE'),
         coalesce(sum(length(body)) filter (where tier='CORE'),0)
    into v_total, v_core, v_core_len
    from foundation.owner_rule_current where scope='global' and status='ACTIVE' and valid_until is null;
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

-- Rules by availability, with versioned ref and validity.
create function foundation.owner_rule_list(p_status text default 'ACTIVE', p_scope text default null)
returns jsonb
language plpgsql stable security invoker set search_path='' as $body$
begin
  if p_status is not null and p_status not in ('ACTIVE','EXPIRED','RETIRED') then
    raise exception 'Owner rules are ACTIVE, EXPIRED or RETIRED' using errcode='22023';
  end if;
  if p_scope is not null and p_scope<>'global' and not exists(select 1 from foundation.domain where domain=p_scope) then
    raise exception 'Unknown scope %; use global or a domain',p_scope using errcode='22023';
  end if;
  return jsonb_build_object('level','R3','status',p_status,'scope',p_scope,
    'rules',coalesce((select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
        'ref',r.ref,'scope',r.scope,'rule_key',r.rule_key,'status',r.status,'authority',r.authority,
        'tier',r.tier,'valid_from',r.valid_from,'valid_until',r.valid_until,
        'until_local',to_char(r.valid_until at time zone 'America/Chicago','YYYY-MM-DD HH24:MI'),
        'rule',case when r.scope='global' or p_scope is not null
                      or coalesce((select d.sensitivity from foundation.domain d where d.domain=r.scope),'NORMAL')<>'SENSITIVE'
                    then r.body end,
        'retired_reason',r.retired_reason))
      order by r.valid_until nulls last, r.scope, r.rule_key)
      from foundation.owner_rule_current r
     where (p_status is null or r.status=p_status) and (p_scope is null or r.scope=p_scope)),'[]'::jsonb));
end;
$body$;

insert into foundation.connector_extra(fn, note) values
 ('foundation.owner_rule_list','RV1.1: owner rules by status and scope, with ref and validity')
on conflict (fn) do nothing;

create or replace function foundation.index()
 returns jsonb language sql stable set search_path to ''
as $function$
with tmp as (
  select r.body, r.valid_until, r.rule_key,
         row_number() over w as n, sum(length(r.body)) over w as chars
    from foundation.owner_rule_current r
   where r.scope='global' and r.valid_until is not null and r.status='ACTIVE'
  window w as (order by r.valid_until, r.rule_key rows between unbounded preceding and current row)
), shown as (
  select * from tmp where n<=3 and chars<=600
)
select jsonb_strip_nulls(jsonb_build_object(
  'system','Ariel OS Beta 4','protocol','ariel-os','protocol_version',5,'level','R1',
  'owner_language','es',
  'owner',(select jsonb_build_object('entity_id',o.entity_id,'label',e.label)
             from foundation.owner_identity o join identity.entity e on e.id = o.entity_id
             order by o.recorded_at desc limit 1),
  'owner_rules',(select jsonb_agg(r.body order by r.rule_key) from foundation.owner_rule_current r
                  where r.scope='global' and r.tier='CORE' and r.status='ACTIVE'),
  'temporary_rules',(select jsonb_agg(jsonb_build_object('rule',s.body,
                        'until',to_char(s.valid_until at time zone 'America/Chicago','YYYY-MM-DD HH24:MI'))
                        order by s.valid_until, s.rule_key) from shown s),
  'temporary_more',(select case when count(*)>(select count(*) from shown) then jsonb_build_object(
                      'total',count(*),'shown',(select count(*) from shown),
                      'read',$t$foundation.owner_rule_list('ACTIVE','global')$t$,
                      'must','Read them all before acting') end from tmp),
  'expired_rules',(select case when count(*)>0 then jsonb_build_object('count',count(*),
                     'read',$t$foundation.owner_rule_list('EXPIRED')$t$,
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

-- Office: a rule cited for new recipients must be in force now.
create or replace function office.set_invoice_recipients(p_invoice_id uuid, p_to text[], p_cc text[],
  p_source_event_id uuid, p_rule_scope text default null, p_rule_key text default null)
returns text
language plpgsql security invoker set search_path='' as $body$
declare v_ver integer; v_cur office.invoice_recipient%rowtype; v_to text[]; v_cc text[];
begin
  perform office.require_event(p_source_event_id);
  if not exists(select 1 from office.invoice where id=p_invoice_id) then
    raise exception 'Unknown invoice' using errcode='22023';
  end if;
  v_to:=array(select lower(btrim(x)) from unnest(p_to) x);
  v_cc:=array(select lower(btrim(x)) from unnest(coalesce(p_cc,'{}')) x);
  if cardinality(v_to)=0 or exists(select 1 from unnest(v_to||v_cc) x where x !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$') then
    raise exception 'Recipients must be email addresses (at least one in to)' using errcode='22023';
  end if;
  if p_rule_key is not null then
    select version into v_ver from foundation.owner_rule_current
     where scope=p_rule_scope and rule_key=p_rule_key and status='ACTIVE';
    if v_ver is null then
      raise exception 'No active owner rule %/% (unknown, expired or retired)',p_rule_scope,p_rule_key using errcode='22023';
    end if;
  end if;
  select * into v_cur from office.invoice_recipient_current where invoice_id=p_invoice_id;
  if found and v_cur.to_emails=v_to and v_cur.cc_emails=v_cc and v_cur.rule_key is not distinct from p_rule_key
     and v_cur.rule_version is not distinct from v_ver then
    return 'ALREADY_CURRENT';
  end if;
  insert into office.invoice_recipient(invoice_id,to_emails,cc_emails,rule_scope,rule_key,rule_version,source_event_id)
  values (p_invoice_id,v_to,v_cc,case when p_rule_key is not null then p_rule_scope end,p_rule_key,v_ver,p_source_event_id);
  return 'RECORDED';
end;
$body$;

revoke all on function foundation.check_rule_budget(),
  foundation.set_owner_rule(text,text,text,text,uuid,timestamptz,boolean),
  foundation.owner_rule_list(text,text), foundation.index(),
  office.set_invoice_recipients(uuid,text[],text[],uuid,text,text)
  from public,anon,authenticated,service_role;
