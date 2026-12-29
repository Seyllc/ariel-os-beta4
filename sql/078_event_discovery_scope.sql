-- #150: observation credentials only receive projected event metadata.
begin;
alter table foundation.connector_key
 add column observer_lane text,
 add column observer_domains text[],
 add column observer_revision uuid,
 add constraint connector_observation_scope check (
   (observer_lane is null and observer_domains is null and observer_revision is null)
   or (observer_lane is not null and (observer_lane='synthetic' or observer_lane ~ '^pilot:W[0-9]+[a-z]?$')
       and observer_domains is not null and cardinality(observer_domains) between 1 and 9
       and array_position(observer_domains,null) is null and observer_revision is not null));

-- Provisioned under the same private administrative boundary as connector_issue_key.
-- A limited key can only be retired or narrowed/reconfigured, never silently upgraded.
create function foundation.guard_observer_scope() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='UPDATE' and old.observer_lane is not null and new.observer_lane is null then
   raise exception 'Revoke the observer credential' using errcode='22023';
 end if;
 if new.observer_lane is not null then
   if exists(select from unnest(new.observer_domains) x where not exists(select from foundation.domain d where d.domain=x)) then
     raise invalid_parameter_value;
   end if;
   new.observer_revision:=gen_random_uuid();
 end if;
 return new;
end $$;
create trigger observer_scope before insert or update of observer_lane,observer_domains,observer_revision
 on foundation.connector_key for each row execute function foundation.guard_observer_scope();

-- Compile the canonical 036/060 reference columns once when installing the migration.
-- The view holds no rows. Predicate pushdown can use the producer's existing indexes.
do $$
declare branches text;
begin
 select string_agg(format('select %I as event_id,%L::text as domain from %I.%I where %I is not null',
  a.attname,n.nspname,n.nspname,c.relname,a.attname),' union all ' order by n.nspname,c.relname,a.attnum)
 into branches from pg_class c join pg_namespace n on n.oid=c.relnamespace join pg_attribute a on a.attrelid=c.oid
 where c.relkind='r' and not a.attisdropped and a.atttypid='uuid'::regtype
 and n.nspname in ('foundation','identity','work','office','finance','therapy','health','personal')
 and a.attname in ('source_event_id','opened_by_event_id','evidence_event_id');
 execute 'create view foundation.event_reference_domain as '||branches;
end $$;

create function foundation.event_classification(p_id uuid,p_labels jsonb)
returns table(declared text[],interpreted text[],used text[],classification text)
language sql stable set search_path='' as $$
 with labels as (
 select j.value,d.domain from jsonb_array_elements(case when jsonb_typeof(p_labels)='array' then p_labels else '[]' end) j
 left join foundation.domain d on to_jsonb(d.domain)=j.value
 ), evidence as (
 select array(select distinct domain from labels where domain is not null order by 1) decl,
 array(select distinct d.domain from foundation.interpretation i join foundation.domain d on d.domain=i.interpretation->>'domain'
       where i.event_id=p_id order by 1) interp,
 array(select distinct u.domain from foundation.event_reference_domain u where u.event_id=p_id order by 1) uses
 )
 select decl,interp,uses,case
 when (p_labels is not null and (jsonb_typeof(p_labels)<>'array' or cardinality(decl)=0 or exists(select from labels where domain is null)))
      or (cardinality(decl)>0 and not (interp||uses <@ decl)) then 'CONFLICT'
 when cardinality(decl||interp||uses)=0 then 'UNKNOWN'
 else 'INCOMPLETE' end
 from evidence
$$;
-- Legacy columns/ordering are retained. Classification is computed only when selected.
create or replace view foundation.event_brief as
 select e.id event_id,e.source_kind,e.source_ref,e.recorded_at,p.technical_state,
 (select max(i.revision) from foundation.interpretation i where i.event_id=e.id) latest_revision,
 'captured'::text certainty,
 (select to_jsonb(c) from foundation.event_classification(e.id,e.raw_payload->'domains') c) domain_evidence
 from foundation.event e join foundation.event_processing p on p.event_id=e.id;

-- Specialized projection in the existing R3 registry. Generic browse retains its
-- original columns, grouping dimensions and response shape for ordinary agents.
alter table foundation.browse_source add column observation_contract jsonb;
update foundation.browse_source set observation_contract='{"area":"foundation.events","purpose":"metadata review",
 "filters":["domain","class","screen","state","month","day"],"order":"recorded_at/id descending; pass next_cursor",
 "classification":["UNKNOWN","INCOMPLETE","CONFLICT"],"screen":["REVIEWABLE","EXCLUDED","UNCLASSIFIED"],
 "source":"R4 unavailable; reviewable concerns metadata only"}'
 where area='foundation.events' and source='foundation.event_brief'::regclass;

create function foundation.observer_events(k foundation.connector_key,args jsonb) returns jsonb
language plpgsql stable set search_path='' as $$
declare
 f jsonb:=coalesce(args->'filters','{}'); lim int:=coalesce((args->>'limit')::int,15);
 cur text:=args->>'cursor'; boundary uuid; at_time timestamptz; signature text;
 rec record; entry jsonb; row_j jsonb; rows_j jsonb:='[]'; next_id uuid; continuation text; result jsonb;
 allowed text[]:=k.observer_domains; v_lane text:=k.observer_lane; open_domains text[];
begin
 if not exists(select from foundation.browse_source b where b.area='foundation.events' and b.observation_contract is not null) then raise insufficient_privilege; end if;
 if args-array['area','filters','limit','cursor']<>'{}' or args->>'area' is distinct from 'foundation.events'
 or jsonb_typeof(f) is distinct from 'object' or f-array['domain','class','screen','state','month','day']<>'{}'
 or exists(select from jsonb_each(f) x where jsonb_typeof(x.value)<>'string' or length(x.value#>>'{}')>40)
 or (f?'day' and not f?'month') or lim not between 1 and 50 then raise invalid_parameter_value; end if;
 if v_lane like 'pilot:%' then
   select p.domains into open_domains from foundation.pilot p where p.pilot=substr(v_lane,7) and p.closed_at is null;
   if not found then raise insufficient_privilege; end if;
   allowed:=array(select x from (select unnest(allowed) x intersect select unnest(open_domains) x) q order by x);
 end if;
 allowed:=array(select distinct x from unnest(allowed) x order by x);
 if f?'domain' and not (f->>'domain'=any(allowed)) then raise invalid_parameter_value; end if;
 if cur is not null then
   if length(cur)<>61 then raise invalid_parameter_value; end if;
   boundary:=split_part(cur,'.',2)::uuid;
   signature:=left(encode(sha256(convert_to(jsonb_build_array(k.id,k.observer_revision,f,allowed,boundary)::text,'UTF8')),'hex'),24);
   if split_part(cur,'.',1)<>signature then raise invalid_parameter_value; end if;
   select e.recorded_at into strict at_time from foundation.event e where e.id=boundary;
 end if;
 for rec in
   select b.event_id,b.recorded_at,b.technical_state,b.source_kind,b.latest_revision,b.source_kind='owner_confirmation' as confirmation,b.domain_evidence as evidence
   from foundation.event_brief b join foundation.event e on e.id=b.event_id
   where ((v_lane='synthetic' and e.raw_payload @> '{"synthetic":true}' and not e.raw_payload?'pilot')
       or (v_lane like 'pilot:%' and not e.raw_payload?'synthetic' and e.raw_payload->>'pilot'=substr(v_lane,7)))
   and (boundary is null or (b.recorded_at,b.event_id)<(at_time,boundary))
   and (not f?'state' or b.technical_state=f->>'state')
   and (not f?'month' or to_char(b.recorded_at at time zone 'America/Chicago','YYYY-MM')=f->>'month')
   and (not f?'day' or to_char(b.recorded_at at time zone 'America/Chicago','YYYY-MM-DD')=f->>'day')
   order by b.recorded_at desc,b.event_id desc
 loop
   declare c jsonb:=rec.evidence; domains jsonb:=c->'declared'||(c->'interpreted')||(c->'used'); screen text;
   begin
     screen:=case when exists(select from jsonb_array_elements_text(domains) d where not d=any(allowed)) then 'EXCLUDED'
       when c->>'classification'='CONFLICT' or jsonb_array_length(c->'used')=0 then 'UNCLASSIFIED'
       else 'REVIEWABLE' end;
     entry:=jsonb_build_object('id',rec.event_id,'at',rec.recorded_at,'state',rec.technical_state,'screen',screen);
     if screen<>'EXCLUDED' then
       entry:=entry||c||jsonb_build_object('source_kind',
         case when rec.source_kind in ('chat','screenshot','dictation','owner_confirmation','owner_feedback','message','manual') then rec.source_kind else null end,
         'latest_revision',rec.latest_revision);
       if not rec.confirmation and screen='REVIEWABLE' and 'work'=any(allowed) and exists(select from work.time_mark_status m where m.source_event_id=rec.event_id and m.standing='PENDING')
       then entry:=entry||'{"hint":"work.hours"}'; end if;
       if not rec.confirmation and screen='REVIEWABLE' and 'profile'=any(allowed) and exists(select from profile.fixture_source s where s.event_id=rec.event_id and s.lane=v_lane and s.domain=any(allowed) and s.sensitivity='NORMAL' and s.owner_id=profile.current_owner() and profile.lane_open(s.lane)
         and profile.policy_allowed(s.owner_id,s.lane,s.domain,s.source_class,s.sensitivity,'DISCOVERY','ACCESS')
         and profile.policy_allowed(s.owner_id,s.lane,s.domain,s.source_class,s.sensitivity,'DISCOVERY','LEARN'))
       then entry:=entry||'{"profile_hint":true}'; end if;
     end if;
     if (f?'domain' and (screen='EXCLUDED' or not domains ? (f->>'domain')))
       or (f?'class' and entry->>'classification' is distinct from f->>'class')
       or (f?'screen' and screen<>f->>'screen') then continue; end if;
     -- Same R3 representation as ordinary browse, with nulls for withheld fields.
     row_j:=jsonb_build_array(entry->'id',entry->'at',entry->'state',entry->'screen',
       entry->'source_kind',entry->'latest_revision',entry->'classification',entry->'declared',
       entry->'interpreted',entry->'used',entry->'hint',entry->'profile_hint');
     if jsonb_array_length(rows_j)>=lim or length((rows_j||jsonb_build_array(row_j))::text)>2400 then
       signature:=left(encode(sha256(convert_to(jsonb_build_array(k.id,k.observer_revision,f,allowed,next_id)::text,'UTF8')),'hex'),24);
       continuation:=signature||'.'||next_id; exit;
     end if;
     rows_j:=rows_j||jsonb_build_array(row_j); next_id:=rec.event_id;
   end;
 end loop;
 result:=jsonb_strip_nulls(jsonb_build_object('level','R3','area','foundation.events','mode','rows','cols',jsonb_build_array('event_id','recorded_at','technical_state','screen',
 'source_kind','latest_revision','classification','declared','interpreted','used','hint','profile_hint'),'rows',rows_j,
 'same',jsonb_build_object('original','UNAVAILABLE'),'scope',jsonb_build_object('consulted','foundation.events','purpose','metadata review'),
 'next_cursor',continuation));
 return jsonb_build_object('status','ok','result',result);
end $$;

-- Keep the 077 capture hook and legacy audit path intact. The update serializes
-- credential reconfiguration/revocation with dispatch and refreshes the verified row.
do $$
declare src text:=pg_get_functiondef('public.ariel_os_connector(text,text,jsonb)'::regprocedure);
 anchor text:='update foundation.connector_key set last_used_at=clock_timestamp() where id=v_key.id;';
 branch text:=$dispatch$
 update foundation.connector_key set last_used_at=clock_timestamp() where id=v_key.id and revoked_at is null returning * into v_key;
 if not found then return jsonb_build_object('status','denied'); end if;
 if v_key.observer_lane is not null then
   begin
     if p_action='browse' then
       lock table foundation.pilot in share mode;
       v_out:=foundation.observer_events(v_key,v_args);
     elsif p_action='ping' then v_out:='{"status":"ok"}';
     elsif p_action='bootstrap' and v_args='{}' then
       v_out:=jsonb_build_object('status','ok',
         'connector',jsonb_build_object('agent_id',v_key.agent_id,'label',v_key.label),
         'bootstrap',jsonb_build_object('level','R1','system','Ariel OS Beta 4',
           'how','Observation metadata only. Read contract(foundation.events); browse foundation.events. Original sources and writes unavailable.',
           'domains',jsonb_build_array(jsonb_build_object('domain','foundation','open_when','Scoped event metadata review.'))));

     elsif p_action='index' and v_args in ('{}','{"domain":"foundation"}') then
       select jsonb_build_object('status','ok','result',jsonb_build_object('level','R1',
         'domain','foundation','areas',jsonb_build_array(jsonb_build_object('area',b.area,
           'for','Scoped event metadata review','browse',true,'v',left(md5(b.observation_contract::text),8)))))
         into strict v_out from foundation.browse_source b where b.area='foundation.events';
     elsif p_action='contract' and v_args='{"area":"foundation.events"}' then
       select jsonb_build_object('status','ok','result',jsonb_build_object('level','R2',
         'area',b.area,'v',left(md5(b.observation_contract::text),8),'contract',b.observation_contract))
         into strict v_out from foundation.browse_source b where b.area='foundation.events';
     else raise insufficient_privilege; end if;
   exception when others then v_out:='{"status":"error","sqlstate":"42501","message":"Observation unavailable"}'; end;
   insert into foundation.connector_call(key_id,action,ok,sqlstate)
    values(v_key.id,coalesce(p_action,'?'),v_out->>'status'='ok',v_out->>'sqlstate');
   return v_out;
 end if;
$dispatch$;
begin
 if cardinality(string_to_array(src,anchor))<>2 or position('learning_review' in src)=0 then raise exception 'Unexpected F4 connector'; end if;
 execute replace(src,anchor,branch);
end $$;
revoke all on foundation.event_reference_domain from public,anon,authenticated,service_role;
revoke all on function foundation.guard_observer_scope(),foundation.event_classification(uuid,jsonb),
 foundation.observer_events(foundation.connector_key,jsonb) from public,anon,authenticated,service_role;
commit;
