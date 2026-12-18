-- Ariel OS Beta 4 — B1: load a backup into a database built from sql/ and
-- compare it table by table. Run by restore_check.sh; needs a superuser
-- (session_replication_role) and the table backup_load(rel, n, md5, rows).
\set ON_ERROR_STOP 1
set timezone='UTC';
-- Close live authority before even validating the input. B1 never imports a binding.
truncate profile_runtime.binding;
-- Delivery handles are ephemeral and carry no historical authority.
delete from profile_runtime.delivery;
set session_replication_role=replica;
do $load$
declare r record; v_cols text; v_trunc text;
begin
  -- Tables in the clean database that the backup does not carry, or the reverse.
  if exists(select 1 from foundation.backup_tables() t where t.rel not in (select rel from backup_load))
     or exists(select 1 from backup_load b where b.rel not in (select rel from foundation.backup_tables())) then
    raise exception 'B1 RESTORE FAIL: table sets differ (backup vs sql/)';
  end if;
  select string_agg(rel, ', ') into v_trunc from backup_load;
  execute 'truncate profile_runtime.binding, '||v_trunc;
  for r in select b.rel, b.rows from backup_load b order by b.rel loop
    select string_agg(quote_ident(a.attname), ',' order by a.attnum) into v_cols
      from pg_attribute a
     where a.attrelid=r.rel::regclass and a.attnum>0 and not a.attisdropped and a.attgenerated='';
    execute format('insert into %s (%s) overriding system value select %s from jsonb_populate_recordset(null::%s, $1)',
                   r.rel, v_cols, v_cols, r.rel) using r.rows;
  end loop;
end $load$;
set session_replication_role=origin;
-- Replica mode skips FK triggers. Verify every Profile FK against restored
-- rows (including the ordinal keys that enforce strict dependency order).
do $profile_fk$
declare fk record; predicates text; present text; broken boolean;
begin
 for fk in select * from pg_constraint where connamespace='profile'::regnamespace and contype='f' loop
   select string_agg(format('p.%I=c.%I',p.attname,c.attname),' and '),
          string_agg(format('c.%I is not null',c.attname),' and ')
     into predicates,present
     from unnest(fk.conkey,fk.confkey) k(child,parent)
     join pg_attribute c on c.attrelid=fk.conrelid and c.attnum=k.child
     join pg_attribute p on p.attrelid=fk.confrelid and p.attnum=k.parent;
   execute format('select exists(select from %s c where %s and not exists(select from %s p where %s))',
                  fk.conrelid::regclass,present,fk.confrelid::regclass,predicates) into broken;
   if broken then raise exception 'B1 RESTORE FAIL: invalid Profile FK %',fk.conname; end if;
 end loop;
 -- Evidence provenance mirrors profile.record_source (070): the synthetic lane
 -- cites profile_fixture events; a real lane 'pilot:<P>' cites events whose
 -- raw_payload carries that pilot and no synthetic marker. Hash, origin and
 -- time must still be the cited event's own (same coalesce as record_source).
 if exists(select from profile.evidence e join foundation.event f on f.id=e.fixture_event_id
           where ((e.lane='synthetic' and f.source_kind='profile_fixture'
                       and f.raw_payload='{"synthetic":true,"domain":"profile"}'::jsonb)
                   or (e.lane<>'synthetic' and e.lane='pilot:'||(f.raw_payload->>'pilot')
                       and not f.raw_payload ? 'synthetic')) IS NOT TRUE
              or e.source_hash<>coalesce(f.content_sha256,f.id::text)
              or e.source_origin_key<>coalesce(f.source_ref,f.id::text)
              or e.occurrence_at is distinct from f.occurred_at)
 or exists(select from profile.contribution c where
   not exists(select from profile.evidence e where e.contribution_id=c.id and e.role='SUPPORT' and e.submission_ref is null)
   or (c.kind='SYNTHESIS' and not exists(select from profile.contribution_dependency d where d.contribution_id=c.id)))
 or exists(select from profile.contribution c join profile.contribution p on p.id=c.parent_id where p.ordinal>=c.ordinal)
 or exists(select from profile.owner_control r left join profile.owner_control x on x.id=r.referenced_exclusion
   where r.action='RESTORE_USE' and (x.action is distinct from 'EXCLUDE_USE' or r.owner_id<>x.owner_id or r.claim_id<>x.claim_id
   or r.contribution_id is distinct from x.contribution_id or r.purpose<>x.purpose))
 or exists(select from profile_runtime.binding) or exists(select from profile_runtime.delivery)
 then raise exception 'B1 RESTORE FAIL: invalid Profile provenance or ancestry'; end if;
end $profile_fk$;
-- Identity columns continue after the highest restored value.
do $seq$
declare r record; v_max bigint;
begin
  for r in select a.attrelid::regclass::text rel, a.attname col, pg_get_serial_sequence(a.attrelid::regclass::text, a.attname) seq
             from pg_attribute a join pg_class c on c.oid=a.attrelid join pg_namespace n on n.oid=c.relnamespace
            where a.attidentity<>'' and n.nspname in ('foundation','identity','work','office','finance','health','personal','therapy','profile') loop
    execute format('select max(%I) from %s', r.col, r.rel) into v_max;
    if v_max is not null then perform setval(r.seq, v_max); end if;
  end loop;
end $seq$;
do $cmp$
declare v_bad text; v_tables int; v_rows bigint;
begin
  select string_agg(b.rel||' (backup '||b.n||' rows, restored '||coalesce(h.n,0)||')', '; ') into v_bad
    from backup_load b left join foundation.backup_table_hashes() h on h.rel=b.rel
   where h.md5 is distinct from b.md5 or h.n is distinct from b.n;
  if v_bad is not null then
    raise exception 'B1 RESTORE FAIL: %', v_bad;
  end if;
  select count(*), sum(n) into v_tables, v_rows from backup_load;
  raise notice 'B1 RESTORE PASS: % tables, % rows, every count and md5 equal to the backup', v_tables, v_rows;
end $cmp$;
