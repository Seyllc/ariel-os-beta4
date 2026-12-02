-- Gate PR3 acceptance (DECISIONS X-01): R1 grouped by domain, declared
-- effects between areas, uniform provenance on R3 rows, and answers that
-- say what was and was not consulted. Synthetic data only. Run after sql/022.
create or replace function pg_temp.browse_rows(r jsonb) returns setof jsonb language sql immutable as $f$
  select (select jsonb_object_agg(c.value #>> '{}',x.value->((c.ordinality-1)::int))
            from jsonb_array_elements(r->'cols') with ordinality c)||coalesce(r->'same','{}'::jsonb)
    from jsonb_array_elements(coalesce(r->'rows','[]'::jsonb)) x
$f$;
do $pr3$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-00000000c011';
 v_s uuid; v_u uuid; v_e uuid; v_e2 uuid; v_i integer; v_r jsonb; v_top jsonb; v_a jsonb;
 v_area text; v_n integer:=0; v_bad record; v_row jsonb; v_job uuid; v_max integer:=0;
 v_filters jsonb; v_filters_ids text[];
begin
 -- 1. Entry index: domains and area names only; each area in exactly one domain.
 v_top:=foundation.index();
 -- Until 051 R1 lists each domain's areas; from 052 (X2) R1 is a router and
 -- the areas live only in foundation.index(domain) (checked just below).
 if jsonb_array_length(v_top->'domains')<>(select count(*) from foundation.domain)
    or v_top::text ~ '"n"|"r3"|"r4"|"v":'
    or (exists(select 1 from jsonb_array_elements(v_top->'domains') d where jsonb_typeof(d.value->'areas')='array')
        and ((select count(*) from jsonb_array_elements(v_top->'domains') d,
                jsonb_array_elements_text(case when jsonb_typeof(d.value->'areas')='array' then d.value->'areas' else '[]' end) a)
               <>(select count(*) from foundation.capability)
             or exists(select 1 from foundation.capability c where not exists(
                select 1 from jsonb_array_elements(v_top->'domains') d
                 where d.value->>'domain'=c.domain and d.value->'areas' ? c.area))))
    or length(v_top::text)>3000 then
   raise exception 'PR3 FAIL: entry index %',left(v_top::text,300);
 end if;
 begin perform foundation.index('no_such'); raise exception 'PR3 FAIL: unknown domain';
 exception when sqlstate '22023' then null; end;
 if (select count(*) from foundation.domain d
       where jsonb_array_length(foundation.index(d.domain)->'areas')
             <>(select count(*) from foundation.capability c where c.domain=d.domain))>0 then
   raise exception 'PR3 FAIL: a domain index misses areas';
 end if;
 raise notice 'PR3 INDEX PASS: entry index % chars lists % domains and their areas; counts live in foundation.index(domain)',
   length(v_top::text),jsonb_array_length(v_top->'domains');

 -- 2. Declared effects: R2 and browse agree with the table; bad rows refused.
 for v_area in select area from foundation.capability loop
   v_r:=foundation.contract(v_area);
   if coalesce((select array_agg(k order by k) from jsonb_object_keys(coalesce(v_r->'affects','{}')) k),'{}')
        <>coalesce((select array_agg(to_area order by to_area) from foundation.area_effect where from_area=v_area),'{}')
      or coalesce((select array_agg(k order by k) from jsonb_object_keys(coalesce(v_r->'affected_by','{}')) k),'{}')
        <>coalesce((select array_agg(from_area order by from_area) from foundation.area_effect where to_area=v_area),'{}') then
     raise exception 'PR3 FAIL: contract effects of %',v_area;
   end if;
 end loop;
 for v_area in select area from foundation.browse_source loop
   v_r:=foundation.browse(v_area);
   if v_r#>'{scope,consulted}'<>jsonb_build_array(v_area)
      or v_r#>>'{scope,not_consulted}'<>'every other area'
      or coalesce(v_r#>'{scope,check_also}','[]')<>coalesce((select jsonb_agg(from_area order by from_area)
           from foundation.area_effect where to_area=v_area),'[]') then
     raise exception 'PR3 FAIL: browse scope of % %',v_area,v_r->'scope';
   end if;
 end loop;
 for v_bad in select * from (values ('work.jobs','work.jobs','self'),('work.jobs','no.area','x'),
                                     ('work.jobs','work.hours',repeat('x',61))) t(a,b,w) loop
   begin
     insert into foundation.area_effect values (v_bad.a,v_bad.b,v_bad.w);
     raise exception 'PR3 FAIL: bad effect accepted %',v_bad;
   exception when sqlstate '23514' or sqlstate '23503' then null; end;
 end loop;
 raise notice 'PR3 EFFECTS PASS: % declared effects; R2 affects/affected_by and browse check_also match; self, unknown and long reasons refused',
   (select count(*) from foundation.area_effect);

 -- 3. Provenance: rows of every browse area name origin, at, certainty and a
 -- ref that resolves to its source event.
 v_s:=identity.register('site','Fictional Dogwood Row');
 v_u:=identity.register('unit','1',v_s);
 select event_id into v_e from foundation.capture_event_internal('pr3-sms','fictional:pr3:open',
   'SYNTHETIC FICTION: sink leaks','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e,'fictional:pr3:open:1','Agent P (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: open',
     'job',jsonb_build_object('system','internal','ref','pr3-1','title','Sink leak','site','Fictional Dogwood Row','unit','1'),
     'items',jsonb_build_array(
       jsonb_build_object('key','drip','kind','OBSERVATION','category','plumbing','action','observe',
         'summary','Drip under the sink','site','Fictional Dogwood Row','unit','1'),
       jsonb_build_object('key','trap','kind','ACTION','category','plumbing','action','tighten',
         'summary','Tightened the trap','site','Fictional Dogwood Row','unit','1',
         'pending',jsonb_build_array('watch_for_drip'))),
     'visit',jsonb_build_object('key','pr3-v1','state','CONFIRMED',
       'start','2026-12-21T09:00:00-06:00','end','2026-12-21T10:00:00-06:00')));
 select job_id into v_job from work.job_current where system='internal' and ref='pr3-1';
 -- A later capture from another channel changes the job: its row now points there.
 select event_id into v_e2 from foundation.capture_event_internal('pr3-email','fictional:pr3:wait',
   'SYNTHETIC FICTION: waiting for part','{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_e2,'fictional:pr3:wait:1','Agent P (unverified)',
   jsonb_build_object('domain','work','summary','SYNTHETIC: wait',
     'job',jsonb_build_object('system','internal','ref','pr3-1','site','Fictional Dogwood Row','unit','1',
       'state',jsonb_build_object('state','WAITING','reason','part on order'))));
 for v_area,v_filters in select * from (values
     ('foundation.events','{"kind":"pr3-sms"}'::jsonb),('work.jobs','{"site":"Fictional Dogwood Row"}'),
     ('work.visits','{"site":"Fictional Dogwood Row"}'),('work.facts','{"site":"Fictional Dogwood Row"}'),
     ('work.history','{"site":"Fictional Dogwood Row"}')) t loop
   v_r:=foundation.browse(v_area,v_filters);
   if v_r->>'mode'<>'rows' or not (v_r->'prov' ?& array['origin','at','certainty','ref'])
      or jsonb_array_length(v_r->'rows')<1 then
     raise exception 'PR3 FAIL: % provenance shape %',v_area,left(v_r::text,300);
   end if;
   for v_row in select * from pg_temp.browse_rows(v_r) loop
     v_n:=v_n+1;
     if (v_row->>(v_r#>>'{prov,at}')) is null
        or v_row->>(v_r#>>'{prov,certainty}') not in ('captured','observed','reported','confirmed')
        or not exists(select 1 from foundation.event e where e.id=(v_row->>(v_r#>>'{prov,ref}'))::uuid
                        and e.source_kind=v_row->>(v_r#>>'{prov,origin}'))
        or not exists(select 1 from foundation.event_source((v_row->>(v_r#>>'{prov,ref}'))::uuid) x
                        where x.raw_text is not null) then
       raise exception 'PR3 FAIL: % row provenance %',v_area,v_row;
     end if;
   end loop;
 end loop;
 v_r:=foundation.browse('work.jobs','{"site":"Fictional Dogwood Row"}');
 v_row:=(select x from pg_temp.browse_rows(v_r) x limit 1);
 if (v_row->>'ref')::uuid<>v_e2 or v_row->>'origin'<>'pr3-email' or v_row->>'job_ref'<>'pr3-1' then
   raise exception 'PR3 FAIL: job ref is not its latest source %',v_row;
 end if;
 v_r:=foundation.browse('work.history','{"site":"Fictional Dogwood Row"}');
 -- Both facts come from one capture: its ref and time are said once in
 -- "same", but the key and the order column always stay on the rows.
 if (select string_agg(x->>'action'||':'||(x->>'certainty'),',' order by x->>'action') from pg_temp.browse_rows(v_r) x)
      <>'observe:observed,tighten:reported'
    or not (v_r->'cols' ?& array['claim_id','interpreted_at']) or not (v_r->'same' ? 'source_event_id') then
   raise exception 'PR3 FAIL: history certainty %',left(v_r::text,300);
 end if;
 raise notice 'PR3 PROVENANCE PASS: % rows in 5 areas carry origin, at, certainty and a ref that opens its source; a job points to its latest change',v_n;

 -- 4. "same": a value equal on every row is said once; key and order never fold;
 -- one row folds nothing.
 for v_i in 1..14 loop
   select event_id into v_e from foundation.capture_event_internal('pr3-kind-'||v_i,'fictional:pr3:wide-'||v_i,
     'SYNTHETIC FICTION: wide '||v_i,'{"synthetic":true}'::jsonb,null,v_agent);
   perform foundation.submit_interpretation(v_e,'fictional:pr3:wide-'||v_i||':1','Agent P (unverified)',
     jsonb_build_object('domain','work','summary','SYNTHETIC: wide',
       'job',jsonb_build_object('system','vendor-'||v_i,'ref','pr3-wide-'||v_i,
         'title','A longer synthetic job title number '||v_i,'site','Fictional Dogwood Row','unit','1',
         'external_status',jsonb_build_object('status','Vendor status '||v_i),
         'state',jsonb_build_object('state',case v_i%3 when 0 then 'OPEN' when 1 then 'SCHEDULED' else 'IN_PROGRESS' end))));
 end loop;
 v_r:=foundation.browse('work.jobs','{"site":"Fictional Dogwood Row"}');
 if v_r->>'mode'<>'rows' or (v_r->>'total')::int<>15 or (v_r->>'shown')::int>=15
    or (v_r->>'shown')::int<>jsonb_array_length(v_r->'rows') or not v_r ? 'next_cursor'
    or (v_r->'same') ? 'job_id' or (v_r->'same') ? 'last_change'
    or not (v_r->'same' ? 'certainty') or v_r->'cols' ? 'certainty'
    or (v_r->'same') ? 'origin' then
   raise exception 'PR3 FAIL: fold on a wide page %',left(v_r::text,400);
 end if;
 v_max:=length(v_r::text); v_n:=(v_r->>'shown')::int;
 select array_agg(x->>'job_id') into v_filters_ids from pg_temp.browse_rows(v_r) x;
 while v_r ? 'next_cursor' loop
   v_r:=foundation.browse('work.jobs','{"site":"Fictional Dogwood Row"}',v_r->>'next_cursor');
   v_max:=greatest(v_max,length(v_r::text));
   select v_filters_ids||array_agg(x->>'job_id') into v_filters_ids from pg_temp.browse_rows(v_r) x;
 end loop;
 if v_max>3000 or cardinality(v_filters_ids)<>15 or (select count(distinct x) from unnest(v_filters_ids) x)<>15 then
   raise exception 'PR3 FAIL: wide pages (% chars max, % ids)',v_max,cardinality(v_filters_ids);
 end if;
 v_r:=foundation.browse('work.jobs','{"site":"Fictional Dogwood Row","unit":"1"}',null,1);
 if v_r->>'mode'<>'rows' or jsonb_array_length(v_r->'rows')<>1 or v_r ? 'same'
    or jsonb_array_length(v_r->'cols')<>(select cardinality(row_cols)-2 from foundation.browse_source where area='work.jobs') then
   raise exception 'PR3 FAIL: one row folded';
 end if;
 raise notice 'PR3 FOLD PASS: worst case (every row from a different channel): first page % of 15 rows, every page <= % chars, all 15 reached once; constants said once',v_n,v_max;

 -- 5. Scope of about() and of a sensitive area.
 v_a:=foundation.about(v_u);
 if (select array_agg(x order by x) from (
       select jsonb_array_elements_text(v_a#>'{scope,consulted}') x
       union all select jsonb_array_elements_text(v_a#>'{scope,not_consulted}')) t)
      <>(select array_agg(area order by area) from foundation.capability)
    or exists(select 1 from jsonb_array_elements_text(v_a#>'{scope,consulted}') x
               where x in (select jsonb_array_elements_text(v_a#>'{scope,not_consulted}')))
    or not (v_a#>'{scope,consulted}' ? 'work.jobs') then
   raise exception 'PR3 FAIL: about scope %',v_a->'scope';
 end if;
 begin
   update foundation.domain set sensitivity='SENSITIVE' where domain='work';
   if foundation.index('work')->'not_consulted'<>(select jsonb_agg(area order by sort_order,area) from foundation.capability where domain='work')
      or foundation.index('work')::text ~ '"r3"|"r4"|"browse"'
      or (select d.value->'areas' from jsonb_array_elements(foundation.index()->'domains') d where d.value->>'domain'='work')<>'"on request"'
      or foundation.about(v_u)#>>'{about,work.jobs}'<>'on request'
      or foundation.about(v_u)#>'{scope,consulted}' ? 'work.jobs'
      or foundation.contract('work.jobs')->>'sensitivity'<>'SENSITIVE' then
     raise exception 'PR3 FAIL: sensitive domain exposed';
   end if;
   begin perform foundation.browse('work.jobs'); raise exception 'PR3 FAIL: browse of a sensitive area';
   exception when sqlstate '22023' then null; end;
   raise exception 'PR3_ROLLBACK_SENSITIVE';
 exception when others then
   if sqlerrm<>'PR3_ROLLBACK_SENSITIVE' then raise; end if;
 end;
 if (select sensitivity from foundation.domain where domain='work')<>'NORMAL' then
   raise exception 'PR3 FAIL: sensitivity probe left behind';
 end if;
 raise notice 'PR3 SCOPE PASS: about() splits every area into consulted / not consulted; a sensitive domain is listed, not opened';
 raise notice 'PR3 PASS: domain-grouped R1, declared effects, uniform provenance, consulted / not consulted';
end;
$pr3$;
