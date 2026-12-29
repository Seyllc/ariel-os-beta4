-- Disposable sources; all data and administrative scope assignments roll back.
begin;
do $test$
declare
 observer text; ordinary text; actor uuid; observer_id uuid; verified uuid; ev uuid; source_id uuid; ev_conflict uuid;
 scope jsonb:='{"area":"foundation.events","limit":50}'; req jsonb; page jsonb; item jsonb; token text;
 seen uuid[]:='{}'; expected uuid[]:='{}'; max_rows int:=0; max_page int:=0; v jsonb; action text;
begin
 select access_key,agent_id into ordinary,actor from foundation.connector_issue_key('fixture-discovery-ordinary');
 select access_key,key_id,agent_id into observer,observer_id,verified from foundation.connector_issue_key('fixture-discovery-observer');
 update foundation.connector_key set observer_lane='synthetic',observer_domains=array['work','identity'] where id=observer_id;
 page:=public.ariel_os_connector(observer,'bootstrap','{}');
 assert page->>'status'='ok' and page#>>'{connector,agent_id}'=verified::text
   and page#>>'{connector,label}'='fixture-discovery-observer' and length(page::text)<=3000;
 assert not (page#>'{bootstrap}') ? 'owner_rules';
 assert public.ariel_os_connector(observer,'bootstrap','{"agent_id":"forged"}')->>'sqlstate'='42501';
 page:=public.ariel_os_connector(observer,'contract','{"area":"foundation.events"}');
 assert page#>>'{result,level}'='R2';
 assert length((page->'result')::text)<=2500;
 assert public.ariel_os_connector(observer,'index','{"domain":"foundation"}')#>>'{result,areas,0,v}'=page#>>'{result,v}';
 assert public.ariel_os_connector(observer,'contract','{"area":"profile.learning"}')->>'sqlstate'='42501';
 for i in 1..54 loop
   v:=case i when 1 then '{}' when 2 then '{"domains":["work","therapy"]}' when 3 then '{"domains":["work",7]}'
    when 4 then '{"domains":["work"]}' when 5 then '{"domains":["work","identity"]}'
    else '{"domains":["work","identity"]}' end;
   select event_id into ev from foundation.capture_event_internal(repeat('s',80),repeat('f',470)||i,'PRIVATE_FIXTURE_159',
      v||'{"synthetic":true}',null,actor);
   if i=1 then source_id:=ev; end if;
   if i in (4,5) then
     perform identity.register_party('person','Fictional observer '||i,
      jsonb_build_array(jsonb_build_object('kind','email','value','fixture-'||i||'@example.invalid')),'owner_stated',ev);
     if i=4 then ev_conflict:=ev; end if;
   end if;
   expected:=array_append(expected,ev);
 end loop;
 -- Include existing synthetic rows if this suite follows other fixtures.
 select array_agg(id order by recorded_at desc,id desc) into expected from foundation.event
 where raw_payload @> '{"synthetic":true}' and not raw_payload?'pilot';
 req:=scope;
 loop
   page:=public.ariel_os_connector(observer,'browse',req);
   assert page->>'status'='ok',page::text;
   max_rows:=greatest(max_rows,length((page#>'{result,rows}')::text));
   max_page:=greatest(max_page,length(page::text));
   assert max_rows<=2400 and max_page<=3000;
   assert not page::text like '%PRIVATE_FIXTURE_159%' and not page::text like '%therapy%';
   assert page#>'{result,cols}'='["event_id","recorded_at","technical_state","screen","source_kind","latest_revision","classification","declared","interpreted","used","hint","profile_hint"]';
   for item in select value from jsonb_array_elements(page#>'{result,rows}') loop
     seen:=array_append(seen,(item->>0)::uuid);
     if item->>3='EXCLUDED' then
       assert not exists(select 1 from jsonb_array_elements(item) with ordinality x(v,n) where n>4 and x.v<>'null'::jsonb);
     end if;
     if item->>0=source_id::text then assert item->>6='UNKNOWN'; end if;
     if item->>0=ev_conflict::text then assert item->>6='CONFLICT'; end if;
   end loop;
   token:=page#>>'{result,next_cursor}';exit when token is null;
   assert public.ariel_os_connector(observer,'browse',scope||jsonb_build_object('cursor',token,'filters','{"domain":"work"}'::jsonb))->>'status'='error';
   assert public.ariel_os_connector(observer,'browse',scope||jsonb_build_object('cursor',split_part(token,'.',1)||'.'||gen_random_uuid()))->>'sqlstate'='42501';
   req:=scope||jsonb_build_object('cursor',token);
 end loop;
 assert seen=expected and cardinality(seen)>=54;
 page:=public.ariel_os_connector(observer,'browse',scope||'{"filters":{"domain":"identity","screen":"REVIEWABLE"}}');
 assert jsonb_array_length(page#>'{result,rows}')>=1 and page#>'{result,rows,0,9}' ? 'identity';
 assert public.ariel_os_connector(observer,'browse',scope||'{"filters":{"domain":"therapy"}}')->>'status'='error';
 assert public.ariel_os_connector(observer,'browse',scope||'{"filters":{"screen":"EXCLUDED","domain":"work"}}')#>'{result,rows}'='[]';
 req:=jsonb_build_object('fn','foundation.event_source','args',jsonb_build_object('event_id',source_id));
 assert public.ariel_os_connector(ordinary,'call',req)::text like '%PRIVATE_FIXTURE_159%';
 foreach action in array array['call','read','about','rules','unexpected'] loop
   assert public.ariel_os_connector(observer,action,req)->>'sqlstate'='42501';
 end loop;
 assert public.ariel_os_connector(observer,'read','{"rel":"foundation.event_brief"}')->>'sqlstate'='42501';
 assert public.ariel_os_connector(observer,'call','{"fn":"foundation.event_attention","args":{}}')->>'sqlstate'='42501';
 assert public.ariel_os_connector(observer,'browse',scope||'{"agent_id":"forged"}')->>'sqlstate'='42501';
 token:=public.ariel_os_connector(observer,'browse',scope||'{"limit":1}')#>>'{result,next_cursor}';
 update foundation.connector_key set observer_domains=array['identity'] where id=observer_id;
 assert public.ariel_os_connector(observer,'browse',scope||jsonb_build_object('cursor',token))->>'sqlstate'='42501';
 update foundation.connector_key set observer_lane='pilot:W6' where id=observer_id;
 assert not public.ariel_os_connector(observer,'browse',scope)::text like '%'||source_id||'%';
 update foundation.pilot set closed_at=clock_timestamp(),close_reason='synthetic gate' where pilot='W6' and closed_at is null;
 assert public.ariel_os_connector(observer,'browse',scope)->>'sqlstate'='42501';
 perform foundation.connector_revoke_key(observer_id,'synthetic revocation');
 assert public.ariel_os_connector(observer,'browse',scope)->>'status'='denied';
 raise notice 'F4 observer PASS: % ordered rows; largest rows % chars, response % chars',cardinality(seen),max_rows,max_page;
end $test$;
rollback;
