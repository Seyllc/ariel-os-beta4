-- W2 contract (sql/015_identity_people_relations.sql). All data FICTIONAL.
-- Mirrors real patterns: tenant data from a ticket screenshot, the same
-- tenant texting from a contact whose name is wrong, homonyms, the owner
-- confirming an inferred relation, a unit nobody registered yet, and the
-- unit above another one.
-- Run after a fresh database executes sql/001...015 in order.
-- Area entries of every domain (PR3 groups the R1 index by domain).
create or replace function pg_temp.areas_index() returns jsonb language sql stable as $f$
  select jsonb_build_object('areas',coalesce(jsonb_agg(a.value order by d.ordinality,a.ordinality),'[]'::jsonb))
    from jsonb_array_elements(foundation.index()->'domains') with ordinality d,
         jsonb_array_elements(foundation.index(d.value->>'domain')->'areas') with ordinality a
$f$;
do $w2$
declare
 v_agent constant uuid:='00000000-0000-4000-8000-00000000c004';
 v_site uuid; v_ub uuid; v_uc uuid; v_org uuid; v_alpha uuid; v_alpha2 uuid; v_mgr uuid;
 v_ticket uuid; v_sms uuid; v_ev uuid; v_conf uuid; v_conf2 uuid; v_work uuid;
 v_rel uuid; v_prop uuid; v_prop2 uuid; v_r record; v_boot jsonb; v_n bigint;
begin
 v_site:=identity.register('site','Fictional Cedar Lane');
 v_ub:=identity.register('unit','B',v_site);

 select event_id into v_ticket from foundation.capture_event_internal('w2-ticket','fictional:w2:ticket-1',
   'SYNTHETIC FICTION: ticket 900001 | Resident request | Fictional Cedar Lane - B | Tenant Alpha, (555) 010-0001, alpha@example.test',
   '{"synthetic":true}'::jsonb,null,v_agent);

 -- 1. Strong evidence registers people and organizations by identifier.
 select * into v_r from identity.register_party('person','Tenant Alpha',
   '[{"kind":"phone","value":"(555) 010-0001"},{"kind":"email","value":"Alpha@Example.test"}]',
   'source_document',v_ticket);
 v_alpha:=v_r.entity_id;
 if v_r.receipt_status<>'CREATED' then raise exception 'W2 FAIL: tenant not created'; end if;
 select entity_id into v_org from identity.register_party('organization','Fictional PM Co',
   '[{"kind":"email","value":"dispatch@fictional-pm.test"}]','source_document',v_ticket);
 select entity_id into v_mgr from identity.register_party('person','Manager Delta',
   '[{"kind":"phone","value":"555-010-0099"}]','owner_stated',v_ticket);
 -- Side-effecting calls run one per statement (OR evaluation order is not guaranteed).
 if (select receipt_status from identity.assert_relation(v_alpha,'tenant_of',v_ub,'source_document',v_ticket))<>'RECORDED' then
   raise exception 'W2 FAIL: tenant_of not recorded'; end if;
 if (select receipt_status from identity.assert_relation(v_alpha,'tenant_of',v_ub,'source_document',v_ticket))<>'ALREADY_CURRENT' then
   raise exception 'W2 FAIL: tenant_of replay'; end if;
 if (select receipt_status from identity.assert_relation(v_org,'manages',v_site,'source_document',v_ticket))<>'RECORDED' then
   raise exception 'W2 FAIL: manages'; end if;
 if (select receipt_status from identity.assert_relation(v_mgr,'coordinates_for',v_org,'owner_stated',v_ticket))<>'RECORDED' then
   raise exception 'W2 FAIL: coordinates_for'; end if;
 begin
   perform identity.assert_relation(v_ub,'tenant_of',v_alpha,'source_document',v_ticket);
   raise exception 'W2 FAIL: reversed relation accepted';
 exception when sqlstate '22023' then null; end;
 begin
   perform identity.assert_relation(v_alpha,'tenant_of',v_ub,'agent_inferred',v_ticket);
   raise exception 'W2 FAIL: inferred relation asserted directly';
 exception when sqlstate '22023' then null; end;
 raise notice 'W2 REGISTER PASS: person/org by identifier, relations checked by kind, inferences cannot assert';

 -- 2. Phone normalization: any formatting resolves to the same person.
 if (select count(*) from identity.resolve_identifier('phone','555.010.0001'))<>1
    or (select entity_id from identity.resolve_identifier('phone','+1 555 010 0001'))<>v_alpha
    or (select entity_id from identity.resolve_identifier('email',' ALPHA@example.TEST '))<>v_alpha then
   raise exception 'W2 FAIL: identifier normalization';
 end if;
 begin
   perform identity.register_party('person','Nobody','[{"kind":"phone","value":"123"}]','source_document',v_ticket);
   raise exception 'W2 FAIL: invalid phone accepted';
 exception when sqlstate '22023' then null; end;
 raise notice 'W2 IDENTIFIER PASS: formats normalize to one key; invalid phone refused';

 -- 3. Same phone from an SMS contact with a wrong name: same person, alias.
 select event_id into v_sms from foundation.capture_event_internal('w2-sms','fictional:w2:sms-1',
   'SYNTHETIC FICTION: SMS from contact "B Cedar Alfa Glen" (555) 010-0001: water is cold.',
   '{"synthetic":true}'::jsonb,null,v_agent);
 select * into v_r from identity.register_party('person','B Cedar Alfa Glen',
   '[{"kind":"phone","value":"555 010 0001"}]','source_document',v_sms);
 if v_r.entity_id<>v_alpha or v_r.receipt_status<>'MATCHED_LABEL_DIFFERS'
    or (select status from identity.resolve_mention('person','B Cedar Alfa Glen'))<>'RESOLVED' then
   raise exception 'W2 FAIL: phone did not link the SMS to the ticket tenant';
 end if;
 raise notice 'W2 PHONE-LINK PASS: wrong contact name resolved by phone, kept as weak alias';

 -- 4. Homonyms stay distinct; a bare name never creates or matches.
 select * into v_r from identity.register_party('person','Tenant Alpha',
   '[{"kind":"phone","value":"555-010-0002"}]','source_document',v_ticket);
 v_alpha2:=v_r.entity_id;
 if v_r.receipt_status<>'CREATED' or v_alpha2=v_alpha
    or (select status from identity.resolve_mention('person','Tenant Alpha'))<>'AMBIGUOUS' then
   raise exception 'W2 FAIL: homonyms merged';
 end if;
 begin
   perform identity.register_party('person','Tenant Alpha',
     '[{"kind":"phone","value":"555-010-0001"},{"kind":"phone","value":"555-010-0002"}]','source_document',v_ticket);
   raise exception 'W2 FAIL: identifiers of two people merged';
 exception when sqlstate '23505' then null; end;
 begin
   perform identity.register_party('person','Just A Name','[]','owner_stated',v_ticket);
   raise exception 'W2 FAIL: party without identifiers registered directly';
 exception when sqlstate '22023' then null; end;
 raise notice 'W2 HOMONYM PASS: same name, different phone -> two people; conflicting keys refused; bare name refused';

 -- 5. Inferred relation -> proposal; only a clear owner answer decides.
 select * into v_r from identity.propose_relation(v_alpha2,'tenant_of',v_ub,v_sms,'Agent Y (unverified)');
 v_prop:=v_r.proposal_id;
 if v_r.receipt_status<>'OPENED' then raise exception 'W2 FAIL: proposal not opened'; end if;
 if (select receipt_status from identity.propose_relation(v_alpha2,'tenant_of',v_ub,v_sms,'Agent Z (unverified)'))<>'DUPLICATE' then
   raise exception 'W2 FAIL: duplicate proposal'; end if;
 if (select question from identity.proposal_inbox('OPEN') where proposal_id=v_prop)
       <>'¿Confirmas que «Tenant Alpha» es inquilino(a) de «B»?'
    or exists(select 1 from identity.neighbors(v_ub,1) where entity_id=v_alpha2) then
   raise exception 'W2 FAIL: inferred relation not held as an open proposal';
 end if;
 select event_id into v_conf from foundation.capture_event_internal('owner_confirmation','fictional:w2:conf-unsure',
   'creo que sí',jsonb_build_object('synthetic',true,'owner_confirmation',
     jsonb_build_object('proposal_id',v_prop,'answer','UNSURE')),null,v_agent);
 begin
   perform identity.decide_proposal(v_prop,v_conf);
   raise exception 'W2 FAIL: unsure answer decided';
 exception when sqlstate '22023' then null; end;
 select event_id into v_conf from foundation.capture_event_internal('owner_confirmation','fictional:w2:conf-yes',
   'sí, ella es la inquilina',jsonb_build_object('synthetic',true,'owner_confirmation',
     jsonb_build_object('proposal_id',v_prop,'answer','YES')),null,v_agent);
 select * into v_r from identity.decide_proposal(v_prop,v_conf);
 v_rel:=v_r.relation_id;
 if v_r.receipt_status<>'ACCEPTED'
    or (select basis from identity.relation where id=v_rel)<>'owner_confirmed'
    or (select source_event_id from identity.relation where id=v_rel)<>v_conf
    or not exists(select 1 from identity.neighbors(v_ub,1) where entity_id=v_alpha2 and via_predicate='tenant_of')
    or (select technical_state from foundation.event_processing where event_id=v_conf)<>'DONE' then
   raise exception 'W2 FAIL: owner YES did not create the relation with its evidence';
 end if;
 if (select receipt_status from identity.decide_proposal(v_prop,v_conf))<>'DUPLICATE' then
   raise exception 'W2 FAIL: decision replay'; end if;
 begin
   perform identity.decide_proposal(v_prop,(select event_id from foundation.capture_event_internal(
     'owner_confirmation','fictional:w2:conf-late','no',jsonb_build_object('synthetic',true,
     'owner_confirmation',jsonb_build_object('proposal_id',v_prop,'answer','NO')),null,v_agent)));
   raise exception 'W2 FAIL: decided proposal re-decided';
 exception when sqlstate '23505' then null; end;
 raise notice 'W2 OWNER-CONFIRM PASS: proposal -> UNSURE keeps open -> YES creates owner_confirmed relation backed by the answer event';

 -- 6. A clear NO rejects and creates nothing.
 select proposal_id into v_prop2 from identity.propose_relation(v_alpha2,'works_for',v_org,v_sms,'Agent Y (unverified)');
 select event_id into v_conf2 from foundation.capture_event_internal('owner_confirmation','fictional:w2:conf-no',
   'no, ella no trabaja ahí',jsonb_build_object('synthetic',true,'owner_confirmation',
     jsonb_build_object('proposal_id',v_prop2,'answer','NO')),null,v_agent);
 if (select receipt_status from identity.decide_proposal(v_prop2,v_conf2))<>'REJECTED'
    or exists(select 1 from identity.relation where subject_id=v_alpha2 and predicate='works_for') then
   raise exception 'W2 FAIL: owner NO';
 end if;
 begin
   update identity.proposal set question='edited' where id=v_prop2;
   raise exception 'W2 FAIL: decided proposal editable';
 exception when sqlstate '55000' then null; end;
 raise notice 'W2 OWNER-REJECT PASS: NO rejects without effect; decided proposals are frozen';

 -- 7. Work names a unit nobody registered: proposal, not a mute wait.
 select event_id into v_work from foundation.capture_event_internal('w2-screenshot','fictional:w2:unit-c',
   'SYNTHETIC FICTION: patched ceiling in unit C under the bathroom of unit B... ',
   '{"synthetic":true}'::jsonb,null,v_agent);
 perform foundation.submit_interpretation(v_work,'fictional:w2:wc1','Agent Y (unverified)',
   '{"domain":"work","summary":"SYNTHETIC: ceiling patch","items":[
     {"key":"patch","category":"drywall","action":"patch_ceiling","summary":"Patched ceiling","site":"Fictional Cedar Lane","unit":"C","pending":["texture_and_paint"]}]}');
 select proposal_id into v_prop from identity.proposal_inbox('OPEN')
  where entity_kind='unit' and label='C' and proposed_by='server:missing-scope' and source_event_id=v_work;
 v_boot:=pg_temp.areas_index();
 if v_prop is null
    or (select technical_state from foundation.event_processing where event_id=v_work)<>'WAITING_IDENTITY'
    or ((select x.value->'n' from jsonb_array_elements(v_boot->'areas') x where x.value->>'area'='identity')->>'open_proposals')::bigint<>(select count(*) from identity.proposal where status='OPEN')
    or not (foundation.contract('identity')->'contract' ? 'write') then
   raise exception 'W2 FAIL: unknown unit did not open a visible proposal';
 end if;
 select event_id into v_conf from foundation.capture_event_internal('owner_confirmation','fictional:w2:conf-unit-c',
   'sí, regístrala',jsonb_build_object('synthetic',true,'owner_confirmation',
     jsonb_build_object('proposal_id',v_prop,'answer','YES')),null,v_agent);
 select entity_id into v_uc from identity.decide_proposal(v_prop,v_conf);
 if v_uc is null
    or (select technical_state from foundation.event_processing where event_id=v_work)<>'DONE'
    or (select count(*) from work.claim where source_event_id=v_work and unit_id=v_uc)<>1
    or (select count(*) from work.pending where source_event_id=v_work and unit_label='C')<>1 then
   raise exception 'W2 FAIL: accepting the unit did not release the retained Work event';
 end if;
 raise notice 'W2 MISSING-SCOPE PASS: unknown unit -> proposal in bootstrap -> owner YES -> unit created -> Work applied';

 -- 8. Graph: tenant -> unit -> site, and the unit above.
 perform identity.assert_relation(v_ub,'above',v_uc,'owner_stated',v_work);
 if not exists(select 1 from identity.neighbors(v_alpha,3) where entity_id=v_uc
                  and depth=2 and via_predicate='above' and direction='out')
    or not exists(select 1 from identity.neighbors(v_alpha,3) where entity_id=v_site and depth=2)
    or not exists(select 1 from identity.neighbors(v_alpha,3) where entity_id=v_org and depth=3)
    or exists(select 1 from identity.neighbors(v_alpha,3,array['tenant_of']) where entity_id=v_site) then
   raise exception 'W2 FAIL: graph traversal';
 end if;
 begin
   perform identity.neighbors(v_alpha,4);
   raise exception 'W2 FAIL: unbounded traversal allowed';
 exception when sqlstate '22023' then null; end;
 raise notice 'W2 GRAPH PASS: tenant -> unit B -> unit C above / site / managing org; predicate filter; depth bounded';

 -- 9. Tenant moves out: relation ends, history stays.
 select id into v_rel from identity.relation where subject_id=v_alpha and predicate='tenant_of';
 select event_id into v_ev from foundation.capture_event_internal('w2-ticket','fictional:w2:moveout',
   'SYNTHETIC FICTION: tenant Alpha moved out of B.','{"synthetic":true}'::jsonb,null,v_agent);
 if identity.end_relation(v_rel,clock_timestamp(),'moved out',v_ev)<>'ENDED' then
   raise exception 'W2 FAIL: end not recorded'; end if;
 if identity.end_relation(v_rel,clock_timestamp(),'moved out',v_ev)<>'DUPLICATE' then
   raise exception 'W2 FAIL: end replay'; end if;
 if exists(select 1 from identity.relation_current where id=v_rel)
    or not exists(select 1 from identity.relation where id=v_rel)
    or exists(select 1 from identity.neighbors(v_alpha,1) where entity_id=v_ub) then
   raise exception 'W2 FAIL: ending a relation';
 end if;
 begin
   delete from identity.relation where id=v_rel;
   raise exception 'W2 FAIL: relation deletable';
 exception when sqlstate '55000' then null; end;
 raise notice 'W2 PASS: people, identifiers, owner-confirmed relations, proposals and bounded graph';
end;
$w2$;
