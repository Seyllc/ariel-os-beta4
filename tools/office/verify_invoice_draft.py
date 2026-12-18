#!/usr/bin/env python3
"""Verify a saved Gmail draft (raw RFC 5322 MIME, not a preview).
Input: original bundle, current bundle fetched after saving, raw draft,
and exact local files submitted as attachments. No Gmail permissions needed.
Exit nonzero on missing/truncated bodies, stale invoice, wrong recipients,
or wrong/missing/extra attachment. Never sends mail.
"""
import argparse
import json
from collections import Counter
from email import policy
from email.parser import BytesParser
from email.utils import getaddresses
from pathlib import Path


def _body(s):
    # SMTP transfer may normalize newlines and add a terminal newline only.
    return s.replace('\r\n', '\n').replace('\r', '\n').rstrip('\n')


def _addresses(values):
    return Counter(addr.lower() for _, addr in getaddresses(values))


def verify(bundle, current, raw, attachments):
    errors = []
    if not bundle.get('ready') or not current.get('ready'):
        errors.append('invoice not ready')
    if (not bundle.get('bundle_sha256')
            or bundle['bundle_sha256'] != current.get('bundle_sha256')
            or bundle != current):
        errors.append('invoice bundle changed or missing')
    msg = BytesParser(policy=policy.default).parsebytes(raw)
    if str(msg.get('Subject', '')) != bundle.get('subject'):
        errors.append('subject mismatch')
    for header in ('to', 'cc'):
        if _addresses([str(v) for v in msg.get_all(header, [])]) != _addresses(bundle.get(header) or []):
            errors.append(header + ' mismatch')
    if msg.get_all('bcc'):
        errors.append('unexpected bcc')
    actual_attachments = []
    bodies = {'text/plain': [], 'text/html': []}
    for part in msg.walk():
        if part.is_multipart():
            continue
        if part.get_filename() or part.get_content_disposition() == 'attachment':
            actual_attachments.append((part.get_filename(), part.get_payload(decode=True)))
        elif part.get_content_type() in bodies:
            bodies[part.get_content_type()].append(_body(part.get_content()))
        else:
            errors.append('unexpected MIME part')
    for mime, field in (('text/plain', 'text'), ('text/html', 'html')):
        if not isinstance(bundle.get(field), str) or bodies[mime] != [_body(bundle[field])]:
            errors.append(field + ' body mismatch')
    pdf = bundle.get('pdf_filename')
    if not pdf or pdf not in attachments or not attachments[pdf].startswith(b'%PDF-'):
        errors.append('canonical PDF missing')
    if Counter(actual_attachments) != Counter(attachments.items()):
        errors.append('attachment names or bytes mismatch')
    return errors


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('original_bundle', type=Path)
    parser.add_argument('current_bundle', type=Path)
    parser.add_argument('draft', type=Path)
    parser.add_argument('attachments', type=Path, nargs='+')
    args = parser.parse_args()
    files = {p.name: p.read_bytes() for p in args.attachments}
    if len(files) != len(args.attachments):
        parser.error('duplicate attachment filenames')
    errors = verify(json.loads(args.original_bundle.read_text()),
                    json.loads(args.current_bundle.read_text()),
                    args.draft.read_bytes(), files)
    print(json.dumps({'verified': not errors, 'problems': errors}))
    return int(bool(errors))


if __name__ == '__main__':
    raise SystemExit(main())
