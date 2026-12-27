#!/usr/bin/env python3
"""Mutate one field of the disposable B1 fixture. Never use on real backups."""
import json
import sys
from pathlib import Path

if len(sys.argv) not in (3, 4):
    sys.exit("expected input, output and optional tamper mode")
src, out = map(Path, sys.argv[1:3])
if src.resolve() == out.resolve():
    sys.exit("refusing to overwrite the source")
mode = sys.argv[3] if len(sys.argv) == 4 else "hash"
doc = json.loads(src.read_text(encoding="utf-8"))
tables = doc.get("backup", doc)["tables"]
synthetic = mode.startswith("synthetic-")
action = mode.removeprefix("synthetic-")
lane = "synthetic" if synthetic else "pilot:W6"


def find(table, predicate):
    for row in tables[table]["rows"]:
        if predicate(row):
            return row
    sys.exit(f"missing fixture for {mode}: {table}")


target = find("profile.evidence", lambda r: r["lane"] == lane)
source = find("foundation.event", lambda r: r["id"] == target["fixture_event_id"])
payload = source["raw_payload"]
if action == "hash":
    target["source_hash"] += "-tampered"
elif action == "reference":
    target["source_origin_key"] += "-tampered"
elif action == "date":
    target["occurrence_at"] = None if target["occurrence_at"] else "2001-01-01T00:00:00Z"
elif action == "wrong-lane":
    if synthetic:
        source["source_kind"] = "message"
    else:
        payload["pilot"] = "W999"
elif action == "missing-pilot":
    del payload["pilot"]
elif action == "null-pilot":
    payload["pilot"] = None
elif action == "mixed":
    payload["synthetic"] = True
elif action == "fk":
    target["fixture_event_id"] = "00000000-0000-0000-0000-000000000000"
elif action == "ancestry":
    # Valid composite FK, invalid ordering. Keep relation and all IDs intact.
    child = find("profile.contribution", lambda r: r["lane"] == lane and r["parent_id"])
    child["parent_id"] = child["id"]
else:
    sys.exit("unknown tamper mode")
out.write_text(json.dumps(doc), encoding="utf-8")
print("tamper mode:", mode)
