-- Ariel OS Beta 4 / 3AB M1: isolated synthetic event storage.
-- Prototype only. Requires 001-003 and database ariel_3a. NOT RUN.
BEGIN;
DO $$
BEGIN
  IF current_database() <> 'ariel_3a' THEN
    RAISE EXCEPTION 'SYNTHETIC_LAB_ONLY';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='foundation_private.capabilities'::regclass
      AND conname='capabilities_operation_check'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='foundation_private.capabilities'::regclass
      AND conname='capabilities_check'
  ) THEN
    RAISE EXCEPTION 'UNEXPECTED_3A_FOUNDATION_CONTRACT';
  END IF;
END $$;

-- Explicit Work event privileges; do not reuse Identity or work/context_read.
-- Existing grants remain unchanged. No Work event capability is auto-granted.
ALTER TABLE foundation_private.capabilities
  DROP CONSTRAINT capabilities_operation_check,
  DROP CONSTRAINT capabilities_check;
ALTER TABLE foundation_private.capabilities
  ADD CONSTRAINT b4_3ab_operations
    CHECK (operation IN ('read','propose','execute','create_unit','correct_alias',
      'context_read','event_read','event_ingest','event_process','event_apply','event_recover','unit_register')),
  ADD CONSTRAINT b4_3ab_domain_operations
    CHECK ((domain='identity' AND operation IN
       ('read','propose','execute','create_unit','correct_alias'))
      OR (domain='work' AND operation IN
       ('context_read','event_read','event_ingest','event_process','event_apply','event_recover','unit_register')));

CREATE SCHEMA event_private AUTHORIZATION b4_store;
CREATE SCHEMA event_runtime AUTHORIZATION b4_store;
GRANT USAGE ON SCHEMA event_private TO b4_exec;
GRANT USAGE ON SCHEMA event_runtime TO b4_client,b4_exec;

SET ROLE b4_store;
CREATE TABLE event_private.events (
  event_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  scope_id uuid NOT NULL REFERENCES work_fixture.contexts,
  purpose text NOT NULL CHECK (length(purpose) BETWEEN 1 AND 80),
  source_ref uuid NOT NULL,
  source_kind text NOT NULL DEFAULT 'synthetic_claim' CHECK (source_kind='synthetic_claim'),
  submitted_by name NOT NULL DEFAULT session_user,
  event_kind text NOT NULL CHECK (event_kind IN ('unit_observation','invalid_synthetic')),
  reference text NOT NULL CHECK (length(btrim(reference)) BETWEEN 1 AND 120),
  normalized text GENERATED ALWAYS AS
    (lower(regexp_replace(btrim(reference),'\s+',' ','g'))) STORED,
  technical_state text NOT NULL DEFAULT 'RECEIVED'
    CHECK (technical_state IN ('RECEIVED','PROCESSING','WAITING','RETRYING','DONE','INCIDENT')),
  semantic_result text CHECK (semantic_result IN
    ('APPLIED','REJECTED','AWAITING_CONFIRMATION')),
  semantic_reason text,
  technical_reason text,
  identity_propose_request_id uuid NOT NULL DEFAULT gen_random_uuid(),
  identity_execute_request_id uuid NOT NULL DEFAULT gen_random_uuid(),
  proposal_id uuid REFERENCES identity_private.proposals,
  identity_id uuid REFERENCES identity_private.entities,
  identity_receipt jsonb,
  work_receipt jsonb,
  event_receipt jsonb,
  claim_token uuid,
  claimed_by name,
  lease_expires_at timestamptz,
  attempts integer NOT NULL DEFAULT 0 CHECK (attempts >= 0),
  max_attempts integer NOT NULL DEFAULT 3 CHECK (max_attempts BETWEEN 1 AND 10),
  next_retry_at timestamptz,
  version integer NOT NULL DEFAULT 1,
  received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  touched_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  UNIQUE(scope_id,source_ref),
  CHECK ((technical_state='DONE') = COALESCE(semantic_result IN ('APPLIED','REJECTED'),false)),
  CHECK (technical_state NOT IN ('RETRYING','INCIDENT','RECEIVED','PROCESSING')
    OR semantic_result IS NULL),
  CHECK ((technical_state='WAITING') = COALESCE(semantic_result='AWAITING_CONFIRMATION',false)),
  CHECK ((technical_state='PROCESSING' AND claim_token IS NOT NULL AND
           claimed_by IS NOT NULL AND lease_expires_at IS NOT NULL)
       OR (technical_state<>'PROCESSING' AND claim_token IS NULL AND
           claimed_by IS NULL AND lease_expires_at IS NULL))
);
CREATE INDEX event_pending ON event_private.events
  (scope_id,purpose,technical_state,lease_expires_at,next_retry_at);

CREATE TABLE event_private.submissions (
  event_id uuid NOT NULL REFERENCES event_private.events,
  scope_id uuid NOT NULL,
  purpose text NOT NULL,
  submitted_by name NOT NULL DEFAULT session_user,
  request_id uuid NOT NULL,
  recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY(event_id,submitted_by),
  UNIQUE(submitted_by,request_id)
);
CREATE TABLE event_private.requests (
  actor_role name NOT NULL DEFAULT session_user,
  operation text NOT NULL,
  request_id uuid NOT NULL,
  scope_id uuid NOT NULL,
  purpose text NOT NULL,
  arguments jsonb NOT NULL,
  response jsonb NOT NULL,
  PRIMARY KEY(actor_role,operation,request_id)
);
CREATE TABLE event_private.incidents (
  incident_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  event_id uuid NOT NULL UNIQUE REFERENCES event_private.events,
  scope_id uuid NOT NULL,
  purpose text NOT NULL,
  cause_code text NOT NULL,
  attempts integer NOT NULL,
  responsibility text NOT NULL DEFAULT 'synthetic_operator',
  recovery_route text NOT NULL,
  recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  resolved_at timestamptz,
  resolution_code text
);

-- Synthetic Work adapter, separate from Runtime event records.
CREATE TABLE work_fixture.event_effects (
  event_id uuid PRIMARY KEY REFERENCES event_private.events,
  scope_id uuid NOT NULL,
  entity_id uuid NOT NULL REFERENCES identity_private.entities,
  receipt_id uuid NOT NULL UNIQUE DEFAULT gen_random_uuid(),
  applied_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  work_context_version integer NOT NULL
);
-- Controlled by test administrator only; not by b4_client or b4_exec INSERT.
CREATE TABLE work_fixture.failure_injections (
  event_id uuid PRIMARY KEY REFERENCES event_private.events,
  scope_id uuid NOT NULL,
  purpose text NOT NULL,
  remaining integer NOT NULL CHECK (remaining BETWEEN 0 AND 10),
  failure_code text NOT NULL DEFAULT 'SYNTHETIC_TRANSIENT'
    CHECK (failure_code='SYNTHETIC_TRANSIENT')
);
RESET ROLE;

-- The elevated executor is not a login. Force scope filtering everywhere.
GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA event_private TO b4_exec;
GRANT SELECT,INSERT ON work_fixture.event_effects TO b4_exec;
GRANT SELECT,UPDATE(remaining) ON work_fixture.failure_injections TO b4_exec;
GRANT UPDATE(units) ON work_fixture.contexts TO b4_exec;
GRANT CREATE ON SCHEMA event_private TO b4_exec;
SET ROLE b4_exec;
CREATE FUNCTION event_private.visible(p_scope uuid,p_purpose text) RETURNS boolean
LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $$
  SELECT foundation_private.policy('work','event_read',p_scope,p_purpose) IS NOT NULL
$$;
RESET ROLE;
REVOKE CREATE ON SCHEMA event_private FROM b4_exec;

DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['events','submissions','requests','incidents'] LOOP
    EXECUTE format('ALTER TABLE event_private.%I ENABLE ROW LEVEL SECURITY',t);
    EXECUTE format('ALTER TABLE event_private.%I FORCE ROW LEVEL SECURITY',t);
    EXECUTE format('CREATE POLICY scoped ON event_private.%I TO b4_exec USING (event_private.visible(scope_id,purpose)) WITH CHECK (event_private.visible(scope_id,purpose))',t);
  END LOOP;
END $$;
ALTER TABLE work_fixture.event_effects ENABLE ROW LEVEL SECURITY;
ALTER TABLE work_fixture.event_effects FORCE ROW LEVEL SECURITY;
-- An effect is only read/written while the actor has Work event visibility.
CREATE POLICY scoped ON work_fixture.event_effects TO b4_exec
  USING (EXISTS (
    SELECT 1 FROM event_private.events e
     WHERE e.event_id=work_fixture.event_effects.event_id
       AND e.scope_id=work_fixture.event_effects.scope_id
       AND event_private.visible(e.scope_id,e.purpose)))
  WITH CHECK (EXISTS (
    SELECT 1 FROM event_private.events e
     WHERE e.event_id=work_fixture.event_effects.event_id
       AND e.scope_id=work_fixture.event_effects.scope_id
       AND event_private.visible(e.scope_id,e.purpose)));
ALTER TABLE work_fixture.failure_injections ENABLE ROW LEVEL SECURITY;
ALTER TABLE work_fixture.failure_injections FORCE ROW LEVEL SECURITY;
CREATE POLICY scoped ON work_fixture.failure_injections TO b4_exec
  USING (event_private.visible(scope_id,purpose))
  WITH CHECK (event_private.visible(scope_id,purpose));

-- Fixture administrator updates also serialize against event APIs.
CREATE TRIGGER fixture_effect_change BEFORE INSERT OR UPDATE OR DELETE
  ON work_fixture.event_effects FOR EACH ROW EXECUTE FUNCTION work_fixture.lock_change();
CREATE TRIGGER fixture_failure_change BEFORE INSERT OR UPDATE OR DELETE
  ON work_fixture.failure_injections FOR EACH ROW EXECUTE FUNCTION work_fixture.lock_change();
COMMIT;
