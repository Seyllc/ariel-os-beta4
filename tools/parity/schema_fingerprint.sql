-- Ariel OS Beta 4 — huella del esquema vivo para comparar alojado contra una base limpia de sql/.
-- Correr igual en los dos lados y comparar fila por fila. Solo lectura.
-- Funciones: dos huellas, con comentarios (F) y sin comentarios (F_code). Si F difiere y F_code
-- coincide, la diferencia son solo comentarios dentro del cuerpo.
-- Para localizar una diferencia: agrupar por k en vez de agregar y comparar los md5.
with s as (select unnest(array['foundation','identity','work','office','finance','health','personal','therapy','profile','profile_runtime','public']) n),
fn as (select p.oid, n.nspname||'.'||p.proname||'('||pg_get_function_identity_arguments(p.oid)||')' k
         from pg_proc p join pg_namespace n on n.oid=p.pronamespace join s on s.n=n.nspname
        where p.prokind in ('f','p')
          and not exists (select 1 from pg_depend d where d.objid=p.oid and d.deptype='e')),
f as (select k, md5(pg_get_functiondef(oid)) h from fn),
fc as (select fn.k, md5(string_agg(regexp_replace(l,'\s*--.*$',''),E'\n' order by i)) h
         from fn, lateral unnest(string_to_array(pg_get_functiondef(fn.oid),E'\n')) with ordinality t(l,i)
        where btrim(regexp_replace(l,'\s*--.*$',''))<>'' group by fn.k),
c as (select table_schema||'.'||table_name k,
             md5(string_agg(column_name||':'||data_type||':'||coalesce(column_default,'')||':'||is_nullable, ',' order by ordinal_position)) h
        from information_schema.columns join s on s.n=table_schema group by 1),
v as (select schemaname||'.'||viewname k, md5(definition) h from pg_views join s on s.n=schemaname),
t as (select n.nspname||'.'||c2.relname||'.'||tg.tgname k, md5(pg_get_triggerdef(tg.oid)) h
        from pg_trigger tg join pg_class c2 on c2.oid=tg.tgrelid join pg_namespace n on n.oid=c2.relnamespace
        join s on s.n=n.nspname where not tg.tgisinternal),
co as (select n.nspname||'.'||cl.relname||'.'||x.conname k, md5(pg_get_constraintdef(x.oid)) h
         from pg_constraint x join pg_class cl on cl.oid=x.conrelid join pg_namespace n on n.oid=cl.relnamespace
         join s on s.n=n.nspname),
i as (select schemaname||'.'||indexname k, md5(indexdef) h from pg_indexes join s on s.n=schemaname),
-- Optional observation contract is included only when registered. to_jsonb
-- keeps the fingerprint script compatible with pre-078 schema stages.
cap as (select a.area k, md5(a.contract::text||coalesce(a.list_fns::text,'')||coalesce(a.detail_fns::text,'')
                 ||coalesce(nullif(to_jsonb(b)->'observation_contract','null'::jsonb)::text,'') ) h
          from foundation.capability a left join foundation.browse_source b on b.area=a.area)
select 'F' g, count(*) n, md5(string_agg(k||h,'|' order by k)) h from f
union all select 'F_code', count(*), md5(string_agg(k||h,'|' order by k)) from fc
union all select 'C', count(*), md5(string_agg(k||h,'|' order by k)) from c
union all select 'V', count(*), md5(string_agg(k||h,'|' order by k)) from v
union all select 'T', count(*), md5(string_agg(k||h,'|' order by k)) from t
union all select 'K', count(*), md5(string_agg(k||h,'|' order by k)) from co
union all select 'I', count(*), md5(string_agg(k||h,'|' order by k)) from i
union all select 'CONTRACTS', count(*), md5(string_agg(k||h,'|' order by k)) from cap;
