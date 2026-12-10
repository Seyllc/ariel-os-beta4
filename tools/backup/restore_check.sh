#!/bin/bash
# Ariel OS Beta 4 — B1 restore check.
# Builds a blank database from sql/, loads a backup file (JSON from
# public.ariel_os_backup or the ariel-os-backup Edge function) and compares
# every table's count and md5 with the backup. Never commit backup files:
# they hold real personal data.
# Usage: restore_check.sh <backup.json[.gz]> <database name>   (PG* env vars for the server)
set -euo pipefail
FILE=$1; DB=$2
cd "$(dirname "$0")/../.."
psql -X -v ON_ERROR_STOP=1 -qc "drop database if exists $DB" -c "create database $DB" >/dev/null
args=(); for f in $(ls sql/[0-9][0-9][0-9]_*.sql | LC_ALL=C sort); do args+=(-f "$f"); done
psql -X -q -v ON_ERROR_STOP=1 -d "$DB" "${args[@]}" >/dev/null
TMP=$(mktemp)
# The file goes in as one JSON value, parsed by PostgreSQL (jsonb keeps numeric
# scale, e.g. 35.00; a Python round trip would not).
python3 - "$FILE" "$TMP" <<'PY'
import gzip, sys
src, out = sys.argv[1], sys.argv[2]
raw = gzip.open(src, 'rt', encoding='utf-8').read() if src.endswith('.gz') else open(src, encoding='utf-8').read()
esc = raw.strip().replace('\\', '\\\\').replace('\t', '\\t').replace('\n', '\\n').replace('\r', '\\r')
open(out, 'w', encoding='utf-8').write(esc + '\n')
PY
psql -X -v ON_ERROR_STOP=1 -d "$DB" -q \
  -c "create table backup_doc(doc jsonb)" \
  -c "\\copy backup_doc from stdin" < "$TMP"
psql -X -v ON_ERROR_STOP=1 -d "$DB" -q \
  -c "create table backup_load(rel text primary key, n bigint, md5 text, rows jsonb)" \
  -c "insert into backup_load select t.key, (t.value->>'n')::bigint, t.value->>'md5', t.value->'rows'
        from backup_doc d, jsonb_each(coalesce(d.doc->'backup',d.doc)->'tables') t
       where coalesce(d.doc->'backup',d.doc)->>'format'='ariel-os-beta4-backup/1'"
psql -X -At -d "$DB" -c "select 'backup taken_at '||(coalesce(doc->'backup',doc)->>'taken_at')||', '||
   (select count(*) from backup_load)||' tables, '||jsonb_array_length(coalesce(doc->'backup',doc)->'migrations')||' migrations recorded' from backup_doc"
rm -f "$TMP"
OUT=$(psql -X -v ON_ERROR_STOP=1 -d "$DB" -q -f tools/backup/load_rows.sql 2>&1) || true
echo "$OUT" | grep -E "B1|ERROR" || echo "$OUT" | tail -5
psql -X -v ON_ERROR_STOP=1 -d "$DB" -qc "drop table backup_load, backup_doc"
echo "$OUT" | grep -q "B1 RESTORE PASS"
