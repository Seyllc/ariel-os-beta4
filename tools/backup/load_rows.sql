-- Ariel OS Beta 4 — B1: load a backup into a database built from sql/ and
-- compare it table by table. Run by restore_check.sh; needs a superuser
-- (session_replication_role) and the table backup_load(rel, n, md5, rows).
\set ON_ERROR_STOP 1
set timezone='UTC';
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
  execute 'truncate '||v_trunc;
  for r in select b.rel, b.rows from backup_load b order by b.rel loop
    select string_agg(quote_ident(a.attname), ',' order by a.attnum) into v_cols
      from pg_attribute a
     where a.attrelid=r.rel::regclass and a.attnum>0 and not a.attisdropped and a.attgenerated='';
    execute format('insert into %s (%s) overriding system value select %s from jsonb_populate_recordset(null::%s, $1)',
                   r.rel, v_cols, v_cols, r.rel) using r.rows;
  end loop;
end $load$;
set session_replication_role=origin;
-- Identity columns continue after the highest restored value.
do $seq$
declare r record; v_max bigint;
begin
  for r in select a.attrelid::regclass::text rel, a.attname col, pg_get_serial_sequence(a.attrelid::regclass::text, a.attname) seq
             from pg_attribute a join pg_class c on c.oid=a.attrelid join pg_namespace n on n.oid=c.relnamespace
            where a.attidentity<>'' and n.nspname in ('foundation','identity','work','office','finance','health','personal','therapy') loop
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
