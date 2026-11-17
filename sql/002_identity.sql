BEGIN;
CREATE SCHEMA identity AUTHORIZATION b4_store;
CREATE SCHEMA identity_private AUTHORIZATION b4_store;
CREATE SCHEMA work_fixture AUTHORIZATION b4_store;
GRANT USAGE ON SCHEMA identity,work_fixture TO b4_client,b4_exec;
GRANT USAGE ON SCHEMA identity_private TO b4_exec;
SET ROLE b4_store;
-- Fixture authority only: Identity never writes or owns this hierarchy.
CREATE TABLE work_fixture.contexts (
  scope_id uuid PRIMARY KEY,
  site_id uuid NOT NULL,
  building_id uuid NOT NULL,
  version integer NOT NULL DEFAULT 1,
  active boolean NOT NULL DEFAULT true,
  units jsonb NOT NULL DEFAULT '{}' CHECK (jsonb_typeof(units)='object')
);
-- Synthetic evidence oracle, seeded only by the test administrator. Not an event inbox.
CREATE TABLE work_fixture.attestations (
  source_ref uuid PRIMARY KEY,
  scope_id uuid NOT NULL REFERENCES work_fixture.contexts,
  reference_normalized text NOT NULL,
  evidence_kind text NOT NULL CHECK(evidence_kind='explicit_attestation')
);
CREATE TABLE identity_private.entities (
  entity_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  scope_id uuid NOT NULL,
  kind text NOT NULL CHECK (kind IN ('unit','building','site','person','organization','project')),
  version integer NOT NULL DEFAULT 1,
  source_ref uuid NOT NULL,
  UNIQUE(entity_id,scope_id)
);
CREATE TABLE identity_private.aliases (
  alias_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  entity_id uuid NOT NULL,
  scope_id uuid NOT NULL,
  spelling text NOT NULL CHECK (length(btrim(spelling)) BETWEEN 1 AND 120),
  normalized text GENERATED ALWAYS AS (lower(regexp_replace(btrim(spelling),'\s+',' ','g'))) STORED,
  version integer NOT NULL DEFAULT 1,
  source_ref uuid NOT NULL,
  FOREIGN KEY(entity_id,scope_id) REFERENCES identity_private.entities(entity_id,scope_id),
  UNIQUE(scope_id,normalized,entity_id)
);
CREATE INDEX alias_resolution ON identity_private.aliases(normalized,scope_id);
CREATE TABLE identity_private.proposals (
  proposal_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  proposal_key jsonb NOT NULL UNIQUE,
  scope_id uuid NOT NULL,
  purpose text NOT NULL,
  intent text NOT NULL CHECK(intent IN ('create_unit','review_reference')),
  reference text NOT NULL,
  normalized text NOT NULL,
  work_version integer NOT NULL,
  state text NOT NULL DEFAULT 'OPEN' CHECK(state IN ('OPEN','AUTHORIZED','APPLIED','REJECTED','SUPERSEDED')),
  version integer NOT NULL DEFAULT 1,
  from_entity uuid,
  to_entity uuid,
  entity_id uuid REFERENCES identity_private.entities,
  receipt jsonb
);
CREATE TABLE identity_private.proposal_sources (
  proposal_id uuid NOT NULL REFERENCES identity_private.proposals,
  source_event_id uuid NOT NULL,
  scope_id uuid NOT NULL,
  submitted_by name NOT NULL DEFAULT session_user,
  evidence_kind text NOT NULL CHECK(evidence_kind IN ('explicit_attestation','nominal_pattern','unspecified')),
  PRIMARY KEY(proposal_id,source_event_id)
);
CREATE TABLE identity_private.requests (
  actor_role name NOT NULL DEFAULT session_user,
  operation text NOT NULL,
  request_id uuid NOT NULL,
  scope_id uuid NOT NULL,
  arguments jsonb NOT NULL,
  response jsonb NOT NULL,
  PRIMARY KEY(actor_role,operation,request_id)
);
CREATE TABLE identity_private.alias_history (
  alias_id uuid NOT NULL,
  version integer NOT NULL,
  scope_id uuid NOT NULL,
  entity_id uuid NOT NULL,
  spelling text NOT NULL,
  source_ref uuid NOT NULL,
  corrected_by name NOT NULL DEFAULT session_user,
  PRIMARY KEY(alias_id,version)
);
RESET ROLE;
GRANT SELECT ON work_fixture.contexts,work_fixture.attestations TO b4_exec;
GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA identity_private TO b4_exec;
DO $$ DECLARE t text; BEGIN
  FOREACH t IN ARRAY ARRAY['entities','aliases','proposals','proposal_sources','requests','alias_history'] LOOP
    EXECUTE format('ALTER TABLE identity_private.%I ENABLE ROW LEVEL SECURITY',t);
    EXECUTE format('ALTER TABLE identity_private.%I FORCE ROW LEVEL SECURITY',t);
    EXECUTE format('CREATE POLICY contextual ON identity_private.%I TO b4_exec USING (foundation_private.visible(scope_id)) WITH CHECK (foundation_private.visible(scope_id))',t);
  END LOOP;
END $$;
ALTER TABLE work_fixture.contexts ENABLE ROW LEVEL SECURITY;
ALTER TABLE work_fixture.contexts FORCE ROW LEVEL SECURITY;
CREATE POLICY contextual ON work_fixture.contexts TO b4_exec
  USING (foundation_private.visible(scope_id));
ALTER TABLE work_fixture.attestations ENABLE ROW LEVEL SECURITY;
ALTER TABLE work_fixture.attestations FORCE ROW LEVEL SECURITY;
CREATE POLICY contextual ON work_fixture.attestations TO b4_exec
  USING (foundation_private.visible(scope_id));
GRANT CREATE ON SCHEMA identity,identity_private,work_fixture TO b4_exec;
SET ROLE b4_exec;

CREATE FUNCTION identity_private.normalize(p_text text) RETURNS text
LANGUAGE sql IMMUTABLE SET search_path=pg_catalog,pg_temp AS $$
 SELECT lower(regexp_replace(btrim(p_text),'\s+',' ','g'))
$$;
CREATE FUNCTION identity_private.neutral() RETURNS jsonb
LANGUAGE sql IMMUTABLE SET search_path=pg_catalog,pg_temp AS $$
 SELECT jsonb_build_object('contract_version',1,'result','UNAVAILABLE_OR_RESTRICTED')
$$;
CREATE FUNCTION identity_private.can_read(p_scope uuid,p_purpose text) RETURNS boolean
LANGUAGE sql VOLATILE SET search_path=pg_catalog,pg_temp AS $$
 SELECT foundation_private.policy('identity','read',p_scope,p_purpose) IS NOT NULL
    AND foundation_private.policy('work','context_read',p_scope,p_purpose) IS NOT NULL
$$;
CREATE FUNCTION identity_private.replay(p_op text,p_id uuid,p_args jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $$
DECLARE r identity_private.requests;
BEGIN
 SELECT * INTO r FROM identity_private.requests WHERE actor_role=session_user AND operation=p_op AND request_id=p_id;
 IF FOUND THEN
   IF r.arguments<>p_args THEN RAISE EXCEPTION 'REQUEST_CONFLICT' USING ERRCODE='22023'; END IF;
   RETURN r.response;
 END IF;
 RETURN NULL;
END $$;
CREATE FUNCTION identity_private.remember(p_op text,p_id uuid,p_scope uuid,p_args jsonb,p_response jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $$
BEGIN
 INSERT INTO identity_private.requests(operation,request_id,scope_id,arguments,response)
   VALUES(p_op,p_id,p_scope,p_args,p_response);
 RETURN p_response;
END $$;
CREATE FUNCTION identity_private.proposal_view(p_id uuid) RETURNS jsonb
LANGUAGE sql VOLATILE SET search_path=pg_catalog,pg_temp AS $$
 SELECT jsonb_build_object('contract_version',1,'result',CASE WHEN p.state='APPLIED' THEN 'IDENTITY_APPLIED'
   WHEN p.state IN ('REJECTED','SUPERSEDED') THEN 'IDENTITY_DENIED' ELSE 'IDENTITY_PENDING' END,
   'proposal_id',p.proposal_id,'proposal_key',p.proposal_key,'state',p.state,'version',p.version,
   'scope_id',p.scope_id,'work_context_version',p.work_version,
   'source_event_refs',COALESCE((SELECT jsonb_agg(s.source_event_id ORDER BY s.source_event_id)
     FROM identity_private.proposal_sources s WHERE s.proposal_id=p.proposal_id AND s.submitted_by=session_user),'[]'::jsonb))
 FROM identity_private.proposals p WHERE p.proposal_id=p_id
$$;

CREATE FUNCTION work_fixture.read_context(p_scope uuid,p_purpose text) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $$
DECLARE c work_fixture.contexts;
BEGIN
 PERFORM foundation_private.enter();
 IF NOT identity_private.can_read(p_scope,p_purpose) THEN RETURN identity_private.neutral(); END IF;
 SELECT * INTO c FROM work_fixture.contexts WHERE scope_id=p_scope AND active;
 IF NOT FOUND THEN RETURN identity_private.neutral(); END IF;
 RETURN jsonb_build_object('scope_id',c.scope_id,'site_id',c.site_id,'building_id',c.building_id,
   'version',c.version,'units',c.units,'synthetic',true);
END $$;

-- Test-harness updates acquire the same serialization lock. No client can invoke DML.
CREATE FUNCTION work_fixture.lock_change() RETURNS trigger
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $$
BEGIN
 PERFORM pg_advisory_xact_lock(347031);
 IF TG_OP='DELETE' THEN RETURN OLD; END IF;
 IF TG_OP='UPDATE' AND TG_TABLE_NAME='contexts' THEN NEW.version:=OLD.version+1; END IF;
 RETURN NEW;
END $$;
RESET ROLE;
CREATE TRIGGER lock_context_change BEFORE INSERT OR UPDATE OR DELETE ON work_fixture.contexts
 FOR EACH ROW EXECUTE FUNCTION work_fixture.lock_change();
CREATE TRIGGER lock_attestation_change BEFORE INSERT OR UPDATE OR DELETE ON work_fixture.attestations
 FOR EACH ROW EXECUTE FUNCTION work_fixture.lock_change();
SET ROLE b4_exec;

CREATE FUNCTION identity.resolve(p_reference text,p_scope uuid,p_purpose text,p_kind text DEFAULT 'unit')
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $$
DECLARE matches jsonb; item jsonb; n integer; c work_fixture.contexts;
BEGIN
 PERFORM foundation_private.enter();
 IF p_scope IS NOT NULL AND NOT identity_private.can_read(p_scope,p_purpose) THEN RETURN identity_private.neutral(); END IF;
 IF p_reference IS NULL OR btrim(p_reference)='' OR length(p_reference)>120 THEN
   RETURN jsonb_build_object('contract_version',1,'result','NO_REFERENCE');
 END IF;
 SELECT COALESCE(jsonb_agg(x),'[]'::jsonb) INTO matches FROM (
   SELECT e.entity_id,e.kind,e.version AS identity_version,a.alias_id,a.version AS alias_version,
     a.scope_id,wc.version AS work_context_version,
     COALESCE(wc.units->>a.normalized=e.entity_id::text,false) AS work_registered
   FROM identity_private.aliases a JOIN identity_private.entities e USING(entity_id,scope_id)
   JOIN work_fixture.contexts wc ON wc.scope_id=a.scope_id AND wc.active
   WHERE a.normalized=identity_private.normalize(p_reference) AND e.kind=p_kind
     AND (p_scope IS NULL OR a.scope_id=p_scope) AND identity_private.can_read(a.scope_id,p_purpose)
   ORDER BY e.entity_id LIMIT 21
 ) x;
 n:=jsonb_array_length(matches);
 IF n=1 THEN RETURN jsonb_build_object('contract_version',1,'result','RESOLVED') || (matches->0); END IF;
 IF n>1 THEN RETURN jsonb_build_object('contract_version',1,'result','AMBIGUOUS','candidates',matches); END IF;
 IF p_scope IS NULL THEN RETURN jsonb_build_object('contract_version',1,'result','NO_REFERENCE'); END IF;
 SELECT * INTO c FROM work_fixture.contexts WHERE scope_id=p_scope AND active;
 IF NOT FOUND THEN RETURN identity_private.neutral(); END IF;
 RETURN jsonb_build_object('contract_version',1,'result',CASE WHEN p_kind='unit'
   THEN 'UNKNOWN_UNIT_OF_KNOWN_BUILDING' ELSE 'UNKNOWN_PROPERTY' END,
   'scope_id',p_scope,'work_context_version',c.version);
END $$;

CREATE FUNCTION identity.propose(p_reference text,p_scope uuid,p_purpose text,
 p_source_event uuid,p_evidence text,p_request uuid) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $$
DECLARE c work_fixture.contexts; key jsonb; args jsonb; response jsonb; pid uuid; norm text;
BEGIN
 PERFORM foundation_private.enter();
 IF NOT identity_private.can_read(p_scope,p_purpose) OR
   foundation_private.policy('identity','propose',p_scope,p_purpose) IS NULL THEN RETURN identity_private.neutral(); END IF;
 IF p_reference IS NULL OR length(btrim(p_reference)) NOT BETWEEN 1 AND 120 OR p_source_event IS NULL
   OR p_request IS NULL OR p_evidence IS NULL OR p_evidence NOT IN ('explicit_attestation','nominal_pattern','unspecified') THEN
   RAISE EXCEPTION 'INVALID_REQUEST' USING ERRCODE='22023';
 END IF;
 args:=jsonb_build_array(p_reference,p_scope,p_purpose,p_source_event,p_evidence);
 response:=identity_private.replay('propose',p_request,args);
 IF response IS NOT NULL THEN RETURN response; END IF;
 SELECT * INTO c FROM work_fixture.contexts WHERE scope_id=p_scope AND active;
 IF NOT FOUND THEN RETURN identity_private.neutral(); END IF;
 norm:=identity_private.normalize(p_reference);
 key:=jsonb_build_array(1,'identity',p_scope,p_purpose,'create_unit',norm,c.version);
 INSERT INTO identity_private.proposals(proposal_key,scope_id,purpose,intent,reference,normalized,work_version)
   VALUES(key,p_scope,p_purpose,'create_unit',p_reference,norm,c.version)
   ON CONFLICT(proposal_key) DO NOTHING RETURNING proposal_id INTO pid;
 IF pid IS NULL THEN SELECT proposal_id INTO pid FROM identity_private.proposals WHERE proposal_key=key; END IF;
 INSERT INTO identity_private.proposal_sources(proposal_id,source_event_id,scope_id,evidence_kind)
   VALUES(pid,p_source_event,p_scope,p_evidence) ON CONFLICT(proposal_id,source_event_id) DO NOTHING;
 response:=identity_private.proposal_view(pid);
 INSERT INTO foundation_private.audit(operation,scope_id,result,request_id) VALUES('propose',p_scope,'IDENTITY_PENDING',p_request);
 RETURN identity_private.remember('propose',p_request,p_scope,args,response);
END $$;

CREATE FUNCTION identity.get_proposal(p_id uuid,p_scope uuid,p_purpose text) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $$
BEGIN
 PERFORM foundation_private.enter();
 IF NOT identity_private.can_read(p_scope,p_purpose) THEN RETURN identity_private.neutral(); END IF;
 IF NOT EXISTS(SELECT 1 FROM identity_private.proposals WHERE proposal_id=p_id AND scope_id=p_scope AND purpose=p_purpose)
 THEN RETURN identity_private.neutral(); END IF;
 RETURN identity_private.proposal_view(p_id);
END $$;
RESET ROLE;
REVOKE CREATE ON SCHEMA identity,identity_private,work_fixture FROM b4_exec;
GRANT EXECUTE ON FUNCTION identity.resolve(text,uuid,text,text),identity.propose(text,uuid,text,uuid,text,uuid),
 identity.get_proposal(uuid,uuid,text),work_fixture.read_context(uuid,text) TO b4_client;
COMMIT;
