-- Ariel OS Beta 4 / 3AB M3-M4: synthetic coordination and operational recovery.
-- No external Work writes, no scheduler, no real credentials/data. NOT RUN.
BEGIN;
GRANT CREATE ON SCHEMA event_private,event_runtime TO b4_exec;
SET ROLE b4_exec;
CREATE FUNCTION event_private.wait_identity(p_event uuid,p_proposal uuid,p_reason text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $$
BEGIN
  UPDATE event_private.events SET technical_state='WAITING',
    semantic_result='AWAITING_CONFIRMATION',semantic_reason=p_reason,
    technical_reason=NULL,proposal_id=p_proposal,
    attempts=0,claim_token=NULL,claimed_by=NULL,lease_expires_at=NULL,
    next_retry_at=NULL,version=version+1,touched_at=clock_timestamp()
    WHERE event_id=p_event;
END $$;

CREATE FUNCTION event_private.operational_issue(p_event uuid,p_scope uuid,p_purpose text,
  p_cause text,p_attempts integer,p_route text) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $$
BEGIN
  PERFORM event_private.record_incident(p_event,p_scope,p_purpose,p_cause,p_attempts,p_route);
  UPDATE event_private.events SET technical_state='INCIDENT',semantic_result=NULL,
    semantic_reason=NULL,technical_reason=p_cause,claim_token=NULL,
    claimed_by=NULL,lease_expires_at=NULL,next_retry_at=NULL,
    version=version+1,touched_at=clock_timestamp()
    WHERE event_id=p_event;
END $$;

CREATE FUNCTION event_runtime.complete(p_event uuid,p_scope uuid,p_purpose text,
  p_claim_token uuid,p_request uuid,p_decision uuid DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $$
DECLARE
  e event_private.events; c work_fixture.contexts; proposal identity_private.proposals;
  args jsonb; prior jsonb; resolution jsonb; pr jsonb; answer jsonb;
  canonical uuid; work_receipt_id uuid; policy_id uuid; policy_ver integer;
  injection integer; identity_receipt jsonb; work_receipt jsonb; semantic_receipt jsonb;
BEGIN
  PERFORM foundation_private.enter();
  IF NOT event_private.can_do('event_process',p_scope,p_purpose)
     OR NOT event_private.can_do('event_apply',p_scope,p_purpose) THEN
    RETURN identity_private.neutral();
  END IF;
  IF p_event IS NULL OR p_claim_token IS NULL OR p_request IS NULL THEN
    RAISE EXCEPTION 'INVALID_COMPLETION' USING ERRCODE='22023';
  END IF;
  args:=jsonb_build_array(p_event,p_scope,p_purpose,p_claim_token,p_decision);
  prior:=event_private.replay('complete',p_request,args);
  IF prior IS NOT NULL THEN RETURN prior; END IF;
  SELECT * INTO e FROM event_private.events WHERE event_id=p_event
    AND scope_id=p_scope AND purpose=p_purpose;
  IF NOT FOUND THEN RETURN identity_private.neutral(); END IF;
  IF e.technical_state='DONE' THEN RETURN event_private.view_event(e.event_id); END IF;
  -- A claim token is not authorization. Require same authenticated claimant,
  -- live lease, valid Work event powers and current Identity read/context.
  IF e.technical_state<>'PROCESSING' OR e.claim_token IS DISTINCT FROM p_claim_token
     OR e.claimed_by IS DISTINCT FROM session_user OR e.lease_expires_at<=clock_timestamp() THEN
    RETURN jsonb_build_object('contract_version',1,'result','INVALID_OR_EXPIRED_CLAIM');
  END IF;
  policy_id:=foundation_private.policy('work','event_apply',p_scope,p_purpose);
  SELECT version INTO policy_ver FROM foundation_private.capabilities WHERE policy_id=policy_id;

  -- Deterministically invalid synthetic type: the only domain-owned rejection in
  -- this MVP. No client-supplied arbitrary rejection reason is accepted.
  IF e.event_kind='invalid_synthetic' THEN
    semantic_receipt:=jsonb_build_object('receipt_id',gen_random_uuid(),
      'event_id',e.event_id,'semantic_result','REJECTED',
      'reason','UNSUPPORTED_SYNTHETIC_OPERATION',
      'authority_id',policy_id,'authority_version',policy_ver);
    UPDATE event_private.events SET technical_state='DONE',semantic_result='REJECTED',
      semantic_reason='UNSUPPORTED_SYNTHETIC_OPERATION',technical_reason=NULL,
      event_receipt=semantic_receipt,claim_token=NULL,claimed_by=NULL,
      lease_expires_at=NULL,attempts=0,version=version+1,touched_at=clock_timestamp()
      WHERE event_id=e.event_id;
    answer:=event_private.view_event(e.event_id);
    RETURN event_private.remember('complete',p_request,p_scope,p_purpose,args,answer);
  END IF;

  -- A test administrator may inject a transient technical failure. This is not
  -- semantic rejection, and no Work effect is performed on this path.
  SELECT fi.remaining INTO injection FROM work_fixture.failure_injections fi
    WHERE fi.event_id=e.event_id AND fi.scope_id=e.scope_id AND fi.purpose=e.purpose;
  IF COALESCE(injection,0)>0 THEN
    UPDATE work_fixture.failure_injections SET remaining=remaining-1
      WHERE event_id=e.event_id;
    IF e.attempts>=e.max_attempts THEN
      PERFORM event_private.operational_issue(e.event_id,e.scope_id,e.purpose,
        'SYNTHETIC_TRANSIENT_EXHAUSTED',e.attempts,'operator_review_then_reopen');
    ELSE
      UPDATE event_private.events SET technical_state='RETRYING',semantic_result=NULL,
        semantic_reason=NULL,technical_reason='SYNTHETIC_TRANSIENT',
        claim_token=NULL,claimed_by=NULL,lease_expires_at=NULL,
        next_retry_at=clock_timestamp()+make_interval(secs=>LEAST(60,5*e.attempts)),
        version=version+1,touched_at=clock_timestamp() WHERE event_id=e.event_id;
    END IF;
    answer:=event_private.view_event(e.event_id);
    RETURN event_private.remember('complete',p_request,p_scope,p_purpose,args,answer);
  END IF;

  resolution:=identity.resolve(e.reference,e.scope_id,e.purpose,'unit');
  -- Already opened proposals may resume through a real owner decision OR
  -- a pre-existing autonomous B+ grant. Identity 3A checks provenance,
  -- attestation, scope, version and revocation for both routes.
  IF resolution->>'result'='UNKNOWN_UNIT_OF_KNOWN_BUILDING'
     AND e.proposal_id IS NOT NULL AND
       (p_decision IS NOT NULL OR
        foundation_private.policy('identity','create_unit',e.scope_id,e.purpose) IS NOT NULL) THEN
    pr:=identity.get_proposal(e.proposal_id,e.scope_id,e.purpose);
    IF pr ? 'version' THEN
      identity_receipt:=identity.confirm_or_execute(e.proposal_id,e.scope_id,e.purpose,
        (pr->>'version')::integer,e.identity_execute_request_id,p_decision);
      IF identity_receipt->>'result'='IDENTITY_APPLIED' THEN
        resolution:=identity.resolve(e.reference,e.scope_id,e.purpose,'unit');
      ELSIF identity_receipt->>'result'='IDENTITY_DENIED' THEN
        PERFORM event_private.operational_issue(e.event_id,e.scope_id,e.purpose,
          'IDENTITY_AUTHORITY_DENIED',e.attempts,'owner_review_authorization');
        answer:=event_private.view_event(e.event_id);
        RETURN event_private.remember('complete',p_request,p_scope,p_purpose,args,answer);
      END IF;
    END IF;
  END IF;
  IF resolution->>'result'='UNKNOWN_UNIT_OF_KNOWN_BUILDING' THEN
    IF foundation_private.policy('identity','propose',e.scope_id,e.purpose) IS NULL THEN
      PERFORM event_private.operational_issue(e.event_id,e.scope_id,e.purpose,
        'IDENTITY_PROPOSE_CAPABILITY_MISSING',e.attempts,'owner_review_authorization');
    ELSE
      pr:=identity.propose(e.reference,e.scope_id,e.purpose,
        e.event_id,'unspecified',e.identity_propose_request_id);
      IF pr->>'result'='IDENTITY_PENDING' AND pr ? 'proposal_id' THEN
        PERFORM event_private.wait_identity(e.event_id,(pr->>'proposal_id')::uuid,
          'UNKNOWN_UNIT_REQUIRES_DECISION');
      ELSE
        PERFORM event_private.operational_issue(e.event_id,e.scope_id,e.purpose,
          'IDENTITY_PROPOSAL_UNAVAILABLE',e.attempts,'operator_investigate');
      END IF;
    END IF;
    answer:=event_private.view_event(e.event_id);
    RETURN event_private.remember('complete',p_request,p_scope,p_purpose,args,answer);
  END IF;
  IF resolution->>'result'<>'RESOLVED' THEN
    PERFORM event_private.operational_issue(e.event_id,e.scope_id,e.purpose,
      'IDENTITY_NOT_UNAMBIGUOUS',e.attempts,'operator_resolve_reference');
    answer:=event_private.view_event(e.event_id);
    RETURN event_private.remember('complete',p_request,p_scope,p_purpose,args,answer);
  END IF;
  canonical:=(resolution->>'entity_id')::uuid;
  IF canonical IS NULL THEN
    RAISE EXCEPTION 'INVALID_IDENTITY_RECEIPT';
  END IF;
  SELECT * INTO c FROM work_fixture.contexts WHERE scope_id=e.scope_id AND active;
  IF NOT FOUND THEN
    PERFORM event_private.operational_issue(e.event_id,e.scope_id,e.purpose,
      'WORK_CONTEXT_UNAVAILABLE',e.attempts,'operator_revalidate_context');
    answer:=event_private.view_event(e.event_id);
    RETURN event_private.remember('complete',p_request,p_scope,p_purpose,args,answer);
  END IF;
  -- Work is the authority for its own structure. A conflicting registration
  -- cannot be overwritten by a matching Identity name.
  IF c.units ? e.normalized AND c.units->>e.normalized IS DISTINCT FROM canonical::text THEN
    PERFORM event_private.operational_issue(e.event_id,e.scope_id,e.purpose,
      'WORK_REFERENCE_CONFLICT',e.attempts,'owner_reconcile_work_reference');
    answer:=event_private.view_event(e.event_id);
    RETURN event_private.remember('complete',p_request,p_scope,p_purpose,args,answer);
  END IF;
  IF NOT (c.units ? e.normalized) THEN
    -- New Work unit registration requires an already APPLIED Identity proposal
    -- explicitly linked to THIS event. Identity itself never updates Work.
    SELECT p.* INTO proposal FROM identity_private.proposals p
    JOIN identity_private.proposal_sources s ON s.proposal_id=p.proposal_id
    WHERE p.scope_id=e.scope_id AND p.normalized=e.normalized AND
      p.state='APPLIED' AND p.entity_id=canonical AND s.source_event_id=e.event_id
    ORDER BY p.proposal_id LIMIT 1;
    IF NOT FOUND THEN
      PERFORM event_private.operational_issue(e.event_id,e.scope_id,e.purpose,
        'WORK_REGISTRATION_NOT_AUTHORIZED',e.attempts,'operator_review_identity_evidence');
      answer:=event_private.view_event(e.event_id);
      RETURN event_private.remember('complete',p_request,p_scope,p_purpose,args,answer);
    END IF;
    IF proposal.work_version<>c.version THEN
      PERFORM event_private.operational_issue(e.event_id,e.scope_id,e.purpose,
        'WORK_CONTEXT_VERSION_CHANGED',e.attempts,'operator_revalidate_context');
      answer:=event_private.view_event(e.event_id);
      RETURN event_private.remember('complete',p_request,p_scope,p_purpose,args,answer);
    END IF;
    -- Identity approval does not confer Work structural authority.
    IF foundation_private.policy('work','unit_register',e.scope_id,e.purpose) IS NULL THEN
      PERFORM event_private.operational_issue(e.event_id,e.scope_id,e.purpose,
        'WORK_UNIT_REGISTRATION_NOT_AUTHORIZED',e.attempts,'owner_review_work_capability');
      answer:=event_private.view_event(e.event_id);
      RETURN event_private.remember('complete',p_request,p_scope,p_purpose,args,answer);
    END IF;
    -- Simulated Work-only registration; the existing fixture trigger versions it.
    UPDATE work_fixture.contexts SET units=jsonb_set(units,ARRAY[e.normalized],
      to_jsonb(canonical::text),true)
      WHERE scope_id=e.scope_id AND version=c.version
      RETURNING * INTO c;
    IF NOT FOUND THEN RAISE EXCEPTION 'WORK_CONCURRENT_VERSION_CHANGED'; END IF;
    identity_receipt:=COALESCE(identity_receipt,proposal.receipt);
  END IF;

  -- Independent Work effect, distinct from Identity and event semantics.
  INSERT INTO work_fixture.event_effects(event_id,scope_id,entity_id,work_context_version)
    VALUES(e.event_id,e.scope_id,canonical,c.version)
    ON CONFLICT(event_id) DO NOTHING;
  SELECT fx.receipt_id INTO work_receipt_id FROM work_fixture.event_effects fx
    WHERE fx.event_id=e.event_id AND fx.scope_id=e.scope_id AND fx.entity_id=canonical;
  IF work_receipt_id IS NULL THEN RAISE EXCEPTION 'WORK_EFFECT_RECEIPT_MISMATCH'; END IF;
  work_receipt:=jsonb_build_object('receipt_id',work_receipt_id,
    'authority','synthetic_work_adapter','entity_id',canonical,
    'work_context_version',c.version);
  semantic_receipt:=jsonb_build_object('receipt_id',gen_random_uuid(),
    'event_id',e.event_id,'semantic_result','APPLIED','entity_id',canonical,
    'work_receipt_id',work_receipt_id,'identity_receipt_id',
      identity_receipt->>'receipt_id',
    'authority_id',policy_id,'authority_version',policy_ver);
  UPDATE event_private.events SET technical_state='DONE',semantic_result='APPLIED',
    semantic_reason=NULL,technical_reason=NULL,identity_id=canonical,
    identity_receipt=identity_receipt,work_receipt=work_receipt,
    event_receipt=semantic_receipt,claim_token=NULL,claimed_by=NULL,
    lease_expires_at=NULL,next_retry_at=NULL,attempts=0,
    version=version+1,touched_at=clock_timestamp() WHERE event_id=e.event_id;
  INSERT INTO foundation_private.audit(operation,scope_id,result,
    authority_id,authority_version,request_id)
    VALUES('work_event_apply',e.scope_id,'APPLIED',policy_id,policy_ver,p_request);
  answer:=event_private.view_event(e.event_id);
  RETURN event_private.remember('complete',p_request,p_scope,p_purpose,args,answer);
END $$;

CREATE FUNCTION event_runtime.watchdog(p_scope uuid,p_purpose text,
  p_grace_seconds integer DEFAULT 0,p_limit integer DEFAULT 50) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $$
DECLARE e event_private.events; retried integer:=0; escalated integer:=0;
BEGIN
  PERFORM foundation_private.enter();
  IF NOT event_private.can_do('event_recover',p_scope,p_purpose) THEN
    RETURN identity_private.neutral();
  END IF;
  IF p_grace_seconds IS NULL OR p_grace_seconds NOT BETWEEN 0 AND 3600 OR
     p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100 THEN
    RAISE EXCEPTION 'INVALID_WATCHDOG_ARGUMENT' USING ERRCODE='22023';
  END IF;
  FOR e IN SELECT * FROM event_private.events
    WHERE scope_id=p_scope AND purpose=p_purpose AND technical_state='PROCESSING'
      AND lease_expires_at<clock_timestamp()-make_interval(secs=>p_grace_seconds)
    ORDER BY lease_expires_at,event_id LIMIT p_limit
  LOOP
    IF e.attempts>=e.max_attempts THEN
      PERFORM event_private.operational_issue(e.event_id,e.scope_id,e.purpose,
        'ABANDONED_CLAIM_EXHAUSTED',e.attempts,'operator_review_then_reopen');
      escalated:=escalated+1;
    ELSE
      UPDATE event_private.events SET technical_state='RETRYING',
        semantic_result=NULL,semantic_reason=NULL,technical_reason='ABANDONED_CLAIM',
        claim_token=NULL,claimed_by=NULL,lease_expires_at=NULL,
        next_retry_at=clock_timestamp()+interval '5 seconds',
        version=version+1,touched_at=clock_timestamp()
        WHERE event_id=e.event_id;
      retried:=retried+1;
    END IF;
  END LOOP;
  RETURN jsonb_build_object('contract_version',1,'retried',retried,
    'incidents',escalated,'synthetic',true);
END $$;

CREATE FUNCTION event_runtime.reopen_incident(p_event uuid,p_scope uuid,p_purpose text,
  p_request uuid) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $$
DECLARE e event_private.events; args jsonb; prior jsonb; answer jsonb;
BEGIN
  PERFORM foundation_private.enter();
  IF NOT event_private.can_do('event_recover',p_scope,p_purpose) THEN
    RETURN identity_private.neutral();
  END IF;
  IF p_event IS NULL OR p_request IS NULL THEN
    RAISE EXCEPTION 'INVALID_RECOVERY_REQUEST' USING ERRCODE='22023';
  END IF;
  args:=jsonb_build_array(p_event,p_scope,p_purpose);
  prior:=event_private.replay('reopen',p_request,args);
  IF prior IS NOT NULL THEN RETURN prior; END IF;
  SELECT * INTO e FROM event_private.events WHERE event_id=p_event AND
    scope_id=p_scope AND purpose=p_purpose;
  IF NOT FOUND THEN RETURN identity_private.neutral(); END IF;
  IF e.technical_state<>'INCIDENT' THEN RETURN event_private.view_event(e.event_id); END IF;
  -- Do not erase incident history. A subsequent failure may reactivate it.
  UPDATE event_private.incidents SET resolved_at=clock_timestamp(),
    resolution_code='AUTHORIZED_REOPEN' WHERE event_id=e.event_id AND resolved_at IS NULL;
  UPDATE event_private.events SET technical_state='RETRYING',semantic_result=NULL,
    semantic_reason=NULL,technical_reason='OPERATOR_REOPEN',attempts=0,
    claim_token=NULL,claimed_by=NULL,lease_expires_at=NULL,
    next_retry_at=clock_timestamp(),version=version+1,touched_at=clock_timestamp()
    WHERE event_id=e.event_id;
  answer:=event_private.view_event(e.event_id);
  RETURN event_private.remember('reopen',p_request,p_scope,p_purpose,args,answer);
END $$;

RESET ROLE;
REVOKE CREATE ON SCHEMA event_private,event_runtime FROM b4_exec;
REVOKE ALL ON FUNCTION event_runtime.complete(uuid,uuid,text,uuid,uuid,uuid),
 event_runtime.watchdog(uuid,text,integer,integer),
 event_runtime.reopen_incident(uuid,uuid,text,uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION event_runtime.complete(uuid,uuid,text,uuid,uuid,uuid),
 event_runtime.watchdog(uuid,text,integer,integer),
 event_runtime.reopen_incident(uuid,uuid,text,uuid) TO b4_client;
COMMIT;
