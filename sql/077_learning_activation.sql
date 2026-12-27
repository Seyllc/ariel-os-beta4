-- #150 A2 + A3. No new callable, agent or grant.
begin;
alter table foundation.capability add column activation_until timestamptz;
update foundation.capability set activation_until=statement_timestamp()+interval '168 hours'
 where area='foundation.learning';

-- Receipt-only R2 sub-contract. A new indexed area would expand every R1
-- about() scope, including unrelated entities. Preserve the 800-char ceiling.
create or replace function foundation.contract(p_area text) returns jsonb
language plpgsql stable security invoker set search_path=''
as $body$
declare c foundation.capability%rowtype;
begin
  if p_area='foundation.learning_activation' then
    select * into strict c from foundation.capability where area='foundation.learning';
    c.contract := $policy$
 {
 "scope":"Require active=true and a current learning_review receipt. Synthetic stays synthetic. Real: open W6 only. Skip confirmations. Never infer consent.",
 "order":"Finish the domain action first. On failure or no reusable signal stop. Check current permissions, pilot, source, contradictions and prior submissions before writing. Use native connector identity.",
 "profile":"For reusable observations or corrections read profile.learning. Check admission, attribution and sensitivity. Keep restricted evidence in its domain. Never expose it to third parties. Retrieval and material use require separate evidence.",
 "edl1":"Only Work time-confirmation grouping signals: read work.hours then foundation.learning. Discovery through proposal only. No decisions, application, graduation or time changes.",
 "retry":"Use event_id and route for stable submission references. Skip duplicates. A review hint is neither acceptance nor use. Report blocked writes and actual receipts separately."
 }$policy$::jsonb;
    return jsonb_build_object('area',p_area,'level','R2','v',left(md5(c.contract::text),8),
      'sensitivity','NORMAL','contract',c.contract,'r3','[]'::jsonb,'r4','[]'::jsonb,
      'active',coalesce(c.activation_until>statement_timestamp(),false),'until',c.activation_until);
  end if;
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

-- Only F4.2 pending captures. Abort on unexpected changes.
do $patch$
declare
 src text := pg_get_functiondef('public.ariel_os_connector(text,text,jsonb)'::regprocedure);
 anchor text := $line$v_out := v_out || jsonb_build_object('next', foundation.connector_capture_next());$line$;
 addition text := $hook$
        if v_capture.source_kind <> 'owner_confirmation'
           and v_out#>>'{result,0,receipt_status}' in ('RECEIVED','DUPLICATE')
           and (v_capture.raw_payload @> '{"synthetic":true}'::jsonb or
                v_capture.raw_payload->>'pilot'='W6')
           and foundation.event_admitted(v_capture.raw_payload)
           and exists (select 1 from foundation.capability
                       where area='foundation.learning' and activation_until > statement_timestamp()) then
          v_out := v_out || jsonb_build_object(
            'next', (v_out->>'next') || ' After successful processing read contract foundation.learning_activation for review.',
            'learning_review',jsonb_build_object('area','foundation.learning_activation',
              'event_id',v_capture.id,'stage','AFTER_PROCESSING'));
        end if;$hook$;
begin
 if cardinality(string_to_array(src,anchor)) <> 2 or position('learning_review' in src)>0 then
   raise exception 'A3: unexpected connector definition';
 end if;
 execute replace(src,anchor,anchor||addition);
end;
$patch$;
commit;
