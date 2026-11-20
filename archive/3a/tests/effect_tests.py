import concurrent.futures
import json
import time
from identity_tests import new_id, propose, S701, S706, HIDDEN, PURPOSE


def execute(db,p,role='agent_a',request=None,decision=None):
    return db.call('identity.confirm_or_execute',p['proposal_id'],p['scope_id'],PURPOSE,
                   p['version'],request or new_id(),decision,role=role)


def confirm(db,p,approve=True,request=None,attest=True):
    # The owner must affirm the precise proposal reference; approve alone is not evidence.
    reference=(db.sql(f"SELECT reference FROM identity_private.proposals "
                      f"WHERE proposal_id='{p['proposal_id']}';") if approve and attest else None)
    claim='NULL' if reference is None else "'" + reference.replace("'", "''") + "'"
    return json.loads(db.sql("SELECT foundation.confirm_identity("
        f"'{p['proposal_id']}','{p['scope_id']}','{PURPOSE}',{p['version']},'{request or new_id()}',"
        f"{str(approve).lower()},clock_timestamp()+interval '1 hour',{claim});",'owner'))


def count(db,ref,scope=S701):
    return int(db.sql(f"SELECT count(*) FROM identity_private.aliases WHERE scope_id='{scope}' AND normalized=lower('{ref}');"))


def wait_activity(db,name,waiting=False):
    deadline=time.monotonic()+6
    while time.monotonic()<deadline:
        if waiting:
            where="a.wait_event='advisory'"
        else:
            where="l.locktype='advisory' AND l.granted AND l.objid=347031"
        n=db.sql(f"SELECT count(*) FROM pg_stat_activity a LEFT JOIN pg_locks l ON a.pid=l.pid "
                 f"WHERE a.application_name='{name}' AND {where};")
        if int(n)>0:
            return
        time.sleep(.05)
    raise AssertionError(f'Did not observe lock state: {name}, waiting={waiting}')


def run(db):
    state={}

    def autonomous():
        policy=db.grant('create_unit',S701,evidence='explicit_attestation')
        state['policy']=policy
        p=propose(db,'701-autonomous',S701)
        r=execute(db,p)
        assert r['result']=='IDENTITY_APPLIED' and r['authority_id']==policy and r['authority_version']==1
        assert r['authority_kind']=='policy' and not r['work_registered']
        assert count(db,'701-autonomous')==1
        assert db.sql('SELECT count(*) FROM foundation_private.identity_decisions;')=='0'
        # A permitted naming pattern still cannot replace explicit evidence.
        weak=propose(db,'701-pattern',S701,evidence='nominal_pattern')
        assert execute(db,weak)['reason']=='INSUFFICIENT_EVIDENCE' and count(db,'701-pattern')==0
        return 'one B+ identity effect, versioned policy receipt, no owner prompt; weak evidence still blocked'
    db.test('T2C-06',autonomous)

    def outside_scope():
        a=db.call('work_fixture.read_context',S701,PURPOSE)
        b=db.call('work_fixture.read_context',S706,PURPOSE)
        assert a['site_id']==b['site_id'] and a['building_id']!=b['building_id']
        p=propose(db,'706-no-authority',S706)
        assert execute(db,p)['result']=='IDENTITY_PENDING'
        assert count(db,'706-no-authority',S706)==0
        return '701 policy cannot authorize 706; proposal stays local pending'
    db.test('T2C-07',outside_scope)

    def revocation_races():
        p=propose(db,'701-revoke-first',S701)
        policy=state['policy']
        with concurrent.futures.ThreadPoolExecutor(2) as pool:
            revoke=pool.submit(db.sql,f"BEGIN; SELECT foundation.revoke_capability('{policy}'); SELECT pg_sleep(3); COMMIT;",'owner',app='revoke-first')
            wait_activity(db,'revoke-first')
            stmt=f"SELECT identity.confirm_or_execute('{p['proposal_id']}','{S701}','{PURPOSE}',1,'{new_id()}',NULL);"
            effect=pool.submit(db.sql,stmt,'agent_a',app='effect-waits')
            wait_activity(db,'effect-waits',True)
            revoke.result()
            result=json.loads(effect.result())
        assert result['result']=='IDENTITY_PENDING' and count(db,'701-revoke-first')==0
        policy=db.grant('create_unit',S701,evidence='explicit_attestation')
        p=propose(db,'701-effect-first',S701)
        with concurrent.futures.ThreadPoolExecutor(2) as pool:
            effect=pool.submit(db.sql,f"BEGIN; SELECT identity.confirm_or_execute('{p['proposal_id']}','{S701}','{PURPOSE}',1,'{new_id()}',NULL); SELECT pg_sleep(3); COMMIT;",'agent_a',app='effect-first')
            wait_activity(db,'effect-first')
            revoke=pool.submit(db.sql,f"SELECT foundation.revoke_capability('{policy}');",'owner',app='revoke-waits')
            wait_activity(db,'revoke-waits',True)
            effect_output=effect.result()
            revoke.result()
        assert 'IDENTITY_APPLIED' in effect_output and count(db,'701-effect-first')==1
        assert execute(db,propose(db,'701-after-revoke',S701))['result']=='IDENTITY_PENDING'
        state['policy']=db.grant('create_unit',S701,evidence='explicit_attestation')
        return 'both lock orders observed via pg_locks/pg_stat_activity: revoke-first blocks effect; effect-first commits before revoke'
    db.test('T2C-08',revocation_races)

    def authenticity():
        p=propose(db,'706-authentic',S706)
        assert execute(db,p,decision=new_id())['reason']=='INVALID_DECISION'
        db.denied(f"SELECT foundation.confirm_identity('{p['proposal_id']}','{S706}','{PURPOSE}',1,'{new_id()}',true,clock_timestamp()+interval '1 hour');")
        db.denied('SELECT * FROM foundation_private.identity_decisions;')
        db.denied('SELECT identity_private.remember(\'execute\',gen_random_uuid(),gen_random_uuid(),\'[]\',\'{}\');')
        password=db.passwords['agent_a']
        try:
            db.passwords['agent_a']='intentionally-invalid-synthetic-password'
            assert db.sql('SELECT 1;','agent_a',check=False).returncode!=0
        finally:
            db.passwords['agent_a']=password
        approved=confirm(db,p)
        assert approved['state']=='AUTHORIZED' and count(db,'706-authentic',S706)==0
        r=execute(db,approved,decision=approved['decision_ref'])
        assert r['result']=='IDENTITY_APPLIED' and r['authority_kind']=='owner_decision'
        assert r['evidence_kind']=='owner_reported' and r['evidence_ref']==approved['decision_ref']
        other=propose(db,'706-wrong-decision',S706)
        assert execute(db,other,decision=approved['decision_ref'])['reason']=='INVALID_DECISION'
        assert count(db,'706-wrong-decision',S706)==0
        return 'real SCRAM login and owner-only confirmation; forged/reused-for-other-target decision refs rejected'
    db.test('T2C-09',authenticity)

    def concurrent_effect():
        with concurrent.futures.ThreadPoolExecutor(2) as pool:
            pa=pool.submit(propose,db,'706-concurrent',S706,'agent_a')
            pb=pool.submit(propose,db,'706-concurrent',S706,'agent_b')
            a,b=pa.result(),pb.result()
        assert a['proposal_id']==b['proposal_id']
        approved=confirm(db,a)
        ra,rb=new_id(),new_id()
        with concurrent.futures.ThreadPoolExecutor(2) as pool:
            fa=pool.submit(execute,db,approved,'agent_a',ra,approved['decision_ref'])
            fb=pool.submit(execute,db,approved,'agent_b',rb,approved['decision_ref'])
            out_a,out_b=fa.result(),fb.result()
        assert out_a==out_b and count(db,'706-concurrent',S706)==1
        pid=a['proposal_id']
        assert db.sql(f"SELECT count(*) FROM identity_private.proposal_sources WHERE proposal_id='{pid}';")=='2'
        assert db.sql(f"SELECT count(*) FROM foundation_private.identity_decisions WHERE proposal_id='{pid}';")=='1'
        assert db.sql(f"SELECT count(*) FROM foundation_private.audit WHERE operation='execute' AND authority_id='{approved['decision_ref']}';")=='1'
        state['applied']=(approved,ra,out_a)
        return 'two distinct synthetic events, one shared proposal/owner decision/identity effect and receipt; domain events deferred to 3AB'
    db.test('T2C-10',concurrent_effect,'PARTIAL')

    def retry():
        p,req,original=state['applied']
        assert execute(db,p,request=req,decision=p['decision_ref'])==original
        assert execute(db,p,decision=p['decision_ref'])==original
        assert count(db,'706-concurrent',S706)==1
        db.denied(f"SELECT identity.confirm_or_execute('{p['proposal_id']}','{S706}','{PURPOSE}',{p['version']},'{req}','{new_id()}');")
        return 'same and new call keys replay identical committed Identity receipt; event replay deferred to 3AB'
    db.test('T2C-11',retry,'PARTIAL')

    def changed_work():
        p=confirm(db,propose(db,'706-context-changed',S706))
        db.sql(f"UPDATE work_fixture.contexts SET building_id=gen_random_uuid() WHERE scope_id='{S706}';")
        r=execute(db,p,decision=p['decision_ref'])
        assert r['reason']=='PRECONDITION_CHANGED'
        assert count(db,'706-context-changed',S706)==0
        assert db.call('identity.get_proposal',p['proposal_id'],S706,PURPOSE)['state']=='SUPERSEDED'
        fresh=propose(db,'706-context-changed',S706)
        assert fresh['proposal_id']!=p['proposal_id']
        return 'changed Work version supersedes old proposal with zero effect; new proposal has new preconditions; Work event deferred'
    db.test('T2C-12',changed_work,'PARTIAL')

    def corrections():
        before=db.sql(f"SELECT row_to_json(c)::text FROM work_fixture.contexts c WHERE scope_id='{S706}';")
        resolved=db.call('identity.resolve','706A',S706,PURPOSE)
        alias,eid=resolved['alias_id'],resolved['entity_id']
        db.sql(f"UPDATE identity_private.aliases SET spelling='706Aa' WHERE alias_id='{alias}';")
        req,src=new_id(),new_id()
        r=db.call('identity.correct_alias',alias,S706,PURPOSE,'706A',1,src,req)
        assert r['result']=='IDENTITY_APPLIED' and r['entity_id']==eid and r['alias_version']==2
        assert db.call('identity.correct_alias',alias,S706,PURPOSE,'706A',1,src,req)==r
        assert db.sql(f"SELECT spelling FROM identity_private.alias_history WHERE alias_id='{alias}' AND version=1;")=='706Aa'
        p=confirm(db,propose(db,'706F',S706))
        execute(db,p,decision=p['decision_ref'])
        from_ref=db.call('identity.resolve','706F',S706,PURPOSE)
        r=db.call('identity.correct_alias',from_ref['alias_id'],S706,PURPOSE,'706D',1,new_id(),new_id())
        assert r['state']=='OPEN' and r['reason']=='REFERENT_REVIEW_REQUIRED'
        assert execute(db,r)['reason']=='REVIEW_REQUIRED'
        assert db.call('identity.resolve','706F',S706,PURPOSE)['entity_id']==from_ref['entity_id']
        assert db.call('identity.resolve','706D',S706,PURPOSE)['entity_id']!=from_ref['entity_id']
        after=db.sql(f"SELECT row_to_json(c)::text FROM work_fixture.contexts c WHERE scope_id='{S706}';")
        assert before==after
        return 'real spelling correction versioned on same ID; 706F to 706D becomes non-executable review proposal; Work unchanged'
    db.test('T2C-15',corrections)

    def decision_lifecycle():
        p=confirm(db,propose(db,'706-revoked-decision',S706))
        db.call('foundation.revoke_decision',p['decision_ref'],role='owner')
        assert execute(db,p,decision=p['decision_ref'])['reason']=='INVALID_DECISION'
        p=confirm(db,propose(db,'706-rejected',S706),approve=False)
        assert p['state']=='REJECTED'
        assert execute(db,p,decision=p['decision_ref'])['result']=='IDENTITY_DENIED'
        assert count(db,'706-rejected',S706)==0
        p=confirm(db,propose(db,'706-expired-decision',S706))
        # Synthetic administrative time fixture; runtime clients cannot change expiry.
        db.sql(f"UPDATE foundation_private.identity_decisions SET expires_at=clock_timestamp()-interval '1 second' WHERE decision_id='{p['decision_ref']}';")
        assert execute(db,p,decision=p['decision_ref'])['reason']=='INVALID_DECISION'
        return 'revoked/expired/rejected owner decisions produce zero effects'
    db.test('SEC-decision-lifecycle',decision_lifecycle)

    def confirmation_vs_revoke():
        p=propose(db,'706-confirm-revoke',S706)
        policy=db.sql(f"SELECT policy_id FROM foundation_private.capabilities c JOIN foundation_private.actors a USING(actor_id) WHERE a.db_role='agent_a' AND operation='execute' AND scope_id='{S706}' AND NOT revoked;")
        with concurrent.futures.ThreadPoolExecutor(2) as pool:
            cf=pool.submit(db.sql,f"BEGIN; SELECT foundation.confirm_identity('{p['proposal_id']}','{S706}','{PURPOSE}',1,'{new_id()}',true,clock_timestamp()+interval '1 hour','706-confirm-revoke'); SELECT pg_sleep(3); COMMIT;",'owner',app='confirm-holds')
            wait_activity(db,'confirm-holds')
            rv=pool.submit(db.sql,f"SELECT foundation.revoke_capability('{policy}');",'owner',app='revoke-execution')
            wait_activity(db,'revoke-execution',True)
            out=cf.result()
            rv.result()
        approved=json.loads(out.splitlines()[0])
        assert execute(db,approved,decision=approved['decision_ref'])['result']=='UNAVAILABLE_OR_RESTRICTED'
        assert count(db,'706-confirm-revoke',S706)==0
        db.grant('execute',S706)
        return 'owner confirmation races with execute-capability revocation; confirmation alone cannot bypass new permission check'
    db.test('SEC-confirmation-revocation-race',confirmation_vs_revoke)

    def atomicity():
        db.sql("CREATE FUNCTION public.inject_identity_failure() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN IF NEW.spelling='701-rollback' THEN RAISE EXCEPTION 'synthetic failure'; END IF; RETURN NEW; END $$;"
               "CREATE TRIGGER synthetic_failure BEFORE INSERT ON identity_private.aliases FOR EACH ROW EXECUTE FUNCTION public.inject_identity_failure();")
        p=propose(db,'701-rollback',S701)
        before=db.sql('SELECT count(*) FROM identity_private.entities;')
        req=new_id()
        db.denied(f"SELECT identity.confirm_or_execute('{p['proposal_id']}','{S701}','{PURPOSE}',1,'{req}',NULL);")
        assert db.sql('SELECT count(*) FROM identity_private.entities;')==before
        assert db.sql(f"SELECT count(*) FROM identity_private.requests WHERE request_id='{req}';")=='0'
        assert db.call('identity.get_proposal',p['proposal_id'],S701,PURPOSE)['state']=='OPEN'
        db.sql('DROP TRIGGER synthetic_failure ON identity_private.aliases; DROP FUNCTION public.inject_identity_failure();')
        assert execute(db,p,request=req)['result']=='IDENTITY_APPLIED' and count(db,'701-rollback')==1
        return 'injected alias failure rolls back entity/receipt/request; retry applies once after repair (no event lifecycle)'
    db.test('SEC-identity-atomicity',atomicity)

    def permissions_and_rls():
        assert db.sql("SELECT count(*) FROM pg_roles WHERE rolname IN ('b4_exec','b4_store','b4_client','owner','agent_a','agent_b','denied') AND (rolsuper OR rolcreaterole OR rolbypassrls);")=='0'
        assert db.sql("SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace, LATERAL aclexplode(COALESCE(p.proacl,acldefault('f',p.proowner))) a WHERE n.nspname IN ('foundation','foundation_private','identity','identity_private','work_fixture') AND a.grantee=0 AND a.privilege_type='EXECUTE';")=='0'
        assert db.sql("SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname IN ('foundation_private','identity_private','work_fixture') AND c.relkind='r' AND NOT(c.relrowsecurity AND c.relforcerowsecurity);")=='0'
        assert db.sql("SELECT has_table_privilege('b4_exec','work_fixture.contexts','INSERT,UPDATE,DELETE,TRUNCATE');")=='f'
        db.denied('CREATE TEMP TABLE actors (is_owner bool);')
        # Test-only diagnostic definer deliberately omits any WHERE filter.
        db.sql(f"CREATE FUNCTION identity.rls_probe() RETURNS jsonb LANGUAGE sql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $$ SELECT jsonb_build_object('hidden',count(*) FILTER (WHERE scope_id='{HIDDEN}'),'visible',count(*)) FROM identity_private.entities $$; ALTER FUNCTION identity.rls_probe() OWNER TO b4_exec; REVOKE ALL ON FUNCTION identity.rls_probe() FROM PUBLIC; GRANT EXECUTE ON FUNCTION identity.rls_probe() TO agent_a;")
        r=db.call('identity.rls_probe')
        assert r['hidden']==0 and r['visible']>0
        db.sql(f"CREATE FUNCTION identity.rls_write_probe() RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $$ DECLARE e uuid; BEGIN INSERT INTO identity_private.entities(scope_id,kind,source_ref) VALUES('{S701}','unit',gen_random_uuid()) RETURNING entity_id INTO e; UPDATE identity_private.entities SET scope_id='{HIDDEN}' WHERE entity_id=e; END $$; ALTER FUNCTION identity.rls_write_probe() OWNER TO b4_exec; REVOKE ALL ON FUNCTION identity.rls_write_probe() FROM PUBLIC; GRANT EXECUTE ON FUNCTION identity.rls_write_probe() TO agent_a;")
        error=db.denied('SELECT identity.rls_write_probe();')
        assert 'row-level security' in error
        db.sql('DROP FUNCTION identity.rls_probe(); DROP FUNCTION identity.rls_write_probe();')
        return 'private ACLs, no PUBLIC EXECUTE/BYPASSRLS, forced RLS filters hidden rows and rejects cross-scope UPDATE WITH CHECK'
    db.test('SEC-privileges-RLS',permissions_and_rls)

    def evidence_authority():
        forged=propose(db,'701-fabricated-evidence',S701,register=False)
        assert execute(db,forged)['reason']=='INSUFFICIENT_EVIDENCE'
        assert count(db,'701-fabricated-evidence')==0
        other_source=db.sql("SELECT source_ref FROM work_fixture.attestations WHERE reference_normalized='701-autonomous';")
        wrong=propose(db,'701-wrong-evidence-target',S701,source=other_source,register=False)
        assert execute(db,wrong)['reason']=='INSUFFICIENT_EVIDENCE'
        valid_source=new_id()
        p=propose(db,'701-withdrawn-evidence',S701,source=valid_source)
        db.sql(f"DELETE FROM work_fixture.attestations WHERE source_ref='{valid_source}';")
        assert execute(db,p)['reason']=='INSUFFICIENT_EVIDENCE'
        db.denied("INSERT INTO work_fixture.attestations VALUES(gen_random_uuid(),"
                  f"'{S701}','701-fabricated-evidence','explicit_attestation');")
        assert db.sql("SELECT has_table_privilege('b4_exec','work_fixture.attestations','INSERT,UPDATE,DELETE,TRUNCATE');")=='f'
        return 'client evidence classification is insufficient: synthetic oracle must bind source, scope and reference; no client writes'
    db.test('SEC-evidence-provenance',evidence_authority)

    def read_revocation():
        p,req,original=state['applied']
        policy=db.sql(f"SELECT policy_id FROM foundation_private.capabilities c JOIN foundation_private.actors a USING(actor_id) WHERE a.db_role='agent_a' AND operation='read' AND scope_id='{S706}' AND NOT revoked;")
        db.call('foundation.revoke_capability',policy,role='owner')
        assert execute(db,p,request=req,decision=p['decision_ref'])['result']=='UNAVAILABLE_OR_RESTRICTED'
        assert db.call('identity.get_proposal',p['proposal_id'],S706,PURPOSE)['result']=='UNAVAILABLE_OR_RESTRICTED'
        assert execute(db,p,role='agent_b',decision=p['decision_ref'])==original
        db.grant('read',S706)
        return 'cached receipt and shared proposal cannot bypass current read permission; independently authorized actor still has access'
    db.test('SEC-replay-after-read-revocation',read_revocation)

    def confirm_idempotency():
        p=propose(db,'706-confirm-once',S706)
        req=new_id()
        expiry=db.sql("SELECT (clock_timestamp()+interval '1 hour')::text;")
        stmt=f"SELECT foundation.confirm_identity('{p['proposal_id']}','{S706}','{PURPOSE}',1,'{req}',true,'{expiry}','706-confirm-once');"
        with concurrent.futures.ThreadPoolExecutor(2) as pool:
            a=pool.submit(db.sql,stmt,'owner')
            b=pool.submit(db.sql,stmt,'owner')
            ra,rb=json.loads(a.result()),json.loads(b.result())
        assert ra==rb and ra['state']=='AUTHORIZED'
        assert db.sql(f"SELECT count(*) FROM foundation_private.identity_decisions WHERE proposal_id='{p['proposal_id']}';")=='1'
        assert confirm(db,p)['reason']=='STALE_OR_UNSUPPORTED'
        assert execute(db,ra,decision=ra['decision_ref'])['result']=='IDENTITY_APPLIED'
        return 'concurrent owner confirmation retries yield one decision; stale independent confirmation cannot decide twice'
    db.test('SEC-confirmation-idempotency',confirm_idempotency)

    def same_request_concurrent():
        p=propose(db,'701-same-request',S701)
        req=new_id()
        with concurrent.futures.ThreadPoolExecutor(2) as pool:
            a=pool.submit(execute,db,p,'agent_a',req)
            b=pool.submit(execute,db,p,'agent_a',req)
            ra,rb=a.result(),b.result()
        assert ra==rb and count(db,'701-same-request')==1
        assert db.sql(f"SELECT count(*) FROM identity_private.requests WHERE request_id='{req}';")=='1'
        return 'two concurrent executions of identical actor/request produce one committed mutation and one request receipt'
    db.test('SEC-same-request-concurrency',same_request_concurrent)

    def owner_explicit_attestation():
        # This reference has no synthetic oracle attestation.
        p=propose(db,'706-owner-reported-unit',S706,evidence='unspecified',register=False)
        assert db.sql("SELECT count(*) FROM work_fixture.attestations "
                      "WHERE reference_normalized='706-owner-reported-unit';")=='0'
        generic=json.loads(db.sql("SELECT foundation.confirm_identity("
            f"'{p['proposal_id']}','{S706}','{PURPOSE}',{p['version']},'{new_id()}',"
            "true,clock_timestamp()+interval '1 hour');",'owner'))
        assert generic['result']=='IDENTITY_PENDING'
        assert generic['reason']=='EXPLICIT_OWNER_ATTESTATION_REQUIRED'
        assert db.call('identity.get_proposal',p['proposal_id'],S706,PURPOSE)['state']=='OPEN'
        assert db.sql(f"SELECT count(*) FROM foundation_private.identity_decisions "
                      f"WHERE proposal_id='{p['proposal_id']}';")=='0'
        db.denied("SELECT foundation.confirm_identity("
            f"'{p['proposal_id']}','{S706}','{PURPOSE}',{p['version']},'{new_id()}',"
            "true,clock_timestamp()+interval '1 hour','706-wrong-reference');",role='owner')
        db.denied("SELECT foundation.confirm_identity("
            f"'{p['proposal_id']}','{S706}','{PURPOSE}',{p['version']},'{new_id()}',"
            "true,clock_timestamp()+interval '1 hour','706-owner-reported-unit');",role='agent_a')
        approved=confirm(db,p)
        wrong_scope=db.call('identity.confirm_or_execute',p['proposal_id'],S701,PURPOSE,
                            approved['version'],new_id(),approved['decision_ref'])
        assert wrong_scope['result']=='UNAVAILABLE_OR_RESTRICTED'
        r=execute(db,approved,decision=approved['decision_ref'])
        assert r['result']=='IDENTITY_APPLIED' and r['authority_kind']=='owner_decision'
        assert r['evidence_kind']=='owner_reported' and r['evidence_ref']==approved['decision_ref']
        assert db.sql(f"SELECT source_ref FROM identity_private.entities "
                      f"WHERE entity_id='{r['entity_id']}';")==approved['decision_ref']
        assert not r['work_registered'] and count(db,'706-owner-reported-unit',S706)==1
        assert db.sql(f"SELECT owner_attested_reference FROM foundation_private.identity_decisions "
                      f"WHERE decision_id='{approved['decision_ref']}';")=='706-owner-reported-unit'
        assert execute(db,approved,decision=approved['decision_ref'])==r
        assert count(db,'706-owner-reported-unit',S706)==1
        revoked=confirm(db,propose(db,'706-revoked-owner-claim',S706,evidence='unspecified',register=False))
        db.call('foundation.revoke_decision',revoked['decision_ref'],role='owner')
        assert execute(db,revoked,decision=revoked['decision_ref'])['reason']=='INVALID_DECISION'
        assert count(db,'706-revoked-owner-claim',S706)==0
        return 'authenticated owner claim creates once without B+ oracle; generic, wrong target and forged claim blocked'
    db.test('SEC-owner-explicit-attestation',owner_explicit_attestation)
