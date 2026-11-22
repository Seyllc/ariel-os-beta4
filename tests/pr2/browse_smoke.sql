-- Gate PR2 acceptance: adaptive R3 (foundation.browse). Rows when few,
-- groups when many, at most two drills before rows, cursor pages, compact
-- rows without raw text. Synthetic data only. Run after sql/021.
-- Test helper: rows come as arrays under "cols"; expand them to objects.
create or replace function pg_temp.browse_rows(r jsonb) returns setof jsonb language sql immutable as $f$
  select (select jsonb_object_agg(c.value #>> '{}',x.value->((c.ordinality-1)::int))
            from jsonb_array_elements(r->'cols') with ordinality c)||coalesce(r->'same','{}'::jsonb)
    from jsonb_array_elements(coalesce(r->'rows','[]'::jsonb)) x
$f$;
do $pr2$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-00000000c010';
 v_a uuid; v_b uuid; v_c uuid; v_e uuid; v_i integer; v_u text; v_r jsonb; v_r2 jsonb;
 v_seen uuid[]:='{}'; v_cursor text; v_pages integer:=0; v_bad jsonb; v_max integer:=0;
 v_cols text[]:=array['job_id','system','job_ref','title','site','unit','internal_state','external_status','last_change','ref','origin','certainty'];
begin
 v_a:=identity.register('site','Fictional Ash Row');
 perform identity.register('unit','1',v_a); perform identity.register('unit','2',v_a); perform identity.register('unit','3',v_a);
 v_b:=identity.register('site','Fictional Birch Court'); perform identity.register('unit','1',v_b);
 v_c:=identity.register('site','Fictional Cypress Lane'); perform identity.register('unit','1',v_c);
 -- 30 open jobs in Ash Row (10 per unit), 10 in Birch Court, 5 open + 5 done in Cypress Lane.
 for v_i in 1..50 loop
   select event_id into v_e from foundation.capture_event_internal('pr2-ticket','fictional:pr2:'||v_i,
     'SYNTHETIC FICTION: raw ticket words '||v_i,'{"synthetic":true}'::jsonb,null,v_agent);
   perform foundation.submit_interpretation(v_e,'fictional:pr2:'||v_i||':1','Agent S (unverified)',
     jsonb_build_object('domain','work','summary','SYNTHETIC: browse','job',jsonb_build_object(
       'system','internal','ref','pr2-'||v_i,'title','Browse job '||v_i,
       'site',case when v_i<=30 then 'Fictional Ash Row' when v_i<=40 then 'Fictional Birch Court' else 'Fictional Cypress Lane' end,
       'unit',case when v_i<=30 then ((v_i-1)%3+1)::text else '1' end,
       'state',jsonb_build_object('state',case when v_i>45 then 'DONE'
                                              when v_i in (1,4,7,10,13) then 'SCHEDULED' else 'OPEN' end))));
 end loop;

 -- Few: compact rows, key columns only, no raw text.
 v_r:=foundation.browse('work.jobs','{"site":"Fictional Cypress Lane"}');
 if v_r->>'mode'<>'rows' or (v_r->>'total')::int<>5 or jsonb_array_length(v_r->'rows')<>5
    or v_r ? 'next_cursor'
    or (select array_agg(c order by c) from (select c #>> '{}' c from jsonb_array_elements(v_r->'cols') c
         union all select jsonb_object_keys(coalesce(v_r->'same','{}'::jsonb))) u)
       <>(select array_agg(c order by c) from unnest(array_remove(v_cols,'site')) c)
    or v_r::text like '%raw ticket words%' then
   raise exception 'PR2 FAIL: few -> rows %',left(v_r::text,300);
 end if;
 raise notice 'PR2 FEW PASS: 5 open jobs -> 5 compact rows (% chars), key columns only, the filtered site said once',length(v_r::text);

 -- Many: groups by the first dimension that splits; drill twice to rows.
 v_r:=foundation.browse('work.jobs');
 if v_r->>'mode'<>'groups' or v_r->>'by'<>'site'
    or (select sum((g.value->>'n')::int) from jsonb_array_elements(v_r->'groups') g)<>(v_r->>'total')::int
    or not exists(select 1 from jsonb_array_elements(v_r->'groups') g where g.value->>'value'='Fictional Ash Row' and (g.value->>'n')::int=30)
    or not exists(select 1 from jsonb_array_elements(v_r->'groups') g where g.value->>'value'='Fictional Cypress Lane' and (g.value->>'n')::int=5)
    or length(v_r::text)>1500 or not (v_r->'dims' ? 'month') then
   raise exception 'PR2 FAIL: many -> groups by site %',left(v_r::text,300);
 end if;
 v_r2:=foundation.browse('work.jobs','{"site":"Fictional Ash Row"}');
 if v_r2->>'mode'<>'groups' or v_r2->>'by'<>'unit' or (v_r2->>'total')::int<>30
    or jsonb_array_length(v_r2->'groups')<>3
    or exists(select 1 from jsonb_array_elements(v_r2->'groups') g where (g.value->>'n')::int<>10) then
   raise exception 'PR2 FAIL: first drill -> groups by unit %',left(v_r2::text,300);
 end if;
 v_r2:=foundation.browse('work.jobs','{"site":"Fictional Ash Row","unit":"2"}');
 if v_r2->>'mode'<>'rows' or jsonb_array_length(v_r2->'rows')<>10
    or exists(select 1 from pg_temp.browse_rows(v_r2) x where x ? 'unit' or x ? 'site')
    or v_r2#>>'{filters,unit}'<>'2' or v_r2#>>'{filters,site}'<>'Fictional Ash Row' then
   raise exception 'PR2 FAIL: second drill -> rows';
 end if;
 raise notice 'PR2 MANY PASS: % open jobs -> groups by site (% chars) -> Ash Row by unit -> 10 rows',v_r->>'total',length(v_r::text);

 -- Two drills is the cap: Ash Row unit 1 still splits by state (5 SCHEDULED,
 -- 5 OPEN), yet after two drills it is pages with a cursor, no more groups.
 v_cursor:=null;
 loop
   v_r:=foundation.browse('work.jobs','{"site":"Fictional Ash Row","unit":"1"}',v_cursor,4);
   if v_r->>'mode'<>'rows' then raise exception 'PR2 FAIL: grouped after two drills'; end if;
   v_pages:=v_pages+1;
   v_max:=greatest(v_max,length(v_r::text));
   select v_seen||coalesce(array_agg((x->>'job_id')::uuid),'{}') into v_seen from pg_temp.browse_rows(v_r) x;
   v_cursor:=v_r->>'next_cursor';
   exit when v_cursor is null or v_pages>5;
 end loop;
 if v_pages<>3 or cardinality(v_seen)<>10 or (select count(distinct x) from unnest(v_seen) x)<>10
    or exists(select 1 from unnest(v_seen) x where x not in
               (select job_id from work.job_current where site='Fictional Ash Row' and unit='1')) then
   raise exception 'PR2 FAIL: cursor pages (% pages, % ids)',v_pages,cardinality(v_seen);
 end if;
 -- A dimension that does not split is skipped: Birch Court has one unit -> pages.
 v_r:=foundation.browse('work.jobs','{"site":"Fictional Birch Court"}',null,5);
 if v_r->>'mode'<>'rows' or jsonb_array_length(v_r->'rows')<>5 or not v_r ? 'next_cursor' then
   raise exception 'PR2 FAIL: no splitting dimension -> pages';
 end if;
 raise notice 'PR2 CAP PASS: after two drills -> 3 pages of 4/4/2, no duplicates; a one-value dimension is skipped';

 -- A full default page (15 rows) stays compact.
 v_r:=foundation.browse('work.jobs','{"site":"Fictional Ash Row","unit":"1"}',null,15);
 v_r:=foundation.browse('work.jobs',jsonb_build_object('open',null,'site','Fictional Ash Row'),null,15);
 v_r:=foundation.browse('foundation.events','{"kind":"pr2-ticket"}');
 if jsonb_array_length(v_r->'rows')<>15 or length(v_r::text)>3000 then
   raise exception 'PR2 FAIL: a full default page is % chars',length(v_r::text);
 end if;
 raise notice 'PR2 PAGE PASS: a full default page of 15 rows is % chars',length(v_r::text);

 -- Defaults can be removed with null: done jobs appear.
 v_r:=foundation.browse('work.jobs','{"open":null,"site":"Fictional Cypress Lane"}');
 if (v_r->>'total')::int<>10
    or (select count(*) from pg_temp.browse_rows(v_r) x where x->>'internal_state'='DONE')<>5 then
   raise exception 'PR2 FAIL: default filter removal';
 end if;
 v_r:=foundation.browse('work.jobs','{"open":"no"}');
 if v_r->>'mode'<>'rows' or (v_r->>'total')::int<>(select count(*) from work.job_current where internal_state in ('DONE','CANCELLED')) then
   raise exception 'PR2 FAIL: closed jobs filter';
 end if;
 raise notice 'PR2 DEFAULTS PASS: open jobs by default; {"open":null} shows all, {"open":"no"} only closed';

 -- Events: references only, grouped when many, by month and day.
 v_r:=foundation.browse('foundation.events','{"kind":"pr2-ticket"}');
 -- Same state, same month, one kind: nothing splits them (day needs month) -> pages.
 if (v_r->>'total')::int<>50 or v_r->>'mode'<>'rows' or jsonb_array_length(v_r->'rows')<>15
    or not v_r ? 'next_cursor' or v_r::text like '%raw ticket words%' then
   raise exception 'PR2 FAIL: events browse %',left(v_r::text,300);
 end if;
 v_r:=foundation.browse('foundation.events',jsonb_build_object('kind','pr2-ticket',
        'month',to_char(clock_timestamp() at time zone 'America/Chicago','YYYY-MM'),
        'day',to_char(clock_timestamp() at time zone 'America/Chicago','YYYY-MM-DD')),null,10);
 if v_r->>'mode'<>'rows' or jsonb_array_length(v_r->'rows')<>10 or not v_r ? 'next_cursor'
    or v_r::text like '%raw ticket words%' then
   raise exception 'PR2 FAIL: events by day';
 end if;
 raise notice 'PR2 EVENTS PASS: 50 events that no dimension splits -> pages of 15; by month and day -> pages; never the raw words';

 -- Visits come soonest first; ones without a time go last.
 for v_i in 1..3 loop
   select event_id into v_e from foundation.capture_event_internal('pr2-visit','fictional:pr2:visit-'||v_i,
     'SYNTHETIC FICTION: visit '||v_i,'{"synthetic":true}'::jsonb,null,v_agent);
   perform foundation.submit_interpretation(v_e,'fictional:pr2:visit-'||v_i||':1','Agent S (unverified)',
     jsonb_build_object('domain','work','summary','SYNTHETIC: visit','job',jsonb_build_object(
       'system','internal','ref','pr2-41','site','Fictional Cypress Lane','unit','1'),
       'visit',case v_i when 3 then jsonb_build_object('key','v'||v_i,'state','AWAITING_TENANT','availability','any day')
         else jsonb_build_object('key','v'||v_i,'state','CONFIRMED',
           'start',case v_i when 1 then '2026-12-20T09:00:00-06:00' else '2026-12-14T09:00:00-06:00' end,
           'end',case v_i when 1 then '2026-12-20T10:00:00-06:00' else '2026-12-14T10:00:00-06:00' end) end));
 end loop;
 v_r:=foundation.browse('work.visits','{"site":"Fictional Cypress Lane"}');
 if v_r->>'mode'<>'rows' or jsonb_array_length(v_r->'rows')<>3
    or (select string_agg(x->>'visit_key',',') from pg_temp.browse_rows(v_r) x)<>'v2,v1,v3' then
   raise exception 'PR2 FAIL: visits order %',left(v_r::text,300);
 end if;
 raise notice 'PR2 VISITS PASS: soonest first, unscheduled last';

 -- Wrong use is refused with the way out.
 foreach v_bad in array array['{"color":"red"}','{"unit":"1"}','{"site":3}']::jsonb[] loop
   begin
     perform foundation.browse('work.jobs',v_bad);
     raise exception 'PR2 FAIL: bad filter accepted %',v_bad;
   exception when sqlstate '22023' then null; end;
 end loop;
 begin perform foundation.browse('identity'); raise exception 'PR2 FAIL: area without browse';
 exception when sqlstate '22023' then null; end;
 begin perform foundation.browse('work.jobs','{}',null,0); raise exception 'PR2 FAIL: limit 0';
 exception when sqlstate '22023' then null; end;
 begin perform foundation.browse('work.jobs','{}','not-a-cursor'); raise exception 'PR2 FAIL: bad cursor';
 exception when sqlstate '22023' then null; end;
 if not exists(select 1 from jsonb_array_elements(foundation.index('work')->'areas') x
                where x.value->>'area'='work.jobs' and x.value->'browse'='true'::jsonb)
    or v_max>3000 then
   raise exception 'PR2 FAIL: index mark or page size %',v_max;
 end if;
 raise notice 'PR2 PASS: adaptive browse - rows if few, groups if many, two drills, cursor pages, compact rows';
end;
$pr2$;
