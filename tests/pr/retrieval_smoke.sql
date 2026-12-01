-- Gate PR acceptance (FR-RETRIEVAL-01..08, B2-03): Progressive Retrieval R0-R4.
-- 030 made finance a real domain: the placeholder domain is "savings".
-- Measures what an agent receives at each level. Synthetic data only.
-- Run after sql/022 (R1 grouped by domain: the top index lists domains,
-- foundation.index(domain) gives counts and pointers).
create or replace function pg_temp.areas_index() returns jsonb language sql stable as $f$
  select jsonb_build_object('areas',coalesce(jsonb_agg(a.value order by d.ordinality,a.ordinality),'[]'::jsonb))
    from jsonb_array_elements(foundation.index()->'domains') with ordinality d,
         jsonb_array_elements(foundation.index(d.value->>'domain')->'areas') with ordinality a
$f$;
do $pr$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-00000000c009';
 v_probe jsonb; v_idx jsonb; v_idx0 integer; v_idx1 integer; v_c jsonb; v_a jsonb;
 v_site uuid; v_unit uuid; v_org uuid; v_person uuid; v_e uuid; v_i integer; v_name text;
 v_reach text[]; v_top jsonb;
 c record;
begin
 -- R0 -> R1: tiny probe, light index, the old name lands on the same index.
 v_probe:=public.ariel_os_probe();
 v_top:=foundation.index();
 v_idx:=pg_temp.areas_index();
 if length(v_probe::text)>300 or v_probe->>'index'<>'select foundation.index();'
    or foundation.bootstrap()<>v_top
    or v_top->>'level'<>'R1' or (v_top->>'protocol_version')::int<4
    or v_top ?| array['contract','state','areas'] or length(v_top::text)>3000
    or exists(select 1 from jsonb_array_elements(v_idx->'areas') x
               where not (x.value ?& array['area','for','v'])
                  or x.value ? 'contract' or jsonb_typeof(x.value->'n') not in ('object','string')) then
   raise exception 'PR FAIL: R0/R1 shape';
 end if;
 raise notice 'PR LEVELS PASS: probe % chars -> index % chars, counts and pointers only; bootstrap is the same index',
   length(v_probe::text),length(v_top::text);

 -- Pointers: every R3/R4 name resolves; registry refuses a missing function.
 for c in select x.value->>'area' area, f.value #>> '{}' fn
            from jsonb_array_elements(v_idx->'areas') x,
                 jsonb_array_elements(coalesce(x.value->'r3','[]')||coalesce(x.value->'r4','[]')) f
 loop
   if to_regproc(c.fn) is null then
     raise exception 'PR FAIL: broken pointer % in %',c.fn,c.area;
   end if;
 end loop;
 for c in select area from foundation.capability loop
   v_c:=foundation.contract(c.area);
   if v_c->>'level'<>'R2' or v_c->>'v'<>(select x.value->>'v' from jsonb_array_elements(v_idx->'areas') x
                                          where x.value->>'area'=c.area)
      or length(v_c::text)>2500 then
     raise exception 'PR FAIL: R2 contract of % (% chars)',c.area,length(v_c::text);
   end if;
   perform x::regprocedure from jsonb_array_elements_text(v_c->'r3'||v_c->'r4') x;
 end loop;
 begin
   insert into foundation.capability(area,domain,sort_order,purpose,list_fns,contract)
   values ('office.ghost','office',99,'x',array['office.no_such_fn(text)']::regprocedure[],'{}');
   raise exception 'PR FAIL: pointer to a missing function registered';
 exception when sqlstate '42883' or sqlstate '3F000' then null; end;
 begin
   perform foundation.contract('no.such_area');
   raise exception 'PR FAIL: unknown area accepted';
 exception when sqlstate '22023' then null; end;
 raise notice 'PR POINTERS PASS: every R3/R4 pointer resolves; each R2 <= 2500 chars with matching version; missing functions cannot be registered';

 -- Nothing lost: everything the old bootstrap listed is reachable from R1.
 select array_agg(f.value #>> '{}') into v_reach
   from jsonb_array_elements(v_idx->'areas') x,
        jsonb_array_elements(coalesce(x.value->'r3','[]')||coalesce(x.value->'r4','[]')) f;
 -- Lists of events, follow-ups, jobs and visits are reached through browse (PR2).
 if (select count(*) from jsonb_array_elements(v_idx->'areas') x
      where x.value->>'area' in ('foundation.events','work.facts','work.jobs','work.visits','work.history')
        and x.value->'browse'='true'::jsonb)<>5 then
   raise exception 'PR FAIL: a browsable area is not marked in the index';
 end if;
 foreach v_name in array array['foundation.confirmation_inbox','foundation.event_source',
   'identity.proposal_inbox','work.hypothesis_list','work.current_claims','work.history',
   'work.job_timeline','work.calendar_queue','work.time_mark_inbox','work.job_hours',
   'work.company_hours','work.operational_receipts'] loop
   if not v_name=any(v_reach) then
     raise exception 'PR FAIL: % not reachable from the index',v_name;
   end if;
 end loop;
 if not (foundation.contract('foundation.events')->'contract' ?& array['capture','interpret','technical_states','data_policy'])
    or not (foundation.contract('work.facts')->'contract' ?& array['items','rules'])
    or not (foundation.contract('identity')->'contract' ? 'write')
    or (select count(*) from unnest(array['work.jobs','work.visits','work.hours']) a
         where foundation.contract(a)->'contract' ? 'envelope')<>3 then
   raise exception 'PR FAIL: a write contract is missing from R2';
 end if;
 raise notice 'PR COMPLETE PASS: every list, detail and write rule of the old bootstrap is one pointer away';

 -- R3 references vs R4 source: lists carry no raw text.
 select event_id into v_e from foundation.capture_event_internal('pr-sms','fictional:pr:raw',
   'SYNTHETIC FICTION: exact tenant words that only R4 should return','{"synthetic":true}'::jsonb,null,v_agent);
 if exists(select 1 from foundation.event_list() x where to_jsonb(x)::text like '%exact tenant words%')
    or not exists(select 1 from foundation.event_list() x where x.event_id=v_e)
    or (select raw_text from foundation.event_source(v_e))<>'SYNTHETIC FICTION: exact tenant words that only R4 should return'
    or foundation.index('foundation')::text like '%exact tenant words%' then
   raise exception 'PR FAIL: raw text leaked above R4';
 end if;
 raise notice 'PR R3/R4 PASS: lists reference the event; only event_source returns the exact words';

 -- Volume: 60 more open jobs barely move the index; counts stay exact.
 v_site:=identity.register('site','Fictional Volume Yard');
 v_unit:=identity.register('unit','1',v_site);
 v_idx0:=length(foundation.index('work')::text);
 for v_i in 1..60 loop
   select event_id into v_e from foundation.capture_event_internal('pr-ticket','fictional:pr:job-'||v_i,
     'SYNTHETIC FICTION: ticket '||v_i,'{"synthetic":true}'::jsonb,null,v_agent);
   perform foundation.submit_interpretation(v_e,'fictional:pr:job-'||v_i||':1','Agent R (unverified)',
     jsonb_build_object('domain','work','summary','SYNTHETIC: volume','job',jsonb_build_object(
       'system','internal','ref','vol-'||v_i,'title','Volume job '||v_i,'site','Fictional Volume Yard','unit','1')));
 end loop;
 v_idx1:=length(foundation.index('work')::text);
 v_idx:=pg_temp.areas_index();
 if v_idx1-v_idx0>12 or v_idx1>3000
    or (select (x.value#>>'{n,open_jobs}')::int from jsonb_array_elements(v_idx->'areas') x
         where x.value->>'area'='work.jobs')<>(select count(*) from work.job_list()) then
   raise exception 'PR FAIL: index grows with data (% -> % chars)',v_idx0,v_idx1;
 end if;
 raise notice 'PR VOLUME PASS: +60 open jobs -> index % -> % chars; counts exact',v_idx0,v_idx1;

 -- Five more domains: each registers a row and its areas; the entry index
 -- stays small; SENSITIVE shows no counts.
 begin
   insert into foundation.domain(domain,sort_order,purpose) values
   ('travel',70,'Trips, bookings and itineraries.'),
   ('savings',80,'Savings goals and accounts; placeholder.'),
   ('communication',90,'Messages to tenants and managers; commitments made.'),
   ('personal',100,'Personal agenda and reminders outside work.');
   insert into foundation.domain(domain,sort_order,sensitivity,purpose) values
   ('medicalfx',110,'SENSITIVE','On request.');
   insert into foundation.capability(area,domain,sort_order,purpose,counter,list_fns,detail_fns,contract) values
   ('travel.trips','travel',70,'Invoices and quotes for the client companies; what is sent or overdue.','work.count_jobs()',array['work.job_list(text,text,text)','work.find_job(text,text)']::regprocedure[],array['work.job_timeline(uuid)']::regprocedure[],'{"x":1}'),
   ('savings.accounts','savings',80,'Savings goals and accounts; placeholder for the volume test.','work.count_hours()',array['work.time_mark_inbox(integer)','work.job_hours(uuid)']::regprocedure[],'{}','{"x":1}'),
   ('communication.messages','communication',90,'Drafts and messages sent to tenants and managers; commitments made.','work.count_visits()',array['work.visit_list(text,timestamp with time zone,timestamp with time zone)','work.calendar_queue(integer)']::regprocedure[],'{}','{"x":1}'),
   ('personal.agenda','personal',100,'Personal agenda and reminders outside work.','work.count_jobs()',array['work.job_list(text,text,text)']::regprocedure[],'{}','{"x":1}');
   insert into foundation.capability(area,domain,sort_order,sensitivity,purpose,counter,list_fns,about_fn,contract) values
   ('medicalfx.records','medicalfx',110,'SENSITIVE','Health notes.','work.count_jobs()',array['work.job_list(text,text,text)']::regprocedure[],'work.about(uuid)','{"x":1}');
   v_top:=foundation.index();
   v_idx:=pg_temp.areas_index();
   v_a:=(select x.value from jsonb_array_elements(v_idx->'areas') x where x.value->>'area'='medicalfx.records');
   if length(v_top::text)>3000 or jsonb_array_length(v_idx->'areas')<>(select count(*) from foundation.capability)
      or jsonb_array_length(v_top->'domains')<>(select count(*) from foundation.domain)
      or (select x.value->'areas' from jsonb_array_elements(v_top->'domains') x where x.value->>'domain'='medicalfx')<>'"on request"'
      or foundation.index('medicalfx')->'not_consulted'<>'["medicalfx.records"]'
      or exists(select 1 from foundation.domain d where length(foundation.index(d.domain)::text)>3000)
      or v_a->>'n'<>'on request' or v_a ? 'r3' or v_a ? 'r4'
      or foundation.about(v_unit)#>>'{about,medicalfx.records}'<>'on request' then
     raise exception 'PR FAIL: five more domains (% chars) or sensitive area exposed',length(v_idx::text);
   end if;
   raise notice 'PR DOMAINS PASS: five more domains (one SENSITIVE) -> entry index % chars; the sensitive one shows no counts or pointers',length(v_top::text);
   raise exception 'PR_ROLLBACK_DOMAINS';
 exception when others then
   if sqlerrm<>'PR_ROLLBACK_DOMAINS' then raise; end if;
 end;
 if exists(select 1 from foundation.capability where domain in ('travel','savings','communication','personal','medicalfx')) then
   raise exception 'PR FAIL: placeholder domains left behind';
 end if;
 if exists(select 1 from foundation.domain where domain in ('travel','savings','communication','personal','medicalfx')) then
   raise exception 'PR FAIL: placeholder domains left behind';
 end if;

 -- Entity-scoped R1: what each domain holds about one unit, company or person.
 select event_id into v_e from foundation.capture_event_internal('pr-setup','fictional:pr:org',
   'SYNTHETIC FICTION: Volume PM manages Volume Yard; tenant Zeta in 1','{"synthetic":true}'::jsonb,null,v_agent);
 select entity_id into v_org from identity.register_party('organization','Fictional Volume PM',
   '[{"kind":"email","value":"ops@volume-pm.test"}]','source_document',v_e);
 perform identity.assert_relation(v_org,'manages',v_site,'source_document',v_e);
 select entity_id into v_person from identity.register_party('person','Tenant Zeta',
   '[{"kind":"phone","value":"+1 512 555 0199"}]','source_document',v_e);
 perform identity.assert_relation(v_person,'tenant_of',v_unit,'source_document',v_e);
 v_a:=foundation.about(v_unit);
 if v_a->>'level'<>'R1' or length(v_a::text)>800
    or v_a#>>'{about,identity,kind}'<>'unit' or v_a#>>'{about,identity,parent}'<>'Fictional Volume Yard'
    or (v_a#>>'{about,identity,relations}')::int<>(select count(*) from identity.graph_edge g where v_unit in (g.src_id,g.dst_id))
    or not exists(select 1 from identity.graph_edge g where g.src_id=v_person and g.dst_id=v_unit and g.predicate='tenant_of')
    or (v_a#>>'{about,work.jobs,open_jobs}')::int<>60
    or (v_a->'about')::text like '%555%' then
   raise exception 'PR FAIL: about(unit) %',v_a;
 end if;
 if (foundation.about(v_person)#>>'{about,identity,identifiers}')::int<>1
    or foundation.about(v_person)->'about' ? 'work.jobs'
    or (foundation.about(v_person)->'about')::text like '%555%' then
   raise exception 'PR FAIL: about(person)';
 end if;
 raise notice 'PR ABOUT PASS: about(unit) % chars: identity + work counts, no identifier values; a person has no Work entry',length(v_a::text);
 raise notice 'PR PASS: Progressive Retrieval R0-R4 measured: bounded index, R2 per area, references above R4';
end;
$pr$;
