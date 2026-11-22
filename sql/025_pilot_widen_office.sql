-- Canonical clean-build migration 025 / Ariel OS Beta 4.
-- Gate W6b (owner 2026-11-21 23:28 CST: «Yo digo que Office ya puede guardar
-- también datos reales»): the real-data pilot W6 now covers Office too.
--   * A pilot can grow, never shrink: foundation.widen_pilot(pilot, domain,
--     authorized_by) adds one domain and records who authorized it in
--     foundation.pilot_change (append-only). Without that record the pilot
--     row cannot change; closing stays the kill switch.
--   * Real Office writes carry the same marker, raw_payload {"pilot":"W6"}:
--     one marker for all real data.
--   * Legal and government cases stay sensitive by default (024).

create table foundation.pilot_change (
  id uuid primary key default gen_random_uuid(),
  pilot text not null references foundation.pilot(pilot),
  added_domain text not null references foundation.domain(domain),
  authorized_by text not null check (length(btrim(authorized_by)) between 1 and 200),
  recorded_at timestamptz not null default clock_timestamp(),
  unique (pilot,added_domain)
);
create trigger pilot_change_immutable before update or delete on foundation.pilot_change
  for each row execute function foundation.deny_canonical_mutation();
create trigger pilot_change_no_truncate before truncate on foundation.pilot_change
  for each statement execute function foundation.deny_canonical_mutation();

-- Closing (once) or widening with a recorded authorization; nothing else.
create or replace function foundation.pilot_guard() returns trigger
language plpgsql security invoker set search_path='' as $body$
begin
  if tg_op='DELETE' or new.pilot<>old.pilot or new.authorized_by<>old.authorized_by
     or new.opened_at<>old.opened_at or old.closed_at is not null then
    raise exception 'A pilot can only be closed, once, or widened with a recorded authorization' using errcode='55000';
  end if;
  if new.domains<>old.domains then
    if new.closed_at is not null or not (new.domains @> old.domains)
       or exists(select 1 from unnest(new.domains) d
                  where d<>all(old.domains)
                    and not exists(select 1 from foundation.pilot_change c
                                    where c.pilot=new.pilot and c.added_domain=d)) then
      raise exception 'A pilot only grows, one recorded authorization per added domain' using errcode='55000';
    end if;
  end if;
  return new;
end;
$body$;

create function foundation.widen_pilot(p_pilot text, p_domain text, p_authorized_by text)
returns text[]
language plpgsql security invoker set search_path='' as $body$
declare v foundation.pilot%rowtype;
begin
  select * into v from foundation.pilot where pilot=p_pilot for update;
  if not found or v.closed_at is not null then
    raise exception 'Pilot % is unknown or closed',p_pilot using errcode='22023';
  end if;
  if p_domain=any(v.domains) then return v.domains; end if;
  insert into foundation.pilot_change(pilot,added_domain,authorized_by) values (p_pilot,p_domain,p_authorized_by);
  update foundation.pilot set domains=domains||p_domain where pilot=p_pilot returning domains into v.domains;
  return v.domains;
end;
$body$;

select foundation.widen_pilot('W6','office',
  'Owner in chat, 2026-11-21 23:28 CST: «Yo digo que Office ya puede guardar también datos reales».');

update foundation.capability
   set contract=jsonb_set(contract,'{data_policy}',to_jsonb(
     'Pilot W6 open for Work and Office: a real capture carries raw_payload {"pilot":"W6"} (a screenshot: extracted text in raw_text, image_sha256 in raw_payload; no image). Tests carry {"synthetic":true}. Never both.'::text))
 where area='foundation.events';
update foundation.capability
   set contract=jsonb_set(contract,'{data_policy}',to_jsonb(
     'Real data under pilot W6: the source event carries raw_payload {"pilot":"W6"}. LEGAL and GOVERNMENT cases are sensitive by default.'::text))
 where area='office.cases';

revoke all on foundation.pilot_change from public,anon,authenticated,service_role;
revoke all on function foundation.widen_pilot(text,text,text), foundation.pilot_guard()
  from public,anon,authenticated,service_role;
