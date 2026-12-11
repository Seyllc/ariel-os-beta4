"""Integration test against disposable GoTrue + PostgREST. See PROFILE_P3_TESTING.md."""
import base64
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import secrets
import subprocess
import sys
import time
from urllib.error import HTTPError
from uuid import UUID, uuid4

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools/profile"))
from owner_client import post, submit


AUTH = "http://127.0.0.1:58571"
REST = "http://127.0.0.1:58572"


def sql(statement):
    return subprocess.run(["psql", "-XAtq", "-v", "ON_ERROR_STOP=1"], input=statement,
                          text=True, capture_output=True, check=True).stdout.strip()


def expect_error(fn, codes):
    try:
        for attempt in range(4):
            try:
                fn()
                break
            except ConnectionResetError:
                if attempt == 3:
                    raise
                time.sleep(0.2)
    except HTTPError as err:
        body = json.load(err)
        assert body.get("code") in codes and "id" not in body, (err.code, body.get("code"))
    else:
        raise AssertionError("Unexpected owner receipt")


def main():
    if (os.environ.get("PGHOST"), os.environ.get("PGDATABASE")) != ("127.0.0.1", "p3a_124"):
        raise SystemExit("Requires the disposable p3a_124 PostgreSQL fixture on loopback")
    assert sql("select count(*) from profile.owner_principal p join identity.entity e on e.id=p.owner_id "
               "where e.label='Fictional PRF owner' and p.owner_id=profile.current_owner()") == "1"
    creds = {"email": f"fixture-{uuid4().hex}@example.invalid", "password": secrets.token_urlsafe(32)}
    post(AUTH + "/signup", creds, "synthetic")
    session = post(AUTH + "/token?grant_type=password", creds, "synthetic")
    uid = UUID(session["user"]["id"])
    token = session["access_token"]
    policy = dict(op="decide_source_policy", domain="profile", source_class="OWNER_DECLARATION",
                  sensitivity="NORMAL", purpose="CONTEXT", operation="USE", allowed=True)
    version = int(sql("select coalesce(max(version),0) from profile.source_policy where domain='profile' and "
                      "source_class='OWNER_DECLARATION' and sensitivity='NORMAL' and purpose='CONTEXT' and operation='USE'"))
    request = dict(policy, submission_ref=str(uuid4()), expected_version=version)
    send = lambda jwt, args: submit(REST, "synthetic", jwt, args)
    expect_error(lambda: send(token, request), {"42501"})
    sql("insert into profile_runtime.binding select true,id,owner_id,'" + str(uid) +
        "',true from profile.owner_principal where owner_id=profile.current_owner() "
        "on conflict(singleton) do update set auth_subject=excluded.auth_subject,reconciled=true")
    first = send(token, request)
    assert first["status"] == "RECORDED"
    assert send(token, request) == {**first, "status": "DUPLICATE"}
    expect_error(lambda: send(token, {**request, "allowed": False}), {"23505"})
    expect_error(lambda: send(token, {**request, "subject": str(uid)}), {"22023"})
    def race(_):
        try:
            return send(token, dict(policy, expected_version=version + 1, submission_ref=str(uuid4())))["status"]
        except HTTPError as err:
            return json.load(err)["code"]
    with ThreadPoolExecutor(2) as pool:
        assert sorted(pool.map(race, range(2))) == ["40001", "RECORDED"]
    target = sql("select claim_id from profile.contribution order by ordinal limit 1")
    control = dict(op="submit_owner_control", action="DISPUTE", purpose="ALL", reason="Fixture correction",
                   claim_id=target, submission_ref=str(uuid4()))
    assert send(token, control)["status"] == "RECORDED"
    post(AUTH + "/logout?scope=local", None, "synthetic", token)
    claims = json.loads(base64.urlsafe_b64decode(token.split(".")[1] + "=="))
    assert claims["exp"] > time.time()
    fresh = dict(request, submission_ref=str(uuid4()), expected_version=version + 2)
    for args in (request, fresh, control):
        expect_error(lambda: send(token, args), {"42501"})
    token = post(AUTH + "/token?grant_type=password", creds, "synthetic")["access_token"]
    assert send(token, request)["id"] == first["id"]
    # Hold the administrative deletion open as the replay begins. The request
    # must observe the revocation after COMMIT, even with a live Auth session.
    with subprocess.Popen(["psql", "-XAtq", "-v", "ON_ERROR_STOP=1"], stdin=subprocess.PIPE,
                          stdout=subprocess.PIPE, text=True) as admin, ThreadPoolExecutor(1) as pool:
        admin.stdin.write("begin; delete from profile_runtime.binding; select 'locked';\n")
        admin.stdin.flush()
        assert admin.stdout.readline().strip() == "locked"
        pending = pool.submit(expect_error, lambda: send(token, request), {"42501"})
        admin.stdin.write("commit;\n\\q\n")
        admin.stdin.flush()
        pending.result(timeout=15)
    for args in (request, fresh, control):
        expect_error(lambda: send(token, args), {"42501"})
    sid = UUID(json.loads(base64.urlsafe_b64decode(token.split(".")[1] + "=="))["session_id"])
    assert sql(f"select count(*) from auth.sessions where id='{sid}'") == "1"
    assert sql("select count(*) from profile.source_policy where submission_ref='" + fresh["submission_ref"] + "'") == "0"
    post(AUTH + "/logout?scope=local", None, "synthetic", token)
    print("P3 AUTH HTTP PASS: owner policy/control, version race, logout and unbinding deny writes and replay")


if __name__ == "__main__":
    main()
