-- 063 / EDL1.3: Work time confirmation grouping, manifest and W12 receipts.
-- The only learned effect is a presentation. Owner responses are distinct W12 evidence.
-- No graduation or verification; no hosted application or production data.
begin;
create table work.time_group (
 id uuid primary key default gen_random_uuid(),
 rule_id uuid not null, version integer not null, authorization_transition_id uuid not null,
 input_event_id uuid not null references foundation.event(id),
 attempt_ref text not null check(length(btrim(attempt_ref)) between 1 and 200),
 manifest_hash text not null check(manifest_hash ~ '^[0-9a-f]{64}$'),
 manifest jsonb not null check(jsonb_typeof(manifest)='array' and jsonb_array_length(manifest) between 2 and 10),
 agent_id uuid not null references foundation.connector_key(agent_id),
 recorded_at timestamptz not null default clock_timestamp(),
 foreign key(rule_id,version,authorization_transition_id) references foundation.learned_rule_transition(rule_id,version,id),
 unique(rule_id,version,attempt_ref)
);
create table work.time_group_member (
 group_id uuid not null references work.time_group(id),
 time_mark_id uuid not null references work.time_mark(id),
 primary key(group_id,time_mark_id), unique(time_mark_id)
);
create table work.time_group_delivery (
 group_id uuid primary key references work.time_group(id),
 application_id uuid not null unique references foundation.learned_application(id),
 agent_id uuid not null references foundation.connector_key(agent_id),
 recorded_at timestamptz not null default clock_timestamp()
);
do $g$
declare t text;
begin
 foreach t in array array['time_group','time_group_member','time_group_delivery'] loop
  execute format('alter table work.%I enable row level security',t);
  execute format('alter table work.%I force row level security',t);
  execute format('revoke all on work.%I from public,anon,authenticated,service_role',t);
  execute format('create trigger edl_immutable before update or delete on work.%I for each row execute function foundation.deny_canonical_mutation()',t);
  execute format('create trigger edl_no_truncate before truncate on work.%I for each statement execute function foundation.deny_canonical_mutation()',t);
 end loop;
end $g$;

-- Snapshot only the context shown, from canonical Work state, never agent supplied.
-- A conflict includes several unresolved candidates for the same visit/kind,
-- any different counted mark for that kind, or contradictory arrival/departure.
create function work.edl_group_item(p_mark_id uuid,p_lane text)
returns jsonb language plpgsql stable set search_path='' as $f$
declare m work.time_mark_status%rowtype; c work.visit_current%rowtype; e foundation.event%rowtype;
begin
 select * into m from work.time_mark_status where id=p_mark_id;
 if not found or m.standing<>'PENDING' or m.origin not in ('INFERRED','MESSAGE_TIME') then return null; end if;
 select * into c from work.visit_current where visit_id=m.visit_id;
 if not found or c.state='CANCELLED' or nullif(btrim(c.site),'') is null or nullif(btrim(c.unit),'') is null then return null; end if;
 select * into e from foundation.event where id=m.source_event_id;
 if not found or not foundation.event_admitted(e.raw_payload) or
    (case when e.raw_payload->'synthetic'='true'::jsonb then 'synthetic' else 'pilot:'||(e.raw_payload->>'pilot') end) is distinct from p_lane then return null; end if;
 if exists(select 1 from work.time_mark_status x where x.visit_id=m.visit_id and x.id<>m.id and x.standing<>'REJECTED'
    and ((x.kind=m.kind and (x.standing='PENDING' or x.at<>m.at))
      or (x.kind<>m.kind and (case when m.kind='ARRIVAL' then x.at-m.at else m.at-x.at end) not between interval '1 microsecond' and interval '24 hours')))
 then return null; end if;
 return jsonb_build_object('time_mark_id',m.id,'visit_id',m.visit_id,'job_title',c.job_title,'site',c.site,'unit',c.unit,
   'visit_state',c.state,'visit_state_at',to_char(c.state_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
   'kind',m.kind,'at_utc',to_char(m.at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
   'local_time',to_char(m.at at time zone 'America/Chicago','YYYY-MM-DD HH24:MI:SS'),
   'timezone','America/Chicago','origin',m.origin,'basis',m.basis,'origin_event_id',m.source_event_id,'state','PENDING');
end $f$;

create function work.reserve_time_group(p_rule_id uuid,p_version integer,p_definition_hash text,p_input_event_id uuid,p_mark_ids uuid[],p_attempt_ref text,p_verified_agent_id uuid)
returns jsonb language plpgsql set search_path='' as $f$
declare c foundation.learned_rule_current%rowtype; g work.time_group%rowtype; x uuid; j jsonb; items jsonb:='[]'; h text;
begin
 if p_mark_ids is null or cardinality(p_mark_ids) not between 2 and 10 or array_position(p_mark_ids,null) is not null
    or (select count(distinct i) from unnest(p_mark_ids) i)<>cardinality(p_mark_ids)
    or nullif(btrim(p_attempt_ref),'') is null or length(p_attempt_ref)>200 then raise exception 'Need 2..10 distinct marks and attempt_ref' using errcode='22023'; end if;
 perform 1 from foundation.learned_rule where id=p_rule_id for update;
 select * into c from foundation.learned_rule_current where rule_id=p_rule_id;
 if not found or c.version is distinct from p_version or c.definition_hash is distinct from p_definition_hash
    or c.lane is distinct from foundation.edl_lane(p_input_event_id,true) then
  raise exception 'Unknown/stale/cross-lane learning rule' using errcode='22023'; end if;
 select * into g from work.time_group where rule_id=p_rule_id and version=p_version and attempt_ref=p_attempt_ref;
 if found then
  if g.input_event_id is distinct from p_input_event_id or (select array_agg(time_mark_id order by time_mark_id) from work.time_group_member where group_id=g.id)
       is distinct from (select array_agg(i order by i) from unnest(p_mark_ids) i) then raise exception 'Attempt reference reused for another group' using errcode='22023'; end if;
  return jsonb_build_object('status','EXISTING','group_id',g.id,'manifest_hash',g.manifest_hash,'may_present',false);
 end if;
 if c.state<>'TEMPORARY' then return jsonb_build_object('status','BLOCKED','reason','Rule not active','may_present',false); end if;
 -- Stable lock order protects concurrent group reservations across rules.
 perform 1 from work.time_mark where id=any(p_mark_ids) order by id for update;
 if exists(select 1 from work.time_group_member where time_mark_id=any(p_mark_ids)) then
  return jsonb_build_object('status','OVERLAP','may_present',false); end if;
 for x in select i from unnest(p_mark_ids) i order by i loop
  j:=work.edl_group_item(x,c.lane);
  if j is null then return jsonb_build_object('status','BLOCKED','reason','Ineligible or ambiguous mark; use normal Work flow','may_present',false); end if;
  items:=items||jsonb_build_array(j);
 end loop;
 h:=encode(sha256(convert_to(jsonb_build_object('rule_id',p_rule_id,'version',p_version,'definition_hash',p_definition_hash,'items',items)::text,'UTF8')),'hex');
 insert into work.time_group(rule_id,version,authorization_transition_id,input_event_id,attempt_ref,manifest_hash,manifest,agent_id)
 values(p_rule_id,p_version,c.transition_id,p_input_event_id,p_attempt_ref,h,items,p_verified_agent_id) returning * into g;
 insert into work.time_group_member select g.id,i from unnest(p_mark_ids) i;
 return jsonb_build_object('status','RESERVED','group_id',g.id,'manifest_hash',h,'manifest',items,'may_present',true);
end $f$;

-- Called after displaying the exact manifest, by the reserving client.
-- Receipt is a reported presentation, not evidence of human utility.
create function work.present_time_group(p_group_id uuid,p_manifest_hash text,p_verified_agent_id uuid)
returns jsonb language plpgsql set search_path='' as $f$
declare g work.time_group%rowtype; c foundation.learned_rule_current%rowtype; a uuid; j jsonb;
begin
 select * into g from work.time_group where id=p_group_id;
 if not found or g.manifest_hash is distinct from p_manifest_hash then raise exception 'Unknown or stale group manifest' using errcode='22023'; end if;
 perform 1 from foundation.learned_rule where id=g.rule_id for update;
 select application_id into a from work.time_group_delivery where group_id=g.id;
 if found then return jsonb_build_object('status','ALREADY_PRESENTED','application_id',a,'may_present',false); end if;
 select * into c from foundation.learned_rule_current where rule_id=g.rule_id;
 if c.state<>'TEMPORARY' or c.version<>g.version or c.transition_id<>g.authorization_transition_id
    or c.lane is distinct from foundation.edl_lane(g.input_event_id,true) or g.agent_id<>p_verified_agent_id then
  raise exception 'Group may not be presented under this agent/authority' using errcode='22023'; end if;
 perform 1 from work.time_mark where id in (select time_mark_id from work.time_group_member where group_id=g.id) order by id for update;
 for j in select value from jsonb_array_elements(g.manifest) loop
  if work.edl_group_item((j->>'time_mark_id')::uuid,c.lane) is distinct from j then
   return jsonb_build_object('status','STALE','may_present',false,'reason','Use normal Work flow; no application recorded'); end if;
 end loop;
 insert into foundation.learned_application(rule_id,version,input_event_id,independent_case_key,target_key,action_code,input_digest,
  authorization_transition_id,attempt_ref,adapter_receipt_ref,agent_id,outcome)
 values(g.rule_id,g.version,g.input_event_id,'group:'||g.id,'group:'||g.id,'WORK_TIME_CONFIRMATION_GROUP',g.manifest_hash,
   g.authorization_transition_id,'group:'||g.id,'group:'||g.id,p_verified_agent_id,'APPLIED') returning id into a;
 insert into work.time_group_delivery(group_id,application_id,agent_id) values(g.id,a,p_verified_agent_id);
 return jsonb_build_object('status','APPLIED','application_id',a,'group_id',g.id,'owner_utility_verified',false);
end $f$;

-- Explicit retrieval for human-requested recovery; never authorizes a new display.
create function work.inspect_time_group(p_group_id uuid,p_synthetic boolean default false)
returns jsonb language plpgsql stable set search_path='' as $f$
declare g work.time_group%rowtype; l text; a uuid;
begin
 select * into g from work.time_group where id=p_group_id;
 if not found then raise exception 'Unknown group' using errcode='22023'; end if;
 select lane into l from foundation.learned_rule where id=g.rule_id;
 if (l='synthetic') is distinct from p_synthetic or (l<>'synthetic' and not exists(select 1 from foundation.pilot p where 'pilot:'||p.pilot=l and p.closed_at is null and 'work'=any(p.domains))) then
  raise exception 'Incorrect group lane' using errcode='22023'; end if;
 select application_id into a from work.time_group_delivery where group_id=g.id;
 return jsonb_build_object('group_id',g.id,'manifest_hash',g.manifest_hash,'manifest',g.manifest,'application_id',a,
  'status',case when a is null then 'RESERVED_DELIVERY_UNCERTAIN' else 'PRESENTED' end,'may_present',false);
end $f$;

-- A distinct literal owner response identifies only the shown items answered.
-- The original event survives errors. Each W12 event is derived idempotently;
-- partial results are explicit and replay does not re-decide a mark.
create function work.decide_time_group(p_owner_response_event_id uuid,p_verified_agent_id uuid)
returns jsonb language plpgsql set search_path='' as $f$
declare e foundation.event%rowtype; g work.time_group%rowtype; d work.time_group_delivery%rowtype;
  payload jsonb; k text; ans text; x uuid; item jsonb; ev uuid; l text; result jsonb:='[]'; code text; err text; failed boolean:=false;
begin
 perform foundation.require_owner_event(p_owner_response_event_id);
 select * into e from foundation.event where id=p_owner_response_event_id;
 payload:=e.raw_payload->'time_group_decision';
 if jsonb_typeof(payload) is distinct from 'object' or (e.raw_payload-'synthetic'-'pilot'-'time_group_decision')<>'{}'::jsonb
    or jsonb_typeof(payload->'items') is distinct from 'object' or (payload-'group_id'-'manifest_hash'-'items')<>'{}'::jsonb
    or (select count(*) from jsonb_object_keys(payload->'items')) not between 1 and 10 then
   raise exception 'Need standalone literal group response with exact manifest and explicit per-item answers' using errcode='22023'; end if;
 select * into g from work.time_group where id=(payload->>'group_id')::uuid;
 if not found or g.manifest_hash is distinct from payload->>'manifest_hash' then raise exception 'Unknown or stale group manifest' using errcode='22023'; end if;
 perform 1 from foundation.learned_rule where id=g.rule_id for update;
 select * into d from work.time_group_delivery where group_id=g.id;
 select lane into l from foundation.learned_rule where id=g.rule_id;
 if d.group_id is null or e.recorded_at<d.recorded_at or l is distinct from foundation.edl_lane(e.id,false) then
   raise exception 'Response must be later than presentation and in the same lane' using errcode='22023'; end if;
 -- Validate all input before any writes; never apply an unexpected item.
 for k,ans in select key,value from jsonb_each_text(payload->'items') loop
  if ans is null or ans not in ('YES','NO','UNSURE') or not exists(select 1 from work.time_group_member where group_id=g.id and time_mark_id=k::uuid) then
   raise exception 'Invalid answer or item outside manifest' using errcode='22023'; end if;
 end loop;
 perform 1 from work.time_mark where id in (select time_mark_id from work.time_group_member where group_id=g.id) order by id for update;
 for item in select value from jsonb_array_elements(g.manifest) loop
  x:=(item->>'time_mark_id')::uuid; ans:=payload->'items'->>x::text;
  code:='PENDING'; err:=null; ev:=null;
  if ans in ('YES','NO') then
   begin
    -- A replay of our previous decision remains legitimate even though it no longer is PENDING.
    select td.owner_confirmation_event_id into ev from work.time_mark_decision td join foundation.event de on de.id=td.owner_confirmation_event_id
     where td.time_mark_id=x and de.raw_payload->>'group_response_event_id'=e.id::text
       and de.raw_payload->>'group_manifest_hash'=g.manifest_hash;
    if found then
     code:=work.decide_time_mark(x,ev);
    else
     if work.edl_group_item(x,l) is distinct from item then raise exception 'Mark no longer matches the shown item' using errcode='22023'; end if;
     select event_id into ev from foundation.capture_event_internal('owner_confirmation','edl-group:'||e.id||':'||x,
       e.raw_text,jsonb_strip_nulls(jsonb_build_object('synthetic',e.raw_payload->'synthetic','pilot',e.raw_payload->'pilot',
       'group_response_event_id',e.id,'group_manifest_hash',g.manifest_hash,
       'owner_confirmation',jsonb_build_object('time_mark_id',x,'answer',ans))),e.occurred_at,p_verified_agent_id);
     code:=work.decide_time_mark(x,ev);
    end if;
   exception when others then
    failed:=true; code:='ERROR'; get stacked diagnostics err=message_text;
   end;
  end if;
  result:=result||jsonb_build_array(jsonb_build_object('time_mark_id',x,'answer',ans,'status',code,'confirmation_event_id',ev,'error',err));
 end loop;
 if not failed then perform foundation.close_as_context(e.id,'Group reply processed; only explicitly answered items decided','EDL1'); end if;
 return jsonb_build_object('status',case when failed then 'PARTIAL_ERROR' else 'PROCESSED' end,'group_id',g.id,'items',result,'owner_utility_verified',false);
end $f$;

create or replace function foundation.find_learning(p_domain text,p_synthetic boolean default false)
returns jsonb language sql stable set search_path='' as $f$
 select coalesce(jsonb_agg(jsonb_build_object('rule_id',c.rule_id,'version',c.version,'definition_hash',c.definition_hash,
  'state',c.state,'description',c.description,'presentation_ref',c.presentation_ref,'expires_at',c.effective_expires_at,'execution_enabled',false,'work_group_enabled',c.state='TEMPORARY')), '[]'::jsonb)
 from foundation.learned_rule_current c
 where c.domain=p_domain and ((p_synthetic and c.lane='synthetic') or (not p_synthetic and c.lane like 'pilot:%'
  and exists(select 1 from foundation.pilot p where 'pilot:'||p.pilot=c.lane and p.closed_at is null and 'work'=any(p.domains))))
$f$;
create or replace function foundation.inspect_learning(p_rule_id uuid,p_synthetic boolean default false)
returns jsonb language plpgsql stable set search_path='' as $f$
declare c foundation.learned_rule_current%rowtype;
begin
 select * into c from foundation.learned_rule_current x where x.rule_id=p_rule_id
  and ((p_synthetic and x.lane='synthetic') or (not p_synthetic and x.lane like 'pilot:%'
   and exists(select 1 from foundation.pilot p where 'pilot:'||p.pilot=x.lane and p.closed_at is null and 'work'=any(p.domains))));
 if not found then raise exception 'Unknown learning rule in selected lane' using errcode='22023'; end if;
 return jsonb_build_object('rule',to_jsonb(c),'execution_enabled',false,'work_group_enabled',c.state='TEMPORARY',
  'transitions',(select coalesce(jsonb_agg(to_jsonb(t) order by t.seq),'[]'::jsonb) from foundation.learned_rule_transition t where t.rule_id=p_rule_id),
  'evidence',(select coalesce(jsonb_agg(jsonb_build_object('origin_event_id',e.origin_event_id,'role',e.evidence_role,'kind',e.evidence_kind,'agent_id',e.agent_id)),'[]'::jsonb) from foundation.learned_evidence e where e.rule_id=p_rule_id),
  'applications',(select coalesce(jsonb_agg(jsonb_build_object('application_id',a.id,'receipt_ref',a.adapter_receipt_ref,'outcome',a.outcome,'recorded_at',a.created_at) order by a.created_at),'[]'::jsonb) from foundation.learned_application a where a.rule_id=p_rule_id),
  'verified_cases',0);
end $f$;


update foundation.capability set contract=contract||jsonb_build_object(
 'scope','Work grouping only. EDL1.3 presents eligible questions; work_group_enabled indicates active temporary rule; execution_enabled=false means no generic executor. No graduation or semantic verification. Read Work hours contract first.',
 'decide','Capture standalone owner_confirmation with literal response and raw_payload.learning_decision {rule_id,version,definition_hash,presentation_ref,answer: YES|NO|UNSURE}; call foundation.decide_learning(owner_confirmation_event_id). TEMPORARY allows only the typed Work group operation, not other execution.',
 'authority','Agent identity injected by connector. Discovery responses do not authorize execution directly; use Work group contract. Do not confirm hours from learning approval.')
 where area='foundation.learning';
insert into foundation.capability(area,domain,sort_order,purpose,contract) values
 ('work.learning_group','work',90,'Present a group of Work time questions under an active learned rule.',
 jsonb_build_object('reserve','work.reserve_time_group(rule_id, version, definition_hash, input_event_id, mark_ids, attempt_ref): only RESERVED/may_present permits showing each exact item. No decisions; fallback to normal Work flow if blocked, overlap or uncertain delivery.',
 'present','work.present_time_group(group_id, manifest_hash): after actual display by reserving agent. APPLIED means reported presentation only; not confirmed hours or verified utility.',
 'inspect','work.inspect_time_group(group_id, synthetic): explicit recovery; synthetic defaults false; do not show again automatically.',
 'reply','Capture literal standalone owner_confirmation raw_payload.time_group_decision {group_id,manifest_hash,items: object with displayed UUID keys and YES/NO/UNSURE values}; call work.decide_time_group(owner_response_event_id). No inference; omit unanswered marks. Check per-item status, retry original source only; no utility credit.',
 'limits','No ETA is counted without W12 owner evidence. No invoices or other authority. Reserved marks are never regrouped automatically; use existing Work flow for unresolved marks. No semantic evaluation yet.'));
create or replace function foundation.connector_invoke(p_fn text, p_args jsonb, p_agent uuid)
returns jsonb
language plpgsql set search_path='' as $f$
declare
  v_schema text; v_name text; v_oid oid; v_args jsonb; v_k text; v_v jsonb; v_map jsonb;
  v_sql text; v_parts text[] := '{}'; v_res jsonb; v_names text[]; v_types oid[]; v_nreq int;
  v_ret oid; v_retset boolean; v_i int; v_t text; v_expr text; v_arg text; v_ok boolean; r record;
begin
  if p_fn is null or p_fn !~ '^[a-z]+\.[a-z][a-z_0-9]*$' then
    raise exception 'fn must be schema.function' using errcode='22023';
  end if;
  if not exists(select 1 from foundation.connector_callable() c where c.fn=p_fn) then
    raise exception 'Function % is not named by any contract', p_fn using errcode='42501',
      hint='Read foundation.contract(area) for the functions you may call.';
  end if;
  if p_args is not null and jsonb_typeof(p_args)<>'object' then
    raise exception 'args must be an object of named arguments' using errcode='22023';
  end if;
  v_schema := split_part(p_fn,'.',1); v_name := split_part(p_fn,'.',2);
  v_args := coalesce(p_args,'{}'::jsonb);

  -- Pick the overload where every key resolves to a distinct input parameter
  -- and every required parameter is given (the capture agent id is filled in).
  for r in
    select p.oid, p.proargnames, array(select unnest(p.proargtypes::oid[])) as types,  -- oidvector is 0-based
           p.pronargs, p.pronargdefaults, p.prorettype, p.proretset, p.proargmodes
      from pg_proc p join pg_namespace n on n.oid=p.pronamespace
     where n.nspname=v_schema and p.proname=v_name and p.prokind='f'
  loop
    v_names := r.proargnames[1:r.pronargs];
    if r.proargmodes is not null then
      select array_agg(nm order by ord) into v_names
        from unnest(r.proargnames, r.proargmodes) with ordinality u(nm, md, ord)
       where md in ('i','b','v');
    end if;
    v_names := coalesce(v_names, '{}');
    v_map := '{}'::jsonb; v_ok := true;
    for v_k, v_v in select * from jsonb_each(v_args) loop
      v_arg := foundation.connector_arg(v_k, v_names);
      if v_arg is null or v_map ? v_arg then v_ok := false; exit; end if;
      v_map := v_map || jsonb_build_object(v_arg, v_v);
    end loop;
    continue when not v_ok;
    v_nreq := r.pronargs - r.pronargdefaults;
    if exists(select 1 from generate_subscripts(v_names,1) i
               where i <= v_nreq and not (v_map ? v_names[i])
                 and not (v_names[i]='p_verified_agent_id' and p_fn in ('foundation.capture_event_internal','foundation.observe_learning','foundation.reserve_learning','foundation.present_learning','foundation.decide_learning','work.reserve_time_group','work.present_time_group','work.decide_time_group'))) then
      continue;
    end if;
    v_oid := r.oid; v_types := r.types; v_ret := r.prorettype; v_retset := r.proretset;
    exit;
  end loop;
  if v_oid is null then
    raise exception 'No form of % takes these arguments: %', p_fn,
      (select string_agg(k, ', ') from jsonb_object_keys(v_args) k)
      using errcode='42883',
      hint='Arguments: '||coalesce((select string_agg(pg_get_function_arguments(p.oid), ' | ')
               from pg_proc p join pg_namespace n on n.oid=p.pronamespace
              where n.nspname=v_schema and p.proname=v_name),'none');
  end if;

  for v_i in 1..coalesce(array_length(v_names,1),0) loop
    v_k := v_names[v_i];
    v_t := format_type(v_types[v_i], null);
    if v_k = 'p_verified_agent_id' and p_fn in ('foundation.capture_event_internal','foundation.observe_learning','foundation.reserve_learning','foundation.present_learning','foundation.decide_learning','work.reserve_time_group','work.present_time_group','work.decide_time_group') then
      v_parts := v_parts || format('%I => %L::uuid', v_k, p_agent);
      continue;
    end if;
    continue when not (v_map ? v_k);
    v_v := v_map->v_k;
    if v_t in ('jsonb','json') then
      v_expr := format('(%L::jsonb)::%s', v_v::text, v_t);
    elsif v_t like '%[]' then
      if jsonb_typeof(v_v) = 'null' then v_expr := format('null::%s', v_t);
      elsif jsonb_typeof(v_v) <> 'array' then
        raise exception 'Argument % must be a JSON array', v_k using errcode='22023';
      else
        v_expr := format('(select array_agg(x) from jsonb_array_elements_text(%L::jsonb) x)::%s', v_v::text, v_t);
      end if;
    elsif jsonb_typeof(v_v) = 'null' then
      v_expr := format('null::%s', v_t);
    else
      v_expr := format('%L::%s', v_v #>> '{}', v_t);
    end if;
    v_parts := v_parts || format('%I => %s', v_k, v_expr);
  end loop;

  if v_ret = 'void'::regtype then
    execute format('select %I.%I(%s)', v_schema, v_name, array_to_string(v_parts, ', '));
    return jsonb_build_object('status','ok');
  end if;
  v_sql := format('select coalesce(jsonb_agg(to_jsonb(t)), ''[]''::jsonb) from %I.%I(%s) t',
                  v_schema, v_name, array_to_string(v_parts, ', '));
  execute v_sql into v_res;
  if not v_retset then
    v_res := v_res->0;
    if jsonb_typeof(v_res)='object' and (select count(*) from jsonb_object_keys(v_res))=1 and v_res ? v_name then
      v_res := v_res->v_name;
    end if;
  end if;
  return jsonb_build_object('status','ok','result',v_res);
end $f$;

revoke all on function work.edl_group_item(uuid,text), work.reserve_time_group(uuid,integer,text,uuid,uuid[],text,uuid),
 work.present_time_group(uuid,text,uuid), work.inspect_time_group(uuid,boolean), work.decide_time_group(uuid,uuid)
 from public,anon,authenticated,service_role;
commit;
