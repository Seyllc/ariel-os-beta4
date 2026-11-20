-- Beta 4 synthetic-only domain boundary tests.
do $privacy_negative$
declare v_domain text;v_event uuid;v_status text;v_receipt text;
begin
 foreach v_domain in array array['office','finance','personal','health','therapy']
 loop
  select r.event_id,r.disposition,r.capture_receipt
    into v_event,v_status,v_receipt
  from intake.pilot_route_domain(
   'sim-other-domain-'||v_domain,
   jsonb_build_array(jsonb_build_object(
     'domain',v_domain,'content_class','synthetic_work_only',
     'text','SYNTHETIC: '||upper(v_domain)||': fictional private vignette'
   ))
  ) r;
  if v_event is not null or v_status<>'EXTERNAL_DOMAIN_REQUIRED'
      or v_receipt<>'NOT_CAPTURED'
      or exists(select 1 from foundation.event e
          where e.source_ref='sim-other-domain-'||v_domain)
  then
    raise exception 'PRIVACY FAIL: non-Work % reached Foundation',v_domain;
  end if;
 end loop;
 if (select count(*) from intake.pilot_domain_policy()
      where domain in ('office','finance','personal','health','therapy')
        and work_intake_permitted=false)<>5 then
   raise exception 'PRIVACY FAIL: denied domain policy is incomplete';
 end if;
 raise notice 'PRIVACY NEGATIVE PASS: Office/Finance/Personal/Health/Therapy never enter Foundation through Work intake';
end;
$privacy_negative$;

do $privacy_mixed$
declare v_event uuid;v_disposition text;
begin
 select r.event_id,r.disposition into v_event,v_disposition
 from intake.pilot_route_domain(
  'sim-mixed-work-therapy-001',
  '[{"domain":"work","content_class":"synthetic_work_only","text":"SYNTHETIC: WORK: replace fictional sink"},{"domain":"therapy","content_class":"synthetic_work_only","text":"SYNTHETIC: THERAPY: fictional confidential note"}]'::jsonb
 ) r;
 if v_event is not null or v_disposition<>'SPLIT_OR_CLASSIFICATION_REQUIRED'
   or exists(select 1 from foundation.event
      where source_ref='sim-mixed-work-therapy-001')
 then raise exception 'PRIVACY FAIL: mixed sensitive message entered Work';end if;

 select r.event_id,r.disposition into v_event,v_disposition
 from intake.pilot_route_domain(
   'sim-mislabeled-work-001',
   '[{"domain":"work","content_class":"requires_sensitive_review","text":"SYNTHETIC: WORK: sensitive fictional data"}]'::jsonb
 ) r;
 if v_event is not null or v_disposition<>'REVIEW_REQUIRED'
  or exists(select 1 from foundation.event where source_ref='sim-mislabeled-work-001')
 then raise exception 'PRIVACY FAIL: unsafe declared work segment accepted';end if;
 raise notice 'PRIVACY MIXED PASS: mixed domains and non-approved Work classification fail closed with no raw record';
end;
$privacy_mixed$;

do $privacy_positive$
declare v_event uuid;v_again uuid;v_status text;v_capture text;
begin
 select r.event_id,r.disposition,r.capture_receipt
 into v_event,v_status,v_capture
 from intake.pilot_route_domain(
  'sim-domain-work-only-001',
  '[{"domain":"work","content_class":"synthetic_work_only","text":"SYNTHETIC: WORK: serviced fictional ventilation fan, no real data."}]'::jsonb
 ) r;
 if v_event is null or v_status<>'WORK_CAPTURED' or v_capture<>'RECEIVED'
    or not exists(select 1 from intake.pilot_work_domain_route
           where event_id=v_event and domain='work')
    or (select count(*) from work.pilot_claim where source_event_id=v_event)<>0
 then raise exception 'PRIVACY FAIL: synthetic Work route did not store single controlled source';end if;
 select r.event_id,r.capture_receipt into v_again,v_capture
 from intake.pilot_route_domain(
  'sim-domain-work-only-001',
  '[{"domain":"work","content_class":"synthetic_work_only","text":"SYNTHETIC: WORK: serviced fictional ventilation fan, no real data."}]'::jsonb
 ) r;
 if v_again<>v_event or v_capture<>'DUPLICATE'
    or (select count(*) from intake.pilot_work_domain_route where event_id=v_event)<>1
 then raise exception 'PRIVACY FAIL: replay not idempotent';end if;
 if has_function_privilege('anon',
    'intake.pilot_route_domain(text,jsonb,text,jsonb)','EXECUTE')
    or has_function_privilege('authenticated',
    'intake.pilot_domain_policy()','EXECUTE') then
   raise exception 'PRIVACY FAIL: Work-only gate exposed to public';
 end if;
 raise notice 'PRIVACY WORK PASS: only explicit synthetic Work segment captured, no Work processing without interpretation, replay DUPLICATE';
end;
$privacy_positive$;
