-- Run only after restoring the synthetic #127 fixture at the matching revision.
begin;
do $$
declare r profile.material_use; q jsonb:='{"conversation_ref":"fixture-127","route_domain":"work","purpose":"REFLECTION","audience":"OWNER_INTERNAL","selector":{"domain_topic":"fixture"}}';
begin
 select * into strict r from profile.material_use where submission_ref='use-127';
 assert not exists(select from profile_runtime.binding);
 assert not exists(select from profile_runtime.delivery);
 assert profile.retrieve(q,2,r.agent_id,r.delivery_id)->>'status'='EMPTY';
 assert profile.retrieve(q,2,r.agent_id,null,r.delivery_id)->>'status'='EMPTY';
 begin
 perform profile.record_material_use(r.submission_ref,q,r.delivery_id,r.selection,r.impact,r.agent_id);
 raise exception 'restored receipt replayed';
 exception when insufficient_privilege then null; end;
 raise notice 'B1 Profile history restored; prior cursor, delivery and receipt denied';
end $$;
rollback;
