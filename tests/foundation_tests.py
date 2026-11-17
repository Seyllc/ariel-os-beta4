def run(db):
    scope='00000000-0000-4000-8000-000000000701'
    other='00000000-0000-4000-8000-000000000706'

    def authorization():
        assert db.call('foundation.evaluate','identity','read',scope,'work_context')['result']=='DENY'
        pid=db.grant('read',scope)
        assert db.call('foundation.evaluate','identity','read',scope,'work_context')['policy_id']==pid
        assert db.call('foundation.evaluate','identity','read',other,'work_context')['result']=='DENY'
        assert db.call('foundation.evaluate','identity','read',scope,'other_purpose')['result']=='DENY'
        assert db.call('foundation.evaluate','work','read',scope,'work_context')['result']=='DENY'
        db.call('foundation.revoke_capability',pid,role='owner')
        assert db.call('foundation.evaluate','identity','read',scope,'work_context')['result']=='DENY'
        assert db.sql(f"SELECT version FROM foundation_private.capabilities WHERE policy_id='{pid}';")=='2'
        return 'scope, purpose, domain and committed revocation enforced'
    db.test('M1-context-revocation',authorization)

    def spoof():
        original=db.passwords['agent_a']
        try:
            db.passwords['agent_a']='wrong-synthetic-password'
            assert db.sql('SELECT 1;','agent_a',check=False).returncode!=0
        finally:
            db.passwords['agent_a']=original
        db.denied("SET ROLE owner;")
        db.denied("SET SESSION AUTHORIZATION owner;")
        db.denied("SET ROLE b4_exec;")
        db.denied("SELECT foundation.grant_capability('agent_a','identity','read',"
                  f"'{scope}','work_context',now(),now()+interval '1 hour');")
        assert 'DENY' in db.sql("SET app.actor_id='owner'; SET app.owner='true'; "
            f"SELECT foundation.evaluate('identity','read','{scope}','work_context');",'agent_a')
        db.denied('SELECT * FROM foundation_private.capabilities;')
        db.denied('INSERT INTO foundation_private.actors(db_role,is_owner) VALUES (session_user,true);')
        db.denied('CREATE TABLE public.attack (id int);')
        db.denied(f"BEGIN ISOLATION LEVEL REPEATABLE READ; SELECT foundation.evaluate('identity','read','{scope}','work_context');")
        return 'authenticated login cannot impersonate owner, elevate roles or inject actor metadata'
    db.test('M1-authentication-boundary',spoof)

    def validity():
        for times in ["now()-interval '2 hours',now()-interval '1 hour'", "now()+interval '1 hour',now()+interval '2 hours'"]:
            pid=db.sql("SELECT foundation.grant_capability('agent_a','identity','read',"
                f"'{scope}','work_context',{times});",'owner')
            assert db.call('foundation.evaluate','identity','read',scope,'work_context')['result']=='DENY'
            db.call('foundation.revoke_capability',pid,role='owner')
        return 'expired and future policies do not authorize'
    db.test('M1-validity',validity)
