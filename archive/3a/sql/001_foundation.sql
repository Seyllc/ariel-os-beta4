-- 3A v1. Fresh, isolated PostgreSQL 17 database only. No production bootstrap.
BEGIN;
CREATE ROLE b4_store NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOBYPASSRLS;
CREATE ROLE b4_exec NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOBYPASSRLS;
CREATE ROLE b4_client NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOBYPASSRLS;
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
REVOKE ALL ON DATABASE ariel_3a FROM PUBLIC;
GRANT CONNECT ON DATABASE ariel_3a TO b4_client;
CREATE SCHEMA foundation AUTHORIZATION b4_store;
CREATE SCHEMA foundation_private AUTHORIZATION b4_store;
GRANT USAGE ON SCHEMA foundation TO b4_client, b4_exec;
GRANT USAGE ON SCHEMA foundation_private TO b4_exec;
ALTER DEFAULT PRIVILEGES FOR ROLE b4_store REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
ALTER DEFAULT PRIVILEGES FOR ROLE b4_exec REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
SET ROLE b4_store;
CREATE TABLE foundation_private.actors (
  actor_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  db_role name NOT NULL UNIQUE,
  is_owner boolean NOT NULL DEFAULT false,
  active boolean NOT NULL DEFAULT true
);
CREATE UNIQUE INDEX one_owner ON foundation_private.actors (is_owner) WHERE is_owner;
CREATE TABLE foundation_private.capabilities (
  policy_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_id uuid NOT NULL REFERENCES foundation_private.actors,
  domain text NOT NULL CHECK (domain IN ('identity','work')),
  operation text NOT NULL CHECK (operation IN ('read','propose','execute','create_unit','correct_alias','context_read')),
  scope_id uuid NOT NULL,
  purpose text NOT NULL CHECK (length(purpose) BETWEEN 1 AND 80),
  evidence_kind text CHECK (evidence_kind = 'explicit_attestation'),
  starts_at timestamptz NOT NULL,
  expires_at timestamptz NOT NULL CHECK (expires_at > starts_at),
  version integer NOT NULL DEFAULT 1,
  revoked boolean NOT NULL DEFAULT false,
  granted_by uuid NOT NULL REFERENCES foundation_private.actors,
  CHECK ((domain = 'work' AND operation = 'context_read') OR
         (domain = 'identity' AND operation <> 'context_read')),
  CHECK ((operation = 'create_unit') = (evidence_kind IS NOT NULL))
);
CREATE INDEX capability_lookup ON foundation_private.capabilities
  (actor_id, domain, operation, scope_id, purpose) WHERE NOT revoked;
CREATE UNIQUE INDEX one_active_capability ON foundation_private.capabilities
  (actor_id, domain, operation, scope_id, purpose) WHERE NOT revoked;
CREATE TABLE foundation_private.audit (
  audit_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  occurred_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  actor_role name NOT NULL DEFAULT session_user,
  operation text NOT NULL,
  scope_id uuid,
  result text NOT NULL,
  authority_id uuid,
  authority_version integer,
  request_id uuid
);
RESET ROLE;
GRANT SELECT,INSERT,UPDATE ON foundation_private.actors, foundation_private.capabilities TO b4_exec;
GRANT INSERT ON foundation_private.audit TO b4_exec;
DO $$ DECLARE t text; BEGIN
  FOREACH t IN ARRAY ARRAY['actors','capabilities','audit'] LOOP
    EXECUTE format('ALTER TABLE foundation_private.%I ENABLE ROW LEVEL SECURITY',t);
    EXECUTE format('ALTER TABLE foundation_private.%I FORCE ROW LEVEL SECURITY',t);
    EXECUTE format('CREATE POLICY executor ON foundation_private.%I TO b4_exec USING (true) WITH CHECK (true)',t);
  END LOOP;
END $$;
GRANT CREATE ON SCHEMA foundation, foundation_private TO b4_exec;
SET ROLE b4_exec;

-- No actor/GUC/JWT supplied by a client is used. SESSION_USER is the DB login.
CREATE FUNCTION foundation_private.enter(p_owner boolean DEFAULT false) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF current_setting('transaction_isolation') <> 'read committed' THEN
    RAISE EXCEPTION 'READ_COMMITTED_REQUIRED' USING ERRCODE='25000';
  END IF;
  -- Deliberately serialize this single-owner MVP. Held until commit/rollback.
  PERFORM pg_advisory_xact_lock(347031);
  IF NOT EXISTS (SELECT 1 FROM foundation_private.actors
      WHERE db_role=session_user AND active AND (NOT p_owner OR is_owner)) THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE='42501';
  END IF;
END $$;

CREATE FUNCTION foundation_private.policy(p_domain text,p_op text,p_scope uuid,p_purpose text)
RETURNS uuid LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT c.policy_id FROM foundation_private.capabilities c
  JOIN foundation_private.actors a USING(actor_id)
  WHERE a.db_role=session_user AND a.active AND NOT c.revoked
    AND c.domain=p_domain AND c.operation=p_op AND c.scope_id=p_scope AND c.purpose=p_purpose
    AND c.starts_at<=clock_timestamp() AND c.expires_at>clock_timestamp()
  ORDER BY c.policy_id LIMIT 1
$$;

-- Coarse RLS scope guard; API functions additionally check operation + purpose.
CREATE FUNCTION foundation_private.visible(p_scope uuid) RETURNS boolean
LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT EXISTS (SELECT 1 FROM foundation_private.actors a
    WHERE a.db_role=session_user AND a.active AND (a.is_owner OR EXISTS (
      SELECT 1 FROM foundation_private.capabilities c WHERE c.actor_id=a.actor_id
        AND c.domain='identity' AND c.operation='read' AND c.scope_id=p_scope
        AND NOT c.revoked AND c.starts_at<=clock_timestamp() AND c.expires_at>clock_timestamp())))
$$;

CREATE FUNCTION foundation.evaluate(p_domain text,p_operation text,p_scope uuid,p_purpose text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE pid uuid; ver integer; answer text;
BEGIN
  PERFORM foundation_private.enter();
  pid:=foundation_private.policy(p_domain,p_operation,p_scope,p_purpose);
  SELECT version INTO ver FROM foundation_private.capabilities WHERE policy_id=pid;
  answer:=CASE WHEN pid IS NULL THEN 'DENY' ELSE 'ALLOW' END;
  INSERT INTO foundation_private.audit(operation,scope_id,result,authority_id,authority_version)
    VALUES ('evaluate',p_scope,answer,pid,ver);
  RETURN jsonb_strip_nulls(jsonb_build_object('contract_version',1,'result',answer,'policy_id',pid,'policy_version',ver));
END $$;

CREATE FUNCTION foundation.grant_capability(p_grantee name,p_domain text,p_operation text,
  p_scope uuid,p_purpose text,p_starts timestamptz,p_expires timestamptz,p_evidence text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE pid uuid; target uuid; owner_id uuid;
BEGIN
  PERFORM foundation_private.enter(true);
  SELECT actor_id INTO target FROM foundation_private.actors WHERE db_role=p_grantee AND active AND NOT is_owner;
  SELECT actor_id INTO owner_id FROM foundation_private.actors WHERE db_role=session_user;
  IF target IS NULL THEN RAISE EXCEPTION 'INVALID_GRANTEE' USING ERRCODE='22023'; END IF;
  INSERT INTO foundation_private.capabilities(actor_id,domain,operation,scope_id,purpose,starts_at,expires_at,evidence_kind,granted_by)
    VALUES(target,p_domain,p_operation,p_scope,p_purpose,p_starts,p_expires,p_evidence,owner_id) RETURNING policy_id INTO pid;
  INSERT INTO foundation_private.audit(operation,scope_id,result,authority_id,authority_version)
    VALUES('grant',p_scope,'GRANTED',pid,1);
  RETURN pid;
END $$;

CREATE FUNCTION foundation.revoke_capability(p_policy uuid) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE c foundation_private.capabilities;
BEGIN
  PERFORM foundation_private.enter(true);
  UPDATE foundation_private.capabilities SET revoked=true, version=version+1
    WHERE policy_id=p_policy AND NOT revoked RETURNING * INTO c;
  IF NOT FOUND THEN RETURN jsonb_build_object('result','UNCHANGED'); END IF;
  INSERT INTO foundation_private.audit(operation,scope_id,result,authority_id,authority_version)
    VALUES('revoke',c.scope_id,'REVOKED',c.policy_id,c.version);
  RETURN jsonb_build_object('result','REVOKED','policy_version',c.version);
END $$;
RESET ROLE;
REVOKE CREATE ON SCHEMA foundation,foundation_private FROM b4_exec;
GRANT EXECUTE ON FUNCTION foundation.evaluate(text,text,uuid,text),
  foundation.grant_capability(name,text,text,uuid,text,timestamptz,timestamptz,text),
  foundation.revoke_capability(uuid) TO b4_client;
COMMIT;
