#!/usr/bin/env python3
"""B1 negative check: copy a fixture backup and corrupt the source_hash of one
real-lane (pilot:*) profile.evidence row. The restore must then FAIL with
'invalid Profile provenance or ancestry'. Fictional fixture data only.
Usage: tamper_profile_evidence.py <backup.json> <tampered.json> [hash|missing-pilot|null-pilot]"""
import json, sys
if len(sys.argv) not in (3, 4):
    sys.exit("expected input, output and optional tamper mode")
mode = sys.argv[3] if len(sys.argv) == 4 else "hash"
src, out = sys.argv[1], sys.argv[2]
doc = json.load(open(src, encoding='utf-8'))
body = doc.get('backup', doc)
rows = body['tables']['profile.evidence']['rows']
target = next((r for r in rows if str(r.get('lane', '')).startswith('pilot:')), None)
if target is None:
    sys.exit('no real-lane profile.evidence row in the fixture backup')
if mode == "hash":
    target['source_hash'] = 'tampered-by-b1-negative-check'
elif mode in ("missing-pilot", "null-pilot"):
    source = next((r for r in body['tables']['foundation.event']['rows']
                   if r['id'] == target['fixture_event_id']), None)
    if source is None:
        sys.exit('no cited event in fixture backup')
    if mode == "missing-pilot":
        source['raw_payload'].pop('pilot', None)
    else:
        source['raw_payload']['pilot'] = None
else:
    sys.exit('unknown tamper mode')
json.dump(doc, open(out, 'w', encoding='utf-8'))
print('tamper mode:', mode)
