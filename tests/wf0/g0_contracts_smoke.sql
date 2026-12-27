-- WF0 G0 (sql/076): Work contracts and connector signatures. Issue #144.
-- Synthetic data only; run after sql/076 on a disposable database.
-- Markers: WF0 ... PASS.
do $wf0$
declare
  y_key text; y_read jsonb; y_before uuid;
  v_key text; v_key_id uuid; v_r jsonb; v_c jsonb; v_sig jsonb; a record; k text;
  v_site uuid; v_unit uuid; v_eq uuid; v_ev1 uuid; v_ev2 uuid; v_ev3 uuid; v_root uuid;
  v_review uuid; v_new_claim uuid; v_job uuid;
begin
  select k2.access_key, k2.key_id into v_key, v_key_id from foundation.connector_issue_key('wf0-synthetic') k2;

  -- 1. The connector serves the new rules (C1, C2, C3, C5, C6).
  v_c := public.ariel_os_connector(v_key,'contract',jsonb_build_object('area','work.facts'));
  if v_c->>'status'<>'ok'
     or v_c::text not like '%Record Work-relevant investigation before, during and after visits%'
     or v_c::text not like '%A question alone adds no fact%'
     or v_c::text not like '%claim_review%'
     or v_c::text not like '%NOT items%'
     or v_c::text not like '%expected_current_review_id%' then
    raise exception 'WF0 FAIL: work.facts rules %', left(v_c::text,400);
  end if;
  v_c := public.ariel_os_connector(v_key,'contract',jsonb_build_object('area','work.jobs'));
  if v_c::text like '%buildium%' or v_c#>>'{result,contract,amend}' is null
     or v_c#>>'{result,contract,envelope}' not like '%<ticket platform per owner rules>%' then
    raise exception 'WF0 FAIL: work.jobs %', left(v_c::text,400);
  end if;
  v_c := public.ariel_os_connector(v_key,'contract',jsonb_build_object('area','work.hours'));
  if v_c#>>'{result,contract,rules,0}' not like '%salgo en N%'
     or v_c#>>'{result,contract,rules,0}' not like '%cannot count yet%'
     or v_c#>>'{result,contract,rules,0}' not like '%Said in passing counts the same%'
     or jsonb_array_length(v_c#>'{result,contract,rules}')<>4 then
    raise exception 'WF0 FAIL: work.hours %', left(v_c::text,400);
  end if;
  v_c := public.ariel_os_connector(v_key,'contract',jsonb_build_object('area','foundation.events'));
  if v_c#>>'{result,contract,interpret,rules}' not like '%investigation rule before closing Work context%'
     or v_c#>>'{result,contract,technical_states,DONE}' not like '%claim_review%' then
    raise exception 'WF0 FAIL: foundation.events %', left(v_c::text,400);
  end if;
  if exists(select 1 from foundation.capability where contract::text like '%buildium%') then
    raise exception 'WF0 FAIL: a contract still shows buildium';
  end if;
  raise notice 'WF0 CONTRACTS PASS: investigation, claim_review form, job key, hours and event rules served by the connector';

  -- 2. R2 budget: the whole foundation.contract(area) response, every area.
  for a in select c.area, length(foundation.contract(c.area)::text) n from foundation.capability c loop
    if a.n>2500 then raise exception 'WF0 FAIL: R2 of % is % chars', a.area, a.n; end if;
  end loop;
  raise notice 'WF0 R2 PASS: every foundation.contract(area) <= 2500 chars (work.facts %, work.jobs %, work.hours %, foundation.events %)',
    length(foundation.contract('work.facts')::text), length(foundation.contract('work.jobs')::text),
    length(foundation.contract('work.hours')::text), length(foundation.contract('foundation.events')::text);

  -- 3. C4: signatures include R3/R4 pointers and keep every text-derived one.
  v_sig := public.ariel_os_connector(v_key,'contract',jsonb_build_object('area','work.jobs'))->'signatures';
  if v_sig->>'work.find_job' is distinct from 'p_system text, p_ref text'
     or v_sig->>'work.job_timeline' is null then
    raise exception 'WF0 FAIL: work.jobs signatures %', v_sig;
  end if;
  for a in select c.area from foundation.capability c loop
    v_sig := foundation.connector_signatures(a.area);
    for k in
      select distinct coalesce(m[1], c.domain)||'.'||m[2]
        from foundation.capability c
        cross join lateral regexp_matches(c.contract::text, '(?:\m([a-z]+)\.)?\m([a-z][a-z_0-9]*)\s*\(', 'g') m
        join foundation.connector_callable() cf on cf.fn = coalesce(m[1], c.domain)||'.'||m[2]
       where c.area = a.area
    loop
      if not (v_sig ? k) then raise exception 'WF0 FAIL: % lost signature %', a.area, k; end if;
    end loop;
    for k in select jsonb_object_keys(v_sig) loop
      if not exists(select 1 from foundation.connector_callable() cf where cf.fn=k) then
        raise exception 'WF0 FAIL: % signature % is not callable', a.area, k;
      end if;
    end loop;
  end loop;
  -- The connector accepts the names the signatures give.
  v_r := public.ariel_os_connector(v_key,'call',jsonb_build_object('fn','work.find_job',
           'args',jsonb_build_object('p_system','wf0-fiction','p_ref','1')));
  if v_r->>'status'<>'ok' then raise exception 'WF0 FAIL: find_job with signature names %', v_r; end if;
  v_r := public.ariel_os_connector(v_key,'call',jsonb_build_object('fn','work.find_job',
           'args',jsonb_build_object('system','wf0-fiction','ref','1')));
  if v_r->>'status'<>'ok' then raise exception 'WF0 FAIL: find_job with plain names %', v_r; end if;
  raise notice 'WF0 SIGNATURES PASS: R3/R4 signatures served, none lost, all callable; find_job callable by them';

  -- 4. C2: the documented claim_review form works through the connector.
  v_site := identity.register('site','WF0 Fictional Lane');
  v_unit := identity.register('unit','WF0-1',v_site);
  v_eq := identity.register('equipment','WF0 Kitchen Faucet',v_unit);
  v_r := public.ariel_os_connector(v_key,'call',jsonb_build_object('fn','foundation.capture_event_internal',
           'args',jsonb_build_object('source_kind','wf0-chat','source_ref','fictional:wf0:1',
             'raw_text','SYNTHETIC FICTION: replaced the Delta cartridge','raw_payload',jsonb_build_object('synthetic',true),
             'occurred_at',null)));
  v_ev1 := (v_r#>>'{result,0,event_id}')::uuid;
  v_r := public.ariel_os_connector(v_key,'call',jsonb_build_object('fn','foundation.submit_interpretation',
           'args',jsonb_build_object('event_id',v_ev1,'submission_ref','wf0:1','reported_agent','wf0',
             'interpretation',jsonb_build_object('domain','work','summary','Cartridge replaced',
               'job',jsonb_build_object('system','internal','ref','fictional-wf0-job','title','Fictional WF0 job','site','WF0 Fictional Lane','unit','WF0-1'),
               'items',jsonb_build_array(jsonb_build_object('key','cartridge','kind','ACTION','category','plumbing',
                 'action','replace_cartridge','summary','Replaced the Delta cartridge',
                 'site','WF0 Fictional Lane','unit','WF0-1','equipment','WF0 Kitchen Faucet'))))));
  select id into v_root from work.claim where source_event_id=v_ev1;
  if v_r->>'status'<>'ok' or v_root is null then raise exception 'WF0 FAIL: root claim %', v_r; end if;
  select job_id into v_job from work.find_job('internal','fictional-wf0-job');
  if v_job is null then raise exception 'WF0 FAIL: synthetic job not found'; end if;
  v_r := public.ariel_os_connector(v_key,'call',jsonb_build_object('fn','work.find_job',
           'args',jsonb_build_object('p_system','internal','p_ref','fictional-wf0-job')));
  if v_r->>'status' is distinct from 'ok' or
     not exists(select 1 from jsonb_array_elements(coalesce(v_r->'result','[]'::jsonb)) x where x->>'job_id'=v_job::text) then
     raise exception 'WF0 FAIL: existing job not returned through connector'; end if;
  v_r := public.ariel_os_connector(v_key,'call',jsonb_build_object('fn','work.job_timeline',
           'args',jsonb_build_object('p_job_id',v_job)));
  if v_r->>'status' is distinct from 'ok' or
     not exists(select 1 from jsonb_array_elements(coalesce(v_r->'result','[]'::jsonb)) x where x->>'entry_kind'='job_opened') then
     raise exception 'WF0 FAIL: timeline not returned through connector'; end if;

  -- #144, scenario 10. Y reads before X commits a correction.
  select access_key into strict y_key from foundation.connector_issue_key('wf0-reader-y');
  y_read := jsonb_build_object('fn','work.current_claims','args',jsonb_build_object(
      'p_site','WF0 Fictional Lane','p_unit','WF0-1','p_equipment','WF0 Kitchen Faucet'));
  v_r := public.ariel_os_connector(y_key,'call',y_read);
  if v_r->>'status' is distinct from 'ok' then raise exception 'Y initial read: %',v_r; end if;
  select (x->>'current_correction_id')::uuid into strict y_before
    from jsonb_array_elements(v_r->'result') x
   where x->>'target_claim_id'=v_root::text and x->>'current_claim_id'=v_root::text;
  if y_before is not null then raise exception 'Unexpected baseline correction'; end if;

  v_r := public.ariel_os_connector(v_key,'call',jsonb_build_object('fn','foundation.capture_event_internal',
           'args',jsonb_build_object('source_kind','wf0-chat','source_ref','fictional:wf0:2',
             'raw_text','SYNTHETIC FICTION: it was a Moen cartridge, not Delta','raw_payload',jsonb_build_object('synthetic',true),
             'occurred_at',null)));
  v_ev2 := (v_r#>>'{result,0,event_id}')::uuid;
  v_r := public.ariel_os_connector(v_key,'call',jsonb_build_object('fn','foundation.submit_interpretation',
           'args',jsonb_build_object('event_id',v_ev2,'submission_ref','wf0:2','reported_agent','wf0',
             'interpretation',jsonb_build_object('domain','work','summary','Correction: Moen cartridge',
               'facts',jsonb_build_object('site','WF0 Fictional Lane','unit','WF0-1','equipment','WF0 Kitchen Faucet',
                 'category','plumbing','action','replace_cartridge'),
               'claim_review',jsonb_build_object('target_claim_id',v_root,'kind','CORRECTION',
                 'reason','Owner: it was a Moen cartridge, not Delta','expected_current_review_id',null)))));
  select r.id, r.review_claim_id into v_review, v_new_claim from work.claim_review r where r.target_claim_id=v_root;
  if v_r->>'status'<>'ok' or v_review is null
     or (select technical_state from foundation.event_processing where event_id=v_ev2)<>'DONE'
     or not exists(select 1 from work.operational_receipts(v_ev2,10) o where o.review_id=v_review and o.domain_status='APPLIED' and o.domain_effect='CORRECTION_RECORDED') then
    raise exception 'WF0 FAIL: documented claim_review form did not record (%)', v_r;
  end if;

  v_r:=public.ariel_os_connector(v_key,'call',jsonb_build_object('fn','work.operational_receipts',
    'args',jsonb_build_object('p_event_id',v_ev2,'p_limit',10)));
  if v_r->>'status' is distinct from 'ok' or not exists(
    select 1 from jsonb_array_elements(coalesce(v_r->'result','[]'::jsonb)) x
    where x->>'review_id'=v_review::text and x->>'domain_status'='APPLIED' and x->>'domain_effect'='CORRECTION_RECORDED')
  then raise exception 'WF0 FAIL: correction receipt not served'; end if;
  -- A second correction that read before the first is refused as stale.
  v_r := public.ariel_os_connector(y_key,'call',jsonb_build_object('fn','foundation.capture_event_internal',
           'args',jsonb_build_object('source_kind','wf0-chat','source_ref','fictional:wf0:3',
             'raw_text','SYNTHETIC FICTION: it was a Pfister cartridge','raw_payload',jsonb_build_object('synthetic',true),
             'occurred_at',null)));
  v_ev3 := (v_r#>>'{result,0,event_id}')::uuid;
  perform public.ariel_os_connector(y_key,'call',jsonb_build_object('fn','foundation.submit_interpretation',
           'args',jsonb_build_object('event_id',v_ev3,'submission_ref','wf0:3','reported_agent','wf0-reader-y',
             'interpretation',jsonb_build_object('domain','work','summary','Correction: Pfister cartridge',
               'facts',jsonb_build_object('site','WF0 Fictional Lane','unit','WF0-1','equipment','WF0 Kitchen Faucet',
                 'category','plumbing','action','replace_cartridge'),
               'claim_review',jsonb_build_object('target_claim_id',v_root,'kind','CORRECTION',
                 'reason','Stale reader: Pfister','expected_current_review_id',y_before)))));
  if (select count(*) from work.claim_review where target_claim_id=v_root and review_kind='CORRECTION')<>1
     or not exists(select 1 from work.claim_review_failure f join foundation.interpretation i on i.id=f.review_interpretation_id
                    where i.event_id=v_ev3 and f.sqlstate='23505') then
    raise exception 'WF0 FAIL: stale correction was not refused';
  end if;
  v_r:=public.ariel_os_connector(y_key,'call',jsonb_build_object('fn','work.operational_receipts',
    'args',jsonb_build_object('p_event_id',v_ev3,'p_limit',10)));
  if v_r->>'status' is distinct from 'ok' or not exists(
    select 1 from jsonb_array_elements(coalesce(v_r->'result','[]'::jsonb)) x
    where x->>'domain_status'='REJECTED' and x->>'error_sqlstate'='23505')
    or not exists(select 1 from work.current_claims('WF0 Fictional Lane','WF0-1','WF0 Kitchen Faucet')
       where target_claim_id=v_root and current_claim_id=v_new_claim and current_correction_id=v_review) then
    raise exception 'WF0 FAIL: rejection receipt or current projection incorrect';
  end if;
  if not exists(select 1 from foundation.event x join foundation.event y
      on x.verified_agent_id<>y.verified_agent_id where x.id=v_ev2 and y.id=v_ev3)
    then raise exception 'Expected two independent connector identities'; end if;
  v_r := public.ariel_os_connector(y_key,'call',y_read);
  if v_r->>'status' is distinct from 'ok' or
     (select count(*) from jsonb_array_elements(v_r->'result') x
       where x->>'target_claim_id'=v_root::text and x->>'current_claim_id'=v_new_claim::text
       and x->>'current_correction_id'=v_review::text)<>1 then
    raise exception 'Y cannot recover the correction made by X: %',v_r;
  end if;
  raise notice 'WF0 XY PASS: separate agents, stale write refused and winner visible to Y';
  raise notice 'WF0 CLAIM_REVIEW PASS: documented legacy-facts form records through the connector; a stale second correction is refused (23505)';
  raise notice 'WF0 G0 PASS';
end
$wf0$;
