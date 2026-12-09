-- Canonical migration 062 / Ariel OS Beta 4 — EDL1.2: durable learning discovery.
-- EDL1.1 #106/#110/#111/#112. No learned action, review, grading or data migration.
-- Only the Work grouping procedure is representable in this first adapter.
-- Never apply to Beta 3. Production deployment requires separate authorization.

begin;

create table foundation.learned_rule (
 id uuid primary key default gen_random_uuid(),
 domain text not null references foundation.domain(domain),
 rule_key text not null check (rule_key='WORK_TIME_CONFIRMATION_GROUP'),
 family text not null check (family='PROCEDURE'),
 lane text not null check (lane='synthetic' or lane like 'pilot:%'),
 created_at timestamptz not null default clock_timestamp(),
 unique(domain,rule_key,lane), check(domain='work')
);
create table foundation.learned_rule_version (
 rule_id uuid not null references foundation.learned_rule(id),
 version integer not null check(version>0),
 description text not null check(length(btrim(description)) between 1 and 500),
 trigger_spec jsonb not null check(jsonb_typeof(trigger_spec)='object'),
 scope_spec jsonb not null check(jsonb_typeof(scope_spec)='object'),
 action_code text not null check(action_code='WORK_TIME_CONFIRMATION_GROUP'),
 action_spec jsonb not null check(jsonb_typeof(action_spec)='object'),
 exception_spec jsonb not null check(jsonb_typeof(exception_spec)='object'),
 verifier_code text not null check(verifier_code='WORK_GROUP_UTILITY'),
 graduation_spec jsonb not null check(jsonb_typeof(graduation_spec)='object'),
 definition_hash text not null check(definition_hash ~ '^[0-9a-f]{64}$'),
 created_by_agent uuid not null references foundation.connector_key(agent_id),
 created_at timestamptz not null default clock_timestamp(),
 primary key(rule_id,version), unique(rule_id,version,definition_hash)
);
create table foundation.learned_rule_transition (
 id uuid primary key default gen_random_uuid(),
 rule_id uuid not null, version integer not null, seq integer not null check(seq>0),
 from_state text,
 to_state text not null check(to_state in ('OBSERVED','PROPOSED','TEMPORARY','PERMANENT','SUSPENDED','REJECTED','RETIRED')),
 reason_code text not null,
 origin_event_id uuid references foundation.event(id),
 agent_id uuid not null references foundation.connector_key(agent_id),
 proposal_hash text not null,
 presentation_ref text,
 request_ref text not null check(length(btrim(request_ref)) between 1 and 500),
 effective_expires_at timestamptz,
 recorded_at timestamptz not null default clock_timestamp(),
 foreign key(rule_id,version,proposal_hash) references foundation.learned_rule_version(rule_id,version,definition_hash),
 unique(rule_id,seq), unique(rule_id,request_ref), unique(rule_id,version,id),
 unique(origin_event_id),
 check(from_state is null or from_state in ('OBSERVED','PROPOSED','TEMPORARY','PERMANENT','SUSPENDED','REJECTED','RETIRED')),
 check((to_state='TEMPORARY')=(effective_expires_at is not null)),
 check(to_state<>'PROPOSED' or presentation_ref is not null),
 check(to_state not in ('TEMPORARY','REJECTED') or origin_event_id is not null)
);
create table foundation.learned_application (
 id uuid primary key default gen_random_uuid(),
 rule_id uuid not null, version integer not null,
 input_event_id uuid not null references foundation.event(id),
 independent_case_key text not null check(btrim(independent_case_key)<>''),
 target_key text not null check(btrim(target_key)<>''),
 action_code text not null check(action_code='WORK_TIME_CONFIRMATION_GROUP'),
 input_digest text not null check(input_digest ~ '^[0-9a-f]{64}$'),
 authorization_transition_id uuid not null,
 attempt_ref text not null check(btrim(attempt_ref)<>''),
 adapter_receipt_ref text,
 agent_id uuid not null references foundation.connector_key(agent_id),
 outcome text not null check(outcome in ('APPLIED','NO_EFFECT','BLOCKED','INCIDENT')),
 created_at timestamptz not null default clock_timestamp(),
 foreign key(rule_id,version) references foundation.learned_rule_version(rule_id,version),
 foreign key(rule_id,version,authorization_transition_id) references foundation.learned_rule_transition(rule_id,version,id),
 unique(rule_id,version,attempt_ref), unique(rule_id,version,id,independent_case_key,outcome),
 check(outcome<>'APPLIED' or nullif(btrim(adapter_receipt_ref),'') is not null)
);
create unique index learned_effect_once on foundation.learned_application(rule_id,version,independent_case_key,target_key,action_code) where outcome='APPLIED';
create table foundation.learned_application_review (
 id uuid primary key default gen_random_uuid(),
 application_id uuid not null, rule_id uuid not null, version integer not null,
 independent_case_key text not null, application_outcome text not null default 'APPLIED' check(application_outcome='APPLIED'),
 seq integer not null check(seq>0),
 outcome text not null check(outcome in ('VERIFIED','INCONCLUSIVE','CONTRADICTED')),
 method text not null check(method in ('CONTEXTUAL','OWNER_EXPLICIT')),
 verifier_code text not null check(verifier_code='WORK_GROUP_UTILITY'),
 review_basis_digest text not null check(review_basis_digest ~ '^[0-9a-f]{64}$'),
 reviewer_agent_id uuid not null references foundation.connector_key(agent_id),
 reason_code text not null, reason text not null,
 resolves_review_id uuid,
 recorded_at timestamptz not null default clock_timestamp(),
 foreign key(rule_id,version,application_id,independent_case_key,application_outcome)
   references foundation.learned_application(rule_id,version,id,independent_case_key,outcome),
 unique(application_id,seq), unique(application_id,review_basis_digest),
 unique(rule_id,version,id), unique(application_id,id), unique(rule_id,version,id,independent_case_key),
 foreign key(application_id,resolves_review_id) references foundation.learned_application_review(application_id,id)
);
-- Deliberately origin_event_id, not source_event_id: observing evidence is NOT
-- canonical consumption of a Work event; EU1 must not close that event.
create table foundation.learned_evidence (
 id uuid primary key default gen_random_uuid(),
 rule_id uuid not null, version integer not null,
 review_id uuid,
 origin_event_id uuid not null references foundation.event(id),
 source_origin_key text,
 source_domain text not null references foundation.domain(domain),
 evidence_role text not null check(evidence_role in ('SUPPORT','CONTRADICT','CORRECTION')),
 evidence_kind text not null check(evidence_kind in ('DISCOVERY','INCIDENTAL_CONFIRMATION','EVENT_CORROBORATION','CROSS_DOMAIN_CORROBORATION','OWNER_CONFIRMATION')),
 independent_case_key text,
 rationale text not null,
 agent_id uuid not null references foundation.connector_key(agent_id),
 recorded_at timestamptz not null default clock_timestamp(),
 foreign key(rule_id,version) references foundation.learned_rule_version(rule_id,version),
 foreign key(rule_id,version,review_id,independent_case_key)
  references foundation.learned_application_review(rule_id,version,id,independent_case_key),
 check((review_id is null and independent_case_key is null and evidence_kind='DISCOVERY')
    or (review_id is not null and independent_case_key is not null and evidence_kind<>'DISCOVERY'))
);
create unique index learned_discovery_once on foundation.learned_evidence(rule_id,version,origin_event_id,evidence_role) where review_id is null;
create unique index learned_review_evidence_once on foundation.learned_evidence(review_id,origin_event_id,evidence_role) where review_id is not null;
create index learned_evidence_origin_idx on foundation.learned_evidence(origin_event_id);
create index learned_review_app_idx on foundation.learned_application_review(application_id);
create index learned_app_case_idx on foundation.learned_application(rule_id,version,independent_case_key);
create index learned_transition_latest_idx on foundation.learned_rule_transition(rule_id,seq desc);

-- All six relations remain private, append-only. No direct user/client access.
do $edl2$
declare t text;
begin
 foreach t in array array['learned_rule','learned_rule_version','learned_rule_transition','learned_application','learned_application_review','learned_evidence'] loop
  execute format('alter table foundation.%I enable row level security',t);
  execute format('alter table foundation.%I force row level security',t);
  execute format('revoke all on foundation.%I from public, anon, authenticated, service_role',t);
  execute format('create trigger edl_immutable before update or delete on foundation.%I for each row execute function foundation.deny_canonical_mutation()',t);
  execute format('create trigger edl_no_truncate before truncate on foundation.%I for each statement execute function foundation.deny_canonical_mutation()',t);
 end loop;
end $edl2$;

create view foundation.learned_rule_current as
 select r.id as rule_id,r.domain,r.rule_key,r.lane,v.version,v.description,v.definition_hash,
        t.id as transition_id,t.seq,t.to_state as recorded_state,
        case when t.to_state='TEMPORARY' and t.effective_expires_at<=clock_timestamp() then 'SUSPENDED'
             else t.to_state end as state,
        t.effective_expires_at,t.presentation_ref,t.recorded_at
 from foundation.learned_rule r
 join lateral (select * from foundation.learned_rule_transition t where t.rule_id=r.id order by t.seq desc limit 1) t on true
 join foundation.learned_rule_version v on v.rule_id=r.id and v.version=t.version;
revoke all on foundation.learned_rule_current from public,anon,authenticated,service_role;

-- Validate admission and determine silo. Real signals must have Work scope;
-- their event can contain several domains; do not copy any event text.
create function foundation.edl_lane(p_origin_event_id uuid, p_require_work boolean)
returns text language plpgsql stable set search_path='' as $f$
declare e foundation.event%rowtype; v_lane text;
begin
 select * into e from foundation.event where id=p_origin_event_id;
 if not found or not foundation.event_admitted(e.raw_payload) then
  raise exception 'EDL requires admitted evidence' using errcode='22023';
 end if;
 -- Classification after admission: synthetic and real are both accepted.
 if coalesce(e.raw_payload->'synthetic' = to_jsonb(true),false) then
  v_lane:='synthetic';
 else
  if not exists(select 1 from foundation.pilot p where p.pilot=e.raw_payload->>'pilot'
     and p.closed_at is null and 'work'=any(p.domains)) then
   raise exception 'EDL pilot must cover Work' using errcode='22023';
  end if;
  v_lane:='pilot:'||(e.raw_payload->>'pilot');
 end if;
 if p_require_work and not (
     coalesce((e.raw_payload->'domains') @> '["work"]'::jsonb,false)
     or exists(select 1 from foundation.interpretation i where i.event_id=e.id
          and i.interpretation->>'domain'='work')
     or exists(select 1 from foundation.event_uses(e.id) u where split_part(u.used_in,'.',1)='work')
  ) then
   raise exception 'EDL discovery needs a Work event, not unrelated context' using errcode='22023';
 end if;
 return v_lane;
end $f$;

-- The first candidate is a fixed, typed procedure, never arbitrary agent instructions.
create function foundation.observe_learning(p_origin_event_id uuid,p_submission_ref text,p_verified_agent_id uuid)
returns jsonb language plpgsql set search_path='' as $f$
declare r foundation.learned_rule%rowtype; c foundation.learned_rule_current%rowtype; v_lane text; v_new boolean; d jsonb; h text;
begin
 if nullif(btrim(p_submission_ref),'') is null or length(p_submission_ref)>450 then
  raise exception 'EDL submission_ref required' using errcode='22023';
 end if;
 v_lane:=foundation.edl_lane(p_origin_event_id,true);
 d:=jsonb_build_object('description','Group eligible pending Work time confirmation questions; show every mark; no automatic confirmations.',
  'trigger',jsonb_build_object('min_pending',2),'scope',jsonb_build_object('domain','work'),
  'action_code','WORK_TIME_CONFIRMATION_GROUP','action',jsonb_build_object('mode','PRESENT_ONLY'),
  'exceptions',jsonb_build_object('ambiguous','NORMAL_WORK_FLOW','never_confirm_without_owner',true),
  'verifier','WORK_GROUP_UTILITY','graduation',jsonb_build_object('independent_verified_cases',3,'max_days',30,'unresolved_contradictions',0));
 h:=encode(sha256(convert_to(d::text,'UTF8')),'hex');
 insert into foundation.learned_rule(domain,rule_key,family,lane) values('work','WORK_TIME_CONFIRMATION_GROUP','PROCEDURE',v_lane)
 on conflict(domain,rule_key,lane) do nothing returning * into r;
 v_new:=found;
 if not v_new then
  select * into r from foundation.learned_rule where domain='work' and rule_key='WORK_TIME_CONFIRMATION_GROUP' and lane=v_lane for update;
 else
  insert into foundation.learned_rule_version values(r.id,1,d->>'description',d->'trigger',d->'scope',d->>'action_code',
    d->'action',d->'exceptions',d->>'verifier',d->'graduation',h,p_verified_agent_id,clock_timestamp());
  insert into foundation.learned_rule_transition(rule_id,version,seq,to_state,reason_code,agent_id,proposal_hash,request_ref)
   values(r.id,1,1,'OBSERVED','FIRST_OBSERVATION',p_verified_agent_id,h,'observe:'||p_submission_ref);
 end if;
 select * into c from foundation.learned_rule_current where rule_id=r.id;
 insert into foundation.learned_evidence(rule_id,version,origin_event_id,source_domain,evidence_role,evidence_kind,rationale,agent_id)
 values(r.id,c.version,p_origin_event_id,'work','SUPPORT','DISCOVERY','Candidate observation; no independent validation asserted.',p_verified_agent_id)
 on conflict do nothing;
 return jsonb_build_object('status',case when v_new then 'OBSERVED' else 'EXISTING' end,
  'rule_id',r.id,'version',c.version,'definition_hash',c.definition_hash,'state',c.state,
  'proposal',c.description,'may_present',c.state='OBSERVED' and c.presentation_ref is null,'execution_enabled',false);
end $f$;

-- Claim the presentation before producing user-facing text. A crash after
-- reservation is intentionally not retried automatically; it is visible in
-- inspect_learning, not a second prompt. Explicit recovery is a later tranche.
create function foundation.reserve_learning(p_rule_id uuid,p_version integer,p_definition_hash text,p_presentation_ref text,p_verified_agent_id uuid)
returns jsonb language plpgsql set search_path='' as $f$
declare c foundation.learned_rule_current%rowtype; t foundation.learned_rule_transition%rowtype;
begin
 if nullif(btrim(p_presentation_ref),'') is null or length(p_presentation_ref)>450 then
  raise exception 'Presentation reference required' using errcode='22023'; end if;
 perform 1 from foundation.learned_rule where id=p_rule_id for update;
 select * into c from foundation.learned_rule_current where rule_id=p_rule_id;
 if not found or c.version is distinct from p_version or c.definition_hash is distinct from p_definition_hash
    or (c.lane<>'synthetic' and not exists(select 1 from foundation.pilot p where 'pilot:'||p.pilot=c.lane and p.closed_at is null and 'work'=any(p.domains))) then
  raise exception 'Unknown or stale proposal' using errcode='22023'; end if;
 if c.state<>'OBSERVED' then return jsonb_build_object('status','NOT_ELIGIBLE','state',c.state); end if;
 if c.presentation_ref is not null then
  select * into t from foundation.learned_rule_transition where id=c.transition_id;
  return jsonb_build_object('status',case when t.agent_id=p_verified_agent_id and c.presentation_ref=p_presentation_ref
    then 'RESERVATION_EXISTS' else 'ALREADY_RESERVED' end,'may_present',false);
 end if;
 insert into foundation.learned_rule_transition(rule_id,version,seq,from_state,to_state,reason_code,agent_id,proposal_hash,presentation_ref,request_ref)
 values(p_rule_id,p_version,c.seq+1,'OBSERVED','OBSERVED','PRESENTATION_RESERVED',p_verified_agent_id,p_definition_hash,p_presentation_ref,'reserve:'||p_presentation_ref);
 return jsonb_build_object('status','RESERVED','may_present',true,'proposal',c.description,'presentation_ref',p_presentation_ref);
end $f$;

create function foundation.present_learning(p_rule_id uuid,p_version integer,p_definition_hash text,p_presentation_ref text,p_verified_agent_id uuid)
returns jsonb language plpgsql set search_path='' as $f$
declare c foundation.learned_rule_current%rowtype;
begin
 if nullif(btrim(p_presentation_ref),'') is null or length(p_presentation_ref)>450 then
  raise exception 'Presentation reference required' using errcode='22023'; end if;
 perform 1 from foundation.learned_rule where id=p_rule_id for update;
 select * into c from foundation.learned_rule_current where rule_id=p_rule_id;
 if not found or c.version is distinct from p_version or c.definition_hash is distinct from p_definition_hash
    or (c.lane<>'synthetic' and not exists(select 1 from foundation.pilot p where 'pilot:'||p.pilot=c.lane and p.closed_at is null and 'work'=any(p.domains))) then
  raise exception 'Unknown or stale proposal' using errcode='22023'; end if;
 if c.state='PROPOSED' then
  return jsonb_build_object('status','ALREADY_PRESENTED','rule_id',p_rule_id,'version',p_version,'presentation_ref',c.presentation_ref);
 elsif c.state<>'OBSERVED' or c.presentation_ref is distinct from p_presentation_ref or not exists(
   select 1 from foundation.learned_rule_transition t where t.id=c.transition_id and t.reason_code='PRESENTATION_RESERVED' and t.agent_id=p_verified_agent_id) then
  raise exception 'Proposal must be reserved by this agent before reporting presentation' using errcode='22023'; end if;
 insert into foundation.learned_rule_transition(rule_id,version,seq,from_state,to_state,reason_code,agent_id,proposal_hash,presentation_ref,request_ref)
 values(p_rule_id,p_version,c.seq+1,'OBSERVED','PROPOSED','AGENT_REPORTED_PRESENTATION',p_verified_agent_id,p_definition_hash,p_presentation_ref,'present:'||p_presentation_ref);
 return jsonb_build_object('status','PROPOSED','rule_id',p_rule_id,'version',p_version,'presentation_ref',p_presentation_ref,'read_by_owner_verified',false);
end $f$;

create function foundation.decide_learning(p_owner_confirmation_event_id uuid,p_verified_agent_id uuid)
returns jsonb language plpgsql set search_path='' as $f$
declare e foundation.event%rowtype; c foundation.learned_rule_current%rowtype; t foundation.learned_rule_transition%rowtype; j jsonb; rid uuid; v_answer text; v_state text; v_exp timestamptz;
begin
 perform foundation.require_owner_event(p_owner_confirmation_event_id);
 select * into e from foundation.event where id=p_owner_confirmation_event_id;
 j:=e.raw_payload->'learning_decision';
 if jsonb_typeof(j) is distinct from 'object' or j->>'rule_id' is null or j->>'version' is null
  or j->>'definition_hash' is null or j->>'presentation_ref' is null
  or (e.raw_payload - 'synthetic' - 'pilot' - 'learning_decision') <> '{}'::jsonb then
   raise exception 'Explicit decision must reference rule/version/hash and presentation' using errcode='22023'; end if;
 rid:=(j->>'rule_id')::uuid;
 perform 1 from foundation.learned_rule where id=rid for update;
 select * into c from foundation.learned_rule_current where rule_id=rid;
 if not found or c.version is distinct from (j->>'version')::integer
    or c.definition_hash is distinct from j->>'definition_hash' or c.lane is distinct from foundation.edl_lane(e.id,false) then
   raise exception 'Stale or cross-lane learning decision' using errcode='22023'; end if;
 select * into t from foundation.learned_rule_transition where origin_event_id=e.id;
 if found then
  if t.rule_id<>rid or t.version<>c.version then raise exception 'Decision already consumed elsewhere' using errcode='22023'; end if;
  return jsonb_build_object('status',t.to_state,'replay',true,'rule_id',rid,'version',t.version,'execution_enabled',false);
 end if;
 if c.state<>'PROPOSED' or c.presentation_ref is distinct from j->>'presentation_ref'
    or e.recorded_at<c.recorded_at or (e.raw_payload ? 'owner_confirmation') then
   raise exception 'Decision does not match the presented learning proposal' using errcode='22023'; end if;
 v_answer:=j->>'answer';
 if v_answer='UNSURE' then
  perform foundation.close_as_context(e.id,'Owner unsure about EDL learning; proposal remains pending','EDL1');
  return jsonb_build_object('status','PENDING','rule_id',rid,'execution_enabled',false); end if;
 if v_answer is null or v_answer not in ('YES','NO') then raise exception 'Learning decision must be YES/NO/UNSURE' using errcode='22023'; end if;
 v_state:=case when v_answer='YES' then 'TEMPORARY' else 'REJECTED' end;
 v_exp:=case when v_answer='YES' then clock_timestamp()+interval '30 days' end;
 insert into foundation.learned_rule_transition(rule_id,version,seq,from_state,to_state,reason_code,origin_event_id,agent_id,proposal_hash,presentation_ref,request_ref,effective_expires_at)
 values(rid,c.version,c.seq+1,'PROPOSED',v_state,'OWNER_EXPLICIT',e.id,p_verified_agent_id,c.definition_hash,c.presentation_ref,'decide:'||e.id::text,v_exp);
 -- This dedicated decision has been consumed, not any Work event. Close ONLY
 -- the standalone learning confirmation, using the existing context lifecycle.
 perform foundation.close_as_context(e.id,'EDL learning decision consumed; not a Work confirmation','EDL1');
 return jsonb_build_object('status',v_state,'rule_id',rid,'version',c.version,'expires_at',v_exp,'execution_enabled',false);
end $f$;

create function foundation.find_learning(p_domain text,p_synthetic boolean default false)
returns jsonb language sql stable set search_path='' as $f$
 select coalesce(jsonb_agg(jsonb_build_object('rule_id',c.rule_id,'version',c.version,'definition_hash',c.definition_hash,
  'state',c.state,'description',c.description,'presentation_ref',c.presentation_ref,'expires_at',c.effective_expires_at,'execution_enabled',false)), '[]'::jsonb)
 from foundation.learned_rule_current c
 where c.domain=p_domain and ((p_synthetic and c.lane='synthetic') or (not p_synthetic and c.lane like 'pilot:%'
  and exists(select 1 from foundation.pilot p where 'pilot:'||p.pilot=c.lane and p.closed_at is null and 'work'=any(p.domains))))
$f$;
create function foundation.inspect_learning(p_rule_id uuid,p_synthetic boolean default false)
returns jsonb language plpgsql stable set search_path='' as $f$
declare c foundation.learned_rule_current%rowtype;
begin
 select * into c from foundation.learned_rule_current x where x.rule_id=p_rule_id
  and ((p_synthetic and x.lane='synthetic') or (not p_synthetic and x.lane like 'pilot:%'
   and exists(select 1 from foundation.pilot p where 'pilot:'||p.pilot=x.lane and p.closed_at is null and 'work'=any(p.domains))));
 if not found then raise exception 'Unknown learning rule in selected lane' using errcode='22023'; end if;
 return jsonb_build_object('rule',to_jsonb(c),'execution_enabled',false,
  'transitions',(select coalesce(jsonb_agg(to_jsonb(t) order by t.seq),'[]'::jsonb) from foundation.learned_rule_transition t where t.rule_id=p_rule_id),
  'evidence',(select coalesce(jsonb_agg(jsonb_build_object('origin_event_id',e.origin_event_id,'role',e.evidence_role,'kind',e.evidence_kind,'agent_id',e.agent_id)),'[]'::jsonb) from foundation.learned_evidence e where e.rule_id=p_rule_id),
  'verified_cases',0);
end $f$;

-- No callable application, review or graduation in EDL1.2.
insert into foundation.capability(area,domain,sort_order,purpose,contract) values
 ('foundation.learning','foundation',15,'Discover and authorize a Work learning proposal; no execution yet.',
 jsonb_build_object('scope','Work grouping only. No EDL execution/verification yet. Read Work contract first; use admitted Work event, not sensitive unrelated text.',
 'discover','foundation.observe_learning(origin_event_id, submission_ref): OBSERVED/EXISTING. Reserve before showing a proposal.',
 'reserve','foundation.reserve_learning(rule_id, version, definition_hash, presentation_ref): only RESERVED/may_present=true permits showing. A reserved uncertain delivery is not repeated automatically.',
 'present','foundation.present_learning(rule_id, version, definition_hash, presentation_ref): records declared presentation, not proof of reading.',
 'decide','Capture standalone owner_confirmation with literal response and raw_payload.learning_decision {rule_id,version,definition_hash,presentation_ref,answer: YES|NO|UNSURE}; call foundation.decide_learning(owner_confirmation_event_id). TEMPORARY is not permission to execute in this release.',
 'read','foundation.find_learning(domain, synthetic); foundation.inspect_learning(rule_id, synthetic). The optional synthetic argument defaults to false. No raw text, no global evidence. Synthetic only for tests.',
 'authority','Agent identity injected by connector. Do not claim APPLIED, do not ask again by default, do not confirm hours from learning approval.'));

-- Keep F4 argument resolver; only extend the exact injection allowlist.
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
                 and not (v_names[i]='p_verified_agent_id' and p_fn in ('foundation.capture_event_internal','foundation.observe_learning','foundation.reserve_learning','foundation.present_learning','foundation.decide_learning'))) then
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
    if v_k = 'p_verified_agent_id' and p_fn in ('foundation.capture_event_internal','foundation.observe_learning','foundation.reserve_learning','foundation.present_learning','foundation.decide_learning') then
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

revoke all on function foundation.edl_lane(uuid,boolean), foundation.observe_learning(uuid,text,uuid),
 foundation.reserve_learning(uuid,integer,text,text,uuid), foundation.present_learning(uuid,integer,text,text,uuid), foundation.decide_learning(uuid,uuid),
 foundation.find_learning(text,boolean), foundation.inspect_learning(uuid,boolean)
 from public,anon,authenticated,service_role;
-- No EU1 settlement triggers for source-only learning references; they are not
-- source_event_id/opened_by_event_id/evidence_event_id on purpose.
commit;
