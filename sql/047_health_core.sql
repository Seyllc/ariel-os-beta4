-- Canonical clean-build migration 047 / Ariel OS Beta 4.
-- Gate H1 (owner 2026-12-01 08:24 CST, HEALTH_PERSONAL_V1 / DECISIONS H0-01):
-- the Health domain's first facts: uses, urges and pain.
--   * Logging a use costs one sentence: item + amount is enough; everything
--     else is optional and stays empty when the owner did not say it.
--   * Amounts are numbers in the owner's unit ("fumada"), so they add up per
--     day and per week. The item catalog is extensible: a new substance,
--     medication or caffeine is a row, not a migration.
--   * Cravings and pain on an optional 0-10 scale.
--   * Facts only: what it meant goes to Therapy, linked by id.
--   * Append-only. A correction is a new row that supersedes the old one;
--     a mistaken row is voided the same way. Nothing is edited.
--   * Day boundaries use the owner's zone (America/Chicago).
--   * Real data needs a pilot that covers health (048).

create schema health;
revoke all on schema health from public,anon,authenticated,service_role;

create function health.require_event(p_event_id uuid) returns void
language plpgsql stable security invoker set search_path='' as $body$
declare v_payload jsonb;
begin
  select e.raw_payload into v_payload from foundation.event e where e.id=p_event_id;
  if v_payload is null or not foundation.event_admitted(v_payload)
     or (v_payload ? 'pilot' and not exists(select 1 from foundation.pilot p
           where p.pilot=v_payload->>'pilot' and p.closed_at is null and 'health'=any(p.domains))) then
    raise exception 'Health facts must come from an admitted event (synthetic, or a pilot that covers health)'
      using errcode='22023';
  end if;
end;
$body$;

-- What can be used or taken: substances, medications, caffeine, anything else.
create table health.item (
  id uuid primary key default gen_random_uuid(),
  item_key text not null unique check (item_key ~ '^[a-z0-9][a-z0-9._-]{1,59}$'),
  label text not null check (length(btrim(label)) between 1 and 80),
  kind text not null check (kind in ('SUBSTANCE','MEDICATION','CAFFEINE','OTHER')),
  default_unit text not null check (length(btrim(default_unit)) between 1 and 30),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp()
);

create table health.use_record (
  id uuid primary key default gen_random_uuid(),
  item_id uuid not null references health.item(id),
  amount numeric check (amount is null or amount>0),
  unit text not null check (length(btrim(unit)) between 1 and 30),
  occurred_at timestamptz not null,
  time_precision text not null default 'APPROX' check (time_precision in ('EXACT','APPROX','DAYPART','DAY')),
  craving_before smallint check (craving_before between 0 and 10),
  craving_after smallint check (craving_after between 0 and 10),
  context text[] not null default '{}' check (cardinality(context)<=8),
  note text check (note is null or length(btrim(note)) between 1 and 300),
  voided boolean not null default false,
  supersedes_id uuid unique references health.use_record(id),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp()
);
create unique index use_record_replay on health.use_record(source_event_id,item_id,occurred_at) where supersedes_id is null;

-- A craving that did not end in a use.
create table health.urge_record (
  id uuid primary key default gen_random_uuid(),
  item_id uuid references health.item(id),
  occurred_at timestamptz not null,
  time_precision text not null default 'APPROX' check (time_precision in ('EXACT','APPROX','DAYPART','DAY')),
  intensity smallint check (intensity between 0 and 10),
  what_helped text check (what_helped is null or length(btrim(what_helped)) between 1 and 300),
  context text[] not null default '{}' check (cardinality(context)<=8),
  voided boolean not null default false,
  supersedes_id uuid unique references health.urge_record(id),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp()
);
create unique index urge_record_replay on health.urge_record(source_event_id,occurred_at) where supersedes_id is null;

create table health.pain_record (
  id uuid primary key default gen_random_uuid(),
  zone text not null check (length(btrim(zone)) between 1 and 60),
  intensity smallint check (intensity between 0 and 10),
  occurred_at timestamptz not null,
  time_precision text not null default 'APPROX' check (time_precision in ('EXACT','APPROX','DAYPART','DAY')),
  context text[] not null default '{}' check (cardinality(context)<=8),
  note text check (note is null or length(btrim(note)) between 1 and 300),
  voided boolean not null default false,
  supersedes_id uuid unique references health.pain_record(id),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp()
);
create unique index pain_record_replay on health.pain_record(source_event_id,zone,occurred_at) where supersedes_id is null;

alter table health.item enable row level security;
alter table health.use_record enable row level security;
alter table health.urge_record enable row level security;
alter table health.pain_record enable row level security;

create trigger item_append_only before update or delete on health.item
  for each row execute function foundation.deny_canonical_mutation();
create trigger use_append_only before update or delete on health.use_record
  for each row execute function foundation.deny_canonical_mutation();
create trigger urge_append_only before update or delete on health.urge_record
  for each row execute function foundation.deny_canonical_mutation();
create trigger pain_append_only before update or delete on health.pain_record
  for each row execute function foundation.deny_canonical_mutation();

create function health.clean_tags(p text[]) returns text[]
language sql immutable set search_path='' as $body$
select coalesce((select array_agg(distinct lower(btrim(t)) order by lower(btrim(t)))
                   from unnest(coalesce(p,'{}')) t where btrim(t)<>''),'{}');
$body$;

create function health.add_item(p_item_key text, p_label text, p_kind text, p_default_unit text,
  p_source_event_id uuid) returns uuid
language plpgsql security invoker set search_path='' as $body$
declare v_id uuid;
begin
  perform health.require_event(p_source_event_id);
  select id into v_id from health.item where item_key=lower(btrim(p_item_key));
  if v_id is not null then return v_id; end if;
  insert into health.item(item_key,label,kind,default_unit,source_event_id)
  values (lower(btrim(p_item_key)),btrim(p_label),p_kind,btrim(p_default_unit),p_source_event_id)
  returning id into v_id;
  return v_id;
end;
$body$;

-- One use. A correction passes p_supersedes (a void passes p_void=true with it).
create function health.log_use(p_item_key text, p_amount numeric, p_occurred_at timestamptz,
  p_source_event_id uuid, p_time_precision text default 'APPROX', p_craving_before smallint default null,
  p_craving_after smallint default null, p_context text[] default '{}', p_note text default null,
  p_unit text default null, p_supersedes uuid default null, p_void boolean default false) returns uuid
language plpgsql security invoker set search_path='' as $body$
declare v_item health.item%rowtype; v_id uuid; v_old health.use_record%rowtype;
begin
  perform health.require_event(p_source_event_id);
  select * into v_item from health.item where item_key=lower(btrim(p_item_key));
  if not found then
    raise exception 'Unknown item %; add it to the catalog first (health.add_item)',p_item_key using errcode='22023';
  end if;
  if p_supersedes is not null then
    select * into v_old from health.use_record where id=p_supersedes;
    if not found then raise exception 'Unknown use to correct' using errcode='22023'; end if;
    if exists(select 1 from health.use_record where supersedes_id=p_supersedes) then
      raise exception 'That use was already corrected; correct the current one' using errcode='22023';
    end if;
  elsif p_void then
    raise exception 'A void must name the use it voids (p_supersedes)' using errcode='22023';
  else
    select id into v_id from health.use_record
     where source_event_id=p_source_event_id and item_id=v_item.id and occurred_at=p_occurred_at and supersedes_id is null;
    if v_id is not null then return v_id; end if;
  end if;
  insert into health.use_record(item_id,amount,unit,occurred_at,time_precision,craving_before,craving_after,
    context,note,voided,supersedes_id,source_event_id)
  values (v_item.id,p_amount,coalesce(nullif(btrim(p_unit),''),v_item.default_unit),p_occurred_at,
    coalesce(p_time_precision,'APPROX'),p_craving_before,p_craving_after,health.clean_tags(p_context),
    nullif(btrim(p_note),''),coalesce(p_void,false),p_supersedes,p_source_event_id)
  returning id into v_id;
  return v_id;
end;
$body$;

create function health.log_urge(p_occurred_at timestamptz, p_source_event_id uuid,
  p_item_key text default null, p_intensity smallint default null, p_what_helped text default null,
  p_time_precision text default 'APPROX', p_context text[] default '{}',
  p_supersedes uuid default null, p_void boolean default false) returns uuid
language plpgsql security invoker set search_path='' as $body$
declare v_item uuid; v_id uuid;
begin
  perform health.require_event(p_source_event_id);
  if p_item_key is not null then
    select id into v_item from health.item where item_key=lower(btrim(p_item_key));
    if v_item is null then raise exception 'Unknown item %',p_item_key using errcode='22023'; end if;
  end if;
  if p_supersedes is not null then
    if not exists(select 1 from health.urge_record where id=p_supersedes) then
      raise exception 'Unknown urge to correct' using errcode='22023';
    end if;
    if exists(select 1 from health.urge_record where supersedes_id=p_supersedes) then
      raise exception 'That urge was already corrected; correct the current one' using errcode='22023';
    end if;
  elsif p_void then
    raise exception 'A void must name the urge it voids (p_supersedes)' using errcode='22023';
  else
    select id into v_id from health.urge_record
     where source_event_id=p_source_event_id and occurred_at=p_occurred_at and supersedes_id is null;
    if v_id is not null then return v_id; end if;
  end if;
  insert into health.urge_record(item_id,occurred_at,time_precision,intensity,what_helped,context,voided,
    supersedes_id,source_event_id)
  values (v_item,p_occurred_at,coalesce(p_time_precision,'APPROX'),p_intensity,nullif(btrim(p_what_helped),''),
    health.clean_tags(p_context),coalesce(p_void,false),p_supersedes,p_source_event_id)
  returning id into v_id;
  return v_id;
end;
$body$;

create function health.log_pain(p_zone text, p_occurred_at timestamptz, p_source_event_id uuid,
  p_intensity smallint default null, p_time_precision text default 'APPROX', p_context text[] default '{}',
  p_note text default null, p_supersedes uuid default null, p_void boolean default false) returns uuid
language plpgsql security invoker set search_path='' as $body$
declare v_id uuid;
begin
  perform health.require_event(p_source_event_id);
  if p_supersedes is not null then
    if not exists(select 1 from health.pain_record where id=p_supersedes) then
      raise exception 'Unknown pain record to correct' using errcode='22023';
    end if;
    if exists(select 1 from health.pain_record where supersedes_id=p_supersedes) then
      raise exception 'That pain record was already corrected; correct the current one' using errcode='22023';
    end if;
  elsif p_void then
    raise exception 'A void must name the record it voids (p_supersedes)' using errcode='22023';
  else
    select id into v_id from health.pain_record
     where source_event_id=p_source_event_id and zone=lower(btrim(p_zone)) and occurred_at=p_occurred_at
       and supersedes_id is null;
    if v_id is not null then return v_id; end if;
  end if;
  insert into health.pain_record(zone,intensity,occurred_at,time_precision,context,note,voided,supersedes_id,source_event_id)
  values (lower(btrim(p_zone)),p_intensity,p_occurred_at,coalesce(p_time_precision,'APPROX'),
    health.clean_tags(p_context),nullif(btrim(p_note),''),coalesce(p_void,false),p_supersedes,p_source_event_id)
  returning id into v_id;
  return v_id;
end;
$body$;

-- Current rows: not corrected by a later row, and not voided.
create view health.use_current with (security_invoker=true) as
select u.*, i.item_key, i.label as item_label, i.kind as item_kind,
       (u.occurred_at at time zone 'America/Chicago')::date as local_day
  from health.use_record u join health.item i on i.id=u.item_id
 where not u.voided and not exists(select 1 from health.use_record x where x.supersedes_id=u.id);

create view health.urge_current with (security_invoker=true) as
select g.*, i.item_key, (g.occurred_at at time zone 'America/Chicago')::date as local_day
  from health.urge_record g left join health.item i on i.id=g.item_id
 where not g.voided and not exists(select 1 from health.urge_record x where x.supersedes_id=g.id);

create view health.pain_current with (security_invoker=true) as
select p.*, (p.occurred_at at time zone 'America/Chicago')::date as local_day
  from health.pain_record p
 where not p.voided and not exists(select 1 from health.pain_record x where x.supersedes_id=p.id);

-- Per day and item. Uses without an amount are counted apart, never guessed.
create view health.use_daily with (security_invoker=true) as
select local_day, item_key, unit, count(*) as uses, sum(amount) as total_amount,
       count(*) filter (where amount is null) as uses_without_amount,
       round(avg(craving_before),1) as avg_craving_before, round(avg(craving_after),1) as avg_craving_after
  from health.use_current group by local_day, item_key, unit;

-- Summary for a period (owner days, inclusive): totals, days without use, urges, pain,
-- and the same-length period before it for comparison.
create function health.use_summary(p_item_key text, p_from date, p_to date) returns jsonb
language sql stable security invoker set search_path='' as $body$
with span as (select p_from as f, p_to as t, (p_to-p_from+1) as n),
cur as (select * from health.use_current u, span s where u.item_key=lower(btrim(p_item_key)) and u.local_day between s.f and s.t),
prev as (select * from health.use_current u, span s where u.item_key=lower(btrim(p_item_key))
          and u.local_day between s.f-s.n and s.f-1)
select jsonb_build_object(
  'item',lower(btrim(p_item_key)),'from',p_from,'to',p_to,'days',(select n from span),
  'uses',(select count(*) from cur),
  'total_amount',(select sum(amount) from cur),
  'uses_without_amount',(select count(*) from cur where amount is null),
  'days_with_use',(select count(distinct local_day) from cur),
  'days_without_use',(select n from span)-(select count(distinct local_day) from cur),
  'avg_craving_before',(select round(avg(craving_before),1) from cur),
  'avg_craving_after',(select round(avg(craving_after),1) from cur),
  'urges_resisted',(select count(*) from health.urge_current g, span s
                     where g.local_day between s.f and s.t and (g.item_key is null or g.item_key=lower(btrim(p_item_key)))),
  'pain_records',(select count(*) from health.pain_current p, span s where p.local_day between s.f and s.t),
  'by_day',(select coalesce(jsonb_agg(jsonb_build_object('day',d.local_day,'uses',d.uses,'total',d.total_amount,
              'unit',d.unit) order by d.local_day),'[]')
              from health.use_daily d, span s where d.item_key=lower(btrim(p_item_key)) and d.local_day between s.f and s.t),
  'previous_period',jsonb_build_object('uses',(select count(*) from prev),'total_amount',(select sum(amount) from prev),
              'days_with_use',(select count(distinct local_day) from prev)));
$body$;

create function health.count_records() returns jsonb
language sql stable security invoker set search_path='' as $body$
select jsonb_build_object(
  'items',(select count(*) from health.item),
  'uses_7d',(select count(*) from health.use_current where occurred_at>clock_timestamp()-interval '7 days'),
  'urges_7d',(select count(*) from health.urge_current where occurred_at>clock_timestamp()-interval '7 days'),
  'pain_7d',(select count(*) from health.pain_current where occurred_at>clock_timestamp()-interval '7 days'));
$body$;

-- event_uses: Health rows citing an event count as uses (patch in place).
do $m$
declare d text; f constant text:=$s$c.table_schema in ('foundation','identity','work','office','finance','therapy')$s$;
begin
  d:=pg_get_functiondef('foundation.event_uses(uuid)'::regprocedure);
  if (length(d)-length(replace(d,f,'')))/length(f)<>1 then
    raise exception '047: expected 1 match in foundation.event_uses';
  end if;
  execute replace(d,f,$s$c.table_schema in ('foundation','identity','work','office','finance','therapy','health')$s$);
end;
$m$;

-- Registration.
insert into foundation.domain(domain,sort_order,purpose,open_when) values
('health',55,'Body and treatment facts: uses, cravings, pain; later sleep and medication.',
 'The owner reports a use, a craving, pain, sleep, medication or a health appointment. Meaning goes to Therapy.');
insert into foundation.capability(area,domain,sort_order,purpose,counter,list_fns,detail_fns,contract) values
('health.records','health',85,'Uses, urges and pain as countable facts.',
 'health.count_records()',array['health.use_summary(text,date,date)']::regprocedure[],'{}',
 jsonb_build_object(
  'owner','Health owns facts about the owner''s body and treatment. The account itself is a foundation.event; never edit it.',
  'write','health.log_use(item_key, amount, occurred_at, event[, time_precision, craving_before, craving_after, context[], note, unit, supersedes, void]); health.log_urge(occurred_at, event[, item_key, intensity, what_helped, time_precision, context[], supersedes, void]); health.log_pain(zone, occurred_at, event[, intensity, time_precision, context[], note, supersedes, void]); health.add_item(item_key, label, kind, default_unit, event).',
  'read','health.use_summary(item_key, from_day, to_day); views health.use_daily, health.use_current, health.urge_current, health.pain_current. Days are America/Chicago.',
  'rules','One sentence is enough: item and amount; leave unsaid fields empty, never invent them. Craving, urge and pain intensity are 0-10 and optional. A correction is a new row with supersedes; a mistaken row is voided with supersedes and void. Facts only: what it meant goes to Therapy.',
  'output','Nothing from Health goes into invoices, messages or documents for third parties, nor becomes a fact of another domain. A summary for the owner''s therapist or psychiatrist is given to the owner, only when he asks.',
  'data_policy','Synthetic only until the owner opens a pilot that covers health.'));

revoke all on all tables in schema health from public,anon,authenticated,service_role;
revoke all on all functions in schema health from public,anon,authenticated,service_role;
