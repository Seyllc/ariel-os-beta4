-- Canonical migration 061 / Ariel OS Beta 4 — B1: a backup that has been restored.
--
-- Real state, 2026-12-09: the project is on Supabase's free plan, which keeps no
-- backup the owner can download. Real invoices, payments, Work, Therapy and
-- Health live only in the hosted database; backup and restore had never been
-- tried (HANDOFF, parity audit 2026-12-08). Owner go-ahead in chat, 2026-12-09
-- 15:05 CST («dale con el respaldo»). DECISIONS B1-01.
--
-- Shape (same door as the connector, F4):
--   * foundation.backup_issue_key(minutes): a single-use key, returned once,
--     only its hash stays, expires (default 30 min). Issued by the owner's
--     agent through SQL, never stored in Git.
--   * public.ariel_os_backup(key): checks and spends the key, then returns
--     foundation.backup_snapshot(): every table of the domain schemas, rows as
--     JSON plus a count and an md5 per table, all from one snapshot (STABLE).
--   * foundation.backup_table_hashes(): the same count and md5 per table, so a
--     restored copy can be compared table by table.
--   * The Edge function ariel-os-backup is a thin door to public.ariel_os_backup.
-- Data only: the schema is rebuilt from sql/. Row text is hashed in UTC. The
-- key table itself is never exported. The restore check is
-- tools/backup/restore_check.sh (clean database from sql/, load, compare).
-- Applied in hosted in two parts: canonical_061_backup_export, then
-- canonical_061_backup_export_part2_c_collation (rows ordered by byte order,
-- collate "C", so the md5 does not depend on the server's default collation;
-- found by the first restore of the real backup). This file is the final state.

create table foundation.backup_key (
  id uuid primary key default gen_random_uuid(),
  key_sha256 bytea not null unique,
  created_at timestamptz not null default clock_timestamp(),
  expires_at timestamptz not null,
  used_at timestamptz,
  constraint backup_key_window check (expires_at > created_at)
);
alter table foundation.backup_key enable row level security;
revoke all on foundation.backup_key from public, anon, authenticated, service_role;

create function foundation.backup_issue_key(p_minutes integer default 30)
returns text
language plpgsql set search_path='' as $f$
declare v_key text;
begin
  if p_minutes is null or p_minutes not between 1 and 1440 then
    raise exception 'Minutes between 1 and 1440' using errcode='22023';
  end if;
  -- 64 hex = two random v4 UUIDs without dashes (244 random bits), as in F4.
  v_key := replace(gen_random_uuid()::text,'-','')||replace(gen_random_uuid()::text,'-','');
  insert into foundation.backup_key(key_sha256, expires_at)
  values (sha256(convert_to(v_key,'UTF8')), clock_timestamp()+make_interval(mins=>p_minutes));
  return v_key;
end $f$;

-- Tables that a backup carries: every ordinary table of the domain schemas,
-- except extension objects and the backup keys.
create function foundation.backup_tables()
returns table(rel text)
language sql stable set search_path='' as $f$
  select n.nspname||'.'||c.relname
    from pg_class c join pg_namespace n on n.oid=c.relnamespace
   where c.relkind='r'
     and n.nspname in ('foundation','identity','work','office','finance','health','personal','therapy')
     and not exists(select 1 from pg_depend d where d.objid=c.oid and d.deptype='e')
     and (n.nspname, c.relname)<>('foundation','backup_key')
   order by 1
$f$;

create function foundation.backup_table_hashes()
returns table(rel text, n bigint, md5 text)
language plpgsql stable set search_path='' set timezone='UTC' as $f$
declare r record;
begin
  for r in select t.rel from foundation.backup_tables() t loop
    rel:=r.rel;
    execute format('select count(*), md5(coalesce(string_agg(x::text, E''\n'' order by x::text collate "C"),'''')) from %s x',
                   r.rel) into n, md5;
    return next;
  end loop;
end $f$;

create function foundation.backup_snapshot()
returns jsonb
language plpgsql stable set search_path='' set timezone='UTC' as $f$
declare r record; v_rows jsonb; v_n bigint; v_md5 text; v_tables jsonb:='{}'::jsonb; v_mig jsonb:='[]'::jsonb;
begin
  for r in select t.rel from foundation.backup_tables() t loop
    execute format('select coalesce(jsonb_agg(to_jsonb(x) order by x::text collate "C"),''[]''::jsonb), count(*), '
                   ||'md5(coalesce(string_agg(x::text, E''\n'' order by x::text collate "C"),'''')) from %s x', r.rel)
       into v_rows, v_n, v_md5;
    v_tables:=v_tables||jsonb_build_object(r.rel, jsonb_build_object('n',v_n,'md5',v_md5,'rows',v_rows));
  end loop;
  if to_regclass('supabase_migrations.schema_migrations') is not null then
    execute 'select coalesce(jsonb_agg(name order by version),''[]''::jsonb) from supabase_migrations.schema_migrations'
       into v_mig;
  end if;
  return jsonb_build_object(
    'format','ariel-os-beta4-backup/1',
    'taken_at',clock_timestamp(),
    'migrations',v_mig,
    'tables',v_tables);
end $f$;

create function public.ariel_os_backup(p_key text)
returns jsonb
language plpgsql security definer set search_path='' as $f$
declare v_id uuid;
begin
  if p_key is null or p_key !~ '^[a-f0-9]{64}$' then
    return jsonb_build_object('status','denied','reason','backup key required');
  end if;
  update foundation.backup_key set used_at=clock_timestamp()
   where key_sha256=sha256(convert_to(p_key,'UTF8'))
     and used_at is null and expires_at>clock_timestamp()
  returning id into v_id;
  if v_id is null then
    return jsonb_build_object('status','denied','reason','invalid, used or expired backup key');
  end if;
  return jsonb_build_object('status','ok','backup',foundation.backup_snapshot());
end $f$;

revoke all on function foundation.backup_issue_key(integer) from public, anon, authenticated, service_role;
revoke all on function foundation.backup_tables() from public, anon, authenticated, service_role;
revoke all on function foundation.backup_table_hashes() from public, anon, authenticated, service_role;
revoke all on function foundation.backup_snapshot() from public, anon, authenticated, service_role;
revoke all on function public.ariel_os_backup(text) from public, anon, authenticated;
grant execute on function public.ariel_os_backup(text) to service_role;
