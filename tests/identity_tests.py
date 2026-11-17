import concurrent.futures
import json
import uuid

S701='00000000-0000-4000-8000-000000000701'
S706='00000000-0000-4000-8000-000000000706'
OTHER='00000000-0000-4000-8000-000000000802'
HIDDEN='00000000-0000-4000-8000-000000000999'
PURPOSE='work_context'


def new_id():
    return str(uuid.uuid4())


def propose(db,ref,scope=S706,role='agent_a',evidence='explicit_attestation',request=None,source=None,register=True):
    source=source or new_id()
    if evidence=='explicit_attestation' and register:
        safe=ref.replace("'","''")
        db.sql(f"INSERT INTO work_fixture.attestations VALUES('{source}','{scope}',identity_private.normalize('{safe}'),'explicit_attestation') ON CONFLICT DO NOTHING;")
    return db.call('identity.propose',ref,scope,PURPOSE,source,evidence,request or new_id(),role=role)


def fixture(db):
    for scope in [S701,S706,OTHER,HIDDEN]:
        site='10000000-0000-4000-8000-000000000001' if scope in [S701,S706] else new_id()
        db.sql(f"INSERT INTO work_fixture.contexts(scope_id,site_id,building_id) VALUES('{scope}','{site}',gen_random_uuid());")
    for scope,labels in [(S701,['701A','701B']), (S706,['706A','706D']), (OTHER,['706F']), (HIDDEN,['Sensitive-Sentinel'])]:
        for label in labels:
            eid=new_id()
            db.sql(f"INSERT INTO identity_private.entities(entity_id,scope_id,kind,source_ref) VALUES('{eid}','{scope}','unit',gen_random_uuid());"
                   f"INSERT INTO identity_private.aliases(entity_id,scope_id,spelling,source_ref) VALUES('{eid}','{scope}','{label}',gen_random_uuid());"
                   f"UPDATE work_fixture.contexts SET units=units || jsonb_build_object(lower('{label}'),'{eid}') WHERE scope_id='{scope}';")
    for actor in ['agent_a','agent_b']:
        for scope in [S701,S706,OTHER]:
            for op in ['read','propose','execute','correct_alias']:
                db.grant(op,scope,actor)
            db.grant('context_read',scope,actor,domain='work')


def run(db,stage):
    fixture(db)

    def known():
        r=db.call('identity.resolve','706A',S706,PURPOSE)
        assert r['result']=='RESOLVED' and r['scope_id']==S706 and r['work_registered']
        assert db.sql(f"SELECT count(*) FROM identity_private.entities WHERE entity_id='{r['entity_id']}';")=='1'
        return 'one canonical ID, scoped provenance/version, Work fixture registration'
    db.test('T2C-01',known)

    def ambiguity():
        # Same alias under two sites, with distinct canonical IDs.
        eid=new_id()
        db.sql(f"INSERT INTO identity_private.entities VALUES('{eid}','{S701}','unit',1,gen_random_uuid());"
               f"INSERT INTO identity_private.aliases(entity_id,scope_id,spelling,source_ref) VALUES('{eid}','{S701}','706F',gen_random_uuid());")
        r=db.call('identity.resolve','706F',None,PURPOSE)
        assert r['result']=='AMBIGUOUS' and len(r['candidates'])==2
        assert len({x['entity_id'] for x in r['candidates']})==2
        return 'two visible homonyms, no selected target'
    db.test('T2C-02',ambiguity)

    def insufficient():
        assert db.call('identity.resolve','UNKNOWN',None,PURPOSE)['result']=='NO_REFERENCE'
        assert db.call('identity.resolve','706F',None,PURPOSE)['result']=='AMBIGUOUS'
        assert db.sql('SELECT count(*) FROM identity_private.proposals;')=='0'
        return 'missing context creates no identity or proposal implicitly'
    db.test('T2C-03',insufficient)

    def unknown():
        assert db.call('identity.resolve','706F',S706,PURPOSE)['result']=='UNKNOWN_UNIT_OF_KNOWN_BUILDING'
        r=propose(db,'706F')
        assert r['state']=='OPEN' and r['result']=='IDENTITY_PENDING'
        assert len(r['source_event_refs'])==1
        assert db.sql(f"SELECT count(*) FROM identity_private.aliases WHERE scope_id='{S706}' AND normalized='706f';")=='0'
        return 'local OPEN proposal and synthetic source reference; durable Work event deferred to 3AB'
    db.test('T2C-04',unknown,'PARTIAL')

    def suffix():
        r=propose(db,'701C',S701,evidence='nominal_pattern')
        assert r['state']=='OPEN'
        assert db.sql(f"SELECT count(*) FROM identity_private.aliases WHERE scope_id='{S701}' AND normalized='701c';")=='0'
        return 'suffix pattern produces only local pending proposal; event semantics deferred to 3AB'
    db.test('T2C-05',suffix,'PARTIAL')

    def sharing():
        event_a,event_b=new_id(),new_id()
        with concurrent.futures.ThreadPoolExecutor(2) as pool:
            a=pool.submit(propose,db,'706-shared',S706,'agent_a','explicit_attestation',new_id(),event_a)
            b=pool.submit(propose,db,'706-shared',S706,'agent_b','explicit_attestation',new_id(),event_b)
            ra,rb=a.result(),b.result()
        assert ra['proposal_id']==rb['proposal_id'] and ra['proposal_key']==rb['proposal_key']
        assert ra['source_event_refs']==[event_a] and rb['source_event_refs']==[event_b]
        assert db.sql(f"SELECT count(*) FROM identity_private.proposal_sources WHERE proposal_id='{ra['proposal_id']}';")=='2'
        return 'two concurrent authenticated sessions, one proposal, two distinct synthetic links; effects tested in M3'
    db.test('M2-shared-proposal',sharing)

    def request_reuse():
        req,src=new_id(),new_id()
        a=propose(db,'706-retry',request=req,source=src)
        b=propose(db,'706-retry',request=req,source=src)
        assert a==b
        db.denied(f"SELECT identity.propose('DIFFERENT','{S706}','{PURPOSE}','{src}','explicit_attestation','{req}');")
        assert db.sql(f"SELECT count(*) FROM identity_private.proposals WHERE proposal_id='{a['proposal_id']}';")=='1'
        return 'same request replayed, conflicting payload rejected'
    db.test('M2-request-idempotency',request_reuse)

    def opacity():
        hidden=db.call('identity.resolve','Sensitive-Sentinel',HIDDEN,PURPOSE)
        missing=db.call('identity.resolve','absent',new_id(),PURPOSE)
        assert hidden==missing=={'contract_version':1,'result':'UNAVAILABLE_OR_RESTRICTED'}
        assert db.call('identity.resolve','Sensitive-Sentinel',None,PURPOSE)['result']=='NO_REFERENCE'
        db.denied('SELECT * FROM identity_private.entities;')
        return 'hidden and absent scopes return identical neutral response, no hidden candidate'
    db.test('T2C-13',opacity)

    def isolation():
        for purpose in ['therapy','health','personal']:
            assert db.call('identity.resolve','Sensitive-Sentinel',HIDDEN,purpose)['result']=='UNAVAILABLE_OR_RESTRICTED'
            assert db.call('work_fixture.read_context',HIDDEN,purpose)['result']=='UNAVAILABLE_OR_RESTRICTED'
        db.denied('UPDATE work_fixture.contexts SET active=false;')
        db.denied('INSERT INTO work_fixture.contexts(scope_id,site_id,building_id) VALUES(gen_random_uuid(),gen_random_uuid(),gen_random_uuid());')
        assert db.sql("SELECT count(*) FROM foundation_private.audit WHERE row_to_json(audit)::text LIKE '%Sensitive-Sentinel%';")=='0'
        return 'sensitive sentinel excluded from APIs/audit, Work adapter rejects writes'
    db.test('T2C-14',isolation)
    if stage=='all':
        from effect_tests import run as effects
        effects(db)
