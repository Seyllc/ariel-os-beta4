-- 076 must not widen the invocable set or drop previous signatures.
do $wf0_prepost$
declare a record; k text; sig jsonb;
begin
 if exists (select fn from foundation.connector_callable() except select fn from wf0_pre_callable)
    or exists (select fn from wf0_pre_callable except select fn from foundation.connector_callable()) then
   raise exception 'WF0 FAIL: 076 changed callable set';
 end if;
 for a in select * from wf0_pre_signatures loop
   sig:=foundation.connector_signatures(a.area);
   for k in select jsonb_object_keys(a.signatures) loop
     if not (sig ? k) then raise exception 'WF0 FAIL: prior signature lost % / %',a.area,k; end if;
   end loop;
   for k in select distinct n.nspname||'.'||p.proname
     from foundation.capability c
     cross join lateral unnest(c.list_fns||c.detail_fns) r(fn)
     join pg_proc p on p.oid=r.fn::oid
     join pg_namespace n on n.oid=p.pronamespace
     join foundation.connector_callable() cf on cf.fn=n.nspname||'.'||p.proname
     where c.area=a.area loop
     if not (sig ? k) then raise exception 'WF0 FAIL: missing pointer signature % / %',a.area,k; end if;
   end loop;
 end loop;
 raise notice 'WF0 PREPOST PASS: no callable change, prior signatures kept, registered pointer signatures present';
end
$wf0_prepost$;
drop table wf0_pre_callable, wf0_pre_signatures;
