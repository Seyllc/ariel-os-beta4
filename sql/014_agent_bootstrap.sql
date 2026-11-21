-- Canonical clean-build migration 014 / Ariel OS Beta 4.
-- Synthetic acceptance only until owner authorizes real data.
-- W1 (docs/beta4/WORK_V1.md): one entry point for any agent.
--
-- A new conversation (ChatGPT, Claude, Codex...) has no private memory of
-- this system. It calls public.ariel_os_probe() to learn where to start,
-- then foundation.bootstrap() to get, in one read-only call: the contract
-- (how to capture, interpret and read), the operating rules, and the work
-- that is waiting (open questions, open follow-ups, events needing an
-- agent). Nothing here writes. Text excerpts are bounded to 300 chars.

create function public.ariel_os_probe()
returns jsonb
language sql stable security invoker set search_path=''
as $body$
select jsonb_build_object(
  'system','Ariel OS Beta 4',
  'protocol','ariel-os',
  'protocol_version',2,
  'role','persistent-continuity-backend',
  'bootstrap','select foundation.bootstrap();'
);
$body$;

create function foundation.bootstrap()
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
        'Never invent a site, unit or equipment. If the scope is ambiguous, declare it (v1 facts.scope_status=AMBIGUOUS with scope_candidates) or name the alias; the server asks the owner.',
        'Do not add pending to an ambiguous revision; add them in the revision that names the scope.'),
      'v2_items_example',jsonb_build_object(
        'domain','work','summary','Short summary of the whole capture',
        'items',jsonb_build_array(
          jsonb_build_object('key','symptom-hot-water','category','plumbing','action','report_symptom',
            'summary','Water does not get hot enough','site','Fictional Site','unit','9Z','equipment','Water heater',
            'pending',jsonb_build_array('measure_outlet_temperature')),
          jsonb_build_object('key','thermostat-raised','category','plumbing','action','adjust_thermostat',
            'summary','Thermostat raised yesterday','site','Fictional Site','unit','9Z','equipment','Water heater'))),
      'v1_ambiguous_example',jsonb_build_object(
        'domain','work','summary','Heater filter changed, scope unclear',
        'facts',jsonb_build_object('category','plumbing','action','replace_filter','scope_status','AMBIGUOUS',
          'scope_candidates',jsonb_build_array('Site / Unit / Heater A','Site / Unit / Heater B'),
          'confirmation_question','Which heater?')),
      'close_pending','Add "resolved_pending_ids": ["<pending uuid>"] in a revision of a DIFFERENT event that evidences the closure.'),
    'read',jsonb_build_array(
      'select * from foundation.confirmation_inbox(''OPEN'');  -- questions waiting for the owner',
      'select * from work.pending_list(''OPEN'', site, unit, equipment);',
      'select * from work.current_claims(site, unit, equipment);',
      'select * from work.history(site, unit, equipment);',
      'select * from work.operational_receipts(event_id, 200);',
      'select * from work.claim_state_at(root_claim_id, as_of);',
      'select * from foundation.interpretation_history(event_id);',
      'select * from identity.resolve_mention(kind, mention, site, unit);'),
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
      'needs_agent',(select count(*) from foundation.event_processing
                      where technical_state in ('QUEUED','WAITING_INTERPRETATION',
                        'WAITING_IDENTITY','AWAITING_CONFIRMATION','INCIDENT'))),
    'lists_note','Lists are capped: open_confirmations 50 oldest first; open_pending 50 newest first; needs_agent 20 newest first. Compare with totals.',
    'open_confirmations',coalesce((
      select jsonb_agg(to_jsonb(c) order by c.opened_at)
        from (select confirmation_id,event_id,source_ref,question,candidates,
                     detected_by,opened_revision,opened_at
                from foundation.confirmation_inbox('OPEN') limit 50) c),'[]'::jsonb),
    'open_pending',coalesce((
      select jsonb_agg(to_jsonb(p) order by p.opened_at desc)
        from (select l.pending_id,l.pending_key,l.site,l.unit,l.equipment,
                     l.source_event_id,l.opened_at
                from work.pending_list('OPEN') l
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

revoke all on function public.ariel_os_probe()
  from public,anon,authenticated,service_role;
revoke all on function foundation.bootstrap()
  from public,anon,authenticated,service_role;
