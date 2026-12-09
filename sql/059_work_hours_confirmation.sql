-- Canonical migration 059 / Work hours: explicit realtime reports and atomic confirmation receipt.
-- AJ-01: no confirmation for unambiguous arrival/departure reports at the actual
-- message time. Existing estimates remain pending; no historical backfill.
alter table work.time_mark add column auto_accepted boolean not null default false,
  add constraint time_mark_auto_message_only check (not auto_accepted or origin='MESSAGE_TIME');

-- Retain existing view columns and append the authorization flag. Rejection
-- overrides automatic acceptance; explicit confirmation remains separate evidence.
create or replace view work.time_mark_status as
select m.id,m.visit_id,m.kind,m.at,m.origin,m.basis,m.source_event_id,m.source_interpretation_id,m.recorded_at,
       case when d.decision='REJECTED' then 'REJECTED'
            when m.origin='STATED' or d.decision='CONFIRMED' or m.auto_accepted then 'COUNTED'
            else 'PENDING' end as standing,
       d.owner_confirmation_event_id,d.recorded_at as decided_at,m.auto_accepted
  from work.time_mark m left join work.time_mark_decision d on d.time_mark_id=m.id;

create or replace function foundation.validate_time_marks()
returns trigger
language plpgsql security invoker set search_path=''
as $body$
declare v_m jsonb; v_seen text[]:='{}'; v_k text; v_at timestamptz; v_state text;
        v_arr jsonb:='{}'::jsonb; v_dep jsonb:='{}'::jsonb;
begin
  if not (new.interpretation ? 'time_marks') then return new; end if;
  if new.interpretation->>'domain' is distinct from 'work'
     or jsonb_typeof(new.interpretation->'job') is distinct from 'object'
     or new.interpretation ?| array['facts','claim_review']
     or jsonb_typeof(new.interpretation->'time_marks') is distinct from 'array'
     or jsonb_array_length(new.interpretation->'time_marks') not between 1 and 10 then
    raise exception 'time_marks requires domain work, a job and 1..10 marks (no facts/claim_review)'
      using errcode='22023';
  end if;
  for v_m in select x.value from jsonb_array_elements(new.interpretation->'time_marks') x
  loop
    v_k:=(v_m->>'visit_key')||'/'||(v_m->>'kind');
    if jsonb_typeof(v_m) is distinct from 'object'
       or jsonb_typeof(v_m->'visit_key') is distinct from 'string'
       or (v_m->>'visit_key') !~ '^[a-z0-9][a-z0-9_-]{0,39}$'
       or coalesce(v_m->>'kind','') not in ('ARRIVAL','DEPARTURE')
       or coalesce(v_m->>'origin','') not in ('STATED','INFERRED','MESSAGE_TIME')
       or jsonb_typeof(v_m->'at') is distinct from 'string'
       or (v_m ? 'basis' and (jsonb_typeof(v_m->'basis') is distinct from 'string'
            or length(btrim(v_m->>'basis')) not between 1 and 300))
       or (v_m->>'origin'<>'STATED' and not v_m ? 'basis')
       or v_k=any(v_seen) then
      raise exception 'Invalid time mark (visit_key, kind, at, origin; basis unless STATED; one per visit and kind)'
        using errcode='22023';
    end if;
    v_seen:=v_seen||v_k;
    begin
      v_at:=(v_m->>'at')::timestamptz;
    exception when others then
      raise exception 'time mark "at" must be a timestamp' using errcode='22023';
    end;
    if v_m ? 'direct_report' and jsonb_typeof(v_m->'direct_report') is distinct from 'boolean' then
      raise exception 'direct_report must be boolean' using errcode='22023';
    end if;
    if v_m->'direct_report'='true'::jsonb and (v_m->>'origin'<>'MESSAGE_TIME'
       or jsonb_array_length(new.interpretation->'time_marks')<>1
       or not exists(select 1 from foundation.event e where e.id=new.event_id and e.occurred_at=v_at)) then
      raise exception 'direct_report needs one MESSAGE_TIME mark at the captured event timestamp' using errcode='22023';
    end if;
    select c.state into v_state from work.visit_current c
     where c.job_system=new.interpretation #>> '{job,system}'
       and c.job_ref=btrim(new.interpretation #>> '{job,ref}')
       and c.visit_key=v_m->>'visit_key';
    if v_state is null and (new.interpretation #>> '{visit,key}') is distinct from (v_m->>'visit_key') then
      raise exception 'Time mark names an unknown visit %',v_m->>'visit_key' using errcode='22023';
    end if;
    if v_state='CANCELLED' then
      raise exception 'Visit % was cancelled; it has no time on site',v_m->>'visit_key' using errcode='22023';
    end if;
    if v_m->>'kind'='ARRIVAL' then
      v_arr:=v_arr||jsonb_build_object(v_m->>'visit_key',v_at);
    else
      v_dep:=v_dep||jsonb_build_object(v_m->>'visit_key',v_at);
    end if;
  end loop;
  if exists(select 1 from jsonb_each_text(v_arr) a join jsonb_each_text(v_dep) d on d.key=a.key
             where d.value::timestamptz<=a.value::timestamptz
                or d.value::timestamptz-a.value::timestamptz>interval '24 hours') then
    raise exception 'Departure must follow arrival within 24 h' using errcode='22023';
  end if;
  return new;
end;
$body$;


create or replace function work.apply_time_marks(
  p_event_id uuid, p_interpretation_id uuid, p_job_id uuid, p_marks jsonb
) returns integer
language plpgsql security invoker set search_path=''
as $body$
declare v_m jsonb; v_visit uuid; v_n integer:=0; v_direct boolean; v_at timestamptz; v_occurred timestamptz;
begin
  if not exists(select 1 from foundation.interpretation i
                 where i.id=p_interpretation_id and i.event_id=p_event_id
                   and i.interpretation->'time_marks'=p_marks) then
    raise exception 'Time marks must belong to the revision being applied' using errcode='22023';
  end if;
  select occurred_at into v_occurred from foundation.event where id=p_event_id;
  for v_m in select x.value from jsonb_array_elements(p_marks) x
  loop
    select id into v_visit from work.visit where job_id=p_job_id and visit_key=v_m->>'visit_key';
    if v_visit is null then
      raise exception 'Time mark names an unknown visit %',v_m->>'visit_key' using errcode='22023';
    end if;
    v_at := (v_m->>'at')::timestamptz;
    v_direct := coalesce(v_m->'direct_report'='true'::jsonb,false);
    if v_direct and (v_m->>'origin'<>'MESSAGE_TIME' or v_occurred is null
       or v_at<>v_occurred or jsonb_array_length(p_marks)<>1) then
      raise exception 'direct_report needs one MESSAGE_TIME mark at the captured event timestamp' using errcode='22023';
    end if;
    -- A direct report is not permission to replace an already counted, different time.
    if v_direct and exists(select 1 from work.time_mark_status s
        where s.visit_id=v_visit and s.kind=v_m->>'kind' and s.standing='COUNTED' and s.at<>v_at) then
      v_direct:=false;
    end if;
    insert into work.time_mark(visit_id,kind,at,origin,basis,source_event_id,source_interpretation_id,auto_accepted)
    values (v_visit,v_m->>'kind',(v_m->>'at')::timestamptz,v_m->>'origin',
            nullif(btrim(v_m->>'basis'),''),p_event_id,p_interpretation_id,v_direct)
    on conflict (visit_id,kind,source_interpretation_id) do nothing;
    if found then v_n:=v_n+1; end if;
  end loop;
  return v_n;
end;
$body$;


create or replace function work.decide_time_mark(p_time_mark_id uuid, p_confirmation_event_id uuid)
returns text
language plpgsql security invoker set search_path=''
as $body$
declare v_m work.time_mark%rowtype; v_e foundation.event%rowtype; v_d work.time_mark_decision%rowtype;
        v_answer text;
begin
  select * into v_m from work.time_mark where id=p_time_mark_id;
  if not found then
    raise exception 'Unknown time mark' using errcode='22023';
  end if;
  if v_m.origin='STATED' then
    raise exception 'A stated time needs no confirmation' using errcode='22023';
  end if;
  select * into v_e from foundation.event where id=p_confirmation_event_id;
  if not found or v_e.source_kind<>'owner_confirmation'
     or not foundation.event_admitted(v_e.raw_payload)
     or not exists(select 1 from foundation.event src where src.id=v_m.source_event_id
         and foundation.event_admitted(src.raw_payload)
         and (src.raw_payload->>'pilot') is not distinct from (v_e.raw_payload->>'pilot'))
     or v_e.raw_payload #>> '{owner_confirmation,time_mark_id}' is distinct from p_time_mark_id::text
     or nullif(btrim(v_e.raw_text),'') is null then
    raise exception 'Decision needs an owner_confirmation event (verbatim answer) for this time mark'
      using errcode='22023';
  end if;
  select * into v_d from work.time_mark_decision where time_mark_id=p_time_mark_id;
  if v_d.time_mark_id is not null then
    if v_d.owner_confirmation_event_id=p_confirmation_event_id then
      return 'DUPLICATE';
    end if;
    raise exception 'Time mark already decided with different evidence' using errcode='23505';
  end if;
  v_answer:=v_e.raw_payload #>> '{owner_confirmation,answer}';
  if v_answer is distinct from 'YES' and v_answer is distinct from 'NO' then
    raise exception 'Only a clear YES or NO decides; the time mark stays pending'
      using errcode='22023';
  end if;
  insert into work.time_mark_decision(time_mark_id,decision,owner_confirmation_event_id)
  values (p_time_mark_id,case v_answer when 'YES' then 'CONFIRMED' else 'REJECTED' end,
          p_confirmation_event_id);
  update foundation.event_processing
     set technical_state='DONE',lease_until=null
   where event_id=p_confirmation_event_id
     and technical_state in ('QUEUED','WAITING_INTERPRETATION');
  return case v_answer when 'YES' then 'CONFIRMED' else 'REJECTED' end;
end;
$body$;


-- Work contract: explicit owner evidence not synthetic by default. Preserve the
-- original provenance; direct_report is an authorization, not a new origin.
update foundation.capability set contract=jsonb_build_object(
 'envelope','Add time_marks [{ "visit_key":"v1","kind":"ARRIVAL|DEPARTURE","at":"<timestamp>","origin":"STATED|INFERRED|MESSAGE_TIME","basis":"why","direct_report":true }] next to job (and visit if new). direct_report optional; basis required unless STATED.',
 'rules',jsonb_build_array(
 'STATED only for an explicit owner time. MESSAGE_TIME + direct_report:true ONLY when owner explicitly reports arriving/leaving now, visit unequivocal and at=event.occurred_at (actual message time, not capture time). No ETA, ambiguous scope or historical guess. Otherwise omit direct_report. INFERRED for ETA/deductions, pending.',
 'Only STATED, authorized direct reports and confirmed marks count. A conflicting direct report stays pending; another explicit owner time is a new STATED mark. Check work.time_mark_inbox and work.visit_hours; report pending instead of claiming counted.',
 'For YES/NO/UNSURE capture verbatim source_kind owner_confirmation, raw_payload {"pilot":"W6","owner_confirmation":{"time_mark_id":"<id>","answer":"YES|NO|UNSURE"}} (synthetic fixtures only use synthetic:true instead of pilot). Connector applies YES/NO in the same call; check confirmation.decision. For fallback work.decide_time_mark(time_mark_id,event_id).',
 'Hours are time on site, not travel; no rounding or manually entered duration. Read work.visit_hours for the job. No automatic invoice approval.'))
where area='work.hours';

create or replace function public.ariel_os_connector(p_key text, p_action text, p_args jsonb default '{}'::jsonb)
returns jsonb
language plpgsql security definer set search_path='' as $f$
declare
  v_key foundation.connector_key; v_out jsonb; v_fn text; v_state text; v_msg text; v_hint text; v_detail text;
  v_args jsonb := coalesce(p_args,'{}'::jsonb); v_limit int; v_rel text; v_where text := '';
  v_capture foundation.event%rowtype; v_mark uuid; v_confirmation text; v_decision text; v_confirm_error text;
begin
  if p_key is null or p_key !~ '^[a-f0-9]{64}$' then
    return jsonb_build_object('status','denied','reason','private connector URL required');
  end if;
  select * into v_key from foundation.connector_key
   where key_sha256=sha256(convert_to(p_key,'UTF8')) and revoked_at is null;
  if not found then
    return jsonb_build_object('status','denied','reason','invalid or revoked connector URL');
  end if;
  update foundation.connector_key set last_used_at=clock_timestamp() where id=v_key.id;

  begin
    case p_action
    when 'ping' then
      return jsonb_build_object('status','ok');
    when 'bootstrap' then
      v_out := jsonb_build_object('status','ok',
        'probe', public.ariel_os_probe(),
        'bootstrap', foundation.bootstrap(),
        'connector', jsonb_build_object(
          'agent_id', v_key.agent_id,
          'label', v_key.label,
          'how', 'index(domain) for the domain the conversation touches; contract(area) before writing: it lists the exact signatures. call(fn,args) runs any function a contract names (reads too), with the contract''s names or the exact ones. read(rel) is only for views and tables. capture_event_internal gets this agent_id automatically.'));
    when 'index' then
      v_out := jsonb_build_object('status','ok','result',
        case when nullif(v_args->>'domain','') is null then foundation.index()
             else foundation.index(v_args->>'domain') end);
    when 'rules' then
      v_out := jsonb_build_object('status','ok','result',foundation.rules());
    when 'contract' then
      v_fn := 'foundation.contract';
      v_out := foundation.connector_invoke('foundation.contract', jsonb_build_object('p_area',v_args->>'area'), v_key.agent_id);
      if v_out->>'status'='ok' then
        v_out := v_out || jsonb_build_object('signatures', foundation.connector_signatures(v_args->>'area'));
      end if;
    when 'browse' then
      v_fn := 'foundation.browse';
      v_out := foundation.connector_invoke('foundation.browse',
        jsonb_strip_nulls(jsonb_build_object('p_area',v_args->>'area','p_filters',v_args->'filters',
          'p_cursor',v_args->>'cursor','p_limit',v_args->'limit')), v_key.agent_id);
    when 'about' then
      v_fn := 'foundation.about';
      v_out := foundation.connector_invoke('foundation.about', jsonb_build_object('p_entity_id',v_args->>'entity_id'), v_key.agent_id);
    when 'read' then
      v_rel := v_args->>'rel'; v_fn := v_rel;
      if v_rel is null or not exists(select 1 from foundation.connector_readable() x where x.rel=v_rel) then
        raise exception '% is not a view or table named by any contract', coalesce(v_rel,'(none)')
          using errcode='42501',
          hint=case when exists(select 1 from foundation.connector_callable() c where c.fn=v_rel)
                    then v_rel||' is a function: use call {fn, args}.'
                    else 'read is for views and tables a contract names; functions go through call.' end;
      end if;
      v_limit := least(greatest(coalesce((v_args->>'limit')::int,50),1),200);
      if jsonb_typeof(v_args->'where')='object' then
        if exists(select 1 from jsonb_object_keys(v_args->'where') k
                   where not exists(select 1 from pg_attribute a
                                     where a.attrelid=(v_rel)::regclass and a.attname=k
                                       and a.attnum>0 and not a.attisdropped)) then
          raise exception 'Unknown column in where for %', v_rel using errcode='42703';
        end if;
        select coalesce(' where '||string_agg(format('%I::text = %L', k, v #>> '{}'), ' and '),'')
          into v_where from jsonb_each(v_args->'where') e(k,v);
      end if;
      execute format('select coalesce(jsonb_agg(to_jsonb(t)),''[]''::jsonb) from (select * from %s%s limit %s) t',
                     (v_rel)::regclass, v_where, v_limit) into v_out;
      v_out := jsonb_build_object('status','ok','result',v_out);
    when 'call' then
      v_fn := v_args->>'fn';
      v_out := foundation.connector_invoke(v_fn, coalesce(v_args->'args','{}'::jsonb), v_key.agent_id);
      -- Structured time confirmations have enough information to finish here.
      -- Keep the original capture even if the decision fails (nested savepoint).
      if v_fn='foundation.capture_event_internal' and v_out->>'status'='ok' then
        select * into v_capture from foundation.event where id=(v_out#>>'{result,0,event_id}')::uuid;
        if v_capture.source_kind='owner_confirmation'
           and (v_capture.raw_payload->'owner_confirmation') ? 'time_mark_id' then
          begin
            v_mark:=(v_capture.raw_payload#>>'{owner_confirmation,time_mark_id}')::uuid;
            if v_capture.raw_payload#>>'{owner_confirmation,answer}'='UNSURE' then
              if not exists(select 1 from work.time_mark_status s join foundation.event e on e.id=s.source_event_id
                  where s.id=v_mark and s.standing='PENDING' and foundation.event_admitted(e.raw_payload)
                    and foundation.event_admitted(v_capture.raw_payload)
                    and (e.raw_payload->>'pilot') is not distinct from (v_capture.raw_payload->>'pilot')) then
                raise exception 'UNSURE needs an admitted pending time mark' using errcode='22023';
              end if;
              perform foundation.close_as_context(v_capture.id,'Owner unsure; time mark remains pending',v_key.label);
              v_out:=v_out || jsonb_build_object('confirmation',jsonb_build_object('status','PENDING','time_mark_id',v_mark),
                'next','Owner is unsure; do not report confirmed or count the estimate. Keep the mark pending.');
            else
              v_confirmation:=work.decide_time_mark(v_mark,v_capture.id);
              select decision into v_decision from work.time_mark_decision where time_mark_id=v_mark;
              v_out:=v_out || jsonb_build_object('confirmation',jsonb_build_object('status',v_confirmation,
                'decision',v_decision,'time_mark_id',v_mark));
            end if;
          exception when others then
            get stacked diagnostics v_confirm_error=message_text, v_state=returned_sqlstate;
            v_out:=v_out || jsonb_build_object('status','error','message','Capture preserved; confirmation NOT applied','hint','Inspect confirmation and retry with the original captured event only if its evidence is valid.','confirmation',jsonb_build_object('status','ERROR',
              'sqlstate',v_state,'message',v_confirm_error),
              'next','Capture preserved; confirmation NOT applied. Correct the evidence or retry work.decide_time_mark with the captured event; tell the owner.');
          end;
        end if;
      end if;
      -- F4.2: a capture is not the end of the job. Say what is left, now.
      --       Only while the event is still unused (a replay of a used one says nothing).
      if v_fn='foundation.capture_event_internal' and v_out->>'status'='ok'
         and exists(select 1 from foundation.event_processing p
                     where p.event_id=(v_out#>>'{result,0,event_id}')::uuid
                       and p.technical_state='WAITING_INTERPRETATION')
         and not (v_out ? 'confirmation')
         and not exists(select 1 from foundation.event_uses() u
                         where u.event_id=(v_out#>>'{result,0,event_id}')::uuid) then
        v_out := v_out || jsonb_build_object('next', foundation.connector_capture_next());
      end if;
    else
      raise exception 'Unknown action %', coalesce(p_action,'(null)') using errcode='22023',
        hint='ping, bootstrap, index, rules, contract, browse, about, read, call';
    end case;
  exception when others then
    get stacked diagnostics v_state=returned_sqlstate, v_msg=message_text, v_hint=pg_exception_hint, v_detail=pg_exception_detail;
    insert into foundation.connector_call(key_id, action, fn, ok, sqlstate)
    values (v_key.id, coalesce(p_action,'?'), v_fn, false, v_state);
    return jsonb_strip_nulls(jsonb_build_object('status','error','sqlstate',v_state,'message',v_msg,
      'hint',nullif(v_hint,''),'detail',nullif(v_detail,'')));
  end;
  insert into foundation.connector_call(key_id, action, fn, ok, sqlstate)
  values (v_key.id, p_action, v_fn, v_out->>'status' <> 'error', case when v_out->>'status'='error' then v_state else null end);
  return v_out;
end $f$;

revoke all on function foundation.connector_capture_next() from public, anon, authenticated, service_role;
revoke all on function public.ariel_os_connector(text,text,jsonb) from public, anon, authenticated;
grant execute on function public.ariel_os_connector(text,text,jsonb) to service_role;
