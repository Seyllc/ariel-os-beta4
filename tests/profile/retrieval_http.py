"""Run against the disposable PG17 fixture and the actual MCP Edge handler on loopback."""
import json
import os
import subprocess
import sys
from pathlib import Path
from urllib.parse import urlencode
from urllib.request import Request, urlopen
from uuid import UUID, uuid4

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools" / "profile"))
from retrieval_client import ProfileConversation


def sql(statement):
    result = subprocess.run(["psql", "-XAtq", "-v", "ON_ERROR_STOP=1", "-c", statement],
                            capture_output=True, text=True, check=True)
    return result.stdout.strip()


def main():
    if os.environ.get("PGHOST") != "127.0.0.1" or not os.environ.get("PGDATABASE", "").startswith("prf127_"):
        raise SystemExit("Requires the isolated prf127_ fixture on loopback")
    owner = UUID(sql("select p.owner_id from profile.owner_principal p join identity.entity e "
                     "on e.id=p.owner_id where e.label='Fictional PRF owner' and p.owner_id=profile.current_owner()"))
    key, agent = sql(f"select access_key,agent_id from foundation.connector_issue_key('http-{uuid4().hex[:12]}')").split("|")
    url = "http://127.0.0.1:20903/?" + urlencode({"access_key": key})

    def call(fn, args):
        body = dict(jsonrpc="2.0", id=1, method="tools/call", params=dict(name="call", arguments=dict(fn=fn, args=args)))
        req = Request(url, json.dumps(body).encode(), {"Content-Type": "application/json"})
        with urlopen(req, timeout=12) as response:
            result = json.load(response)["result"]["structuredContent"]
        if result["status"] == "error":
            raise ValueError(result.get("sqlstate"))
        return result["result"]

    topic = "http-" + uuid4().hex
    source = sql("select fixture_event_id from profile.evidence limit 1")
    contributed = call("profile.contribute", dict(submission_ref=topic, claim_id=None, topic_key=topic,
                       item=dict(kind="OBSERVATION", aspect="OTHER", relation="NEW", statement="Synthetic perspective."),
                       sources=[dict(event_id=source, role="SUPPORT")], dependencies=[]))
    cid = UUID(contributed["contribution_id"])
    sql(f"insert into profile.retrieval_facet values('{cid}','work','REFLECTION','{UUID(agent)}','GUIDANCE','Ask briefly.',default)")
    call("profile.link_entity", dict(contribution_id=str(cid), entity_id=str(owner)))
    client = ProfileConversation(call, topic)
    query = client.query("work", "REFLECTION", "OWNER_INTERNAL", dict(domain_topic=topic))
    assert client.on_context(query, relevant=False) is None
    assert client.on_context(query, relevant=True, identity_resolved=False) is None
    assert client.on_context(query, relevant=True) is True
    assert client.on_context(query, relevant=True) is None
    page = client.page(query, 1)
    assert page["items"][0]["guidance"] == "Ask briefly."
    assert client.report(query, page, "FORM", topic) is None
    assert client.page(query, 1) == page
    page = client.page(query, 2)
    assert page["items"][0]["precision"] == "UNKNOWN"
    assert client.continue_with(page, could_change_answer=False, remaining_pages=2) is None
    assert client.response_context(query, impact="FORM") == {"guidance": ["Ask briefly."]}
    assert client.response_context(query, impact="FORM", current_preference="Explain fully.") == {"guidance": ["Explain fully."]}
    basis = client.response_context(query, impact="QUESTION")["basis_for_owner"][0]
    assert basis["kind"] == "OBSERVATION" and basis["precision"] == "UNKNOWN" and basis["evidence"]
    assert basis["attribution"] == {"kind": "AGENT_OBSERVATION", "agent_id": agent, "model": "UNKNOWN"}
    evidence = basis["evidence"][0]
    inspected = call("profile.inspect_source", dict(query=query, ref=evidence["ref"]))
    assert evidence["origin_domain"] == "profile" and evidence["source_ref"] == source
    assert UUID(inspected["source_agent_id"]) and inspected["source_agent_id"] == evidence["source_agent_id"]
    assert inspected["source_ref"] == source and inspected["assessed_by"] == agent
    assert not {"raw_text", "raw_payload", "statement"}.intersection(inspected)
    receipt = client.report(query, page, "INTERPRETATION", topic)
    assert client.report(query, page, "INTERPRETATION", topic) == receipt
    external = dict(query, audience="EXTERNAL_DRAFT", purpose="COMMUNICATION")
    assert client.response_context(external, impact="QUESTION") == {}
    assert client.page(external, 2)["items"] == []
    sql("update profile_runtime.binding set reconciled=false")
    assert client.page(query, 2)["items"] == []
    try:
        client.report(query, page, "INTERPRETATION", topic)
    except ValueError as exc:
        assert str(exc) == "42501"
    else:
        raise AssertionError("Revoked material receipt returned")
    print("PASS F4 MCP HTTP, entity link, triggers, cache revalidation, behavior and material replay")


if __name__ == "__main__":
    main()
