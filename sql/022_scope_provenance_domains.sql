-- Canonical clean-build migration 022 / Ariel OS Beta 4.
-- Synthetic acceptance only until owner authorizes real data.
-- Gate PR3 (owner 2026-11-21, DECISIONS X-01). Four small pieces that the
-- future cross-domain layer will stand on; none of them depends on it:
--   1. R1 grouped by domain. foundation.index() lists domains and the names
--      of their areas; foundation.index(domain) gives that domain's counts
--      and pointers. The entry stays small as domains are added.
--   2. Declared effects between areas (foundation.area_effect): "this area
--      may affect that one", with a short reason. Shown in R2 and as
--      check_also in browse answers.
--   3. Uniform provenance on R3 rows: every browse source declares which
--      columns hold origin, at, certainty and ref (the source event, for
--      foundation.event_source). Certainty is captured | observed |
--      reported (| confirmed, reserved for owner confirmations).
--   4. Scope in answers: browse, about and the domain index say what was
--      consulted and what was not, so "none found" is never confused with
--      "not looked at".
-- Browse also folds a column whose value is the same on every row of a page
-- into "same" (said once), and caps a page at 2400 characters of rows: wide
-- rows (provenance included) give shorter pages with a cursor. Thresholds are unchanged (15 rows / 30 groups /
-- two drills) until real data (W6).

-- 1. Domains.
create table foundation.domain (
  domain text primary key check (domain ~ '^[a-z]+$'),
  sort_order integer not null,
  sensitivity text not null default 'NORMAL' check (sensitivity in ('NORMAL','SENSITIVE')),
  purpose text not null check (length(btrim(purpose)) between 1 and 80)
);
insert into foundation.domain(domain,sort_order,purpose) values
('foundation',10,'Entry point: incoming captures and questions waiting for the owner.'),
('identity',20,'Who and where: places, units, equipment, people, aliases.'),
('work',30,'Trades jobs: facts, decisions, visits, hours, history by place.');
alter table foundation.capability
  add constraint capability_domain_fk foreign key (domain) references foundation.domain(domain);

-- 2. Declared effects between areas.
create table foundation.area_effect (
  from_area text not null references foundation.capability(area),
  to_area text not null references foundation.capability(area),
  why text not null check (length(btrim(why)) between 1 and 60),
  primary key (from_area,to_area),
  check (from_area<>to_area)
);
insert into foundation.area_effect(from_area,to_area,why) values
('foundation.events','work.facts','Unprocessed captures may still add facts.'),
('foundation.events','work.jobs','Unprocessed captures may still change jobs.'),
('foundation.events','work.visits','Unprocessed captures may still move visits.'),
('identity','work.jobs','Merging or splitting a place moves its jobs.'),
('work.facts','work.jobs','Open questions and decisions can hold a job.'),
('work.jobs','work.visits','Closing or cancelling a job ends its visits.'),
('work.visits','work.hours','Hours are marked on visits.'),
('work.history','work.facts','Past facts at a place inform current ones.');

-- 3. Provenance. Browse sources declare their provenance columns.
alter table foundation.browse_source drop constraint browse_source_row_cols_check;
alter table foundation.browse_source
  add constraint browse_source_row_cols_check check (cardinality(row_cols) between 2 and 14),
  add column prov jsonb;

create or replace view foundation.event_brief as
select e.id as event_id,e.source_kind,e.source_ref,e.recorded_at,p.technical_state,
       (select max(i.revision) from foundation.interpretation i where i.event_id=e.id) as latest_revision,
       'captured'::text as certainty
  from foundation.event e join foundation.event_processing p on p.event_id=e.id;

create or replace view work.fact_brief as
select c.id as claim_id,c.fact_kind,c.repair_category as category,c.action_code as action,
       left(c.summary,120) as summary,s.label as site,u.label as unit,eq.label as equipment,
       c.interpreted_at,c.source_event_id,
       e.source_kind as origin,
       case when c.fact_kind='OBSERVATION' then 'observed' else 'reported' end as certainty
  from work.claim c
  join identity.entity s on s.id=c.site_id
  join identity.entity u on u.id=c.unit_id
  left join identity.entity eq on eq.id=c.equipment_id
  join foundation.event e on e.id=c.source_event_id
 where c.fact_kind is distinct from 'HYPOTHESIS'
   and not exists(select 1 from foundation.interpretation i
                   where i.id=c.source_interpretation_id and i.interpretation ? 'claim_review');

-- The source of a job's current row is the latest of: opening, state,
-- external status. The job's own reference is job_ref here, so that "ref"
-- means the source event in every browse area.
create view work.job_brief as
select j.job_id,j.system,j.ref as job_ref,j.title,j.site,j.unit,j.organization,
       j.internal_state,j.internal_reason,j.state_at,j.external_status,j.external_changed_by,
       j.external_assigned_to,j.external_observed_at,j.opened_at,j.last_change,
       s.source_event_id as ref,e.source_kind as origin,'reported'::text as certainty
  from work.job_current j
  join lateral (
    select x.source_event_id from (
      select a.opened_by_event_id as source_event_id,a.recorded_at from work.job a where a.id=j.job_id
      union all
      select b.source_event_id,b.recorded_at from work.job_state b where b.job_id=j.job_id
      union all
      select c.source_event_id,c.recorded_at from work.job_external_status c where c.job_id=j.job_id) x
     order by x.recorded_at desc limit 1) s on true
  join foundation.event e on e.id=s.source_event_id;

create view work.visit_brief as
select v.*,s.source_event_id as ref,e.source_kind as origin,'reported'::text as certainty
  from work.visit_current v
  join lateral (
    select x.source_event_id from work.visit_state x where x.visit_id=v.visit_id
     order by x.recorded_at desc,x.id desc limit 1) s on true
  join foundation.event e on e.id=s.source_event_id;

create view work.pending_brief as
select p.*,e.source_kind as origin,'reported'::text as certainty
  from work.pending_typed p
  join foundation.event e on e.id=p.source_event_id;

update foundation.browse_source set
  row_cols=array['event_id','source_kind','source_ref','recorded_at','technical_state','latest_revision','certainty'],
  prov='{"origin":"source_kind","at":"recorded_at","certainty":"certainty","ref":"event_id"}'
 where area='foundation.events';
update foundation.browse_source set source='work.job_brief',
  row_cols=array['job_id','system','job_ref','title','site','unit','internal_state','external_status','last_change','ref','origin','certainty'],
  prov='{"origin":"origin","at":"last_change","certainty":"certainty","ref":"ref"}'
 where area='work.jobs';
update foundation.browse_source set source='work.visit_brief',
  row_cols=array['visit_id','visit_key','job_title','site','unit','state','window_start','window_end','availability','state_at','ref','origin','certainty'],
  prov='{"origin":"origin","at":"state_at","certainty":"certainty","ref":"ref"}'
 where area='work.visits';
update foundation.browse_source set source='work.pending_brief',
  row_cols=array['pending_id','pending_label','pending_type','site','unit','equipment','decider','opened_at','source_event_id','origin','certainty'],
  prov='{"origin":"origin","at":"opened_at","certainty":"certainty","ref":"source_event_id"}'
 where area='work.facts';
update foundation.browse_source set
  row_cols=array['claim_id','fact_kind','category','action','summary','site','unit','equipment','interpreted_at','source_event_id','origin','certainty'],
  prov='{"origin":"origin","at":"interpreted_at","certainty":"certainty","ref":"source_event_id"}'
 where area='work.history';

alter table foundation.browse_source alter column prov set not null,
  add constraint browse_source_prov_check check (
    jsonb_typeof(prov)='object' and prov ?& array['origin','at','certainty','ref']
    and (prov->>'origin')=any(row_cols) and (prov->>'at')=any(row_cols)
    and (prov->>'certainty')=any(row_cols) and (prov->>'ref')=any(row_cols));

-- Effective sensitivity: an area is sensitive if it or its domain is.
create function foundation.area_sensitive(p_area text) returns boolean
language sql stable security invoker set search_path='' as $body$
select coalesce((select c.sensitivity='SENSITIVE' or d.sensitivity='SENSITIVE'
                   from foundation.capability c join foundation.domain d on d.domain=c.domain
                  where c.area=p_area),false);
$body$;

-- 4. Browse with provenance, folded constants and scope. Same engine as
-- PR2 (021); new: "prov" names the provenance columns, "same" holds a
-- column equal on every row of the page, "scope" says what was consulted,
-- and a page stops at 2400 characters of rows.
create or replace function foundation.browse(
  p_area text, p_filters jsonb default '{}'::jsonb, p_cursor text default null,
  p_limit integer default 15
) returns jsonb
language plpgsql stable security invoker set search_path=''
as $body$
declare
  b foundation.browse_source%rowtype; v_f jsonb; d jsonb; k text;
  v_where text:='true'; v_drills integer:=0; v_total bigint; v_groups jsonb; v_ng integer;
  v_rows jsonb; v_cols text; v_cur jsonb; v_cmp text; v_next text; v_last jsonb;
  v_ord text; v_shown integer; v_dimnames jsonb; v_ki integer; v_oi integer; v_rc text[];
  v_scope jsonb; v_same jsonb:='{}'::jsonb; v_keep integer[]:='{}'; v_i integer;
begin
  select * into b from foundation.browse_source where area=p_area;
  if not found or foundation.area_sensitive(p_area) then
    raise exception 'Area % has no browse source; see foundation.index()',p_area using errcode='22023';
  end if;
  if p_limit is null or p_limit not between 1 and 50 then
    raise exception 'Limit must be 1..50' using errcode='22023';
  end if;
  if jsonb_typeof(coalesce(p_filters,'{}'::jsonb)) is distinct from 'object' then
    raise exception 'Filters must be an object {dimension: value}' using errcode='22023';
  end if;
  v_scope:=jsonb_strip_nulls(jsonb_build_object('consulted',jsonb_build_array(p_area),
    'not_consulted','every other area',
    'check_also',(select jsonb_agg(e.from_area order by e.from_area) from foundation.area_effect e
                   where e.to_area=p_area)));
  v_f:=b.default_filters||coalesce(p_filters,'{}'::jsonb);
  select jsonb_agg(x.value->>'name') into v_dimnames from jsonb_array_elements(b.dims) x;
  for k in select jsonb_object_keys(v_f) loop
    select x.value into d from jsonb_array_elements(b.dims) x where x.value->>'name'=k;
    if d is null then
      raise exception 'Unknown dimension % for %; use one of %',k,p_area,
        (select string_agg(x.value->>'name',', ') from jsonb_array_elements(b.dims) x)
        using errcode='22023';
    end if;
    if jsonb_typeof(v_f->k) not in ('string','null') then
      raise exception 'Filter % must be a string or null',k using errcode='22023';
    end if;
    if jsonb_typeof(v_f->k)='string' then
      if d ? 'requires' and jsonb_typeof(v_f->(d->>'requires')) is distinct from 'string' then
        raise exception 'Dimension % requires % first',k,d->>'requires' using errcode='22023';
      end if;
      v_where:=v_where||format(' and coalesce((%s)::text,''(none)'')=%L',d->>'expr',v_f->>k);
      if not (b.default_filters ? k) then v_drills:=v_drills+1; end if;
    end if;
  end loop;
  execute format('select count(*) from %s where %s',b.source,v_where) into v_total;

  if p_cursor is null and v_total>p_limit and v_drills<2 then
    for d in select x.value from jsonb_array_elements(b.dims) x
              where coalesce((x.value->>'group')::boolean,true)
                and jsonb_typeof(v_f->(x.value->>'name')) is distinct from 'string'
                and (not x.value ? 'requires'
                     or jsonb_typeof(v_f->(x.value->>'requires'))='string')
    loop
      execute format(
        'select count(*),jsonb_agg(jsonb_build_object(''value'',g.v,''n'',g.n) order by g.n desc,g.v)
           from (select coalesce((%s)::text,''(none)'') v,count(*) n from %s where %s group by 1) g',
        d->>'expr',b.source,v_where) into v_ng,v_groups;
      if v_ng between 2 and 30 then
        return jsonb_build_object('level','R3','area',p_area,'mode','groups','by',d->>'name',
          'filters',v_f,'total',v_total,'groups',v_groups,'dims',v_dimnames,'scope',v_scope,
          'drill',format('foundation.browse(%L, filters + {"%s": "<value>"})',p_area,d->>'name'));
      end if;
    end loop;
  end if;

  select array_agg(c order by o) into v_rc from unnest(b.row_cols) with ordinality u(c,o)
   where c in (b.key_col,b.order_col)
      or not exists(select 1 from jsonb_array_elements(b.dims) x
                     where x.value->>'name'=c and x.value->>'expr'=c
                       and jsonb_typeof(v_f->c)='string');
  select string_agg(format('%I',c),',') into v_cols from unnest(v_rc) c;
  v_ki:=array_position(v_rc,b.key_col)-1;
  v_oi:=array_position(v_rc,b.order_col)-1;
  v_cmp:='';
  if p_cursor is not null then
    begin
      v_cur:=p_cursor::jsonb;
    exception when others then
      raise exception 'Invalid cursor' using errcode='22023';
    end;
    v_cmp:=format(' and (coalesce(%I,%L::%s),%I) %s (%L::%s,%L::uuid)',
      b.order_col,case b.order_dir when 'desc' then '-infinity' else 'infinity' end,b.order_type,
      b.key_col,case b.order_dir when 'desc' then '<' else '>' end,
      coalesce(v_cur->>'o',case b.order_dir when 'desc' then '-infinity' else 'infinity' end),
      b.order_type,v_cur->>'k');
  end if;
  v_ord:=format('coalesce(%I,%L::%s) %s,%I %s',b.order_col,
    case b.order_dir when 'desc' then '-infinity' else 'infinity' end,b.order_type,
    b.order_dir,b.key_col,b.order_dir);
  execute format('select coalesce(jsonb_agg(r.a order by r.n),''[]''::jsonb)
                    from (select jsonb_build_array(%s) a,row_number() over (order by %s) n
                            from %s where %s%s order by %s limit %s) r',
    v_cols,v_ord,b.source,v_where,v_cmp,v_ord,p_limit+1) into v_rows;
  -- A page holds at most p_limit rows and at most 2400 characters of rows
  -- (at least one row): wide rows give shorter pages, never a bigger answer.
  select count(*) into v_shown from (
    select sum(length(r.value::text)+2) over (order by r.ordinality) acc
      from jsonb_array_elements(v_rows) with ordinality r
     where r.ordinality<=p_limit) t
   where t.acc<=2400;
  v_shown:=greatest(v_shown,1);
  if jsonb_array_length(v_rows)>v_shown then
    v_last:=v_rows->(v_shown-1);
    v_next:=jsonb_build_object('o',v_last->>v_oi,'k',v_last->>v_ki)::text;
    select jsonb_agg(r.value order by r.ordinality) into v_rows
      from jsonb_array_elements(v_rows) with ordinality r where r.ordinality<=v_shown;
  end if;
  -- A column equal on every row of the page is said once, in "same".
  for v_i in 0..cardinality(v_rc)-1 loop
    if v_shown>1 and v_i not in (v_ki,v_oi)
       and (select count(distinct r.value->v_i) from jsonb_array_elements(v_rows) r)=1 then
      v_same:=v_same||jsonb_build_object(v_rc[v_i+1],v_rows->0->v_i);
    else
      v_keep:=v_keep||v_i;
    end if;
  end loop;
  if v_same<>'{}'::jsonb then
    select coalesce(jsonb_agg((select jsonb_agg(r.value->k2 order by o2)
                                 from unnest(v_keep) with ordinality t(k2,o2)) order by r.ordinality),'[]'::jsonb)
      into v_rows from jsonb_array_elements(v_rows) with ordinality r;
    select array_agg(v_rc[k2+1] order by o2) into v_rc from unnest(v_keep) with ordinality t(k2,o2);
  end if;
  return jsonb_strip_nulls(jsonb_build_object('level','R3','area',p_area,'mode','rows',
    'filters',v_f,'total',v_total,'shown',v_shown,'cols',to_jsonb(v_rc),'rows',v_rows,
    'prov',b.prov,'next_cursor',v_next,'dims',v_dimnames,'scope',v_scope))
    -- added after strip_nulls, which would drop a folded null
    ||case when v_same<>'{}'::jsonb then jsonb_build_object('same',v_same) else '{}'::jsonb end;
end;
$body$;

-- R1, entry: domains and the names of their areas. Small as domains grow.
create or replace function foundation.index() returns jsonb
language sql stable security invoker set search_path=''
as $body$
select jsonb_build_object(
  'system','Ariel OS Beta 4','protocol','ariel-os','protocol_version',4,'level','R1',
  'owner_language','es',
  'data_policy','SYNTHETIC ONLY until W6: raw_payload {"synthetic":true}.',
  'how','Stop once you can answer. Open one domain: foundation.index(domain) for counts and pointers. R3 foundation.browse(area,filters). R2 foundation.contract(area) only to write. R4 only for exact source. Entity: foundation.about(id). Answers say what was not consulted.',
  'domains',(select coalesce(jsonb_agg(jsonb_build_object('domain',d.domain,'for',d.purpose,
       'areas',case when d.sensitivity='SENSITIVE' then to_jsonb('on request'::text)
                    else (select coalesce(jsonb_agg(c.area order by c.sort_order,c.area),'[]'::jsonb)
                            from foundation.capability c where c.domain=d.domain) end)
       order by d.sort_order,d.domain),'[]'::jsonb)
     from foundation.domain d));
$body$;

-- R1, one domain: counts and pointers of its areas (the PR2 entry shape).
create function foundation.index(p_domain text) returns jsonb
language plpgsql stable security invoker set search_path=''
as $body$
declare v_d foundation.domain%rowtype; v_areas jsonb:='[]'::jsonb; c foundation.capability%rowtype;
  v_n jsonb; v_s boolean; v_not jsonb:='[]'::jsonb;
begin
  select * into v_d from foundation.domain where domain=p_domain;
  if not found then
    raise exception 'Unknown domain %; see foundation.index()',p_domain using errcode='22023';
  end if;
  for c in select * from foundation.capability where domain=p_domain order by sort_order,area
  loop
    v_n:=null;
    v_s:=foundation.area_sensitive(c.area);
    if v_s then
      v_not:=v_not||to_jsonb(c.area);
    elsif c.counter is not null then
      execute format('select %s()',c.counter::oid::regproc) into v_n;
    end if;
    v_areas:=v_areas||jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
      'area',c.area,'for',c.purpose,
      'n',case when v_s then to_jsonb('on request'::text) else v_n end,
      'v',left(md5(c.contract::text),8),
      'browse',case when not v_s and exists(select 1 from foundation.browse_source s where s.area=c.area)
                    then 'true'::jsonb end,
      'r3',case when not v_s and cardinality(c.list_fns)>0 then
             (select jsonb_agg(f::oid::regproc::text) from unnest(c.list_fns) f) end,
      'r4',case when not v_s and cardinality(c.detail_fns)>0 then
             (select jsonb_agg(f::oid::regproc::text) from unnest(c.detail_fns) f) end)));
  end loop;
  return jsonb_strip_nulls(jsonb_build_object('level','R1','domain',v_d.domain,'for',v_d.purpose,
    'areas',v_areas,
    'not_consulted',case when jsonb_array_length(v_not)>0 then v_not end));
end;
$body$;

-- R2 also says which areas this one may affect and which may affect it.
create or replace function foundation.contract(p_area text) returns jsonb
language plpgsql stable security invoker set search_path=''
as $body$
declare c foundation.capability%rowtype;
begin
  select * into c from foundation.capability where area=p_area;
  if not found then
    raise exception 'Unknown area %; see foundation.index()',p_area using errcode='22023';
  end if;
  return jsonb_strip_nulls(jsonb_build_object('area',c.area,'level','R2','v',left(md5(c.contract::text),8),
    'sensitivity',case when foundation.area_sensitive(c.area) then 'SENSITIVE' else 'NORMAL' end,
    'contract',c.contract,
    'r3',(select coalesce(jsonb_agg(f::text),'[]'::jsonb) from unnest(c.list_fns) f),
    'r4',(select coalesce(jsonb_agg(f::text),'[]'::jsonb) from unnest(c.detail_fns) f),
    'affects',(select jsonb_object_agg(e.to_area,e.why) from foundation.area_effect e where e.from_area=c.area),
    'affected_by',(select jsonb_object_agg(e.from_area,e.why) from foundation.area_effect e where e.to_area=c.area)));
end;
$body$;

-- R1 for one entity, now with what was and was not consulted.
create or replace function foundation.about(p_entity_id uuid) returns jsonb
language plpgsql stable security invoker set search_path=''
as $body$
declare c foundation.capability%rowtype; v jsonb; v_out jsonb:='{}'::jsonb;
  v_yes jsonb:='[]'::jsonb; v_no jsonb:='[]'::jsonb;
begin
  if not exists(select 1 from identity.entity where id=p_entity_id) then
    raise exception 'Unknown entity' using errcode='22023';
  end if;
  for c in select x.* from foundation.capability x join foundation.domain d on d.domain=x.domain
            order by d.sort_order,x.sort_order,x.area
  loop
    if c.about_fn is null then
      v_no:=v_no||to_jsonb(c.area);
    elsif foundation.area_sensitive(c.area) then
      v_out:=v_out||jsonb_build_object(c.area,'on request');
      v_no:=v_no||to_jsonb(c.area);
    else
      execute format('select %s($1)',c.about_fn::oid::regproc) into v using p_entity_id;
      v_yes:=v_yes||to_jsonb(c.area);
      if v is not null then v_out:=v_out||jsonb_build_object(c.area,v); end if;
    end if;
  end loop;
  return jsonb_build_object('level','R1','entity_id',p_entity_id,'about',v_out,
    'scope',jsonb_build_object('consulted',v_yes,'not_consulted',v_no));
end;
$body$;

create or replace function public.ariel_os_probe()
returns jsonb
language sql stable security invoker set search_path=''
as $body$
select jsonb_build_object(
  'system','Ariel OS Beta 4',
  'protocol','ariel-os',
  'protocol_version',4,
  'role','persistent-continuity-backend',
  'index','select foundation.index();'
);
$body$;

revoke all on foundation.domain, foundation.area_effect, work.job_brief, work.visit_brief,
  work.pending_brief, foundation.event_brief, work.fact_brief
  from public,anon,authenticated,service_role;
revoke all on function foundation.area_sensitive(text), foundation.index(text)
  from public,anon,authenticated,service_role;
revoke all on function foundation.browse(text,jsonb,text,integer), foundation.index(),
  foundation.contract(text), foundation.about(uuid), public.ariel_os_probe()
  from public,anon,authenticated,service_role;
