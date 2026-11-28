-- Gate P5 acceptance (041, DECISIONS P5-01): every Beta 4 domain table has
-- row level security. The schemas checked are read from foundation.domain
-- (plus foundation and public), so a new domain is covered the day it is
-- registered. Run after the last migration. Read-only except a mutation check
-- inside a subtransaction that is always rolled back.
create function pg_temp.p5_tables_without_rls() returns text
language sql stable as $f$
  select string_agg(n.nspname||'.'||c.relname, ', ' order by n.nspname, c.relname)
    from pg_class c join pg_namespace n on n.oid=c.relnamespace
   where c.relkind in ('r','p') and not c.relrowsecurity
     and n.nspname in (select d.domain from foundation.domain d union select 'foundation' union select 'public');
$f$;

do $p5$
declare v_missing text; v_domains int; v_tables int;
begin
 -- 1. Every registered domain that has a schema is checked, and has tables.
 select count(*) into v_domains from foundation.domain d join pg_namespace n on n.nspname=d.domain;
 if v_domains < 6 then
   raise exception 'P5 FAIL: expected the six domain schemas (foundation, identity, work, office, finance, therapy), found %', v_domains;
 end if;
 select count(*) into v_tables from pg_class c join pg_namespace n on n.oid=c.relnamespace
  where c.relkind in ('r','p') and n.nspname in (select domain from foundation.domain);
 if v_tables = 0 then raise exception 'P5 FAIL: no domain tables found'; end if;

 -- 2. None without RLS.
 v_missing := pg_temp.p5_tables_without_rls();
 if v_missing is not null then
   raise exception 'P5 FAIL: tables without row level security: %', v_missing;
 end if;
 raise notice 'P5 RLS PASS: % domain tables in % schemas, all with row level security', v_tables, v_domains;

 -- 3. Mutation: a new table without RLS is caught (rolled back).
 begin
   create table work.p5_mutation_probe(id int);
   if pg_temp.p5_tables_without_rls() is distinct from 'work.p5_mutation_probe' then
     raise exception 'P5 FAIL: a table without RLS was not detected';
   end if;
   raise sqlstate 'P5ROL';
 exception when sqlstate 'P5ROL' then null;
 end;
 if to_regclass('work.p5_mutation_probe') is not null then
   raise exception 'P5 FAIL: mutation probe left behind';
 end if;
 raise notice 'P5 MUTATION PASS: a domain table created without RLS is detected';

 raise notice 'P5 PASS: row level security on every domain table';
end;
$p5$;

drop function pg_temp.p5_tables_without_rls();
