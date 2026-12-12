-- SAFE-01 guard. Hosted API sessions load pg-safeupdate: a DELETE or UPDATE without WHERE
-- fails there, even inside a function, while clean PostgreSQL accepts it. This test fails if
-- any SQL or PL/pgSQL function in an Ariel OS schema has such a statement. Crude statement
-- split on ';' after removing comments and string literals; a false positive is fixed by
-- adding an explicit WHERE (e.g. "where true"), never by excluding the function.
do $$
declare bad text;
begin
 with fn as (
   select p.oid::regprocedure::text k,
          regexp_replace(regexp_replace(lower(p.prosrc), '--[^\n]*', ' ', 'g'), '''([^'']|'''')*''', '''''', 'g') src
     from pg_proc p join pg_namespace n on n.oid=p.pronamespace
     join pg_language l on l.oid=p.prolang
    where n.nspname in ('foundation','identity','work','office','finance','health','personal','therapy','profile','profile_runtime','public')
      and l.lanname in ('sql','plpgsql')
 ), st as (
   select k, ' '||regexp_replace(s, '\s+', ' ', 'g')||' ' s from fn, regexp_split_to_table(src, ';') s
 ), dml as (
   select k, substring(s from '\m((?:delete\s+from|update)\s+[a-z_.]+\s.*)$') t from st
 )
 select string_agg(distinct k, ', ') into bad from dml
  where t is not null
    and (t like 'delete%' or t ~ '^update\s+[a-z_.]+\s+(as\s+)?([a-z_]+\s+)?set\M')
    and t !~ '\mwhere\M';
 if bad is not null then
   raise exception 'SAFEUPDATE GUARD FAIL: DELETE/UPDATE without WHERE in %', bad;
 end if;
 raise notice 'SAFEUPDATE GUARD PASS: no DELETE or UPDATE without WHERE in Ariel OS functions';
end $$;
