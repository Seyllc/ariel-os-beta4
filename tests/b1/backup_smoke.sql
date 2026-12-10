-- Gate B1 (061): the backup door. Synthetic only; keys roll back. Fails without 061.
--   1. A key works once; a used, invalid or expired key is denied.
--   2. The backup carries every table of the domain schemas, never the keys,
--      and its counts and md5 match foundation.backup_table_hashes().
--   3. Only service_role may call the door.
-- The full round trip (load into a database built from sql/) is
-- tools/backup/restore_check.sh, run by CI after this file.
do $b1$
declare v_key text; v_b jsonb; v_bad text;
begin
 if to_regprocedure('public.ariel_os_backup(text)') is null then
   raise exception 'B1 FAIL: 061 not applied (public.ariel_os_backup missing)';
 end if;
 begin
 v_key:=foundation.backup_issue_key(5);
 if v_key !~ '^[a-f0-9]{64}$'
    or exists(select 1 from foundation.backup_key where key_sha256=convert_to(v_key,'UTF8')) then
   raise exception 'B1 FAIL: key shape or stored in clear';
 end if;
 v_b:=public.ariel_os_backup(v_key);
 if v_b->>'status'<>'ok' or v_b#>>'{backup,format}'<>'ariel-os-beta4-backup/1' then
   raise exception 'B1 FAIL: a fresh key was refused: %',v_b;
 end if;
 if public.ariel_os_backup(v_key)->>'status'<>'denied'
    or public.ariel_os_backup(repeat('a',64))->>'status'<>'denied'
    or public.ariel_os_backup('not-a-key')->>'status'<>'denied' then
   raise exception 'B1 FAIL: a used or invalid key was accepted';
 end if;
 update foundation.backup_key set expires_at=created_at+interval '1 second';
 v_key:=foundation.backup_issue_key(1);
 update foundation.backup_key set created_at=clock_timestamp()-interval '2 minutes', expires_at=clock_timestamp()-interval '1 minute'
  where key_sha256=sha256(convert_to(v_key,'UTF8'));
 if public.ariel_os_backup(v_key)->>'status'<>'denied' then
   raise exception 'B1 FAIL: an expired key was accepted';
 end if;
 raise notice 'B1 KEY PASS: single use, invalid and expired keys denied, only the hash stored';

 if v_b#>'{backup,tables}' ? 'foundation.backup_key' then
   raise exception 'B1 FAIL: the backup carries the backup keys';
 end if;
 select string_agg(coalesce(h.rel,t.key),', ') into v_bad
   from foundation.backup_table_hashes() h
   full join jsonb_each(v_b#>'{backup,tables}') t on t.key=h.rel
  where h.rel is null or t.key is null
     or (t.value->>'n')::bigint<>h.n or t.value->>'md5'<>h.md5
     or jsonb_array_length(t.value->'rows')<>h.n;
 if v_bad is not null then
   raise exception 'B1 FAIL: backup and live hashes differ for %',v_bad;
 end if;
 if (select count(*) from jsonb_object_keys(v_b#>'{backup,tables}'))
    <> (select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace
         where c.relkind='r' and n.nspname in ('foundation','identity','work','office','finance','health','personal','therapy','profile'))-1 then
   raise exception 'B1 FAIL: the backup misses tables of the domain schemas';
 end if;
 raise notice 'B1 CONTENT PASS: every domain table, no keys, counts and md5 equal to the live tables';

 if has_function_privilege('anon','public.ariel_os_backup(text)','execute')
    or has_function_privilege('authenticated','public.ariel_os_backup(text)','execute')
    or has_function_privilege('anon','foundation.backup_issue_key(integer)','execute') then
   raise exception 'B1 FAIL: the door is open to anon or authenticated';
 end if;
 raise notice 'B1 PASS: one-use keys, complete backup with per-table hashes, door closed to anon (061)';
 raise exception 'B1_ROLLBACK';
 exception when others then
   if sqlerrm<>'B1_ROLLBACK' then raise; end if;
 end;
end;
$b1$;
