"""Synthetic 3A tests. Standard library + local Docker. Never accepts an existing DB."""
import argparse
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import secrets
import shutil
import subprocess
import sys
import time
import uuid

ROOT = Path(__file__).resolve().parents[1]
IMAGE = 'postgres@sha256:0d938e975177bef9f1f61f3f9dbcf2e0aa0a139568f66d3415ed8892eb97f6ac'
S701 = '00000000-0000-4000-8000-000000000701'


def literal(value):
    if value is None:
        return 'NULL'
    if isinstance(value, (dict, list)):
        value = json.dumps(value, ensure_ascii=True)
    return "'" + str(value).replace("'", "''") + "'"


class Lab:
    def __init__(self, docker, context):
        self.docker = docker
        self.context = context
        self.cid = None
        self.results = []
        self.passwords = {r: secrets.token_hex(24) for r in ['postgres','owner','agent_a','agent_b','denied']}
        self.meta = {}

    def cmd(self, args, *, data=None, env=None, check=True, timeout=45):
        p = subprocess.run([self.docker, '--context', self.context, *args], input=data,
                           text=True, encoding='utf-8', capture_output=True,
                           env=env, timeout=timeout)
        if check and p.returncode:
            # Passwords travel through env/stdin, not command arguments or logs.
            raise RuntimeError(f'Docker command {args[0]} failed: {p.stderr.strip()}')
        return p

    def sql(self, statement, role='postgres', *, check=True, app='3a-test'):
        env = dict(os.environ, PGPASSWORD=self.passwords[role])
        p = self.cmd(['exec','-i','-e','PGPASSWORD', self.cid, 'psql','-X','-qAt',
                      '-h','127.0.0.1','-U',role,'-d','ariel_3a','-v','ON_ERROR_STOP=1',
                      '-v','VERBOSITY=terse'],
                     data=f"SET application_name={literal(app)};\n" + statement, env=env, check=False)
        if check and p.returncode:
            raise RuntimeError(f'SQL as {role}: {p.stderr.strip()}')
        return p.stdout.strip() if check else p

    def call(self, function, *args, role='agent_a'):
        out = self.sql(f'SELECT {function}({",".join(literal(x) for x in args)});',role)
        return json.loads(out)

    def denied(self, statement, role='agent_a'):
        result = self.sql(statement, role, check=False)
        assert result.returncode != 0, 'Expected server rejection'
        return result.stderr

    def grant(self, op, scope=S701, actor='agent_a', domain='identity', purpose='work_context', evidence=None):
        return self.sql(f"SELECT foundation.grant_capability({literal(actor)},{literal(domain)},"
                        f"{literal(op)},{literal(scope)},{literal(purpose)},clock_timestamp()-interval '1 second',"
                        f"clock_timestamp()+interval '1 hour',{literal(evidence)});", 'owner')

    def test(self, name, function, coverage='PASS'):
        start = time.monotonic()
        try:
            detail = function() or 'assertions completed'
        except Exception as exc:
            self.results.append({'id':name,'status':'FAIL','detail':str(exc)})
            print(f'FAIL {name}: {exc}', flush=True)
            raise
        row={'id':name,'status':coverage,'detail':detail,'seconds':round(time.monotonic()-start,3)}
        self.results.append(row)
        print(f'{coverage} {name}: {detail}',flush=True)

    def __enter__(self):
        endpoint=json.loads(self.cmd(['context','inspect',self.context]).stdout)[0]['Endpoints']['docker']['Host']
        if not endpoint.startswith(('npipe://','unix://')):
            raise RuntimeError('Only a local named-pipe/Unix-socket Docker endpoint is allowed')
        self.meta={'endpoint':endpoint,'image':IMAGE,
                   'docker':json.loads(self.cmd(['version','--format','{{json .}}']).stdout),
                   'git_commit':subprocess.check_output(['git','rev-parse','HEAD'],cwd=ROOT,text=True).strip(),
                   'working_tree_dirty':bool(subprocess.check_output(['git','status','--porcelain'],cwd=ROOT,text=True).strip()),
                   'started_at_utc':datetime.now(timezone.utc).isoformat(),
                   'python_version':sys.version.split()[0],
                   'sources':{str(p.relative_to(ROOT)).replace('\\','/'):hashlib.sha256(p.read_bytes()).hexdigest()
                       for folder in ['sql','scripts','tests'] for p in sorted((ROOT/folder).glob('*')) if p.suffix in ['.py','.sql']},
                   'migrations':{}}
        env=dict(os.environ,POSTGRES_PASSWORD=self.passwords['postgres'])
        self.cid=self.cmd(['run','--detach','--rm','--pull=never', '--name','ariel-b4-3a-'+uuid.uuid4().hex[:12],
            '--label','ariel.scope=tramo3a','--network','none',
            '--tmpfs','/var/lib/postgresql/data:rw,noexec,nosuid,size=256m',
            '-e','POSTGRES_PASSWORD','-e','POSTGRES_DB=ariel_3a',
            '-e','POSTGRES_INITDB_ARGS=--auth-host=scram-sha-256 --auth-local=scram-sha-256',IMAGE],env=env).stdout.strip()
        try:
            for _ in range(60):
                r=self.cmd(['exec',self.cid,'pg_isready','-U','postgres','-d','ariel_3a'],check=False)
                if r.returncode==0:
                    # initdb temporarily starts a socket-only server; require TCP too.
                    probe=self.sql('SELECT 1;',check=False)
                    if probe.returncode==0:
                        break
                time.sleep(.25)
            else:
                raise RuntimeError('PostgreSQL did not become ready')
            assert 170000 <= int(self.sql("SHOW server_version_num;")) < 180000
            self.meta['postgres']=self.sql('SELECT version();')
            auth=json.loads(self.sql("SELECT json_agg(DISTINCT auth_method) FROM pg_hba_file_rules;"))
            assert auth==['scram-sha-256'], 'Every HBA rule must require SCRAM authentication'
            self.meta['authentication_methods']=auth
            inspect=json.loads(self.cmd(['inspect',self.cid]).stdout)[0]
            assert inspect['HostConfig']['NetworkMode']=='none'
            assert not inspect['HostConfig']['PortBindings'] and not inspect['Mounts']
            assert inspect['HostConfig']['AutoRemove']
            self.meta['isolation']={'network':'none','ports':[],'mounts':[], 'pgdata':'tmpfs','auto_remove':True}
            return self
        except BaseException:
            self.__exit__(None,None,None)
            raise

    def migrate(self, maximum):
        for path in sorted((ROOT/'sql').glob('*.sql')):
            if int(path.name[:3]) <= maximum:
                self.sql(path.read_text(encoding='utf-8'))
                self.meta['migrations'][path.name]=hashlib.sha256(path.read_bytes()).hexdigest()
        for role in ['owner','agent_a','agent_b','denied']:
            self.sql(f'CREATE ROLE {role} LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOBYPASSRLS '
                     f'PASSWORD {literal(self.passwords[role])} IN ROLE b4_client; '
                     f'ALTER ROLE {role} SET statement_timeout=\'10s\'; '
                     f'ALTER ROLE {role} SET idle_in_transaction_session_timeout=\'10s\'; '
                     f'INSERT INTO foundation_private.actors(db_role,is_owner) VALUES ({literal(role)},{str(role=="owner").lower()});')

    def __exit__(self, *args):
        if self.cid:
            self.cmd(['stop','--timeout','5',self.cid])
            remains=self.cmd(['ps','-a','--filter',f'id={self.cid}','--format','{{.ID}}']).stdout.strip()
            assert not remains, 'Container cleanup failed'
            self.meta['cleanup_verified']=True
            print('CLEANUP verified: disposable container removed',flush=True)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--stage',choices=['m1','m2','all'],default='all')
    parser.add_argument('--docker',default=shutil.which('docker') or str(Path.home()/'AppData/Local/Programs/DockerDesktop/resources/bin/docker.exe'))
    parser.add_argument('--context',default='desktop-linux')
    parser.add_argument('--report',type=Path,default=ROOT/'work/last-test-report.json')
    args=parser.parse_args()
    lab=Lab(args.docker,args.context)
    sys.path.insert(0,str(ROOT/'tests'))
    try:
        with lab:
            lab.migrate({'m1':1,'m2':2,'all':3}[args.stage])
            from foundation_tests import run
            run(lab)
            if args.stage != 'm1':
                from identity_tests import run as run_identity
                run_identity(lab,args.stage)
    finally:
        args.report.parent.mkdir(parents=True,exist_ok=True)
        args.report.write_text(json.dumps({'environment':lab.meta,'tests':lab.results},indent=2),encoding='utf-8')


if __name__=='__main__':
    main()
