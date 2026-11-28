-- Canonical clean-build migration 041 / Ariel OS Beta 4.
-- Mirror of the hosted migration `canonical_039_enable_rls_all_domain_tables`
-- (applied 2026-11-27 15:16 UTC with owner authorization, before Git). In the
-- hosted history it sits before 039/040 of this repo; the effect is the same
-- in either order (RLS has no effect on the owning role).
-- Enable RLS on every Beta 4 domain table that lacks it. No policies:
-- anon/authenticated get nothing; owner (postgres) and service_role bypass RLS.
-- Every new domain table (Therapy included) must be created with RLS enabled.
do $$
declare r record;
begin
  for r in
    select n.nspname, c.relname
    from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where c.relkind = 'r' and not c.relrowsecurity
      and n.nspname in ('foundation','identity','work','office','finance')
  loop
    execute format('alter table %I.%I enable row level security', r.nspname, r.relname);
  end loop;
end $$;
