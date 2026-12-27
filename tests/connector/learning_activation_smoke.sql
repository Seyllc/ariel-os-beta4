begin;
do $test$
declare k text; r jsonb; ev uuid; a jsonb; hint jsonb;
begin
 select access_key into k from foundation.connector_issue_key('a3-synthetic');
 r:=public.ariel_os_connector(k,'contract','{"area":"foundation.learning_activation"}');
 if r#>>'{result,active}' is distinct from 'true' or length((r->'result')::text)>2500 or r#>>'{result,contract,edl1}' is null
    or coalesce(r->'signatures','{}') <> '{}'::jsonb then raise exception 'A2 contract %',r; end if;
 a:='{"fn":"foundation.capture_event_internal","args":{"source_kind":"fixture","source_ref":"fictional:a3:1","raw_text":"SYNTHETIC: group confirmation questions","raw_payload":{"synthetic":true,"domains":["work"]},"occurred_at":null}}';
 r:=public.ariel_os_connector(k,'call',a);
 ev:=(r#>>'{result,0,event_id}')::uuid;
 hint:=r->'learning_review';
 if ev is null or hint is distinct from jsonb_build_object('event_id',ev,'area','foundation.learning_activation','stage','AFTER_PROCESSING')
    or coalesce(r->>'next','') not like '%submit_interpretation%learning_activation%' then raise exception 'A3 capture %',r; end if;
 r:=public.ariel_os_connector(k,'call',a);
 if r->'learning_review' is distinct from hint then raise exception 'pending replay %',r; end if;
 r:=public.ariel_os_connector(k,'call',jsonb_set(a,'{args,raw_text}','"SYNTHETIC conflict"'));
 if r->>'status' is distinct from 'error' or r ? 'learning_review' then raise exception 'conflict %',r; end if;
 r:=public.ariel_os_connector(k,'call',jsonb_build_object('fn','foundation.close_as_context',
    'args',jsonb_build_object('event',ev,'note','SYNTHETIC: context','agent','a3')));
 if r->>'status' is distinct from 'ok' or r ? 'learning_review' then raise exception 'close %',r; end if;
 r:=public.ariel_os_connector(k,'call',a);
 if r->>'status' is distinct from 'ok' or r ? 'learning_review' or r ? 'next' then raise exception 'settled replay %',r; end if;
 a:=jsonb_set(a,'{args,source_kind}','"owner_confirmation"');
 r:=public.ariel_os_connector(k,'call',a);
 if r->>'status' is distinct from 'ok' or r ? 'learning_review' then raise exception 'confirmation %',r; end if;
 -- Fictional W6 input, rolled back. No admission or contribution.
 a:=jsonb_set(jsonb_set(a,'{args,source_kind}','"message"'),'{args,raw_payload}','{"pilot":"W6"}');
 r:=public.ariel_os_connector(k,'call',a);
 if r#>>'{learning_review,area}' is distinct from 'foundation.learning_activation' then raise exception 'W6 %',r; end if;
 update foundation.capability set activation_until=statement_timestamp()-interval '1 second' where area='foundation.learning';
 a:=jsonb_set(a,'{args,source_kind}','"expired_fixture"');
 r:=public.ariel_os_connector(k,'call',a);
 if r->>'status' is distinct from 'ok' or r ? 'learning_review' or not r ? 'next' then raise exception 'expiry %',r; end if;
 r:=public.ariel_os_connector(k,'contract','{"area":"foundation.learning_activation"}');
 if r#>>'{result,active}' is distinct from 'false' then raise exception 'expired contract %',r; end if;
 raise notice 'A2 A3 PASS';
end;
$test$;
rollback;
