-- Ariel OS Beta 4 / 3AB M2: event intake, visibility, claim.
-- Requires 004. No production worker; SQL calls only. NOT RUN.
BEGIN;
GRANT CREATE ON SCHEMA event_private,event_runtime TO b4_exec;
SET ROLE b4_exec;

CREATE FUNCTION event_private.can_read(p_scope uuid,p_purpose text) RETURNS boolean
LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $$
  SELECT event_private.visible(p_scope,p_purpose)
    AND identity_private.can_read(p_scope,p_purpose)
$$;
CREATE FUNCTION event_private.can_do(p_operation text,p_scope uuid,p_purpose text)
RETURNS boolean LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $$
  SELECT event_private.can_read(p_scope,p_purpose)
    AND p_operation IN ('event_ingest','event_process','event_apply','event_recover')
    AND foundation_private.policy('work',p_operation,p_scope,p_purpose) IS NOT NULL
$$;

CREATE FUNCTION event_private.view_event(p_event uuid) RETURNS jsonb
LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $$
 SELECT jsonb_strip_nulls(jsonb_build_object(
   'contract_version',1,'event_id',e.event_id,'scope_id',e.scope_id,
   'purpose',e.purpose,'source_ref',e.source_ref,'source_kind',e.source_kind,
   'reference',e.reference,'event_kind',e.event_kind,
   'technical_state',e.technical_state,'semantic_result',e.semantic_result,
   'semantic_reason',e.semantic_reason,'technical_reason',e.technical_reason,
   'version',e.version,
   'attempts',e.attempts,'max_attempts',e.max_attempts,
   'proposal_id',e.proposal_id,'identity_id',e.identity_id,
   'identity_receipt_id',e.identity_receipt->>'receipt_id',
   'work_receipt_id',e.work_receipt->>'receipt_id',
   'event_receipt_id',e.event_receipt->>'receipt_id',
   'next_retry_at',e.next_retry_at,'received_at',e.received_at,
   'incident', (SELECT jsonb_build_object(
       'incident_id',i.incident_id,'cause_code',i.cause_code,
       'attempts',i.attempts,'responsibility',i.responsibility,
       'recovery_route',i.recovery_route,'recorded_at',i.recorded_at,
       'resolved_at',i.resolved_at) FROM event_private.incidents i
     WHERE i.event_id=e.event_id AND i.resolved_at IS NULL)
 )) FROM event_private.events e WHERE e.event_id=p_event
$$;

CREATE FUNCTION event_private.replay(p_operation text,p_request uuid,p_arguments jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $$
DECLARE old event_private.requests;
BEGIN
  SELECT * INTO old FROM event_private.requests r
  WHERE r.actor_role=session_user AND r.operation=p_operation AND r.request_id=p_request;
  IF FOUND THEN
    IF old.arguments<>p_arguments THEN
      RAISE EXCEPTION 'REQUEST_CONFLICT' USING ERRCODE='22023';
    END IF;
    RETURN old.response;
  END IF;
  RETURN NULL;
END $$;
CREATE FUNCTION event_private.remember(p_operation text,p_request uuid,p_scope uuid,
  p_purpose text,p_arguments jsonb,p_response jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $$
BEGIN
  INSERT INTO event_private.requests(operation,request_id,scope_id,purpose,arguments,response)
    VALUES(p_operation,p_request,p_scope,p_purpose,p_arguments,p_response);
  RETURN p_response;
END $$;
CREATE FUNCTION event_private.record_incident(p_event uuid,p_scope uuid,p_purpose text,
  p_cause text,p_attempts integer,p_recovery text) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $$
DECLARE incident uuid;
BEGIN
  INSERT INTO event_private.incidents(event_id,scope_id,purpose,cause_code,attempts,recovery_route)
    VALUES(p_event,p_scope,p_purpose,p_cause,p_attempts,p_recovery)
    ON CONFLICT(event_id) DO UPDATE SET cause_code=EXCLUDED.cause_code,
      attempts=EXCLUDED.attempts,recovery_route=EXCLUDED.recovery_route,
      resolved_at=NULL,resolution_code=NULL,recorded_at=clock_timestamp()
    RETURNING incident_id INTO incident;
  RETURN incident;
END $$;

CREATE FUNCTION event_runtime.ingest(p_scope uuid,p_purpose text,p_source_ref uuid,
  p_reference text,p_event_kind text,p_request uuid) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $$
DECLARE e event_private.events; args jsonb; prior jsonb; answer jsonb;
BEGIN
  PERFORM foundation_private.enter();
  IF NOT event_private.can_do('event_ingest',p_scope,p_purpose) THEN
    RETURN identity_private.neutral();
  END IF;
  IF p_scope IS NULL OR p_source_ref IS NULL OR p_request IS NULL
     OR p_reference IS NULL OR length(btrim(p_reference)) NOT BETWEEN 1 AND 120
     OR p_event_kind NOT IN ('unit_observation','invalid_synthetic')
     OR p_event_kind IS NULL THEN
    RAISE EXCEPTION 'INVALID_SYNTHETIC_EVENT' USING ERRCODE='22023';
  END IF;
  args:=jsonb_build_array(p_scope,p_purpose,p_source_ref,p_reference,p_event_kind);
  prior:=event_private.replay('ingest',p_request,args);
  IF prior IS NOT NULL THEN RETURN prior; END IF;
  -- Only an already visible building is an admissible synthetic scope.
  IF NOT EXISTS(SELECT 1 FROM work_fixture.contexts c
    WHERE c.scope_id=p_scope AND c.active) THEN RETURN identity_private.neutral(); END IF;
  INSERT INTO event_private.events(scope_id,purpose,source_ref,reference,event_kind)
    VALUES(p_scope,p_purpose,p_source_ref,p_reference,p_event_kind)
    ON CONFLICT(scope_id,source_ref) DO NOTHING RETURNING * INTO e;
  IF NOT FOUND THEN
    SELECT * INTO e FROM event_private.events
      WHERE scope_id=p_scope AND source_ref=p_source_ref;
    IF NOT FOUND OR e.purpose IS DISTINCT FROM p_purpose
       OR e.reference IS DISTINCT FROM p_reference
       OR e.event_kind IS DISTINCT FROM p_event_kind THEN
      RETURN identity_private.neutral();
    END IF;
  END IF;
  INSERT INTO event_private.submissions(event_id,scope_id,purpose,request_id)
    VALUES(e.event_id,p_scope,p_purpose,p_request)
    ON CONFLICT(event_id,submitted_by) DO NOTHING;
  answer:=event_private.view_event(e.event_id);
  INSERT INTO foundation_private.audit(operation,scope_id,result,request_id)
    VALUES('work_event_ingest',p_scope,'RECEIVED',p_request);
  RETURN event_private.remember('ingest',p_request,p_scope,p_purpose,args,answer);
END $$;

CREATE FUNCTION event_runtime.get_event(p_event uuid,p_scope uuid,p_purpose text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $$
BEGIN
  PERFORM foundation_private.enter();
  IF NOT event_private.can_read(p_scope,p_purpose) THEN RETURN identity_private.neutral(); END IF;
  IF NOT EXISTS(SELECT 1 FROM event_private.events e WHERE
    e.event_id=p_event AND e.scope_id=p_scope AND e.purpose=p_purpose) THEN
    RETURN identity_private.neutral();
  END IF;
  RETURN event_private.view_event(p_event);
END $$;

-- Claim and complete are separate commits: watchdog can detect abandoned claims.
CREATE FUNCTION event_runtime.claim(p_event uuid,p_scope uuid,p_purpose text,
  p_request uuid,p_lease_seconds integer DEFAULT 300) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $$
DECLARE e event_private.events; args jsonb; prior jsonb; answer jsonb;
BEGIN
  PERFORM foundation_private.enter();
  IF NOT event_private.can_do('event_process',p_scope,p_purpose) THEN
    RETURN identity_private.neutral();
  END IF;
  IF p_request IS NULL OR p_event IS NULL OR p_lease_seconds NOT BETWEEN 30 AND 900
     OR p_lease_seconds IS NULL THEN
    RAISE EXCEPTION 'INVALID_CLAIM' USING ERRCODE='22023';
  END IF;
  args:=jsonb_build_array(p_event,p_scope,p_purpose,p_lease_seconds);
  prior:=event_private.replay('claim',p_request,args);
  IF prior IS NOT NULL THEN RETURN prior; END IF;
  SELECT * INTO e FROM event_private.events
    WHERE event_id=p_event AND scope_id=p_scope AND purpose=p_purpose;
  IF NOT FOUND THEN RETURN identity_private.neutral(); END IF;
  IF e.technical_state IN ('DONE','INCIDENT','PROCESSING') OR
     (e.technical_state='RETRYING' AND e.next_retry_at>clock_timestamp()) THEN
    RETURN event_private.view_event(e.event_id);
  END IF;
  IF e.attempts>=e.max_attempts THEN
    PERFORM event_private.record_incident(e.event_id,e.scope_id,e.purpose,
      'ATTEMPTS_EXHAUSTED',e.attempts,'operator_review_then_reopen');
    UPDATE event_private.events SET technical_state='INCIDENT',semantic_result=NULL,
      semantic_reason=NULL,claim_token=NULL,claimed_by=NULL,lease_expires_at=NULL,
      version=version+1,touched_at=clock_timestamp() WHERE event_id=e.event_id;
    RETURN event_private.view_event(e.event_id);
  END IF;
  UPDATE event_private.events SET technical_state='PROCESSING',semantic_result=NULL,
    semantic_reason=NULL,claim_token=gen_random_uuid(),claimed_by=session_user,
    lease_expires_at=clock_timestamp()+make_interval(secs=>p_lease_seconds),
    attempts=attempts+1,next_retry_at=NULL,
    version=version+1,touched_at=clock_timestamp()
    WHERE event_id=e.event_id RETURNING * INTO e;
  answer:=event_private.view_event(e.event_id) || jsonb_build_object(
    'claim_token',e.claim_token,'lease_expires_at',e.lease_expires_at);
  RETURN event_private.remember('claim',p_request,p_scope,p_purpose,args,answer);
END $$;
RESET ROLE;
REVOKE CREATE ON SCHEMA event_private,event_runtime FROM b4_exec;
REVOKE ALL ON FUNCTION event_runtime.ingest(uuid,text,uuid,text,text,uuid),
  event_runtime.get_event(uuid,uuid,text),
  event_runtime.claim(uuid,uuid,text,uuid,integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION event_runtime.ingest(uuid,text,uuid,text,text,uuid),
  event_runtime.get_event(uuid,uuid,text),
  event_runtime.claim(uuid,uuid,text,uuid,integer) TO b4_client;
COMMIT;
