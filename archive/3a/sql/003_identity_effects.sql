BEGIN;
SET ROLE b4_store;
CREATE TABLE foundation_private.identity_decisions (
  decision_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  proposal_id uuid NOT NULL UNIQUE REFERENCES identity_private.proposals,
  proposal_version integer NOT NULL,
  scope_id uuid NOT NULL,
  purpose text NOT NULL,
  approved boolean NOT NULL,
  owner_attested_reference text,
  decided_by uuid NOT NULL REFERENCES foundation_private.actors,
  expires_at timestamptz NOT NULL,
  revoked boolean NOT NULL DEFAULT false,
  version integer NOT NULL DEFAULT 1,
  CHECK ((approved AND owner_attested_reference IS NOT NULL) OR
         (NOT approved AND owner_attested_reference IS NULL))
);
RESET ROLE;
ALTER TABLE foundation_private.identity_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE foundation_private.identity_decisions FORCE ROW LEVEL SECURITY;
CREATE POLICY executor ON foundation_private.identity_decisions TO b4_exec USING(true) WITH CHECK(true);
GRANT SELECT,INSERT,UPDATE ON foundation_private.identity_decisions TO b4_exec;
GRANT CREATE ON SCHEMA foundation,identity,identity_private TO b4_exec;
SET ROLE b4_exec;

CREATE FUNCTION foundation.confirm_identity(p_proposal uuid,p_scope uuid,p_purpose text,
  p_expected_version integer,p_request uuid,p_approve boolean,p_expires timestamptz,
  p_attested_reference text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $$
DECLARE p identity_private.proposals; args jsonb; response jsonb; did uuid; owner_id uuid;
BEGIN
 PERFORM foundation_private.enter(true);
 IF p_request IS NULL OR p_approve IS NULL OR p_expires IS NULL OR p_expected_version IS NULL THEN
   RAISE EXCEPTION 'INVALID_REQUEST' USING ERRCODE='22023';
 END IF;
 args:=jsonb_build_array(p_proposal,p_scope,p_purpose,p_expected_version,p_approve,p_expires,p_attested_reference);
 response:=identity_private.replay('confirm',p_request,args);
 IF response IS NOT NULL THEN RETURN response; END IF;
 SELECT * INTO p FROM identity_private.proposals WHERE proposal_id=p_proposal AND scope_id=p_scope AND purpose=p_purpose;
 IF NOT FOUND THEN RETURN identity_private.neutral(); END IF;
 IF p.state<>'OPEN' OR p.version<>p_expected_version OR p.intent<>'create_unit' THEN
   RETURN jsonb_build_object('contract_version',1,'result','IDENTITY_DENIED','reason','STALE_OR_UNSUPPORTED');
 END IF;
 IF p_expires<=clock_timestamp() OR p_expires>clock_timestamp()+interval '24 hours' THEN
   RAISE EXCEPTION 'INVALID_VALIDITY' USING ERRCODE='22023';
 END IF;
 -- Generic approval does not attest that a physical unit exists; leave OPEN.
 IF p_approve AND p_attested_reference IS NULL THEN
   RETURN jsonb_build_object('contract_version',1,'result','IDENTITY_PENDING',
     'reason','EXPLICIT_OWNER_ATTESTATION_REQUIRED');
 END IF;
 IF p_attested_reference IS NOT NULL AND
    (NOT p_approve OR identity_private.normalize(p_attested_reference) IS DISTINCT FROM p.normalized) THEN
   RAISE EXCEPTION 'OWNER_ATTESTATION_MISMATCH' USING ERRCODE='22023';
 END IF;
 SELECT actor_id INTO owner_id FROM foundation_private.actors WHERE db_role=session_user;
 UPDATE identity_private.proposals SET state=CASE WHEN p_approve THEN 'AUTHORIZED' ELSE 'REJECTED' END,
   version=version+1 WHERE proposal_id=p_proposal RETURNING * INTO p;
 INSERT INTO foundation_private.identity_decisions(proposal_id,proposal_version,scope_id,purpose,approved,owner_attested_reference,decided_by,expires_at)
   VALUES(p_proposal,p.version,p_scope,p_purpose,p_approve,p_attested_reference,owner_id,p_expires) RETURNING decision_id INTO did;
 INSERT INTO foundation_private.audit(operation,scope_id,result,authority_id,authority_version,request_id)
   VALUES('confirm_identity',p_scope,p.state,did,1,p_request);
 response:=identity_private.proposal_view(p_proposal) || jsonb_build_object('decision_ref',did,'decision_version',1);
 RETURN identity_private.remember('confirm',p_request,p_scope,args,response);
END $$;

CREATE FUNCTION foundation.revoke_decision(p_decision uuid) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $$
DECLARE d foundation_private.identity_decisions;
BEGIN
 PERFORM foundation_private.enter(true);
 UPDATE foundation_private.identity_decisions SET revoked=true,version=version+1
   WHERE decision_id=p_decision AND NOT revoked RETURNING * INTO d;
 IF NOT FOUND THEN RETURN jsonb_build_object('result','UNCHANGED'); END IF;
 INSERT INTO foundation_private.audit(operation,scope_id,result,authority_id,authority_version)
   VALUES('revoke_decision',d.scope_id,'REVOKED',d.decision_id,d.version);
 RETURN jsonb_build_object('result','REVOKED','decision_version',d.version);
END $$;

CREATE FUNCTION identity.confirm_or_execute(p_proposal uuid,p_scope uuid,p_purpose text,
  p_expected_version integer,p_request uuid,p_decision uuid DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $$
DECLARE p identity_private.proposals; c work_fixture.contexts; d foundation_private.identity_decisions;
 args jsonb; response jsonb; auth_id uuid; auth_ver integer; auth_kind text; eid uuid; refs uuid[]; source_id uuid; source_kind text;
BEGIN
 PERFORM foundation_private.enter();
 IF NOT identity_private.can_read(p_scope,p_purpose) OR
   foundation_private.policy('identity','execute',p_scope,p_purpose) IS NULL THEN RETURN identity_private.neutral(); END IF;
 IF p_request IS NULL OR p_expected_version IS NULL THEN RAISE EXCEPTION 'INVALID_REQUEST' USING ERRCODE='22023'; END IF;
 args:=jsonb_build_array(p_proposal,p_scope,p_purpose,p_expected_version,p_decision);
 response:=identity_private.replay('execute',p_request,args);
 IF response IS NOT NULL THEN RETURN response; END IF;
 SELECT * INTO p FROM identity_private.proposals WHERE proposal_id=p_proposal AND scope_id=p_scope AND purpose=p_purpose;
 IF NOT FOUND THEN RETURN identity_private.neutral(); END IF;
 -- Replay an already committed local effect, after CURRENT access checks. No second mutation.
 IF p.state='APPLIED' THEN RETURN identity_private.remember('execute',p_request,p_scope,args,p.receipt); END IF;
 IF p.state IN ('REJECTED','SUPERSEDED') THEN
   RETURN jsonb_build_object('contract_version',1,'result','IDENTITY_DENIED','reason',p.state);
 END IF;
 IF p.version<>p_expected_version THEN
   RETURN jsonb_build_object('contract_version',1,'result','IDENTITY_PENDING','reason','STALE_VERSION');
 END IF;
 IF p.intent<>'create_unit' THEN
   RETURN jsonb_build_object('contract_version',1,'result','IDENTITY_PENDING','reason','REVIEW_REQUIRED');
 END IF;
 SELECT * INTO c FROM work_fixture.contexts WHERE scope_id=p_scope AND active;
 IF NOT FOUND OR c.version<>p.work_version THEN
   UPDATE identity_private.proposals SET state='SUPERSEDED',version=version+1 WHERE proposal_id=p_proposal;
   INSERT INTO foundation_private.audit(operation,scope_id,result,request_id) VALUES('execute',p_scope,'PRECONDITION_CHANGED',p_request);
   RETURN identity_private.remember('execute',p_request,p_scope,args,
     jsonb_build_object('contract_version',1,'result','IDENTITY_DENIED','reason','PRECONDITION_CHANGED'));
 END IF;
 -- Evidence follows the authority branch; owner-reported evidence is not B+ evidence.
 IF p_decision IS NOT NULL THEN
   SELECT * INTO d FROM foundation_private.identity_decisions WHERE decision_id=p_decision
     AND proposal_id=p_proposal AND proposal_version=p.version AND scope_id=p_scope AND purpose=p_purpose
     AND approved AND NOT revoked AND expires_at>clock_timestamp();
   IF NOT FOUND OR p.state<>'AUTHORIZED' THEN
     RETURN jsonb_build_object('contract_version',1,'result','IDENTITY_DENIED','reason','INVALID_DECISION');
   END IF;
   IF d.owner_attested_reference IS NULL OR
      identity_private.normalize(d.owner_attested_reference) IS DISTINCT FROM p.normalized THEN
     RETURN jsonb_build_object('contract_version',1,'result','IDENTITY_PENDING',
       'reason','EXPLICIT_OWNER_ATTESTATION_REQUIRED');
   END IF;
   auth_id:=d.decision_id; auth_ver:=d.version; auth_kind:='owner_decision';
   source_id:=d.decision_id; source_kind:='owner_reported';
 ELSE
   -- No decision_ref: autonomous B+ requires an independent, matching oracle.
   auth_id:=foundation_private.policy('identity','create_unit',p_scope,p_purpose);
   IF auth_id IS NULL THEN RETURN jsonb_build_object('contract_version',1,'result','IDENTITY_PENDING','reason','NO_AUTHORIZATION'); END IF;
   SELECT version INTO auth_ver FROM foundation_private.capabilities WHERE policy_id=auth_id AND evidence_kind='explicit_attestation';
   IF auth_ver IS NULL THEN RETURN jsonb_build_object('contract_version',1,'result','IDENTITY_DENIED','reason','EVIDENCE_POLICY'); END IF;
   SELECT ps.source_event_id INTO source_id FROM identity_private.proposal_sources ps
     JOIN work_fixture.attestations ev ON ev.source_ref=ps.source_event_id
       AND ev.scope_id=ps.scope_id AND ev.scope_id=p_scope
       AND ev.reference_normalized=p.normalized AND ev.evidence_kind=ps.evidence_kind
     WHERE ps.proposal_id=p_proposal AND ps.evidence_kind='explicit_attestation'
     ORDER BY ps.source_event_id LIMIT 1;
   IF source_id IS NULL THEN
     RETURN jsonb_build_object('contract_version',1,'result','IDENTITY_PENDING','reason','INSUFFICIENT_EVIDENCE');
   END IF;
   auth_kind:='policy'; source_kind:='explicit_attestation'; END IF;
 SELECT array_agg(DISTINCT a.entity_id) INTO refs FROM identity_private.aliases a
   JOIN identity_private.entities e USING(entity_id,scope_id)
   WHERE a.scope_id=p_scope AND a.normalized=p.normalized AND e.kind='unit';
 IF COALESCE(cardinality(refs),0)>1 THEN
   RETURN jsonb_build_object('contract_version',1,'result','IDENTITY_PENDING','reason','AMBIGUOUS');
 END IF;
 -- Time windows are wall-clock based; long transactions do not freeze authorization time.
 IF NOT identity_private.can_read(p_scope,p_purpose) OR foundation_private.policy('identity','execute',p_scope,p_purpose) IS NULL OR
    (auth_kind='policy' AND foundation_private.policy('identity','create_unit',p_scope,p_purpose) IS NULL) OR
    (auth_kind='owner_decision' AND d.expires_at<=clock_timestamp()) THEN
   RETURN jsonb_build_object('contract_version',1,'result','IDENTITY_DENIED','reason','AUTHORIZATION_EXPIRED');
 END IF;
 eid:=refs[1];
 IF eid IS NULL THEN
   INSERT INTO identity_private.entities(scope_id,kind,source_ref) VALUES(p_scope,'unit',source_id) RETURNING entity_id INTO eid;
   INSERT INTO identity_private.aliases(entity_id,scope_id,spelling,source_ref) VALUES(eid,p_scope,p.reference,source_id);
 END IF;
 response:=jsonb_build_object('contract_version',1,'result','IDENTITY_APPLIED','receipt_id',gen_random_uuid(),
   'proposal_id',p_proposal,'entity_id',eid,'scope_id',p_scope,'proposal_version',p.version+1,
   'authority_kind',auth_kind,'authority_id',auth_id,'authority_version',auth_ver,
   'evidence_kind',source_kind,'evidence_ref',source_id,
   'work_context_version',c.version,'work_registered',COALESCE(c.units->>p.normalized=eid::text,false));
 UPDATE identity_private.proposals SET state='APPLIED',version=version+1,entity_id=eid,receipt=response WHERE proposal_id=p_proposal;
 INSERT INTO foundation_private.audit(operation,scope_id,result,authority_id,authority_version,request_id)
   VALUES('execute',p_scope,'IDENTITY_APPLIED',auth_id,auth_ver,p_request);
 RETURN identity_private.remember('execute',p_request,p_scope,args,response);
END $$;

CREATE FUNCTION identity.correct_alias(p_alias uuid,p_scope uuid,p_purpose text,p_spelling text,
 p_expected_version integer,p_source uuid,p_request uuid) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $$
DECLARE a identity_private.aliases; c work_fixture.contexts; args jsonb; response jsonb; norm text;
 target uuid; targets uuid[]; pid uuid; key jsonb; auth_policy uuid; policy_ver integer;
BEGIN
 PERFORM foundation_private.enter();
 auth_policy:=foundation_private.policy('identity','correct_alias',p_scope,p_purpose);
 IF NOT identity_private.can_read(p_scope,p_purpose) OR auth_policy IS NULL THEN RETURN identity_private.neutral(); END IF;
 IF p_spelling IS NULL OR length(btrim(p_spelling)) NOT BETWEEN 1 AND 120 OR p_source IS NULL OR p_request IS NULL
   OR p_expected_version IS NULL THEN RAISE EXCEPTION 'INVALID_REQUEST' USING ERRCODE='22023'; END IF;
 args:=jsonb_build_array(p_alias,p_scope,p_purpose,p_spelling,p_expected_version,p_source);
 response:=identity_private.replay('correct_alias',p_request,args);
 IF response IS NOT NULL THEN RETURN response; END IF;
 SELECT * INTO a FROM identity_private.aliases WHERE alias_id=p_alias AND scope_id=p_scope;
 IF NOT FOUND THEN RETURN identity_private.neutral(); END IF;
 IF a.version<>p_expected_version THEN RETURN jsonb_build_object('contract_version',1,'result','IDENTITY_PENDING','reason','STALE_VERSION'); END IF;
 SELECT * INTO c FROM work_fixture.contexts WHERE scope_id=p_scope AND active;
 IF NOT FOUND THEN RETURN identity_private.neutral(); END IF;
 norm:=identity_private.normalize(p_spelling);
 SELECT array_agg(DISTINCT entity_id) INTO targets FROM identity_private.aliases WHERE scope_id=p_scope AND normalized=norm AND entity_id<>a.entity_id;
 target:=CASE WHEN cardinality(targets)=1 THEN targets[1] ELSE NULL END;
 IF COALESCE(cardinality(targets),0)>0 OR (norm<>a.normalized AND (c.units->>norm IS DISTINCT FROM a.entity_id::text)) THEN
   IF foundation_private.policy('identity','propose',p_scope,p_purpose) IS NULL THEN RETURN identity_private.neutral(); END IF;
   key:=jsonb_build_array(1,'identity',p_scope,p_purpose,'review_reference',norm,c.version,a.entity_id,target);
   INSERT INTO identity_private.proposals(proposal_key,scope_id,purpose,intent,reference,normalized,work_version,from_entity,to_entity)
     VALUES(key,p_scope,p_purpose,'review_reference',p_spelling,norm,c.version,a.entity_id,target)
     ON CONFLICT(proposal_key) DO NOTHING RETURNING proposal_id INTO pid;
   IF pid IS NULL THEN SELECT proposal_id INTO pid FROM identity_private.proposals WHERE proposal_key=key; END IF;
   INSERT INTO identity_private.proposal_sources(proposal_id,source_event_id,scope_id,evidence_kind)
     VALUES(pid,p_source,p_scope,'explicit_attestation') ON CONFLICT DO NOTHING;
   response:=identity_private.proposal_view(pid)||jsonb_build_object('reason','REFERENT_REVIEW_REQUIRED');
   RETURN identity_private.remember('correct_alias',p_request,p_scope,args,response);
 END IF;
 -- Preserve the same canonical entity; never reassign an alias FK or write Work.
 IF EXISTS(SELECT 1 FROM identity_private.aliases WHERE scope_id=p_scope AND normalized=norm AND entity_id=a.entity_id AND alias_id<>p_alias) THEN
   RETURN jsonb_build_object('contract_version',1,'result','IDENTITY_PENDING','reason','ALIAS_ALREADY_EXISTS');
 END IF;
 IF NOT identity_private.can_read(p_scope,p_purpose) OR
   foundation_private.policy('identity','correct_alias',p_scope,p_purpose) IS NULL THEN RETURN identity_private.neutral(); END IF;
 INSERT INTO identity_private.alias_history(alias_id,version,scope_id,entity_id,spelling,source_ref)
   VALUES(a.alias_id,a.version,a.scope_id,a.entity_id,a.spelling,a.source_ref);
 UPDATE identity_private.aliases SET spelling=p_spelling,source_ref=p_source,version=version+1 WHERE alias_id=p_alias;
 UPDATE identity_private.entities SET version=version+1 WHERE entity_id=a.entity_id;
 SELECT version INTO policy_ver FROM foundation_private.capabilities cp WHERE cp.policy_id=auth_policy;
 INSERT INTO foundation_private.audit(operation,scope_id,result,authority_id,authority_version,request_id)
   VALUES('correct_alias',p_scope,'IDENTITY_APPLIED',auth_policy,policy_ver,p_request);
 response:=jsonb_build_object('contract_version',1,'result','IDENTITY_APPLIED','alias_id',p_alias,'entity_id',a.entity_id,'alias_version',a.version+1);
 RETURN identity_private.remember('correct_alias',p_request,p_scope,args,response);
END $$;
RESET ROLE;
REVOKE CREATE ON SCHEMA foundation,identity,identity_private FROM b4_exec;
GRANT EXECUTE ON FUNCTION foundation.confirm_identity(uuid,uuid,text,integer,uuid,boolean,timestamptz,text),
 foundation.revoke_decision(uuid),identity.confirm_or_execute(uuid,uuid,text,integer,uuid,uuid),
 identity.correct_alias(uuid,uuid,text,text,integer,uuid,uuid) TO b4_client;
COMMIT;
