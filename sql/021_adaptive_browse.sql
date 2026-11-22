-- Canonical clean-build migration 021 / Ariel OS Beta 4.
-- Synthetic acceptance only until owner authorizes real data.
-- Gate PR2 (owner 2026-11-21): adaptive R3 inside each area. One call,
-- shaped by how much there is:
--   few  (<= limit, default 15)  -> compact rows (key columns only, column
--                                   names once in "cols"; detail is R4)
--   many                         -> groups with counts by the first useful
--                                   dimension (site, unit, state, month...)
--   still many after two drills  -> pages of rows with a cursor
-- Never more than two drills before rows; groups are capped at 30.
-- Areas declare what can be browsed in foundation.browse_source (a view of
-- references, never raw text, plus its dimensions); a future domain adds a
-- row, not a function. Thresholds are a starting point, to be tuned with
-- real data (W6).

create table foundation.browse_source (
  area text primary key references foundation.capability(area),
  source regclass not null,
  key_col text not null,
  order_col text not null,
  order_type text not null check (order_type in ('timestamptz','text')),
  order_dir text not null check (order_dir in ('asc','desc')),
  row_cols text[] not null check (cardinality(row_cols) between 2 and 10),
  check (key_col=any(row_cols) and order_col=any(row_cols)),
  -- [{"name","expr","group":bool,"requires":dim}] in drill order
  dims jsonb not null check (jsonb_typeof(dims)='array' and jsonb_array_length(dims) between 1 and 8),
  default_filters jsonb not null default '{}'::jsonb check (jsonb_typeof(default_filters)='object')
);

-- References only: events without their raw text (that is R4).
create view foundation.event_brief as
select e.id as event_id,e.source_kind,e.source_ref,e.recorded_at,p.technical_state,
       (select max(i.revision) from foundation.interpretation i where i.event_id=e.id) as latest_revision
  from foundation.event e join foundation.event_processing p on p.event_id=e.id;

-- Facts (never hypotheses) with their place, for browsing history by place and date.
create view work.fact_brief as
select c.id as claim_id,c.fact_kind,c.repair_category as category,c.action_code as action,
       left(c.summary,120) as summary,s.label as site,u.label as unit,eq.label as equipment,
       c.interpreted_at,c.source_event_id
  from work.claim c
  join identity.entity s on s.id=c.site_id
  join identity.entity u on u.id=c.unit_id
  left join identity.entity eq on eq.id=c.equipment_id
 where c.fact_kind is distinct from 'HYPOTHESIS'
   and not exists(select 1 from foundation.interpretation i
                   where i.id=c.source_interpretation_id and i.interpretation ? 'claim_review');

insert into foundation.browse_source(area,source,key_col,order_col,order_type,order_dir,row_cols,dims,default_filters) values
('work.jobs','work.job_current','job_id','last_change','timestamptz','desc',
 array['job_id','system','ref','title','site','unit','internal_state','external_status','last_change'],
 '[{"name":"open","expr":"case when internal_state in (''DONE'',''CANCELLED'') then ''no'' else ''yes'' end","group":false},
   {"name":"site","expr":"site"},
   {"name":"unit","expr":"unit","requires":"site"},
   {"name":"state","expr":"internal_state"},
   {"name":"month","expr":"to_char(last_change at time zone ''America/Chicago'',''YYYY-MM'')"},
   {"name":"system","expr":"system"}]',
 '{"open":"yes"}'),
('work.visits','work.visit_current','visit_id','window_start','timestamptz','asc',
 array['visit_id','visit_key','job_title','site','unit','state','window_start','window_end','availability'],
 '[{"name":"active","expr":"case when state in (''DONE'',''CANCELLED'') then ''no'' else ''yes'' end","group":false},
   {"name":"site","expr":"site"},
   {"name":"week","expr":"to_char(window_start at time zone ''America/Chicago'',''IYYY-\"W\"IW'')"},
   {"name":"state","expr":"state"},
   {"name":"month","expr":"to_char(window_start at time zone ''America/Chicago'',''YYYY-MM'')"}]',
 '{"active":"yes"}'),
('work.facts','work.pending_typed','pending_id','opened_at','timestamptz','desc',
 array['pending_id','pending_label','pending_type','site','unit','equipment','decider','opened_at'],
 '[{"name":"status","expr":"status","group":false},
   {"name":"site","expr":"site"},
   {"name":"unit","expr":"unit","requires":"site"},
   {"name":"type","expr":"pending_type"},
   {"name":"month","expr":"to_char(opened_at at time zone ''America/Chicago'',''YYYY-MM'')"}]',
 '{"status":"OPEN"}'),
('foundation.events','foundation.event_brief','event_id','recorded_at','timestamptz','desc',
 array['event_id','source_kind','source_ref','recorded_at','technical_state','latest_revision'],
 '[{"name":"state","expr":"technical_state"},
   {"name":"month","expr":"to_char(recorded_at at time zone ''America/Chicago'',''YYYY-MM'')"},
   {"name":"day","expr":"to_char(recorded_at at time zone ''America/Chicago'',''YYYY-MM-DD'')","requires":"month"},
   {"name":"kind","expr":"source_kind"}]',
 '{}');

-- A second browsable view of work.facts: the history of facts. Registered as
-- its own area so each area keeps one browse source.
insert into foundation.capability(area,domain,sort_order,purpose,counter,list_fns,detail_fns,contract) values
('work.history','work',35,'Facts over time by place and date.',null,
 '{}',array['work.history(text,text,text)','work.claim_state_at(uuid,timestamp with time zone)']::regprocedure[],
 jsonb_build_object('read','Browse with foundation.browse(''work.history'', filters); write facts through work.facts.'));
insert into foundation.browse_source(area,source,key_col,order_col,order_type,order_dir,row_cols,dims,default_filters) values
('work.history','work.fact_brief','claim_id','interpreted_at','timestamptz','desc',
 array['claim_id','fact_kind','category','action','summary','site','unit','equipment','interpreted_at'],
 '[{"name":"site","expr":"site"},
   {"name":"unit","expr":"unit","requires":"site"},
   {"name":"month","expr":"to_char(interpreted_at at time zone ''America/Chicago'',''YYYY-MM'')"},
   {"name":"category","expr":"category"},
   {"name":"kind","expr":"coalesce(fact_kind,''UNTYPED'')"}]',
 '{}');

-- Lists now covered by browse leave the R1 pointers (they still exist and
-- stay callable); the history of facts (it carries the original text) is R4
-- of work.history.
update foundation.capability set list_fns=array['foundation.confirmation_inbox(text)','work.operational_receipts(uuid,integer)']::regprocedure[],
       purpose='Incoming captures, processing state, questions for the owner.'
 where area='foundation.events';
update foundation.capability set list_fns=array['work.current_claims(text,text,text)','work.hypothesis_list(text,text,text)']::regprocedure[],
       detail_fns='{}' where area='work.facts';
update foundation.capability set list_fns=array['work.find_job(text,text)']::regprocedure[] where area='work.jobs';
update foundation.capability set list_fns=array['work.calendar_queue(integer)']::regprocedure[] where area='work.visits';

-- The adaptive R3 engine. Filters are {dim: value}; a JSON null removes a
-- default filter. Values are bound as literals; expressions come only from
-- browse_source (migrations).
create function foundation.browse(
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
begin
  select * into b from foundation.browse_source where area=p_area;
  if not found then
    raise exception 'Area % has no browse source; see foundation.index()',p_area using errcode='22023';
  end if;
  if p_limit is null or p_limit not between 1 and 50 then
    raise exception 'Limit must be 1..50' using errcode='22023';
  end if;
  if jsonb_typeof(coalesce(p_filters,'{}'::jsonb)) is distinct from 'object' then
    raise exception 'Filters must be an object {dimension: value}' using errcode='22023';
  end if;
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

  -- Many and not yet drilled twice: the first dimension that actually splits.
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
          'filters',v_f,'total',v_total,'groups',v_groups,'dims',v_dimnames,
          'drill',format('foundation.browse(%L, filters + {"%s": "<value>"})',p_area,d->>'name'));
      end if;
    end loop;
  end if;

  -- Rows: compact, ordered, keyset-paged.
  -- A column fixed by a filter is said once, in "filters", not on every row.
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
  v_shown:=least(jsonb_array_length(v_rows),p_limit);
  if jsonb_array_length(v_rows)>p_limit then
    v_last:=v_rows->(p_limit-1);
    v_next:=jsonb_build_object('o',v_last->>v_oi,'k',v_last->>v_ki)::text;
    v_rows:=v_rows - p_limit;
  end if;
  return jsonb_strip_nulls(jsonb_build_object('level','R3','area',p_area,'mode','rows',
    'filters',v_f,'total',v_total,'shown',v_shown,'cols',to_jsonb(v_rc),'rows',v_rows,
    'next_cursor',v_next,'dims',v_dimnames));
end;
$body$;

-- R1 index: "browse":true marks areas foundation.browse can explore (its
-- answer lists the dimensions).
create or replace function foundation.index() returns jsonb
language plpgsql stable security invoker set search_path=''
as $body$
declare v_areas jsonb:='[]'::jsonb; c foundation.capability%rowtype; v_n jsonb; v_dims jsonb;
begin
  for c in select * from foundation.capability order by sort_order,area
  loop
    v_n:=null; v_dims:=null;
    if c.sensitivity='NORMAL' and c.counter is not null then
      execute format('select %s()',c.counter::oid::regproc) into v_n;
    end if;
    if c.sensitivity='NORMAL' and exists(select 1 from foundation.browse_source s where s.area=c.area) then
      v_dims:='true'::jsonb;
    end if;
    v_areas:=v_areas||jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
      'area',c.area,'for',c.purpose,
      'n',case when c.sensitivity='SENSITIVE' then to_jsonb('on request'::text) else v_n end,
      'v',left(md5(c.contract::text),8),
      'browse',v_dims,
      'r3',case when c.sensitivity='NORMAL' and cardinality(c.list_fns)>0 then
             (select jsonb_agg(f::oid::regproc::text) from unnest(c.list_fns) f) end,
      'r4',case when c.sensitivity='NORMAL' and cardinality(c.detail_fns)>0 then
             (select jsonb_agg(f::oid::regproc::text) from unnest(c.detail_fns) f) end)));
  end loop;
  return jsonb_build_object(
    'system','Ariel OS Beta 4','protocol','ariel-os','protocol_version',3,'level','R1',
    'owner_language','es',
    'data_policy','SYNTHETIC ONLY until W6: raw_payload {"synthetic":true}.',
    'how','Stop once you can answer. R3 foundation.browse(area,filters): rows if few, else groups; drill with {dim:value}. R2 foundation.contract(area) only to write. R4 only for exact source. Entity: foundation.about(id).',
    'areas',v_areas);
end;
$body$;

revoke all on foundation.browse_source, foundation.event_brief, work.fact_brief
  from public,anon,authenticated,service_role;
revoke all on function foundation.browse(text,jsonb,text,integer)
  from public,anon,authenticated,service_role;
revoke all on function foundation.index() from public,anon,authenticated,service_role;
