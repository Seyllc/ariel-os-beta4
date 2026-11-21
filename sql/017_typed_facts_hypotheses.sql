-- Canonical clean-build migration 017 / Ariel OS Beta 4.
-- Synthetic acceptance only until owner authorizes real data.
-- W3b (docs/beta4/WORK_V1.md): typed facts, hypotheses with evidence,
-- typed follow-ups and decisions taken by third parties.
--
-- Contract additions (interpretation, domain work):
--   items[].kind      optional OBSERVATION | HYPOTHESIS | ACTION
--                     (absent = untyped, as every claim before 017)
--   items[].pending[] a string (VERIFY, unchanged) or a typed object
--     {key, type:VERIFY|DECISION|RESOURCE, label?, reason?,
--      options[2..10] + decider + reason  (DECISION),
--      resource                           (RESOURCE)}
--   hypothesis_updates[1..10] = {hypothesis_claim_id, status:
--      OPEN|FAVORED|DISCARDED|CONFIRMED, rationale, evidence_claims?,
--      evidence_items?}  - any status but OPEN needs >=1 non-hypothesis
--      evidence on the hypothesis' site. Applied atomically with the items.
--   decision_outcomes[1..25] = {pending_id, chosen, decided_by?}, each in
--      resolved_pending_ids. Closing a DECISION requires its outcome.
-- A hypothesis is never presented as a fact: current_claims and history
-- exclude it; it is read with work.hypothesis_list and in job timelines.
-- Also fixes a 013 gap: a follow-up opened inside an item could only be
-- closed by a v1 `facts` revision. Closure now accepts the scope named by
-- facts, any item, or the job of the resolving revision.

alter table work.claim
  add column fact_kind text
    check (fact_kind is null or fact_kind in ('OBSERVATION','HYPOTHESIS','ACTION'));

create table work.hypothesis_assessment (
  id uuid primary key default gen_random_uuid(),
  hypothesis_claim_id uuid not null references work.claim(id),
  status text not null check (status in ('OPEN','FAVORED','DISCARDED','CONFIRMED')),
  rationale text not null check (length(btrim(rationale)) between 1 and 500),
  evidence_claim_ids uuid[] not null default '{}',
  source_event_id uuid not null references foundation.event(id),
  source_interpretation_id uuid not null references foundation.interpretation(id),
  recorded_at timestamptz not null default clock_timestamp(),
  check (status='OPEN' or cardinality(evidence_claim_ids)>0),
  constraint hypothesis_assessment_once unique (hypothesis_claim_id,source_interpretation_id)
);
create index hypothesis_assessment_latest
  on work.hypothesis_assessment(hypothesis_claim_id,recorded_at desc,id desc);
create trigger hypothesis_assessment_immutable before update or delete on work.hypothesis_assessment
  for each row execute function foundation.deny_canonical_mutation();
create trigger hypothesis_assessment_no_truncate before truncate on work.hypothesis_assessment
  for each statement execute function foundation.deny_canonical_mutation();

-- Typed details of a follow-up. A follow-up without a row here is VERIFY.
create table work.pending_detail (
  pending_id uuid primary key references work.pending(id),
  pending_type text not null check (pending_type in ('VERIFY','DECISION','RESOURCE')),
  reason text check (reason is null or length(btrim(reason)) between 1 and 500),
  options jsonb check (options is null or (jsonb_typeof(options)='array'
                                           and jsonb_array_length(options) between 2 and 10)),
  decider text check (decider is null or length(btrim(decider)) between 1 and 120),
  resource text check (resource is null or length(btrim(resource)) between 1 and 120),
  recorded_at timestamptz not null default clock_timestamp(),
  check ((pending_type='DECISION')=(options is not null and decider is not null and reason is not null)),
  check ((pending_type='RESOURCE')=(resource is not null))
);
create trigger pending_detail_immutable before update or delete on work.pending_detail
  for each row execute function foundation.deny_canonical_mutation();
create trigger pending_detail_no_truncate before truncate on work.pending_detail
  for each statement execute function foundation.deny_canonical_mutation();

-- The option actually chosen when a DECISION follow-up was closed.
create table work.pending_decision (
  pending_id uuid primary key references work.pending_detail(pending_id),
  closure_id uuid not null unique references work.pending_closure(id),
  chosen text not null check (length(btrim(chosen)) between 1 and 200),
  matched_option boolean not null,
  decided_by text check (decided_by is null or length(btrim(decided_by)) between 1 and 120),
  source_interpretation_id uuid not null references foundation.interpretation(id),
  recorded_at timestamptz not null default clock_timestamp()
);
create trigger pending_decision_immutable before update or delete on work.pending_decision
  for each row execute function foundation.deny_canonical_mutation();
create trigger pending_decision_no_truncate before truncate on work.pending_decision
  for each statement execute function foundation.deny_canonical_mutation();

-- Rejects malformed hypothesis updates and decision outcomes at submission,
-- before anything is stored. Claims and follow-ups are immutable, so the
-- existence checks made here stay true.
create function foundation.validate_reasoning()
returns trigger
language plpgsql security invoker set search_path=''
as $body$
declare
  v_i jsonb:=new.interpretation;
  v_u jsonb; v_o jsonb; v_x jsonb;
  v_hyp work.claim%rowtype; v_ev work.claim%rowtype;
  v_site_label text; v_n integer;
  v_seen uuid[]:='{}'; v_id uuid;
begin
  if v_i ? 'hypothesis_updates' then
    if v_i->>'domain' is distinct from 'work'
       or v_i ?| array['facts','claim_review']
       or jsonb_typeof(v_i->'hypothesis_updates') is distinct from 'array'
       or jsonb_array_length(v_i->'hypothesis_updates') not between 1 and 10 then
      raise exception 'hypothesis_updates requires domain work, 1..10 entries, no facts/claim_review'
        using errcode='22023';
    end if;
    for v_u in select x.value from jsonb_array_elements(v_i->'hypothesis_updates') x
    loop
      begin
        v_id:=(v_u->>'hypothesis_claim_id')::uuid;
      exception when others then v_id:=null; end;
      select * into v_hyp from work.claim where id=v_id;
      if jsonb_typeof(v_u) is distinct from 'object' or v_id is null
         or v_hyp.id is null or v_hyp.fact_kind is distinct from 'HYPOTHESIS'
         or v_id=any(v_seen)
         or coalesce(v_u->>'status','') not in ('OPEN','FAVORED','DISCARDED','CONFIRMED')
         or jsonb_typeof(v_u->'rationale') is distinct from 'string'
         or length(btrim(v_u->>'rationale')) not between 1 and 500
         or (v_u ? 'evidence_claims' and (jsonb_typeof(v_u->'evidence_claims') is distinct from 'array'
              or jsonb_array_length(v_u->'evidence_claims')>20))
         or (v_u ? 'evidence_items' and (jsonb_typeof(v_u->'evidence_items') is distinct from 'array'
              or jsonb_array_length(v_u->'evidence_items')>20)) then
        raise exception 'Invalid hypothesis update (existing HYPOTHESIS claim, status, rationale, evidence lists)'
          using errcode='22023';
      end if;
      v_seen:=v_seen||v_id;
      select normalized_label into v_site_label from identity.entity where id=v_hyp.site_id;
      v_n:=0;
      for v_x in select x.value from jsonb_array_elements(coalesce(v_u->'evidence_claims','[]'::jsonb)) x
      loop
        v_ev:=null;
        begin
          select * into v_ev from work.claim where id=(v_x #>> '{}')::uuid;
        exception when others then v_ev:=null; end;
        if v_ev.id is null or v_ev.fact_kind='HYPOTHESIS' or v_ev.site_id<>v_hyp.site_id then
          raise exception 'Hypothesis evidence must be an existing non-hypothesis claim on the same site'
            using errcode='22023';
        end if;
        v_n:=v_n+1;
      end loop;
      for v_x in select x.value from jsonb_array_elements(coalesce(v_u->'evidence_items','[]'::jsonb)) x
      loop
        if not exists(
             select 1 from jsonb_array_elements(
               case when jsonb_typeof(v_i->'items')='array' then v_i->'items' else '[]'::jsonb end) it
              where it.value->>'key'=(v_x #>> '{}')
                and coalesce(it.value->>'kind','') in ('OBSERVATION','ACTION')
                and lower(btrim(it.value->>'site'))=v_site_label) then
          raise exception 'Hypothesis evidence item must be an OBSERVATION/ACTION item of this revision on the same site'
            using errcode='22023';
        end if;
        v_n:=v_n+1;
      end loop;
      if v_u->>'status'<>'OPEN' and v_n=0 then
        raise exception 'Moving a hypothesis requires evidence' using errcode='22023';
      end if;
    end loop;
  end if;

  -- A DECISION is closed only together with the option chosen.
  if jsonb_typeof(v_i->'resolved_pending_ids')='array' then
    for v_x in select x.value from jsonb_array_elements(v_i->'resolved_pending_ids') x
    loop
      begin
        v_id:=(v_x #>> '{}')::uuid;
      exception when others then v_id:=null; end;
      if v_id is not null
         and (select d.pending_type from work.pending_detail d where d.pending_id=v_id)='DECISION'
         and not exists(select 1 from jsonb_array_elements(
               case when jsonb_typeof(v_i->'decision_outcomes')='array'
                    then v_i->'decision_outcomes' else '[]'::jsonb end) o
             where o.value->>'pending_id'=v_id::text) then
        raise exception 'Closing a DECISION requires its decision_outcomes entry'
          using errcode='22023';
      end if;
    end loop;
  end if;
  if v_i ? 'decision_outcomes' then
    v_seen:='{}';
    if v_i->>'domain' is distinct from 'work'
       or jsonb_typeof(v_i->'decision_outcomes') is distinct from 'array'
       or jsonb_array_length(v_i->'decision_outcomes') not between 1 and 25 then
      raise exception 'decision_outcomes requires domain work and 1..25 entries'
        using errcode='22023';
    end if;
    for v_o in select x.value from jsonb_array_elements(v_i->'decision_outcomes') x
    loop
      begin
        v_id:=(v_o->>'pending_id')::uuid;
      exception when others then v_id:=null; end;
      if jsonb_typeof(v_o) is distinct from 'object' or v_id is null or v_id=any(v_seen)
         or (select d.pending_type from work.pending_detail d where d.pending_id=v_id)
            is distinct from 'DECISION'
         or not coalesce(v_i->'resolved_pending_ids','[]'::jsonb) @> jsonb_build_array(v_id::text)
         or jsonb_typeof(v_o->'chosen') is distinct from 'string'
         or length(btrim(v_o->>'chosen')) not between 1 and 200
         or (v_o ? 'decided_by' and (jsonb_typeof(v_o->'decided_by') is distinct from 'string'
              or length(btrim(v_o->>'decided_by')) not between 1 and 120)) then
        raise exception 'Invalid decision outcome (DECISION pending listed in resolved_pending_ids, chosen, decided_by)'
          using errcode='22023';
      end if;
      v_seen:=v_seen||v_id;
    end loop;
  end if;
  return new;
end;
$body$;

create trigger interpretation_validate_reasoning
  before insert on foundation.interpretation
  for each row execute function foundation.validate_reasoning();

-- Items: optional kind and typed follow-ups (013 otherwise unchanged).
create or replace function foundation.validate_items()
returns trigger
language plpgsql security invoker set search_path=''
as $body$
declare
  v_items jsonb; v_item jsonb; v_p jsonb;
  v_keys text[]:='{}'; v_pkeys text[]:='{}'; v_k text; v_t text;
begin
  if not (new.interpretation ? 'items') then return new; end if;
  v_items:=new.interpretation->'items';
  if new.interpretation->>'domain' is distinct from 'work'
     or jsonb_typeof(v_items) is distinct from 'array'
     or jsonb_array_length(v_items) not between 1 and 20 then
    raise exception 'items requires domain work and an array of 1..20 objects'
      using errcode='22023';
  end if;
  if new.interpretation ?| array['facts','pending','claim_review'] then
    raise exception 'items cannot be combined with facts, pending or claim_review'
      using errcode='22023';
  end if;
  for v_item in select x.value from jsonb_array_elements(v_items) x
  loop
    if jsonb_typeof(v_item) is distinct from 'object'
       or jsonb_typeof(v_item->'key') is distinct from 'string'
       or (v_item->>'key') !~ '^[a-z0-9][a-z0-9_-]{0,39}$'
       or (v_item->>'key')=any(v_keys)
       or jsonb_typeof(v_item->'category') is distinct from 'string'
       or length(btrim(v_item->>'category')) not between 1 and 80
       or jsonb_typeof(v_item->'action') is distinct from 'string'
       or length(btrim(v_item->>'action')) not between 1 and 80
       or jsonb_typeof(v_item->'summary') is distinct from 'string'
       or length(btrim(v_item->>'summary')) not between 1 and 500
       or jsonb_typeof(v_item->'site') is distinct from 'string'
       or length(btrim(v_item->>'site')) not between 1 and 120
       or jsonb_typeof(v_item->'unit') is distinct from 'string'
       or length(btrim(v_item->>'unit')) not between 1 and 120
       or (v_item ? 'equipment' and (
             jsonb_typeof(v_item->'equipment') is distinct from 'string'
             or length(btrim(v_item->>'equipment')) not between 1 and 120))
       -- W3b: optional fact kind.
       or (v_item ? 'kind' and coalesce(v_item->>'kind','')
             not in ('OBSERVATION','HYPOTHESIS','ACTION'))
    then
      raise exception 'Invalid item (key, category, action, summary, site, unit, equipment, kind)'
        using errcode='22023';
    end if;
    v_keys:=v_keys||(v_item->>'key');
    if v_item ? 'pending' then
      if jsonb_typeof(v_item->'pending') is distinct from 'array'
         or jsonb_array_length(v_item->'pending')>25 then
        raise exception 'Item pending must be an array of <=25 strings'
          using errcode='22023';
      end if;
      for v_p in select x.value from jsonb_array_elements(v_item->'pending') x
      loop
        -- W3b: a string is a VERIFY follow-up; an object is typed.
        if jsonb_typeof(v_p)='object' then
          v_k:=lower(btrim(coalesce(v_p->>'key','')));
          v_t:=coalesce(v_p->>'type','');
          if jsonb_typeof(v_p->'key') is distinct from 'string'
             or v_t not in ('VERIFY','DECISION','RESOURCE')
             or (v_p ? 'label' and (jsonb_typeof(v_p->'label') is distinct from 'string'
                  or length(btrim(v_p->>'label')) not between 1 and 80))
             or (v_p ? 'reason' and (jsonb_typeof(v_p->'reason') is distinct from 'string'
                  or length(btrim(v_p->>'reason')) not between 1 and 500))
             or (v_t='DECISION' and (
                  jsonb_typeof(v_p->'options') is distinct from 'array'
                  or jsonb_array_length(v_p->'options') not between 2 and 10
                  or exists(select 1 from jsonb_array_elements(v_p->'options') o
                             where jsonb_typeof(o.value)<>'string'
                                or length(btrim(o.value #>> '{}')) not between 1 and 200)
                  or (select count(distinct lower(btrim(o.value #>> '{}')))
                        from jsonb_array_elements(v_p->'options') o)
                     <>jsonb_array_length(v_p->'options')
                  or jsonb_typeof(v_p->'decider') is distinct from 'string'
                  or length(btrim(v_p->>'decider')) not between 1 and 120
                  or length(btrim(coalesce(v_p->>'reason',''))) not between 1 and 500))
             or (v_t<>'DECISION' and (v_p ? 'options' or v_p ? 'decider'))
             or (v_t='RESOURCE' and (jsonb_typeof(v_p->'resource') is distinct from 'string'
                  or length(btrim(v_p->>'resource')) not between 1 and 120))
             or (v_t<>'RESOURCE' and v_p ? 'resource') then
            raise exception 'Invalid typed pending (VERIFY; DECISION needs 2..10 distinct options, decider and reason; RESOURCE needs resource)'
              using errcode='22023';
          end if;
        elsif jsonb_typeof(v_p)='string' then
          v_k:=lower(btrim(v_p #>> '{}'));
        else
          v_k:=null;
        end if;
        if v_k is null or length(v_k) not between 1 and 80
           or v_k=any(v_pkeys) then
          raise exception 'Item pending entries must be distinct 1..80 character keys'
            using errcode='22023';
        end if;
        v_pkeys:=v_pkeys||v_k;
      end loop;
    end if;
  end loop;
  return new;
end;
$body$;

-- Item claims record their kind; a replay with another kind is a conflict.
create or replace function work.apply_item(
  p_event_id uuid,
  p_interpretation_id uuid,
  p_item jsonb,
  p_site_id uuid,
  p_unit_id uuid,
  p_equipment_id uuid default null
) returns table(claim_id uuid, receipt_status text)
language plpgsql security invoker set search_path=''
as $body$
declare
  v_key text:=p_item->>'key';
  v_category text:=btrim(p_item->>'category');
  v_action text:=btrim(p_item->>'action');
  v_summary text:=btrim(p_item->>'summary');
  v_kind text:=p_item->>'kind';
  v_id uuid;
  v_existing work.claim%rowtype;
begin
  if not exists(select 1 from foundation.interpretation i
                 where i.id=p_interpretation_id and i.event_id=p_event_id
                   and i.interpretation->'items' @> jsonb_build_array(p_item))
     or not exists(select 1 from foundation.event e
                    where e.id=p_event_id
                      and e.raw_payload @> '{"synthetic":true}'::jsonb) then
    raise exception 'Item must belong to a synthetic event revision'
      using errcode='22023';
  end if;
  if (select kind from identity.entity where id=p_site_id) is distinct from 'site'
     or (select kind from identity.entity
          where id=p_unit_id and parent_id=p_site_id) is distinct from 'unit'
     or (p_equipment_id is not null and
         (select kind from identity.entity
           where id=p_equipment_id and parent_id=p_unit_id)
           is distinct from 'equipment') then
    raise exception 'Wrong site, unit or equipment scope for item'
      using errcode='22023';
  end if;

  insert into work.claim(
    source_event_id,item_key,repair_category,action_code,summary,
    site_id,unit_id,equipment_id,source_interpretation_id,fact_kind
  ) values (
    p_event_id,v_key,v_category,v_action,v_summary,
    p_site_id,p_unit_id,p_equipment_id,p_interpretation_id,v_kind
  )
  on conflict (source_event_id,item_key) do nothing
  returning id into v_id;
  if v_id is not null then
    return query select v_id,'INTERPRETED'::text;
    return;
  end if;
  select * into v_existing from work.claim
   where source_event_id=p_event_id and item_key=v_key;
  if v_existing.id is null then
    raise exception 'Concurrent item claim needs retry' using errcode='40001';
  end if;
  if v_existing.source_interpretation_id is distinct from p_interpretation_id
     or v_existing.repair_category is distinct from v_category
     or v_existing.action_code is distinct from v_action
     or v_existing.summary is distinct from v_summary
     or v_existing.site_id is distinct from p_site_id
     or v_existing.unit_id is distinct from p_unit_id
     or v_existing.equipment_id is distinct from p_equipment_id
     or v_existing.fact_kind is distinct from v_kind then
    raise exception 'Conflicting Work effect: immutable prior item claim'
      using errcode='23505';
  end if;
  return query select v_existing.id,'DUPLICATE'::text;
end;
$body$;

-- Follow-ups: typed details on open, the chosen option on a DECISION close.
create or replace function work.process_pending_interpretation(
    p_interpretation_id uuid
) returns table(new_pending_count integer,new_resolution_count integer)
language plpgsql security invoker set search_path=''
as $body$
declare
  v_interp foundation.interpretation%rowtype;
  v_origin foundation.event%rowtype;
  v_raw jsonb;
  v_item jsonb;
  v_text text;
  v_key text;
  v_count integer:=0;
  v_closed integer:=0;
  v_resolution_id uuid;
  v_receipt text;
  v_scope jsonb;
  v_pending_id uuid;
  v_outcome jsonb;
  v_closure_id uuid;
  v_options jsonb;
begin
  select * into v_interp from foundation.interpretation
   where id=p_interpretation_id;
  if not found then
    raise exception 'Unknown versioned interpretation' using errcode='22023';
  end if;
  select * into v_origin from foundation.event
   where id=v_interp.event_id and raw_payload @> '{"synthetic":true}'::jsonb;
  if not found then
    raise exception 'Pending pilot requires synthetic Foundation event'
      using errcode='22023';
  end if;
  if v_interp.interpretation->>'domain'<>'work' then
    return query select 0,0;
    return;
  end if;

  v_raw:=v_interp.interpretation->'pending';
  if v_raw is not null then
    if jsonb_typeof(v_raw)<>'array' or jsonb_array_length(v_raw)>25 then
      raise exception 'Invalid pending list (requires array <=25)'
        using errcode='22023';
    end if;
    for v_item in select value from jsonb_array_elements(v_raw)
    loop
      if jsonb_typeof(v_item)<>'string' then
        raise exception 'Pending entries must be strings' using errcode='22023';
      end if;
      v_text:=btrim(v_item #>> '{}');
      v_key:=lower(v_text);
      if length(v_key) not between 1 and 80 then
        raise exception 'Invalid pending key length' using errcode='22023';
      end if;
      insert into work.pending(
        source_event_id,source_interpretation_id,pending_key,pending_label,
        site_label,unit_label,equipment_label
      ) values (
        v_interp.event_id,v_interp.id,v_key,v_text,
        nullif(btrim(v_interp.interpretation #>> '{facts,site}'),''),
        nullif(btrim(v_interp.interpretation #>> '{facts,unit}'),''),
        nullif(btrim(v_interp.interpretation #>> '{facts,equipment}'),'')
      ) on conflict(source_event_id,pending_key) do nothing;
      if found then v_count:=v_count+1; end if;
    end loop;
  end if;

  -- W1: follow-ups declared inside an item inherit that item's scope.
  -- Validated at submission by foundation.validate_items().
  if jsonb_typeof(v_interp.interpretation->'items')='array' then
    for v_scope in select x.value
                     from jsonb_array_elements(v_interp.interpretation->'items') x
    loop
      if jsonb_typeof(v_scope->'pending')='array' then
        for v_item in select value from jsonb_array_elements(v_scope->'pending')
        loop
          -- W3b: typed entries carry their details in work.pending_detail.
          if jsonb_typeof(v_item)='object' then
            v_key:=lower(btrim(v_item->>'key'));
            v_text:=coalesce(nullif(btrim(v_item->>'label'),''),btrim(v_item->>'key'));
          else
            v_text:=btrim(v_item #>> '{}');
            v_key:=lower(v_text);
          end if;
          v_pending_id:=null;
          insert into work.pending(
            source_event_id,source_interpretation_id,pending_key,pending_label,
            site_label,unit_label,equipment_label
          ) values (
            v_interp.event_id,v_interp.id,v_key,v_text,
            nullif(btrim(v_scope->>'site'),''),
            nullif(btrim(v_scope->>'unit'),''),
            nullif(btrim(v_scope->>'equipment'),'')
          ) on conflict(source_event_id,pending_key) do nothing
          returning id into v_pending_id;
          if v_pending_id is not null then
            v_count:=v_count+1;
            if jsonb_typeof(v_item)='object' then
              select coalesce(jsonb_agg(to_jsonb(btrim(o.value #>> '{}')) order by o.ordinality),
                              '[]'::jsonb)
                into v_options
                from jsonb_array_elements(coalesce(v_item->'options','[]'::jsonb))
                     with ordinality o(value,ordinality);
              insert into work.pending_detail(
                pending_id,pending_type,reason,options,decider,resource
              ) values (
                v_pending_id,v_item->>'type',nullif(btrim(v_item->>'reason'),''),
                case when v_item->>'type'='DECISION' then v_options end,
                nullif(btrim(v_item->>'decider'),''),
                nullif(btrim(v_item->>'resource'),'')
              );
            end if;
          end if;
        end loop;
      end if;
    end loop;
  end if;

  v_raw:=v_interp.interpretation->'resolved_pending_ids';
  if v_raw is not null then
    if jsonb_typeof(v_raw)<>'array' or jsonb_array_length(v_raw)>25 then
      raise exception 'Invalid resolved_pending_ids list (requires array <=25)'
        using errcode='22023';
    end if;
    for v_item in select value from jsonb_array_elements(v_raw)
    loop
      if jsonb_typeof(v_item)<>'string' then
        raise exception 'Resolution identifiers must be UUID strings'
          using errcode='22023';
      end if;
      select r.resolution_id,r.receipt_status
        into v_resolution_id,v_receipt
        from work.resolve_pending(
          (v_item #>> '{}')::uuid,v_interp.id
        ) r;
      if v_receipt='RESOLVED' then v_closed:=v_closed+1; end if;
      -- W3b: a DECISION closes with the option actually chosen.
      v_outcome:=null;
      select x.value into v_outcome
        from jsonb_array_elements(
          coalesce(v_interp.interpretation->'decision_outcomes','[]'::jsonb)) x
       where x.value->>'pending_id'=(v_item #>> '{}');
      if (select d.pending_type from work.pending_detail d
           where d.pending_id=(v_item #>> '{}')::uuid)='DECISION' then
        if v_outcome is null then
          raise exception 'Closing a DECISION requires its decision_outcomes entry'
            using errcode='22023';
        end if;
        select d.options into v_options from work.pending_detail d
         where d.pending_id=(v_item #>> '{}')::uuid;
        insert into work.pending_decision(
          pending_id,closure_id,chosen,matched_option,decided_by,
          source_interpretation_id
        ) values (
          (v_item #>> '{}')::uuid,v_resolution_id,btrim(v_outcome->>'chosen'),
          exists(select 1 from jsonb_array_elements_text(v_options) o
                  where lower(o)=lower(btrim(v_outcome->>'chosen'))),
          nullif(btrim(v_outcome->>'decided_by'),''),v_interp.id
        ) on conflict (pending_id) do nothing;
      elsif v_outcome is not null then
        raise exception 'decision_outcomes only applies to DECISION follow-ups'
          using errcode='22023';
      end if;
    end loop;
  end if;
  if jsonb_typeof(v_interp.interpretation->'decision_outcomes')='array'
     and exists(select 1 from jsonb_array_elements(
                  v_interp.interpretation->'decision_outcomes') x
                where not coalesce(v_interp.interpretation->'resolved_pending_ids','[]'::jsonb)
                          @> jsonb_build_array(x.value->>'pending_id')) then
    raise exception 'Every decision outcome must name a pending in resolved_pending_ids'
      using errcode='22023';
  end if;
  return query select v_count,v_closed;
end;
$body$;

-- Closure scope: v1 facts, any v2 item, or the job (fixes the 013 gap).
create or replace function work.resolve_pending(
    p_pending_id uuid,
    p_resolution_interpretation_id uuid
) returns table(resolution_id uuid,receipt_status text)
language plpgsql security invoker set search_path=''
as $body$
declare
  v_pending work.pending%rowtype;
  v_interpretation foundation.interpretation%rowtype;
  v_previous work.pending_closure%rowtype;
  v_new uuid;
  v_site text;
  v_unit text;
  v_equipment text;
begin
  select * into v_pending from work.pending
   where id=p_pending_id;
  if not found then
    raise exception 'Unknown pilot pending' using errcode='22023';
  end if;

  select * into v_interpretation from foundation.interpretation
   where id=p_resolution_interpretation_id;
  if not found
     or v_interpretation.interpretation->>'domain'<>'work'
     or v_interpretation.event_id=v_pending.source_event_id
     or not exists(select 1 from foundation.event e
        where e.id=v_pending.source_event_id
          and e.raw_payload @> '{"synthetic":true}'::jsonb)
     or not exists(select 1 from foundation.event e
        where e.id=v_interpretation.event_id
          and e.raw_payload @> '{"synthetic":true}'::jsonb)
     or jsonb_typeof(v_interpretation.interpretation->'resolved_pending_ids')
       is distinct from 'array'
     or not (
       v_interpretation.interpretation->'resolved_pending_ids'
         @> jsonb_build_array(p_pending_id::text)
     )
  then
    raise exception 'Closure requires distinct synthetic Work evidence and explicit pending id'
      using errcode='22023';
  end if;

  -- Fail closed when scope is incomplete. A site-only event cannot prove
  -- which unit/equipment a later closure applies to.
  v_site:=nullif(lower(btrim(v_pending.site_label)),'');
  v_unit:=nullif(lower(btrim(v_pending.unit_label)),'');
  v_equipment:=nullif(lower(btrim(v_pending.equipment_label)),'');
  -- W3b: the resolving revision names the scope in v1 facts, in any v2
  -- item, or in its job (a job has no equipment).
  if v_site is null or v_unit is null
     or not exists(
       select 1 from (
         select v_interpretation.interpretation->'facts'
          where jsonb_typeof(v_interpretation.interpretation->'facts')='object'
         union all
         select v_interpretation.interpretation->'job'
          where jsonb_typeof(v_interpretation.interpretation->'job')='object'
         union all
         select x.value from jsonb_array_elements(
           case when jsonb_typeof(v_interpretation.interpretation->'items')='array'
                then v_interpretation.interpretation->'items' else '[]'::jsonb end) x
       ) s(sc)
       where nullif(lower(btrim(s.sc->>'site')),'')=v_site
         and nullif(lower(btrim(s.sc->>'unit')),'')=v_unit
         and nullif(lower(btrim(s.sc->>'equipment')),'') is not distinct from v_equipment
     ) then
    raise exception 'Pending closure scope mismatch or incomplete origin: same site/unit/equipment required'
      using errcode='22023';
  end if;

  -- Preserve the existing immutable, idempotent closure semantics.
  insert into work.pending_closure(
    pending_id,resolution_event_id,resolution_interpretation_id,resolution_summary
  ) values(
    p_pending_id,v_interpretation.event_id,v_interpretation.id,
    v_interpretation.interpretation->>'summary'
  )
  on conflict(pending_id) do nothing
  returning id into v_new;
  if v_new is not null then
    return query select v_new,'RESOLVED'::text;
    return;
  end if;

  select * into v_previous from work.pending_closure
   where pending_id=p_pending_id;
  if v_previous.id is null then
    raise exception 'Concurrent resolution requires retry' using errcode='40001';
  end if;
  if v_previous.resolution_interpretation_id is distinct from
      p_resolution_interpretation_id then
    raise exception 'Already resolved with different evidence'
      using errcode='23505';
  end if;
  return query select v_previous.id,'DUPLICATE'::text;
end;
$body$;

-- Processor: hypothesis updates join the atomic items step (016 otherwise unchanged).
create or replace function foundation.process_event(p_event_id uuid)
returns text
language plpgsql security invoker set search_path = ''
as $body$
declare
  v_event foundation.event%rowtype;
  v_state text;
  v_payload jsonb;
  v_site_label text;
  v_unit_label text;
  v_equipment_label text;
  v_site_id uuid;
  v_unit_id uuid;
  v_equipment_id uuid;
  v_claim_id uuid;
  v_receipt text;
  v_result text;
  v_error_state text;
  v_error_message text;
  v_interpretation_id uuid;
  v_interpretation jsonb;
  v_facts jsonb;
  v_items jsonb;
  v_item jsonb;
  v_scopes jsonb:='[]'::jsonb;
  v_missing boolean:=false;
  v_job jsonb;
  v_job_site uuid;
  v_job_unit uuid;
  v_job_id uuid;
  v_upd jsonb;
  v_evidence uuid[];
begin
  select * into v_event from foundation.event where id=p_event_id;
  if not found then
    raise exception 'Unknown source event' using errcode='22023';
  end if;

  -- The automatic route is restricted to synthetic pilot events. Real and
  -- sensitive domain events are not classified by this experimental function.
  if v_event.raw_payload @> '{"synthetic":true}'::jsonb is not true then
    return 'NOT_PILOT';
  end if;

  select p.technical_state into v_state
    from foundation.event_processing p
   where p.event_id=p_event_id for update;
  if not found then
    raise exception 'Missing Foundation technical projection' using errcode='23503';
  end if;
  if v_state='DONE' then return 'DONE'; end if;
  if v_state='INCIDENT' then return 'INCIDENT'; end if;

  update foundation.event_processing
     set technical_state='PROCESSING', attempts=attempts+1,
         lease_until=clock_timestamp()+interval '1 minute'
   where event_id=p_event_id;

  begin
    -- Historical F1 events may already have been manually interpreted.
    if exists (select 1 from work.claim
                where source_event_id=p_event_id) then
      v_result := 'DONE';
    else
      v_payload:=v_event.raw_payload->'work';
      if jsonb_typeof(v_payload) is distinct from 'object' then
        -- For text-only captures, a separate append-only agent
        -- interpretation is the source of Work's structured fields.
        -- Only the latest revision is considered while still pending.
        select i.id,i.interpretation
          into v_interpretation_id,v_interpretation
          from foundation.interpretation i
         where i.event_id=p_event_id
         order by i.revision desc
         limit 1;
        -- W1: a versioned interpretation may carry several typed items.
        -- They resolve and apply atomically: all items or none.
        -- W3a: it may also name its job; the job scope resolves in the
        -- same all-or-nothing step, before any item is applied.
        -- W3b: and assess earlier hypotheses, in the same step.
        if v_interpretation_id is not null
           and v_interpretation->>'domain'='work'
           and (jsonb_typeof(v_interpretation->'items')='array'
                or jsonb_typeof(v_interpretation->'job')='object'
                or jsonb_typeof(v_interpretation->'hypothesis_updates')='array') then
          v_items:=coalesce(v_interpretation->'items','[]'::jsonb);
          v_job:=v_interpretation->'job';
          if jsonb_typeof(v_job)='object' then
            select id into v_job_site from identity.entity
             where kind='site' and parent_id is null
               and normalized_label=lower(btrim(v_job->>'site'));
            if v_job_site is not null then
              select id into v_job_unit from identity.entity
               where kind='unit' and parent_id=v_job_site
                 and normalized_label=lower(btrim(v_job->>'unit'));
            end if;
            if v_job_site is null or v_job_unit is null then
              v_missing:=true;
            end if;
          end if;
          for v_item in select x.value from jsonb_array_elements(v_items) x
          where not v_missing
          loop
            v_site_id:=null; v_unit_id:=null; v_equipment_id:=null;
            v_site_label:=nullif(btrim(v_item->>'site'),'');
            v_unit_label:=nullif(btrim(v_item->>'unit'),'');
            v_equipment_label:=nullif(btrim(v_item->>'equipment'),'');
            select id into v_site_id from identity.entity
             where kind='site' and parent_id is null
               and normalized_label=lower(v_site_label);
            if v_site_id is not null then
              select id into v_unit_id from identity.entity
               where kind='unit' and parent_id=v_site_id
                 and normalized_label=lower(v_unit_label);
            end if;
            if v_unit_id is not null and v_equipment_label is not null then
              select id into v_equipment_id from identity.entity
               where kind='equipment' and parent_id=v_unit_id
                 and normalized_label=lower(v_equipment_label);
            end if;
            if v_site_id is null or v_unit_id is null
               or (v_equipment_label is not null and v_equipment_id is null) then
              v_missing:=true;
              exit;
            end if;
            v_scopes:=v_scopes||jsonb_build_array(jsonb_build_object(
              'item',v_item,'site_id',v_site_id,'unit_id',v_unit_id,
              'equipment_id',v_equipment_id));
          end loop;
          if v_missing then
            v_result:='WAITING_IDENTITY';
          else
            if jsonb_typeof(v_job)='object' then
              v_job_id:=work.apply_job(p_event_id,v_interpretation_id,v_job,
                                       v_job_site,v_job_unit);
            end if;
            for v_item in select x.value from jsonb_array_elements(v_scopes) x
            loop
              select c.claim_id,c.receipt_status into v_claim_id,v_receipt
                from work.apply_item(
                  p_event_id,v_interpretation_id,v_item->'item',
                  (v_item->>'site_id')::uuid,(v_item->>'unit_id')::uuid,
                  (v_item->>'equipment_id')::uuid
                ) c;
              if v_claim_id is null
                 or v_receipt not in ('INTERPRETED','DUPLICATE') then
                raise exception 'Item interpretation did not return a claim'
                  using errcode='P0001';
              end if;
            end loop;
            -- W3b: hypothesis assessments, after this revision's claims exist
            -- so they can cite them as evidence.
            for v_upd in select x.value from jsonb_array_elements(
                coalesce(v_interpretation->'hypothesis_updates','[]'::jsonb)) x
            loop
              select coalesce(array_agg(distinct ev.id),'{}') into v_evidence
                from (
                  select (x.value #>> '{}')::uuid as id
                    from jsonb_array_elements(coalesce(v_upd->'evidence_claims','[]'::jsonb)) x
                  union all
                  select c.id from jsonb_array_elements_text(
                           coalesce(v_upd->'evidence_items','[]'::jsonb)) k
                    join work.claim c on c.source_event_id=p_event_id and c.item_key=k
                ) ev;
              if cardinality(v_evidence)<
                 coalesce(jsonb_array_length(v_upd->'evidence_items'),0) then
                raise exception 'Hypothesis evidence item has no claim in this revision'
                  using errcode='22023';
              end if;
              insert into work.hypothesis_assessment(
                hypothesis_claim_id,status,rationale,evidence_claim_ids,
                source_event_id,source_interpretation_id
              ) values (
                (v_upd->>'hypothesis_claim_id')::uuid,v_upd->>'status',
                btrim(v_upd->>'rationale'),v_evidence,p_event_id,v_interpretation_id
              ) on conflict (hypothesis_claim_id,source_interpretation_id) do nothing;
            end loop;
            v_result:='DONE';
          end if;
        elsif v_interpretation_id is not null
           and v_interpretation->>'domain'='work'
           and jsonb_typeof(v_interpretation->'facts')='object' then
          v_facts:=v_interpretation->'facts';
          v_payload:=jsonb_build_object(
            'category',coalesce(
               nullif(btrim(v_facts->>'category'),''),
               'uncategorized'
            ),
            'action',v_facts->>'action',
            'summary',v_interpretation->>'summary',
            'site',v_facts->>'site',
            'unit',v_facts->>'unit',
            'equipment',v_facts->>'equipment'
          );
        end if;
      end if;
      if v_result is not null then
        null; -- decided by the W1 items branch above
      elsif jsonb_typeof(v_payload) is distinct from 'object' then
        v_result := 'WAITING_INTERPRETATION';
      elsif nullif(btrim(v_payload->>'category'),'') is null
         or nullif(btrim(v_payload->>'action'),'') is null
         or nullif(btrim(v_payload->>'summary'),'') is null then
        v_result := 'WAITING_INTERPRETATION';
      else
        v_site_label:=nullif(btrim(v_payload->>'site'),'');
        v_unit_label:=nullif(btrim(v_payload->>'unit'),'');
        v_equipment_label:=nullif(btrim(v_payload->>'equipment'),'');
        if v_site_label is null or v_unit_label is null then
          -- An incomplete *versioned interpretation* requires another
          -- interpretation revision; entity registration cannot fix
          -- missing labels in an immutable interpretation.
          v_result := case when v_interpretation_id is not null
                            then 'WAITING_INTERPRETATION'
                            else 'WAITING_IDENTITY' end;
        else
          -- NEVER create an identity from an event. Match explicit scope
          -- against previously registered synthetic site/unit/equipment.
          select id into v_site_id from identity.entity
           where kind='site' and parent_id is null
             and normalized_label=lower(v_site_label);

          if v_site_id is not null then
            select id into v_unit_id from identity.entity
             where kind='unit' and parent_id=v_site_id
               and normalized_label=lower(v_unit_label);
          end if;
          if v_unit_id is not null and v_equipment_label is not null then
            select id into v_equipment_id from identity.entity
             where kind='equipment' and parent_id=v_unit_id
               and normalized_label=lower(v_equipment_label);
          end if;

          if v_site_id is null or v_unit_id is null
             or (v_equipment_label is not null and v_equipment_id is null) then
            v_result := 'WAITING_IDENTITY';
          else
            if v_interpretation_id is not null then
              select c.claim_id,c.receipt_status
                into v_claim_id,v_receipt
                from work.apply_versioned(
                  p_event_id,v_interpretation_id,v_site_id,
                  v_unit_id,v_equipment_id
                ) c;
            else
              select c.claim_id,c.receipt_status
                into v_claim_id,v_receipt
                from work.interpret(
                  p_event_id,v_payload->>'category',v_payload->>'action',
                  v_payload->>'summary',v_site_id,v_unit_id,v_equipment_id
                ) c;
            end if;
            if v_claim_id is null
               or v_receipt not in ('INTERPRETED','DUPLICATE') then
              raise exception 'Pilot interpretation did not return a claim'
                using errcode='P0001';
            end if;
            v_result := 'DONE';
          end if;
        end if;
      end if;
    end if;

    update foundation.event_processing
       set technical_state=v_result, lease_until=null,
           incident_reason=null
     where event_id=p_event_id;
    return v_result;
  exception when others then
    -- Store only the PostgreSQL diagnostic, never raw_text or raw_payload.
    -- The exception subtransaction rolls back any partial Work write.
    get stacked diagnostics v_error_state = returned_sqlstate,
                            v_error_message = message_text;
    update foundation.event_processing
       set technical_state='INCIDENT',
           lease_until=null,
           incident_reason=jsonb_build_object(
             'sqlstate',v_error_state,
             'message',left(v_error_message,500)
           )
     where event_id=p_event_id;
    return 'INCIDENT';
  end;
end;
$body$;

-- Receipts: an assessment-only revision is APPLIED / HYPOTHESIS_ASSESSED.
create or replace function work.operational_receipts(
  p_event_id uuid default null,
  p_limit integer default 200
) returns table (
  event_id uuid,
  source_ref text,
  technical_state text,
  interpretation_id uuid,
  interpretation_revision integer,
  domain_status text,
  domain_effect text,
  work_claim_id uuid,
  review_id uuid,
  created_pending_count bigint,
  resolved_pending_count bigint,
  error_sqlstate text,
  error_message text,
  recorded_at timestamptz,
  work_claim_count bigint
)
language plpgsql stable security invoker set search_path=''
as $body$
begin
 if p_limit is null or p_limit not between 1 and 200 then
  raise exception 'Limit must be 1..200' using errcode='22023';
 end if;
 return query
 select e.id,e.source_ref,p.technical_state,
        i.id,i.revision,
        case
          when fr.review_interpretation_id is not null
               or fp.source_interpretation_id is not null
            then 'REJECTED'::text
          when review.id is not null
               or closed.n > 0 or claim.id is not null or job_fx.n > 0
               or hyp_fx.n > 0
            then 'APPLIED'::text
          when opened.n > 0
            then 'RECORDED'::text
          when p.technical_state='INCIDENT'
            then 'INCIDENT'::text
          when p.technical_state='AWAITING_CONFIRMATION'
            then 'AWAITING_CONFIRMATION'::text
          when p.technical_state in (
            'WAITING_INTERPRETATION','WAITING_IDENTITY','QUEUED','PROCESSING'
          ) then 'WAITING'::text
          else 'NO_DOMAIN_EFFECT'::text
        end,
        case
          when fr.review_interpretation_id is not null
            then 'REVIEW_REJECTED'::text
          when fp.source_interpretation_id is not null
            then 'PENDING_OPERATION_REJECTED'::text
          when review.review_kind='CORRECTION'
            then 'CORRECTION_RECORDED'::text
          when review.review_kind='CONTRADICTION'
            then 'CONTRADICTION_RECORDED'::text
          when closed.n>0
            then 'PENDING_RESOLUTION_RECORDED'::text
          when opened.n>0
            then 'PENDING_CREATED'::text
          when claim.id is not null
            then 'WORK_CLAIM_RECORDED'::text
          when job_fx.n>0
            then 'JOB_RECORDED'::text
          when hyp_fx.n>0
            then 'HYPOTHESIS_ASSESSED'::text
          when p.technical_state='INCIDENT'
            then 'TECHNICAL_INCIDENT'::text
          when p.technical_state in (
            'WAITING_INTERPRETATION','WAITING_IDENTITY','AWAITING_CONFIRMATION'
          ) then p.technical_state
          else 'NONE'::text
        end,
        claim.id,review.id,opened.n,closed.n,
        coalesce(fr.sqlstate,fp.sqlstate,p.incident_reason->>'sqlstate'),
        coalesce(fr.error_message,fp.error_message,p.incident_reason->>'message'),
        e.recorded_at,
        coalesce(claim.n,0)
 from foundation.event e
 join foundation.event_processing p on p.event_id=e.id
 left join foundation.interpretation i on i.event_id=e.id
 -- W1: one row per interpretation even when it produced several claims.
 left join lateral (
   select min(c.id::text)::uuid as id,count(*) as n
     from work.claim c
    where c.source_event_id=e.id
      and (
        c.source_interpretation_id=i.id
        or (i.id is null and c.source_interpretation_id is null)
      )
   having count(*)>0
 ) claim on true
 left join work.claim_review review
   on review.review_interpretation_id=i.id
 left join work.claim_review_failure fr
   on fr.review_interpretation_id=i.id
 left join work.pending_failure fp
   on fp.source_interpretation_id=i.id
 left join lateral (
   select count(*) n from work.pending x
   where x.source_interpretation_id=i.id
 ) opened on true
 left join lateral (
   select count(*) n from work.pending_closure x
   where x.resolution_interpretation_id=i.id
 ) closed on true
 -- W3a: job creation, internal state or observed external status.
 left join lateral (
   select (select count(*) from work.job j where j.opened_by_interpretation_id=i.id)
        + (select count(*) from work.job_state s where s.source_interpretation_id=i.id)
        + (select count(*) from work.job_external_status x where x.source_interpretation_id=i.id) n
 ) job_fx on true
 -- W3b: hypothesis assessments.
 left join lateral (
   select count(*) n from work.hypothesis_assessment h
    where h.source_interpretation_id=i.id
 ) hyp_fx on true
 where (p_event_id is null or e.id=p_event_id)
 order by e.recorded_at,e.id,i.revision nulls first
 limit p_limit;
end;
$body$;

-- Read side for W3b. Projections only, rebuildable from the tables above.
create view work.hypothesis_current as
select c.id as hypothesis_claim_id,c.summary,c.repair_category as category,
       s.label as site,u.label as unit,eq.label as equipment,
       coalesce(a.status,'OPEN') as status,a.rationale,
       coalesce((select jsonb_agg(jsonb_build_object('claim_id',e.id,'fact_kind',e.fact_kind,
                                                     'summary',e.summary) order by e.interpreted_at)
                   from work.claim e where e.id=any(a.evidence_claim_ids)),'[]'::jsonb) as evidence,
       a.recorded_at as assessed_at,
       (select count(*) from work.hypothesis_assessment x
         where x.hypothesis_claim_id=c.id) as assessments,
       c.interpreted_at as proposed_at,c.source_event_id
  from work.claim c
  join identity.entity s on s.id=c.site_id
  join identity.entity u on u.id=c.unit_id
  left join identity.entity eq on eq.id=c.equipment_id
  left join lateral (
    select h.status,h.rationale,h.evidence_claim_ids,h.recorded_at
      from work.hypothesis_assessment h
     where h.hypothesis_claim_id=c.id
     order by h.recorded_at desc,h.id desc limit 1) a on true
 where c.fact_kind='HYPOTHESIS';

-- p_status null = live hypotheses (OPEN and FAVORED).
create function work.hypothesis_list(
  p_status text default null, p_site text default null, p_unit text default null
) returns setof work.hypothesis_current
language plpgsql stable security invoker set search_path=''
as $body$
begin
  if p_status is not null and p_status not in ('OPEN','FAVORED','DISCARDED','CONFIRMED','ALL') then
    raise exception 'Unknown hypothesis status %',p_status using errcode='22023';
  end if;
  return query
  select * from work.hypothesis_current h
   where (case when p_status is null then h.status in ('OPEN','FAVORED')
               when p_status='ALL' then true
               else h.status=p_status end)
     and (p_site is null or lower(h.site)=lower(btrim(p_site)))
     and (p_unit is null or lower(h.unit)=lower(btrim(p_unit)))
   order by h.proposed_at,h.hypothesis_claim_id
   limit 200;
end;
$body$;

create view work.pending_typed as
select q.id as pending_id,q.pending_key,q.pending_label,
       coalesce(d.pending_type,'VERIFY') as pending_type,
       case when c.id is null then 'OPEN' else 'RESOLVED' end as status,
       q.site_label as site,q.unit_label as unit,q.equipment_label as equipment,
       d.reason,d.options,d.decider,d.resource,
       dc.chosen,dc.matched_option,dc.decided_by,
       q.source_event_id,q.source_interpretation_id,q.opened_at,
       c.resolution_event_id,c.closed_at
  from work.pending q
  left join work.pending_detail d on d.pending_id=q.id
  left join work.pending_closure c on c.pending_id=q.id
  left join work.pending_decision dc on dc.pending_id=q.id;

create function work.pending_board(
  p_status text default 'OPEN', p_type text default null,
  p_site text default null, p_unit text default null
) returns setof work.pending_typed
language plpgsql stable security invoker set search_path=''
as $body$
begin
  if p_status is not null and p_status not in ('OPEN','RESOLVED','ALL') then
    raise exception 'Status must be OPEN, RESOLVED or ALL' using errcode='22023';
  end if;
  if p_type is not null and p_type not in ('VERIFY','DECISION','RESOURCE') then
    raise exception 'Type must be VERIFY, DECISION or RESOURCE' using errcode='22023';
  end if;
  return query
  select * from work.pending_typed t
   where (p_status is null or p_status='ALL' or t.status=p_status)
     and (p_type is null or t.pending_type=p_type)
     and (p_site is null or lower(btrim(t.site))=lower(btrim(p_site)))
     and (p_unit is null or lower(btrim(t.unit))=lower(btrim(p_unit)))
   order by t.opened_at,t.pending_id
   limit 200;
end;
$body$;

-- Job timeline: hypotheses, assessments, typed follow-ups and decisions.
create or replace function work.job_timeline(p_job_id uuid)
returns table(at timestamptz, entry_kind text, summary text, detail jsonb,
              source_event_id uuid)
language plpgsql stable security invoker set search_path=''
as $body$
declare v_job work.job%rowtype;
begin
  select * into v_job from work.job where id=p_job_id;
  if not found then
    raise exception 'Unknown job' using errcode='22023';
  end if;
  return query
  with job_interp as (
    select i.id from foundation.interpretation i
     where i.interpretation ? 'job'
       and i.interpretation #>> '{job,system}'=v_job.system
       and btrim(i.interpretation #>> '{job,ref}')=v_job.ref
  ), job_pending as (
    select p.* from work.pending p where p.source_interpretation_id in (select id from job_interp)
  )
  select v_job.recorded_at,'job_opened'::text,v_job.title,
         jsonb_build_object('system',v_job.system,'ref',v_job.ref),v_job.opened_by_event_id
  union all
  select s.recorded_at,'internal_state',s.state||coalesce(': '||s.reason,''),
         jsonb_build_object('state',s.state,'reason',s.reason),s.source_event_id
    from work.job_state s where s.job_id=v_job.id
  union all
  select coalesce(x.observed_at,x.recorded_at),'external_status',x.status,
         jsonb_build_object('status',x.status,'changed_by',x.changed_by,
                            'assigned_to',x.assigned_to,'observed_at',x.observed_at),
         x.source_event_id
    from work.job_external_status x where x.job_id=v_job.id
  union all
  -- W3b: hypotheses are their own entry kind, never a work_claim.
  select c.interpreted_at,
         case when c.fact_kind='HYPOTHESIS' then 'hypothesis' else 'work_claim' end,
         c.summary,
         jsonb_build_object('claim_id',c.id,'item_key',c.item_key,'action',c.action_code,
                            'category',c.repair_category,'unit_id',c.unit_id,
                            'equipment_id',c.equipment_id,'fact_kind',c.fact_kind),
         c.source_event_id
    from work.claim c where c.source_interpretation_id in (select id from job_interp)
  union all
  select h.recorded_at,'hypothesis_assessed',h.status||': '||h.rationale,
         jsonb_build_object('hypothesis_claim_id',h.hypothesis_claim_id,'status',h.status,
                            'evidence_claim_ids',to_jsonb(h.evidence_claim_ids)),
         h.source_event_id
    from work.hypothesis_assessment h
   where h.source_interpretation_id in (select id from job_interp)
      or h.hypothesis_claim_id in (select c.id from work.claim c
                                    where c.source_interpretation_id in (select id from job_interp))
  union all
  select p.opened_at,'pending_opened',p.pending_label,
         jsonb_build_object('pending_id',p.id,'site',p.site_label,'unit',p.unit_label,
                            'equipment',p.equipment_label,
                            'pending_type',coalesce(d.pending_type,'VERIFY'),'reason',d.reason,
                            'options',d.options,'decider',d.decider,'resource',d.resource),
         p.source_event_id
    from job_pending p left join work.pending_detail d on d.pending_id=p.id
  union all
  select pc.closed_at,'pending_closed',pc.resolution_summary,
         jsonb_build_object('pending_id',pc.pending_id,'chosen',dc.chosen,
                            'matched_option',dc.matched_option,'decided_by',dc.decided_by),
         pc.resolution_event_id
    from work.pending_closure pc
    left join work.pending_decision dc on dc.pending_id=pc.pending_id
   where pc.pending_id in (select id from job_pending)
  order by 1,2;
end;
$body$;

-- Facts views exclude hypotheses (008/002 otherwise unchanged).
create or replace function work.current_claims(
  p_site text default null,
  p_unit text default null,
  p_equipment text default null
) returns table (
  target_claim_id uuid,
  current_claim_id uuid,
  current_correction_id uuid,
  current_state text,
  current_category text,
  current_action text,
  current_summary text,
  site text,
  unit text,
  equipment text,
  active_contradictions bigint,
  total_review_events bigint
)
language sql stable security invoker set search_path=''
as $body$
select base.id,coalesce(curr.review_claim_id,base.id),curr.id,
  case when coalesce(active_conflicts.n,0)>0 then 'DISPUTED'::text
       when curr.id is not null then 'CORRECTED'::text
       else 'ORIGINAL'::text end,
  effective.repair_category,effective.action_code,effective.summary,
  s.label,u.label,eq.label,
  coalesce(active_conflicts.n,0)::bigint,
  (select count(*) from work.claim_review all_reviews
    where all_reviews.target_claim_id=base.id)
from work.claim base
join identity.entity s on s.id=base.site_id
join identity.entity u on u.id=base.unit_id
left join identity.entity eq on eq.id=base.equipment_id
left join lateral (
 select r.id,r.review_claim_id
 from work.claim_review r
 where r.target_claim_id=base.id and r.review_kind='CORRECTION'
 order by r.recorded_at desc,r.id desc limit 1
) curr on true
join work.claim effective
 on effective.id=coalesce(curr.review_claim_id,base.id)
left join lateral (
 select count(*) as n from work.claim_review conflict
 where conflict.target_claim_id=base.id
   and conflict.review_kind='CONTRADICTION'
   and conflict.prior_correction_id is not distinct from curr.id
) active_conflicts on true
where not exists(
 select 1 from foundation.interpretation i
 where i.id=base.source_interpretation_id
   and i.interpretation ? 'claim_review'
)
-- W3b: a hypothesis is never presented as a fact (see work.hypothesis_list).
and base.fact_kind is distinct from 'HYPOTHESIS'
and (p_site is null or s.normalized_label=lower(btrim(p_site)))
and (p_unit is null or u.normalized_label=lower(btrim(p_unit)))
and (p_equipment is null
  or eq.normalized_label=lower(btrim(p_equipment)))
order by base.interpreted_at,base.id
limit 200;
$body$;

create or replace function work.history(
    p_site_label text,
    p_unit_label text,
    p_equipment_label text default null
) returns table(
    source_event_id uuid, category text, action text, summary text,
    site text, unit text, equipment text, original_text text,
    event_recorded_at timestamptz, interpreted_at timestamptz
)
language sql stable security invoker set search_path = ''
as $body$
select e.id, c.repair_category, c.action_code, c.summary,
       s.label,u.label,eq.label,e.raw_text,e.recorded_at,c.interpreted_at
from work.claim c
join foundation.event e on e.id=c.source_event_id
join identity.entity s on s.id=c.site_id and s.kind='site'
join identity.entity u on u.id=c.unit_id and u.kind='unit'
left join identity.entity eq on eq.id=c.equipment_id and eq.kind='equipment'
where s.normalized_label=lower(btrim(p_site_label))
  and u.normalized_label=lower(btrim(p_unit_label))
  and (p_equipment_label is null or eq.normalized_label=lower(btrim(p_equipment_label)))
  -- W3b: hypotheses are read with work.hypothesis_list, never as history.
  and c.fact_kind is distinct from 'HYPOTHESIS'
order by e.recorded_at,e.id;
$body$;

-- Bootstrap: reasoning contract, open hypotheses and decisions, typed follow-ups.
create or replace function foundation.bootstrap()
returns jsonb
language plpgsql stable security invoker set search_path=''
as $body$
declare
  v_contract jsonb;
  v_state jsonb;
begin
  v_contract:=jsonb_build_object(
    'owner_language','es',
    'data_policy','SYNTHETIC ONLY until the owner authorizes gate W6. Every capture must include raw_payload {"synthetic":true}.',
    'capture',jsonb_build_object(
      'call','select * from foundation.capture_event_internal(p_source_kind, p_source_ref, p_raw_text, p_raw_payload, p_occurred_at, p_verified_agent_id);',
      'rules',jsonb_build_array(
        'Capture the original text exactly; never put your interpretation inside the capture.',
        '(verified_agent_id, source_kind, source_ref) is the idempotency key: a replay returns DUPLICATE, different content under the same ref is refused (23505).',
        'occurred_at = when it happened (for example the message time), not when you capture it; null if unknown.')),
    'interpret',jsonb_build_object(
      'call','select * from foundation.submit_interpretation(p_event_id, p_submission_ref, p_reported_agent, p_interpretation jsonb);',
      'rules',jsonb_build_array(
        'Interpretations are append-only revisions that point to the event; never edit the event.',
        'submission_ref is your idempotency key for that revision.',
        'Several facts in one capture: use items (v2). One fact: facts (v1) is still accepted.',
        'Give every item a kind: OBSERVATION (seen or said), HYPOTHESIS (a possible cause; never a fact), ACTION (done).',
        'Never invent a site, unit or equipment. If the scope is ambiguous, declare it (v1 facts.scope_status=AMBIGUOUS with scope_candidates) or name the alias; the server asks the owner.',
        'Do not add pending to an ambiguous revision; add them in the revision that names the scope.'),
      'v2_items_example',jsonb_build_object(
        'domain','work','summary','Short summary of the whole capture',
        'items',jsonb_build_array(
          jsonb_build_object('key','symptom-hot-water','category','plumbing','action','report_symptom',
            'summary','Water does not get hot enough','site','Fictional Site','unit','9Z','equipment','Water heater',
            'kind','OBSERVATION','pending',jsonb_build_array('measure_outlet_temperature')),
          jsonb_build_object('key','thermostat-raised','category','plumbing','action','adjust_thermostat',
            'summary','Thermostat raised yesterday','site','Fictional Site','unit','9Z','equipment','Water heater',
            'kind','ACTION'))),
      'v1_ambiguous_example',jsonb_build_object(
        'domain','work','summary','Heater filter changed, scope unclear',
        'facts',jsonb_build_object('category','plumbing','action','replace_filter','scope_status','AMBIGUOUS',
          'scope_candidates',jsonb_build_array('Site / Unit / Heater A','Site / Unit / Heater B'),
          'confirmation_question','Which heater?')),
      'close_pending','Add "resolved_pending_ids": ["<pending uuid>"] in a revision of a DIFFERENT event that evidences the closure and names the same site/unit/equipment (in facts, an item, or the job).'),
    'reasoning',jsonb_build_object(
      'hypotheses','An item with kind HYPOTHESIS starts OPEN. current_claims and history never list hypotheses.',
      'assess','Move a hypothesis in a later revision: "hypothesis_updates": [{"hypothesis_claim_id":"<uuid>","status":"OPEN|FAVORED|DISCARDED|CONFIRMED","rationale":"...","evidence_claims":["<claim uuid>"],"evidence_items":["<item key of this revision>"]}]. Any status but OPEN needs at least one OBSERVATION/ACTION evidence on the same site.',
      'typed_pending','An item pending may be a string (VERIFY) or an object: {"key":"...","type":"VERIFY"} | {"key":"...","type":"DECISION","options":["A","B","C"],"decider":"who decides","reason":"why it waits"} | {"key":"...","type":"RESOURCE","resource":"tall ladder","reason":"..."}.',
      'decide','Close a DECISION with resolved_pending_ids plus "decision_outcomes": [{"pending_id":"<uuid>","chosen":"the option chosen","decided_by":"..."}]. A choice outside the options is kept with matched_option=false.',
      'read',jsonb_build_array(
        'select * from work.hypothesis_list(status, site, unit);  -- status null = OPEN and FAVORED',
        'select * from work.pending_board(status, type, site, unit);  -- typed follow-ups and decisions')),
    'read',jsonb_build_array(
      'select * from foundation.confirmation_inbox(''OPEN'');  -- questions waiting for the owner',
      'select * from work.pending_list(''OPEN'', site, unit, equipment);',
      'select * from work.current_claims(site, unit, equipment);',
      'select * from work.history(site, unit, equipment);',
      'select * from work.operational_receipts(event_id, 200);',
      'select * from work.claim_state_at(root_claim_id, as_of);',
      'select * from foundation.interpretation_history(event_id);',
      'select * from identity.resolve_mention(kind, mention, site, unit);'),
    'jobs',jsonb_build_object(
      'rule','A ticket is a job keyed by (system, ref): every screenshot of the same ticket names the same job. Jobs without a ticket use system "internal" and a stable ref you choose.',
      'envelope','Add "job": {"system":"buildium","ref":"<ticket #>","title":"...","site":"...","unit":"...","state":{"state":"OPEN|SCHEDULED|IN_PROGRESS|WAITING|DONE|CANCELLED","reason":"required for WAITING"},"external_status":{"status":"New","changed_by":"...","assigned_to":"...","observed_at":"<timestamp>"}} next to (or instead of) items.',
      'separation','external_status records what the client''s platform shows; it never changes the internal state.',
      'read',jsonb_build_array(
        'select * from work.job_list(state, site, unit);  -- state null = all open (not DONE/CANCELLED)',
        'select * from work.job_timeline(job_id);',
        'select * from work.find_job(system, ref);')),
    'identity',jsonb_build_object(
      'nodes','site, unit, equipment, person, organization. Places are unique by name within their parent; people and organizations are NOT (homonyms): they are identified by phone/email.',
      'resolve',jsonb_build_array(
        'select * from identity.resolve_identifier(''phone'', value);  -- strongest key',
        'select * from identity.resolve_mention(kind, mention, site, unit);  -- names and aliases (weak)',
        'select * from identity.neighbors(entity_id, depth, predicates);  -- graph, depth 1..3'),
      'write',jsonb_build_array(
        'identity.register_party(kind, label, identifiers, basis, source_event_id)  -- needs >=1 phone/email; basis source_document|owner_stated',
        'identity.assert_relation(subject, predicate, object, basis, source_event_id, valid_from)  -- basis source_document|owner_stated',
        'identity.propose_entity(kind, label, parent, identifiers, source_event_id, proposed_by)  -- anything inferred or without identifiers',
        'identity.propose_relation(subject, predicate, object, source_event_id, proposed_by, valid_from)  -- anything inferred',
        'identity.decide_proposal(proposal_id, owner_confirmation_event_id)',
        'identity.end_relation(relation_id, valid_to, reason, source_event_id)'),
      'predicates','tenant_of person->unit; works_for person->organization; coordinates_for person->organization; manages organization->site; above unit->unit',
      'owner_confirmation','Ask the owner the proposal question. Capture the verbatim answer with source_kind owner_confirmation and raw_payload {"synthetic":true,"owner_confirmation":{"proposal_id":"<id>","answer":"YES|NO|UNSURE"}}; then call decide_proposal. Only a clear YES/NO decides; UNSURE keeps it open. The owner''s clear YES is sufficient evidence.',
      'proposals_inbox','select * from identity.proposal_inbox(''OPEN'');'),
    'technical_states',jsonb_build_object(
      'WAITING_INTERPRETATION','No usable interpretation yet: interpret it.',
      'WAITING_IDENTITY','Scope not registered: do not invent it; tell the owner.',
      'AWAITING_CONFIRMATION','Question open in confirmation_inbox: ask the owner, then submit a revision with the answer.',
      'INCIDENT','Technical failure; see incident_reason. Never mark it REJECTED.',
      'DONE','Applied.')
  );

  select jsonb_build_object(
    'generated_at',clock_timestamp(),
    'events_by_state',coalesce((
      select jsonb_object_agg(s.technical_state,s.n)
        from (select technical_state,count(*) n
                from foundation.event_processing group by 1) s),'{}'::jsonb),
    'totals',jsonb_build_object(
      'events',(select count(*) from foundation.event),
      'work_claims',(select count(*) from work.claim),
      'open_pending',(select count(*) from work.pending p
                       where not exists(select 1 from work.pending_closure c
                                         where c.pending_id=p.id)),
      'open_confirmations',(select count(*) from foundation.confirmation
                             where status='OPEN'),
      'open_proposals',(select count(*) from identity.proposal where status='OPEN'),
      'open_jobs',(select count(*) from work.job_current
                    where internal_state not in ('DONE','CANCELLED')),
      'open_hypotheses',(select count(*) from work.hypothesis_current
                          where status in ('OPEN','FAVORED')),
      'open_decisions',(select count(*) from work.pending_typed
                         where status='OPEN' and pending_type='DECISION'),
      'needs_agent',(select count(*) from foundation.event_processing
                      where technical_state in ('QUEUED','WAITING_INTERPRETATION',
                        'WAITING_IDENTITY','AWAITING_CONFIRMATION','INCIDENT'))),
    'lists_note','Lists are capped: open_confirmations and open_proposals 50 oldest first; open_pending and open_jobs 50 newest first; needs_agent 20 newest first. Hypotheses are counted only: read them with work.hypothesis_list. Compare with totals.',
    'open_jobs',coalesce((
      select jsonb_agg(to_jsonb(j) order by j.last_change desc)
        from (select job_id,system,ref,title,site,unit,internal_state,
                     internal_reason,external_status,last_change
                from work.job_current
               where internal_state not in ('DONE','CANCELLED')
               order by last_change desc limit 50) j),'[]'::jsonb),
    'open_proposals',coalesce((
      select jsonb_agg(to_jsonb(p) order by p.opened_at)
        from (select proposal_id,proposal_kind,question,source_event_id,proposed_by,opened_at
                from identity.proposal_inbox('OPEN') limit 50) p),'[]'::jsonb),
    'open_confirmations',coalesce((
      select jsonb_agg(to_jsonb(c) order by c.opened_at)
        from (select confirmation_id,event_id,source_ref,question,candidates,
                     detected_by,opened_revision,opened_at
                from foundation.confirmation_inbox('OPEN') limit 50) c),'[]'::jsonb),
    'open_pending',coalesce((
      select jsonb_agg(to_jsonb(p) order by p.opened_at desc)
        from (select l.pending_id,l.pending_key,l.pending_type,l.site,l.unit,l.equipment,
                     l.reason,l.options,l.decider,l.resource,l.source_event_id,l.opened_at
                from work.pending_typed l
               where l.status='OPEN'
               order by l.opened_at desc limit 50) p),'[]'::jsonb),
    'needs_agent',coalesce((
      select jsonb_agg(to_jsonb(x) order by x.recorded_at desc)
        from (select e.id event_id,e.source_kind,e.source_ref,e.recorded_at,
                     p.technical_state,p.attempts,p.incident_reason,
                     (select max(i.revision) from foundation.interpretation i
                       where i.event_id=e.id) latest_revision,
                     left(e.raw_text,300) text_excerpt
                from foundation.event e
                join foundation.event_processing p on p.event_id=e.id
               where p.technical_state in ('QUEUED','WAITING_INTERPRETATION',
                       'WAITING_IDENTITY','AWAITING_CONFIRMATION','INCIDENT')
               order by e.recorded_at desc limit 20) x),'[]'::jsonb),
    'recent_events',coalesce((
      select jsonb_agg(to_jsonb(r) order by r.recorded_at desc)
        from (select e.id event_id,e.source_kind,e.source_ref,e.recorded_at,
                     p.technical_state,
                     (select count(*) from work.claim c
                       where c.source_event_id=e.id) work_claims
                from foundation.event e
                join foundation.event_processing p on p.event_id=e.id
               order by e.recorded_at desc limit 10) r),'[]'::jsonb)
  ) into v_state;

  return jsonb_build_object(
    'system','Ariel OS Beta 4','protocol','ariel-os','protocol_version',2,
    'contract',v_contract,'state',v_state);
end;
$body$;

revoke all on work.hypothesis_assessment, work.pending_detail, work.pending_decision,
  work.hypothesis_current, work.pending_typed
  from public,anon,authenticated,service_role;
revoke all on function foundation.validate_reasoning()
  from public,anon,authenticated,service_role;
revoke all on function foundation.validate_items()
  from public,anon,authenticated,service_role;
revoke all on function work.apply_item(uuid,uuid,jsonb,uuid,uuid,uuid)
  from public,anon,authenticated,service_role;
revoke all on function work.process_pending_interpretation(uuid)
  from public,anon,authenticated,service_role;
revoke all on function work.resolve_pending(uuid,uuid)
  from public,anon,authenticated,service_role;
revoke all on function foundation.process_event(uuid)
  from public,anon,authenticated,service_role;
revoke all on function work.operational_receipts(uuid,integer)
  from public,anon,authenticated,service_role;
revoke all on function work.hypothesis_list(text,text,text)
  from public,anon,authenticated,service_role;
revoke all on function work.pending_board(text,text,text,text)
  from public,anon,authenticated,service_role;
revoke all on function work.job_timeline(uuid)
  from public,anon,authenticated,service_role;
revoke all on function work.current_claims(text,text,text)
  from public,anon,authenticated,service_role;
revoke all on function work.history(text,text,text)
  from public,anon,authenticated,service_role;
revoke all on function foundation.bootstrap()
  from public,anon,authenticated,service_role;
