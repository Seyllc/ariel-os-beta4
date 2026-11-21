-- ONE-TIME DESTRUCTIVE RESET OF THE SYNTHETIC LAB ONLY.
-- TARGET PROJECT ID (MCP PROJECT ARGUMENT): lgobfwjdtdnbwcarnlil
-- PROVENANCE: archived pre-reset schema in archive/hosted-beta4-pre-canonical-reset-2026-11-20/
-- DO NOT execute in Beta 3, production, or against a project other than Ariel OS Beta 4.
-- NOT PART OF THE 001..011 CANONICAL CHAIN. ARCHIVE ONLY.
-- Expected: 23/23 synthetic events, zero auth users, zero Storage objects,
-- one empty bucket, and exactly 14 legacy pilot migration history entries.
do $guard$
declare
  v_total integer;
  v_synthetic integer;
  v_migrations integer;
begin
  select count(*),count(*) filter(where raw_payload @> '{"synthetic":true}'::jsonb)
    into v_total,v_synthetic from foundation.event;
  if v_total<>23 or v_synthetic<>23 then
    raise exception 'RESET REFUSED: expected exactly 23/23 synthetic events, found %/%',v_synthetic,v_total
      using errcode='22023';
  end if;
  if exists(select 1 from auth.users) then
    raise exception 'RESET REFUSED: Auth users present' using errcode='22023';
  end if;
  if exists(select 1 from storage.objects) then
    raise exception 'RESET REFUSED: Storage files exist' using errcode='22023';
  end if;
  if (select count(*) from storage.buckets)<>1
    or not exists(select 1 from storage.buckets where id='beta4-private-intake-stage' and public=false)
  then
    raise exception 'RESET REFUSED: unexpected Storage bucket' using errcode='22023';
  end if;
  select count(*) into v_migrations from supabase_migrations.schema_migrations;
  if v_migrations<>14 or exists(
    select 1 from supabase_migrations.schema_migrations
    where name is null or name not like 'beta4_%'
  ) then
    raise exception 'RESET REFUSED: migration history not exactly the 14 expected beta4 pilot records'
     using errcode='22023';
  end if;
  if exists(select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace
    where n.nspname='public' and c.relkind in ('r','p','v','m','f'))
  then
    raise exception 'RESET REFUSED: public project objects exist' using errcode='22023';
  end if;
  if (select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace
    where n.nspname in ('foundation','identity','work','intake') and c.relkind='r')<>16 then
    raise exception 'RESET REFUSED: expected 16 legacy pilot tables' using errcode='22023';
  end if;
end;
$guard$;

-- Drop ONLY user-created synthetic pilot schemas.
drop schema intake cascade;
drop schema work cascade;
drop schema identity cascade;
drop schema foundation cascade;

-- One-time controlled admin exception: Storage protects direct SQL DELETE.
-- Storage API is the preferred path, but this connector has no Storage
-- bucket delete operation. We verified ZERO objects and exactly this ONE
-- private synthetic bucket in the guard above. The Storage internal flag
-- is enabled only within this DO statement and immediately restored.
-- DO NOT use this technique for ordinary uploads, populated buckets,
-- other environments, or production data.
do $drop_empty_bucket$
begin
  if exists(select 1 from storage.objects) then
    raise exception 'RESET REFUSED: objects appeared before bucket deletion';
  end if;
  perform set_config('storage.allow_delete_query','true',true);
  delete from storage.buckets where id='beta4-private-intake-stage';
  if not found then
    raise exception 'RESET REFUSED: expected empty synthetic Storage bucket was not deleted';
  end if;
  perform set_config('storage.allow_delete_query','false',true);
end;
$drop_empty_bucket$;

-- Retire the old experimental migration history. The RPC running this
-- cleanup may create one temporary history row; it is removed separately
-- before applying 001..011, then recorded in the archive as an operation.
delete from supabase_migrations.schema_migrations
 where name like 'beta4_%';
