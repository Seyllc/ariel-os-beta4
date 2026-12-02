-- Canonical clean-build migration 051 / Ariel OS Beta 4.
-- Gate X1 (owner 2026-12-01 19:49 CST, DECISIONS X1-01): the entry index (R1)
-- back under 3,000 characters with eight domains and the owner's real rules.
--   * R1 lists each domain with its open_when line and its areas; the
--     purpose ("for") moves to foundation.index(domain) only, where it
--     already is. An agent routes by open_when.
--   * Sharper open_when lines, same meaning.
--   * Shorter owner note and how-to line.
-- Nothing else in R1 changes.

update foundation.domain set open_when=v.o from (values
 ('foundation','Pending questions; a new capture (message, screenshot, dictation).'),
 ('identity','A person, company, property, unit or equipment is named.'),
 ('work','A ticket, job, visit, schedule, hours, or a screenshot of a work chat.'),
 ('office','An invoice, document, form, certification or deadline.'),
 ('finance','A payment, check or deposit, or who still owes what.'),
 ('health','A use, craving, pain, sleep or medication.'),
 ('personal','A goal, a taste or a life event.'),
 ('therapy','How the owner felt, reacted or behaved, or therapist mode; not passing emotion.')
) v(d,o) where domain=v.d;

create or replace function foundation.index()
 returns jsonb language sql stable set search_path to ''
as $function$
select jsonb_strip_nulls(jsonb_build_object(
  'system','Ariel OS Beta 4','protocol','ariel-os','protocol_version',5,'level','R1',
  'owner_language','es',
  'owner',(select jsonb_build_object('entity_id',o.entity_id,'label',e.label,
                   'note','Owner of Ariel OS; relations from this node are his.')
             from foundation.owner_identity o join identity.entity e on e.id = o.entity_id
             order by o.recorded_at desc limit 1),
  'owner_rules',(select jsonb_agg(r.body order by r.rule_key) from foundation.owner_rule_current r
                  where r.scope='global' and r.body is not null),
  'data_policy',coalesce((select 'Real data: pilot '||string_agg(p.pilot||' ('||array_to_string(p.domains,', ')||')',', ')
                                 ||' open. Real capture raw_payload {"pilot":"<pilot>"}; tests {"synthetic":true}.'
                            from foundation.pilot p where p.closed_at is null),
                         'SYNTHETIC ONLY: raw_payload {"synthetic":true}.'),
  'how','Follow owner_rules; stop once you can answer. Open only the domain the message touches (open_when): foundation.index(domain). R3 foundation.browse(area,filters); R2 foundation.contract(area) only to write; R4 exact source only; entity: foundation.about(id).',
  'domains',(select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('domain',d.domain,
       'open_when',case when d.sensitivity='SENSITIVE' then null else d.open_when end,
       'areas',case when d.sensitivity='SENSITIVE' then to_jsonb('on request'::text)
                    else (select coalesce(jsonb_agg(c.area order by c.sort_order,c.area),'[]'::jsonb)
                            from foundation.capability c where c.domain=d.domain) end))
       order by d.sort_order,d.domain),'[]'::jsonb)
     from foundation.domain d)));
$function$;
