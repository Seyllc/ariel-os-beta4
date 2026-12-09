-- 064 / EDL1.4: typed Work group semantic reviews, graduation and owner controls.
-- EDL stays within the single Work presentation adapter, no generic executor.
begin;

-- Source keys are opaque, cross-agent stable when the source reference is
-- preserved. For messages with an occurrence time also use a text/time digest.
-- Never expose or replicate literal source text in Foundation learning rows.
create function foundation.edl_source_keys(p_event_id uuid)
returns text[] language sql stable set search_path='' as $f$
 select array_remove(array[
   encode(sha256(convert_to('ref:'||e.source_ref,'UTF8')),'hex'),
   case when e.occurred_at is not null and nullif(btrim(e.raw_text),'') is not null then
    encode(sha256(convert_to('message:'||to_char(e.occurred_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"')||':'||btrim(e.raw_text),'UTF8')),'hex') end
 ],null) from foundation.event e where e.id=p_event_id
$f$;

-- A case is a distinct delivered group, not a mark, review or agent. Also
-- exclude reused input/mark origins (even cross-agent copies with stable keys).
create function foundation.edl_group_case_keys(p_group_id uuid)
returns text[] language sql stable set search_path='' as $f$
 select coalesce(array_agg(distinct k order by k),'{}'::text[])
 from (
   select g.input_event_id as eid from work.time_group g where g.id=p_group_id
   union
   select m.source_event_id from work.time_group_member gm
    join work.time_mark m on m.id=gm.time_mark_id where gm.group_id=p_group_id
 ) o cross join lateral unnest(foundation.edl_source_keys(o.eid)) k
$f$;

-- Count only in-window, verified applications under a TEMPORARY authorization.
-- A repeated review or shared source is not another independent case. A
-- contradiction anywhere in the version blocks graduation, and remains visible.
create function foundation.edl_progress(p_rule_id uuid,p_version integer)
returns jsonb language plpgsql stable set search_path='' as $f$
declare a record; seen text[]:='{}'; ks text[]; n int:=0; applied int; contradicted int; overlap_count int:=0; reviewed int;
begin
 select count(*) into applied from foundation.learned_application la
  where la.rule_id=p_rule_id and la.version=p_version and la.outcome='APPLIED';
 select count(distinct r.application_id) into reviewed from foundation.learned_application_review r
  where r.rule_id=p_rule_id and r.version=p_version;
 select count(*) into contradicted from foundation.learned_application_review r
  where r.rule_id=p_rule_id and r.version=p_version and r.outcome='CONTRADICTED'
    and not exists(select 1 from foundation.learned_application_review z where z.resolves_review_id=r.id and z.outcome='VERIFIED');
 contradicted:=contradicted+(select count(*) from foundation.learned_evidence e
   where e.rule_id=p_rule_id and e.version=p_version and e.review_id is null and e.evidence_role in ('CONTRADICT','CORRECTION'));
 for a in
  select la.id,g.id as gid from foundation.learned_application la
   join work.time_group_delivery d on d.application_id=la.id join work.time_group g on g.id=d.group_id
   join foundation.learned_rule_transition auth on auth.id=la.authorization_transition_id
   where la.rule_id=p_rule_id and la.version=p_version and la.outcome='APPLIED'
     and auth.to_state='TEMPORARY' and la.created_at>=auth.recorded_at and la.created_at<auth.effective_expires_at
     and exists(select 1 from foundation.learned_application_review r
      where r.application_id=la.id and r.outcome='VERIFIED' and r.recorded_at>=la.created_at and r.recorded_at<auth.effective_expires_at)
     and not exists(select 1 from foundation.learned_application_review r
      where r.application_id=la.id and r.outcome='CONTRADICTED'
       and not exists(select 1 from foundation.learned_application_review z where z.resolves_review_id=r.id and z.outcome='VERIFIED'))
   order by la.created_at,la.id
 loop
  ks:=foundation.edl_group_case_keys(a.gid);
  if cardinality(ks)=0 or ks && seen then overlap_count:=overlap_count+1; else n:=n+1; seen:=seen||ks; end if;
 end loop;
 return jsonb_build_object('applied',applied,'reviewed',reviewed,'verified_cases',n,'overlapping_cases_excluded',overlap_count,
   'unresolved_contradictions',contradicted,'required_cases',3,'ready',n>=3 and contradicted=0);
end $f$;

-- Preserve the original authorization. Graduation changes the state, not
-- the approved action or hash. All callers are serialized by learned_rule.
create function foundation.edl_try_graduate(p_rule_id uuid,p_verified_agent_id uuid)
returns text language plpgsql set search_path='' as $f$
declare c foundation.learned_rule_current%rowtype; p jsonb;
begin
 perform 1 from foundation.learned_rule where id=p_rule_id for update;
 select * into c from foundation.learned_rule_current where rule_id=p_rule_id;
 if not found then raise exception 'Unknown rule' using errcode='22023'; end if;
 if c.state<>'TEMPORARY' then return c.state; end if;
 p:=foundation.edl_progress(c.rule_id,c.version);
 if p->>'ready'='true' and clock_timestamp()<c.effective_expires_at then
  insert into foundation.learned_rule_transition(rule_id,version,seq,from_state,to_state,reason_code,agent_id,proposal_hash,presentation_ref,request_ref)
  values(c.rule_id,c.version,c.seq+1,'TEMPORARY','PERMANENT','THREE_VERIFIED_INDEPENDENT_CASES',p_verified_agent_id,c.definition_hash,c.presentation_ref,'graduate:'||c.seq);
  return 'PERMANENT';
 end if;
 return c.state;
end $f$;

-- A review is grounded in an actual later literal owner report about THIS
-- group/hash. Explicit confirmation may cover several named groups, whereas
-- contextual feedback must be specific to one. No inference directly from W12.
-- This adapter has no independent cross-domain verifier: reject that path
-- rather than claiming evidence from unrelated domains.
create function work.edl_review_group(p_group_id uuid,p_evidence_event_ids uuid[],p_verified_agent_id uuid)
returns jsonb language plpgsql set search_path='' as $f$
declare g work.time_group%rowtype; d work.time_group_delivery%rowtype; a foundation.learned_application%rowtype;
 c foundation.learned_rule_current%rowtype; e foundation.event%rowtype; eid uuid; j jsonb; item jsonb; k text; v text;
 mode text; kind text; verdict text; overall text:='VERIFIED'; keys text[]:='{}'; ks text[]; source_list jsonb:='[]';
 h text; old foundation.learned_application_review%rowtype; review_id uuid; seqno int; state_after text; q record;
begin
 if p_evidence_event_ids is null or cardinality(p_evidence_event_ids) not between 1 and 10 or array_position(p_evidence_event_ids,null) is not null
    or (select count(distinct i) from unnest(p_evidence_event_ids) i)<>cardinality(p_evidence_event_ids) then
   raise exception 'Need 1..10 distinct source event ids' using errcode='22023'; end if;
 select * into g from work.time_group where id=p_group_id;
 if not found then raise exception 'Unknown group' using errcode='22023'; end if;
 perform 1 from foundation.learned_rule where id=g.rule_id for update;
 select * into c from foundation.learned_rule_current where rule_id=g.rule_id;
 select * into d from work.time_group_delivery where group_id=g.id;
 select * into a from foundation.learned_application where id=d.application_id;
 if a.id is null or a.outcome<>'APPLIED' or a.rule_id<>g.rule_id or a.version<>g.version
    or a.input_digest<>g.manifest_hash or a.adapter_receipt_ref<>'group:'||g.id then
  raise exception 'Review needs a delivered group and APPLIED receipt' using errcode='22023'; end if;
 if c.version<>g.version then raise exception 'Review version is not current' using errcode='22023'; end if;
 for eid in select i from unnest(p_evidence_event_ids) i order by i loop
  select * into e from foundation.event where id=eid;
  if not found or nullif(btrim(e.raw_text),'') is null or e.recorded_at<d.recorded_at or e.id=g.input_event_id
     or foundation.edl_lane(eid,false) is distinct from c.lane
     or (e.raw_payload ?| array['owner_confirmation','time_group_decision','learning_decision','learning_control','group_response_event_id']) then
   raise exception 'Not an independent later learning feedback source' using errcode='22023'; end if;
  j:=e.raw_payload->'learning_feedback'; kind:=j->>'kind'; item:=j->'cases'->g.id::text;
  if jsonb_typeof(j) is distinct from 'object' or (j-'kind'-'cases')<>'{}'::jsonb
     or jsonb_typeof(j->'cases') is distinct from 'object' or (select count(*) from jsonb_object_keys(j->'cases')) not between 1 and 10
     or jsonb_typeof(item) is distinct from 'object' or (item-'manifest_hash'-'verdict')<>'{}'::jsonb
     or item->>'manifest_hash' is distinct from g.manifest_hash then
   raise exception 'Feedback does not name the exact delivered manifest' using errcode='22023'; end if;
  verdict:=item->>'verdict';
  if verdict is null or verdict not in ('USEFUL','UNSURE','NOT_USEFUL') then raise exception 'Unknown utility verdict' using errcode='22023'; end if;
  if kind='OWNER_CONFIRMATION' and e.source_kind='owner_confirmation'
     and (e.raw_payload-'synthetic'-'pilot'-'learning_feedback')='{}'::jsonb then
   perform foundation.require_owner_event(eid);
   v:='OWNER_EXPLICIT';
   -- Validate the entire explicitly named set before any review. Reject an
   -- authorization mixed with another rule/version/lane or unknown group.
   for k,item in select key,value from jsonb_each(j->'cases') loop
    if not exists(select 1 from work.time_group gg join work.time_group_delivery dd on dd.group_id=gg.id
       where gg.id=k::uuid and gg.rule_id=g.rule_id and gg.version=g.version and gg.manifest_hash=item->>'manifest_hash'
          and dd.recorded_at<=e.recorded_at)
       or jsonb_typeof(item) is distinct from 'object' or (item-'manifest_hash'-'verdict')<>'{}'::jsonb
       or coalesce(item->>'verdict','') not in ('USEFUL','UNSURE','NOT_USEFUL') then
      raise exception 'Feedback set contains an unknown, stale or invalid item' using errcode='22023'; end if;
   end loop;
  elsif kind in ('INCIDENTAL_CONFIRMATION','EVENT_CORROBORATION') and e.source_kind='owner_feedback'
     and e.occurred_at is not null and e.occurred_at>=d.recorded_at
     and (e.raw_payload-'synthetic'-'pilot'-'domains'-'learning_feedback')='{}'::jsonb
     and e.raw_payload->'domains'='["work"]'::jsonb and (select count(*) from jsonb_object_keys(j->'cases'))=1 then
   v:='CONTEXTUAL';
  else raise exception 'Unsupported verifier source: use literal explicit or specific later owner feedback' using errcode='22023'; end if;
  if e.occurred_at is not null and (e.occurred_at<d.recorded_at or e.occurred_at>e.recorded_at) then raise exception 'Evidence predates application' using errcode='22023'; end if;
  if mode is not null and mode<>v then raise exception 'Separate contextual and explicit reviews' using errcode='22023'; end if;
  mode:=v;
  ks:=foundation.edl_source_keys(eid);
  if ks is null or cardinality(ks)=0 or ks && foundation.edl_group_case_keys(g.id) then
   raise exception 'Evidence reuses an application source' using errcode='22023'; end if;
  if ks && keys then raise exception 'Duplicate source in review' using errcode='22023'; end if;
  keys:=keys||ks;
  if verdict='NOT_USEFUL' then overall:='CONTRADICTED';
  elsif verdict='UNSURE' and overall<>'CONTRADICTED' then overall:='INCONCLUSIVE'; end if;
  source_list:=source_list||jsonb_build_array(jsonb_build_object('event',eid,'origin',ks[1],'kind',kind,'verdict',verdict));
 end loop;
 -- Digest excludes agent and presentation prose. Dedup same stable sources.
 h:=encode(sha256(convert_to(jsonb_build_object('application_id',a.id,'version',a.version,'mode',mode,
  'sources',(select jsonb_agg(jsonb_build_object('origin',x->>'origin','kind',x->>'kind','verdict',x->>'verdict') order by x->>'origin')
     from jsonb_array_elements(source_list) x))::text,'UTF8')),'hex');
 select * into old from foundation.learned_application_review r where r.application_id=a.id and r.review_basis_digest=h;
 if found then return jsonb_build_object('status','EXISTING','review_id',old.id,'outcome',old.outcome,'state',c.state,
    'progress',foundation.edl_progress(c.rule_id,c.version)); end if;
 select coalesce(max(r.seq),0)+1 into seqno from foundation.learned_application_review r where r.application_id=a.id;
 insert into foundation.learned_application_review(application_id,rule_id,version,independent_case_key,seq,outcome,method,
  verifier_code,review_basis_digest,reviewer_agent_id,reason_code,reason)
 values(a.id,a.rule_id,a.version,a.independent_case_key,seqno,overall,mode,'WORK_GROUP_UTILITY',h,p_verified_agent_id,
  case overall when 'VERIFIED' then 'SPECIFIC_OWNER_UTILITY' when 'CONTRADICTED' then 'MATERIAL_OWNER_FEEDBACK' else 'OWNER_UNCERTAIN' end,
  'Typed owner feedback linked to the exact group manifest; original literal source retained separately.') returning id into review_id;
 for q in select x from jsonb_array_elements(source_list) x loop
  insert into foundation.learned_evidence(rule_id,version,review_id,origin_event_id,source_origin_key,source_domain,evidence_role,evidence_kind,
    independent_case_key,rationale,agent_id)
  values(a.rule_id,a.version,review_id,(q.x->>'event')::uuid,q.x->>'origin','work',
   case q.x->>'verdict' when 'NOT_USEFUL' then 'CONTRADICT' else 'SUPPORT' end,q.x->>'kind',a.independent_case_key,
   'Owner feedback for manifest; see captured source.',p_verified_agent_id);
 end loop;
 if overall='CONTRADICTED' and c.recorded_state in ('TEMPORARY','PERMANENT') then
  insert into foundation.learned_rule_transition(rule_id,version,seq,from_state,to_state,reason_code,agent_id,proposal_hash,presentation_ref,request_ref)
  values(c.rule_id,c.version,c.seq+1,c.recorded_state,'SUSPENDED','MATERIAL_CONTRADICTION',p_verified_agent_id,c.definition_hash,c.presentation_ref,'review:'||review_id);
  state_after:='SUSPENDED';
 else
  -- Automatic evaluation never reactivates a suspended/retired rule.
  state_after:=foundation.edl_try_graduate(c.rule_id,p_verified_agent_id);
 end if;
 -- Close only standalone explicit review feedback, once every named group
 -- also has a semantic review citing the SAME source event. Contextual input
 -- may need ordinary Work processing; do not consume it through EDL.
 for eid in select i from unnest(p_evidence_event_ids) i loop
  select * into e from foundation.event where id=eid;
  if e.source_kind='owner_confirmation' and not exists(
   select 1 from jsonb_object_keys(e.raw_payload->'learning_feedback'->'cases') z
   where not exists(select 1 from work.time_group_delivery dd join foundation.learned_application_review rr on rr.application_id=dd.application_id
     join foundation.learned_evidence ee on ee.review_id=rr.id where dd.group_id=z::uuid and ee.origin_event_id=eid)) then
   perform foundation.close_as_context(eid,'EDL utility feedback fully recorded; no Work decision','EDL1');
  end if;
 end loop;
 return jsonb_build_object('status','RECORDED','review_id',review_id,'outcome',overall,'state',state_after,'progress',foundation.edl_progress(c.rule_id,c.version));
end $f$;

-- Grouped owner feedback is consumed atomically in a single invocation.
-- Process contradictions first so no positive item can temporarily graduate a
-- version whose same owner reply already contains a material counterexample.
create function work.review_time_group(p_group_id uuid,p_evidence_event_ids uuid[],p_verified_agent_id uuid)
returns jsonb language plpgsql set search_path='' as $f$
declare e foundation.event%rowtype; cases jsonb; k text; item jsonb; r jsonb; requested jsonb; results jsonb:='[]';
 g work.time_group%rowtype; c foundation.learned_rule_current%rowtype;
begin
 if cardinality(p_evidence_event_ids)=1 then
  select * into e from foundation.event where id=p_evidence_event_ids[1];
  cases:=e.raw_payload->'learning_feedback'->'cases';
  if e.source_kind='owner_confirmation' and jsonb_typeof(cases)='object' and (select count(*) from jsonb_object_keys(cases))>1 then
   if not (cases ? p_group_id::text) or (select count(*) from jsonb_object_keys(cases))>10 then raise exception 'Requested group not in feedback set' using errcode='22023'; end if;
   select * into g from work.time_group where id=p_group_id;
   if not found then raise exception 'Unknown group' using errcode='22023'; end if;
   perform 1 from foundation.learned_rule where id=g.rule_id for update;
   -- Internal verifier independently validates the entire set against this
   -- exact rule and version, before any effect. Any error rolls all back.
   for k,item in select key,value from jsonb_each(cases)
     order by case value->>'verdict' when 'NOT_USEFUL' then 0 else 1 end,key loop
    r:=work.edl_review_group(k::uuid,p_evidence_event_ids,p_verified_agent_id);
    results:=results||jsonb_build_array(jsonb_build_object('group_id',k,'review',r));
    if k=p_group_id::text then requested:=r; end if;
   end loop;
   select * into c from foundation.learned_rule_current where rule_id=g.rule_id;
   return requested||jsonb_build_object('state',c.state,'progress',foundation.edl_progress(c.rule_id,c.version),'grouped_reviews',results);
  end if;
 elsif exists(select 1 from foundation.event f where f.id=any(p_evidence_event_ids)
   and f.source_kind='owner_confirmation' and jsonb_typeof(f.raw_payload->'learning_feedback'->'cases')='object'
   and (select count(*) from jsonb_object_keys(f.raw_payload->'learning_feedback'->'cases'))>1) then
  raise exception 'Process grouped explicit feedback as one source in a separate call' using errcode='22023';
 end if;
 return work.edl_review_group(p_group_id,p_evidence_event_ids,p_verified_agent_id);
end $f$;

-- Explicit revoke or a new trial window on an expired, uncontradicted rule.
-- Suspension by a material contradiction never resumes on a positive review.
create function foundation.control_learning(p_owner_control_event_id uuid,p_verified_agent_id uuid)
returns jsonb language plpgsql set search_path='' as $f$
declare e foundation.event%rowtype; c foundation.learned_rule_current%rowtype; t foundation.learned_rule_transition%rowtype;
 j jsonb; rid uuid; cmd text; days int; next_state text; exp timestamptz;
begin
 perform foundation.require_owner_event(p_owner_control_event_id);
 select * into e from foundation.event where id=p_owner_control_event_id;
 j:=e.raw_payload->'learning_control';
 if jsonb_typeof(j) is distinct from 'object' or (e.raw_payload-'synthetic'-'pilot'-'learning_control')<>'{}'::jsonb
 or (j-'rule_id'-'version'-'definition_hash'-'action'-'days')<>'{}'::jsonb then raise exception 'Standalone owner rule control required' using errcode='22023'; end if;
 rid:=(j->>'rule_id')::uuid; cmd:=j->>'action';
 perform 1 from foundation.learned_rule where id=rid for update;
 select * into c from foundation.learned_rule_current where rule_id=rid;
 if not found or c.version is distinct from (j->>'version')::integer or c.definition_hash is distinct from j->>'definition_hash'
  or c.lane is distinct from foundation.edl_lane(e.id,false) then raise exception 'Unknown or stale rule control' using errcode='22023'; end if;
 select * into t from foundation.learned_rule_transition where origin_event_id=e.id;
 if found then
  if t.rule_id<>rid or t.version<>c.version or t.reason_code not in ('OWNER_REVOKE','OWNER_EXTEND') then raise exception 'Control source already consumed' using errcode='22023'; end if;
  return jsonb_build_object('status',t.to_state,'replay',true,'state',c.state); end if;
 if e.recorded_at<c.recorded_at then raise exception 'Control predates current transition' using errcode='22023'; end if;
 if cmd='REVOKE' and not (j ? 'days') and c.recorded_state in ('TEMPORARY','PERMANENT','SUSPENDED') then
  next_state:='RETIRED';
 elsif cmd='EXTEND' and c.recorded_state='TEMPORARY' and c.state='SUSPENDED' and
   (foundation.edl_progress(rid,c.version)->>'unresolved_contradictions')::int=0 then
  days:=(j->>'days')::int;
  if days is null or days not between 1 and 30 then raise exception 'Extension must be 1..30 days' using errcode='22023'; end if;
  next_state:='TEMPORARY'; exp:=clock_timestamp()+make_interval(days=>days);
 else raise exception 'Control not allowed in this state; material suspension requires a new approved decision' using errcode='22023'; end if;
 insert into foundation.learned_rule_transition(rule_id,version,seq,from_state,to_state,reason_code,origin_event_id,agent_id,proposal_hash,presentation_ref,request_ref,effective_expires_at)
 values(rid,c.version,c.seq+1,c.recorded_state,next_state,'OWNER_'||cmd,e.id,p_verified_agent_id,c.definition_hash,c.presentation_ref,'control:'||e.id,exp);
 perform foundation.close_as_context(e.id,'Owner learning rule control recorded','EDL1');
 return jsonb_build_object('status',next_state,'rule_id',rid,'expires_at',exp);
end $f$;
create or replace function work.reserve_time_group(p_rule_id uuid,p_version integer,p_definition_hash text,p_input_event_id uuid,p_mark_ids uuid[],p_attempt_ref text,p_verified_agent_id uuid)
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
 if c.state not in ('TEMPORARY','PERMANENT') then return jsonb_build_object('status','BLOCKED','reason','Rule not active','may_present',false); end if;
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
create or replace function work.present_time_group(p_group_id uuid,p_manifest_hash text,p_verified_agent_id uuid)
returns jsonb language plpgsql set search_path='' as $f$
declare g work.time_group%rowtype; c foundation.learned_rule_current%rowtype; a uuid; j jsonb;
begin
 select * into g from work.time_group where id=p_group_id;
 if not found or g.manifest_hash is distinct from p_manifest_hash then raise exception 'Unknown or stale group manifest' using errcode='22023'; end if;
 perform 1 from foundation.learned_rule where id=g.rule_id for update;
 select application_id into a from work.time_group_delivery where group_id=g.id;
 if found then return jsonb_build_object('status','ALREADY_PRESENTED','application_id',a,'may_present',false); end if;
 select * into c from foundation.learned_rule_current where rule_id=g.rule_id;
 if c.state not in ('TEMPORARY','PERMANENT') or c.version<>g.version or c.transition_id<>g.authorization_transition_id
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

create or replace function foundation.find_learning(p_domain text,p_synthetic boolean default false)
returns jsonb language sql stable set search_path='' as $f$
 select coalesce(jsonb_agg(jsonb_build_object('rule_id',c.rule_id,'version',c.version,'definition_hash',c.definition_hash,
  'state',c.state,'description',c.description,'presentation_ref',c.presentation_ref,'expires_at',c.effective_expires_at,'execution_enabled',false,'work_group_enabled',c.state in ('TEMPORARY','PERMANENT'))), '[]'::jsonb)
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
 return jsonb_build_object('rule',to_jsonb(c),'execution_enabled',false,'work_group_enabled',c.state in ('TEMPORARY','PERMANENT'),
  'transitions',(select coalesce(jsonb_agg(to_jsonb(t) order by t.seq),'[]'::jsonb) from foundation.learned_rule_transition t where t.rule_id=p_rule_id),
  'evidence',(select coalesce(jsonb_agg(jsonb_build_object('origin_event_id',e.origin_event_id,'role',e.evidence_role,'kind',e.evidence_kind,'agent_id',e.agent_id)),'[]'::jsonb) from foundation.learned_evidence e where e.rule_id=p_rule_id),
  'applications',(select coalesce(jsonb_agg(jsonb_build_object('application_id',a.id,'receipt_ref',a.adapter_receipt_ref,'outcome',a.outcome,'recorded_at',a.created_at) order by a.created_at),'[]'::jsonb) from foundation.learned_application a where a.rule_id=p_rule_id),
  'reviews',(select coalesce(jsonb_agg(jsonb_build_object('review_id',r.id,'application_id',r.application_id,'outcome',r.outcome,'method',r.method,'reason_code',r.reason_code,'recorded_at',r.recorded_at) order by r.recorded_at),'[]'::jsonb) from foundation.learned_application_review r where r.rule_id=p_rule_id),
  'verified_cases',(foundation.edl_progress(c.rule_id,c.version)->>'verified_cases')::int,'progress',foundation.edl_progress(c.rule_id,c.version));
end $f$;



update foundation.capability set purpose='Learn, authorize, evaluate and control the typed Work procedure.',
 contract=contract||jsonb_build_object(
 'scope','Work grouping only. work_group_enabled indicates an active temporary or permanent rule; execution_enabled=false means no generic executor. Read Work hours contract first.',
 'evaluation','Three independent APPLIED groups with separate validated utility inside the authorized trial, zero unresolved contradictions, then automatic PERMANENT under same hash. Expiry blocks use. A material contradiction suspends immediately, even permanent.',
 'control','Capture standalone owner_confirmation raw_payload.learning_control {rule_id,version,definition_hash,action: REVOKE or EXTEND,days for extension only}; call foundation.control_learning(owner_control_event_id). Extension of expired uncontested trial requires explicit days 1..30; revoke is RETIRED. No automatic resumption.',
 'read','foundation.find_learning(domain, synthetic); foundation.inspect_learning(rule_id, synthetic). Optional synthetic defaults false. Inspect shows application, review and progress metadata, not raw text.')
 where area='foundation.learning';
update foundation.capability set contract=contract||jsonb_build_object(
 'review','work.review_time_group(group_id, evidence_event_ids): use only later literal owner utility feedback. Explicit: source_kind owner_confirmation, standalone raw_payload.learning_feedback with kind OWNER_CONFIRMATION and cases object keyed by group UUID with manifest_hash and verdict USEFUL, UNSURE or NOT_USEFUL. May name multiple known groups; submit that source alone and all named groups are reviewed atomically. Record utility, not operational confirmation.',
 'contextual','For spontaneous specific owner feedback use source_kind owner_feedback, exact raw_text and actual occurred_at, raw_payload.domains only work, learning_feedback kind INCIDENTAL_CONFIRMATION or EVENT_CORROBORATION, exactly one named group/hash/verdict. No cross-domain verifier in this adapter. Prefer contextual where sufficient, never infer utility from silence, W12 completion or agent agreement.',
 'limits','No ETA is counted without W12 owner evidence. No invoices or other authority. Reserved marks are never regrouped automatically; use existing Work flow for unresolved marks. Semantic feedback is separate from operational decisions; do not claim verification without a specific literal source.')
 where area='work.learning_group';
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
                 and not (v_names[i]='p_verified_agent_id' and p_fn in ('foundation.capture_event_internal','foundation.observe_learning','foundation.reserve_learning','foundation.present_learning','foundation.decide_learning','work.reserve_time_group','work.present_time_group','work.decide_time_group','work.review_time_group','foundation.control_learning'))) then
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
    if v_k = 'p_verified_agent_id' and p_fn in ('foundation.capture_event_internal','foundation.observe_learning','foundation.reserve_learning','foundation.present_learning','foundation.decide_learning','work.reserve_time_group','work.present_time_group','work.decide_time_group','work.review_time_group','foundation.control_learning') then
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


revoke all on function foundation.edl_source_keys(uuid),foundation.edl_group_case_keys(uuid),foundation.edl_progress(uuid,integer),
 foundation.edl_try_graduate(uuid,uuid),work.edl_review_group(uuid,uuid[],uuid),work.review_time_group(uuid,uuid[] ,uuid),foundation.control_learning(uuid,uuid)
 from public,anon,authenticated,service_role;
commit;
