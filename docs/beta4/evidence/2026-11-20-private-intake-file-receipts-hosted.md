# Beta 4 — Private intake receipts and file-manifest staging (hosted PASS)

**Date:** 2026-11-20 UTC. **Scope:** 100% fictional/synthetic data in Supabase project **Ariel OS Beta 4** `lgobfwjdtdnbwcarnlil`. **No Beta 3 changes, no real conversations or files.**

## Contract built

- New private schema `intake`; private append-only `intake.pilot_attachment_manifest`, forced RLS, no public policies, immutable source and expected file metadata. No real-data admission function is enabled.
- New private Supabase Storage bucket `beta4-private-intake-stage`, `public=false`, maximum 10 MiB per object, allowlist `image/jpeg`, `image/png`, `image/webp`, `application/pdf`. **No Storage upload/read policies or client upload endpoint created.** The hosted bucket was confirmed empty during verification.
- `intake.pilot_capture_with_manifest(source_ref,raw_text,input_mode,manifest)`: explicit opt-in synthetic-only capture, `sim-` source keys, text beginning with `SYNTHETIC:`, text / voice transcript, 0–10 file metadata entries. Rejects URLs and unexpected fields, oversized attachments, unsupported media types, invalid SHA-256 strings and duplicate client references.
- Calls existing F0 capture as a transaction, includes a server-computed **manifest hash** in source integrity, records immutable file metadata, and **reads the stored F0 event and manifest back before acknowledging**. This function does not actually upload file bytes. It returns separate `capture_receipt` (`RECEIVED`, `DUPLICATE`) and `storage_receipt` (`TEXT_PERSISTED`, `FILES_NOT_UPLOADED`, `FILES_PARTIALLY_PRESENT_UNVERIFIED`, `FILES_PRESENT_UNVERIFIED`).
- `intake.pilot_receipt(event_id)`: read-only current receipt by event; includes Foundation technical state and distinct domain-status field. `intake.pilot_manifest_status(event_id)`: expected private bucket/object key and `UPLOAD_PENDING` vs `OBJECT_PRESENT_UNVERIFIED`.
- **Critical honesty:** `storage.objects` existence is only *catalogue presence*, not a hash-verified content receipt; the expected `sha256` remains unverified until a trusted file-integrity worker hashes bytes. These functions never declare a physical file safely uploaded/verified or a repair completed.
- No requirement to identify an individual AI agent. The legacy F0 `verified_agent_id` uses a fixed **synthetic transport namespace** and is not presented as an authenticated person/provider.
- All new functions are `SECURITY INVOKER`; no grants to `anon`, `authenticated` or `service_role`; schema `intake` remains unexposed.

## CI and deployment

- [PR #29](https://github.com/Seyllc/ariel-os-beta4/pull/29).
- SQL `experiments/intake/private_manifest_receipts.sql`, Git blob `fb52bce34adc5e8ccc31236a861a3089d05380b9`.
- `tests/intake/private_manifest_receipts_smoke.sql` and `tests/intake/storage_pg17_stub.sql`; isolated Storage catalogue stub is **CI-only** and must never be installed in hosted Supabase.
- [GitHub Actions PG17 F0–F5 + P0 hardening + both intake contracts #44753354089](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44753354089) **PASS**, including:
  - `PRIVATE INTAKE PASS` for truthful readback, file pending vs fake test object and private bucket;
  - `PRIVATE INTAKE NEGATIVE PASS` for real-content gate, external URL, oversized attachment, conflicting replay;
  - `PRIVATE INTAKE TEXT PASS` for no-file text case;
  - all previous F0–F5 and Identity tests.
- Supabase `apply_migration` succeeded: **`20261120142651_beta4_private_synthetic_intake_storage_receipts`**, eleven total Beta 4 migrations.

## Independently verified hosted source

- New synthetic Foundation event: `a4027dc5-e5cf-499e-9b40-947d268b03d9`, `source_ref=sim-private-hosted-001`, fictional narrated pump inspection.
- First result: `capture_receipt=RECEIVED`, `storage_receipt=FILES_NOT_UPLOADED`, `expected_files=1`, `files_present=0`.
- Independent `intake.pilot_receipt(event_id)`: `capture_confirmed=true`, `technical_state=WAITING_INTERPRETATION`, `file_state=FILES_NOT_UPLOADED`, `domain_status=WAITING`.
- `intake.pilot_manifest_status(event_id)` resolved the expected private key `pilot/a4027dc5-e5cf-499e-9b40-947d268b03d9/mock_photo_a` and returned `UPLOAD_PENDING`. No file existed at that key.
- Same exact request replay: **`DUPLICATE`**, exact same UUID, one manifest row, still **no real file**.
- Separate security queries: `storage.buckets.public=false`, allowed MIME types and 10 MiB limit, `0` private Storage objects, no `storage.objects` policies returned, `anon` and `authenticated` lack USAGE on `intake` and EXECUTE on its functions, `0` Work claims created from this intake event.
- Hosted totals after this fixture: **21 Foundation events, 21 synthetic**, one manifest record, private bucket empty.
- Supabase Security Advisor: 13 **INFO** `rls_enabled_no_policy` findings for intentionally closed internal tables, no security warning requiring a public access grant. Health advisor: zero findings. See [Supabase RLS lint](https://supabase.com/docs/guides/database/database-linter?lint=0008_rls_enabled_no_policy).

## Gate to actual chat/file connectivity — NOT CLAIMED

**Current status: experimental private intake schema and explicit-connector capture only.** ChatGPT does not furnish an automatic all-messages delivery feed to this plugin in normal chat mode. This migration does NOT connect the live Android conversation or upload attached images. A message is recorded only if an authorized caller deliberately invokes this contract. It also **refuses non-synthetic sources**, by design.

For the next gate: implement a trusted authenticated ingress adapter with owner-bound permissions, domain-sensitive routing and privacy/retention policies; a real Storage uploader with robust file-content SHA-256 verification; source provenance from connected ChatGPT files when deliberately submitted; durable monitoring/retries and genuine Identity Work integration. Require explicit owner authorization and test real data boundaries before enabling production. No personal/therapy/health content may be silently routed into Work. Office remains separate for invoices.

**NO GO for automatic real-data ingestion, no Beta 3 change, no real records written here.**
