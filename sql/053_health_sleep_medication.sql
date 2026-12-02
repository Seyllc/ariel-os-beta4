-- Canonical clean-build migration 053 / Ariel OS Beta 4.
-- Gate H2 (owner 2026-12-01 21:02 CST, HEALTH_PERSONAL_V1 / DECISIONS H0-01):
-- sleep and medication in Health.
--   * Sleep: one row per night with start, end, minutes per stage (deep,
--     light, REM, awake), awakenings, score and where it came from. The same
--     night from the same source is stored once (external id or start time),
--     so a bridge (Health Connect) or a manual export can be replayed. The
--     night belongs to the owner's day it ends on (America/Chicago).
--   * Medication: what the owner takes is an item of kind MEDICATION. Each
--     regimen (dose, unit, schedule, who indicated it, since when) is a
--     version: a change replaces the current one without erasing it; a stop
--     is a version too. Doses taken can be logged, optionally.
--   * Append-only; corrections and voids are new rows. Facts only.

create table health.sleep_session (
  id uuid primary key default gen_random_uuid(),
  started_at timestamptz not null,
  ended_at timestamptz not null check (ended_at>started_at and ended_at-started_at<=interval '20 hours'),
  deep_min smallint check (deep_min between 0 and 1200),
  light_min smallint check (light_min between 0 and 1200),
  rem_min smallint check (rem_min between 0 and 1200),
  awake_min smallint check (awake_min between 0 and 1200),
  awakenings smallint check (awakenings between 0 and 100),
  score smallint check (score between 0 and 100),
  source text not null check (source in ('HEALTH_CONNECT','EXPORT','OWNER')),
  external_id text check (external_id is null or length(btrim(external_id)) between 1 and 200),
  note text check (note is null or length(btrim(note)) between 1 and 300),
  voided boolean not null default false,
  supersedes_id uuid unique references health.sleep_session(id),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp()
);
create unique index sleep_session_external on health.sleep_session(source,external_id)
  where external_id is not null and supersedes_id is null;
create unique index sleep_session_start on health.sleep_session(source,started_at) where supersedes_id is null;

create table health.med_regimen (
  id uuid primary key default gen_random_uuid(),
  item_id uuid not null references health.item(id),
  dose numeric check (dose is null or dose>0),
  dose_unit text check (dose_unit is null or length(btrim(dose_unit)) between 1 and 30),
  schedule text check (schedule is null or length(btrim(schedule)) between 1 and 120),
  prescribed_by uuid references identity.entity(id),
  since date,
  stopped boolean not null default false,
  reason text check (reason is null or length(btrim(reason)) between 1 and 300),
  supersedes_id uuid unique references health.med_regimen(id),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp(),
  check (stopped or dose is not null or schedule is not null)
);
create unique index med_regimen_first on health.med_regimen(item_id) where supersedes_id is null;

create table health.dose_record (
  id uuid primary key default gen_random_uuid(),
  item_id uuid not null references health.item(id),
  taken_at timestamptz not null,
  amount numeric check (amount is null or amount>0),
  voided boolean not null default false,
  supersedes_id uuid unique references health.dose_record(id),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp()
);
create unique index dose_record_replay on health.dose_record(source_event_id,item_id,taken_at) where supersedes_id is null;

alter table health.sleep_session enable row level security;
alter table health.med_regimen enable row level security;
alter table health.dose_record enable row level security;
create trigger sleep_append_only before update or delete on health.sleep_session
  for each row execute function foundation.deny_canonical_mutation();
create trigger regimen_append_only before update or delete on health.med_regimen
  for each row execute function foundation.deny_canonical_mutation();
create trigger dose_append_only before update or delete on health.dose_record
  for each row execute function foundation.deny_canonical_mutation();

-- One night. Same source + external id, or same source + start: the same night.
create function health.log_sleep(p_started_at timestamptz, p_ended_at timestamptz, p_source text,
  p_source_event_id uuid, p_deep_min smallint default null, p_light_min smallint default null,
  p_rem_min smallint default null, p_awake_min smallint default null, p_awakenings smallint default null,
  p_score smallint default null, p_external_id text default null, p_note text default null,
  p_supersedes uuid default null, p_void boolean default false) returns uuid
language plpgsql security invoker set search_path='' as $body$
declare v_id uuid;
begin
  perform health.require_event(p_source_event_id);
  if p_supersedes is not null then
    if not exists(select 1 from health.sleep_session where id=p_supersedes) then
      raise exception 'Unknown night to correct' using errcode='22023';
    end if;
    if exists(select 1 from health.sleep_session where supersedes_id=p_supersedes) then
      raise exception 'That night was already corrected; correct the current one' using errcode='22023';
    end if;
  elsif p_void then
    raise exception 'A void must name the night it voids (p_supersedes)' using errcode='22023';
  else
    select s.id into v_id from health.sleep_session s
     where s.supersedes_id is null and s.source=p_source
       and ((p_external_id is not null and s.external_id=btrim(p_external_id)) or s.started_at=p_started_at)
     limit 1;
    if v_id is not null then return v_id; end if;
  end if;
  insert into health.sleep_session(started_at,ended_at,deep_min,light_min,rem_min,awake_min,awakenings,score,
    source,external_id,note,voided,supersedes_id,source_event_id)
  values (p_started_at,p_ended_at,p_deep_min,p_light_min,p_rem_min,p_awake_min,p_awakenings,p_score,
    p_source,nullif(btrim(p_external_id),''),nullif(btrim(p_note),''),coalesce(p_void,false),p_supersedes,p_source_event_id)
  returning id into v_id;
  return v_id;
end;
$body$;

create view health.sleep_current with (security_invoker=true) as
select s.*, round(extract(epoch from (s.ended_at-s.started_at))/60)::integer as duration_min,
       (s.ended_at at time zone 'America/Chicago')::date as local_day
  from health.sleep_session s
 where not s.voided and not exists(select 1 from health.sleep_session x where x.supersedes_id=s.id);

create function health.sleep_summary(p_from date, p_to date) returns jsonb
language sql stable security invoker set search_path='' as $body$
with n as (select * from health.sleep_current where local_day between p_from and p_to)
select jsonb_build_object('from',p_from,'to',p_to,'days',p_to-p_from+1,
  'nights',(select count(*) from n),
  'avg_duration_min',(select round(avg(duration_min)) from n),
  'avg_deep_min',(select round(avg(deep_min)) from n),
  'avg_rem_min',(select round(avg(rem_min)) from n),
  'avg_awakenings',(select round(avg(awakenings),1) from n),
  'avg_score',(select round(avg(score)) from n),
  'by_night',(select coalesce(jsonb_agg(jsonb_build_object('day',local_day,'min',duration_min,'score',score) order by local_day),'[]') from n));
$body$;

-- A regimen: a new one, or a change that replaces the current one.
create function health.set_regimen(p_item_key text, p_source_event_id uuid, p_dose numeric default null,
  p_dose_unit text default null, p_schedule text default null, p_prescribed_by uuid default null,
  p_since date default null, p_reason text default null) returns uuid
language plpgsql security invoker set search_path='' as $body$
declare v_item health.item%rowtype; v_cur health.med_regimen%rowtype; v_id uuid;
begin
  perform health.require_event(p_source_event_id);
  select * into v_item from health.item where item_key=lower(btrim(p_item_key));
  if not found then raise exception 'Unknown item %; add it to the catalog first',p_item_key using errcode='22023'; end if;
  if v_item.kind<>'MEDICATION' then raise exception 'A regimen is for a MEDICATION item' using errcode='22023'; end if;
  if p_prescribed_by is not null and not exists(select 1 from identity.entity where id=p_prescribed_by and kind='person') then
    raise exception 'Prescribed by: a person from Identity' using errcode='22023';
  end if;
  select r.* into v_cur from health.med_regimen r
   where r.item_id=v_item.id and not exists(select 1 from health.med_regimen x where x.supersedes_id=r.id);
  if found and not v_cur.stopped and v_cur.dose is not distinct from p_dose and v_cur.dose_unit is not distinct from nullif(btrim(p_dose_unit),'')
     and v_cur.schedule is not distinct from nullif(btrim(p_schedule),'') then
    return v_cur.id;
  end if;
  insert into health.med_regimen(item_id,dose,dose_unit,schedule,prescribed_by,since,reason,supersedes_id,source_event_id)
  values (v_item.id,p_dose,nullif(btrim(p_dose_unit),''),nullif(btrim(p_schedule),''),
          coalesce(p_prescribed_by,v_cur.prescribed_by),coalesce(p_since,current_date),nullif(btrim(p_reason),''),
          v_cur.id,p_source_event_id)
  returning id into v_id;
  return v_id;
end;
$body$;

create function health.stop_regimen(p_item_key text, p_source_event_id uuid, p_reason text default null,
  p_since date default null) returns uuid
language plpgsql security invoker set search_path='' as $body$
declare v_cur health.med_regimen%rowtype; v_id uuid;
begin
  perform health.require_event(p_source_event_id);
  select r.* into v_cur from health.med_regimen r join health.item i on i.id=r.item_id
   where i.item_key=lower(btrim(p_item_key)) and not exists(select 1 from health.med_regimen x where x.supersedes_id=r.id);
  if not found then raise exception 'No regimen for %',p_item_key using errcode='22023'; end if;
  if v_cur.stopped then return v_cur.id; end if;
  insert into health.med_regimen(item_id,dose,dose_unit,schedule,prescribed_by,since,stopped,reason,supersedes_id,source_event_id)
  values (v_cur.item_id,null,null,null,v_cur.prescribed_by,coalesce(p_since,current_date),true,nullif(btrim(p_reason),''),
          v_cur.id,p_source_event_id)
  returning id into v_id;
  return v_id;
end;
$body$;

create function health.log_dose(p_item_key text, p_taken_at timestamptz, p_source_event_id uuid,
  p_amount numeric default null, p_supersedes uuid default null, p_void boolean default false) returns uuid
language plpgsql security invoker set search_path='' as $body$
declare v_item uuid; v_id uuid;
begin
  perform health.require_event(p_source_event_id);
  select id into v_item from health.item where item_key=lower(btrim(p_item_key)) and kind='MEDICATION';
  if v_item is null then raise exception 'Unknown medication %',p_item_key using errcode='22023'; end if;
  if p_supersedes is not null then
    if exists(select 1 from health.dose_record where supersedes_id=p_supersedes) then
      raise exception 'That dose was already corrected' using errcode='22023';
    end if;
  elsif p_void then
    raise exception 'A void must name the dose it voids (p_supersedes)' using errcode='22023';
  else
    select id into v_id from health.dose_record
     where source_event_id=p_source_event_id and item_id=v_item and taken_at=p_taken_at and supersedes_id is null;
    if v_id is not null then return v_id; end if;
  end if;
  insert into health.dose_record(item_id,taken_at,amount,voided,supersedes_id,source_event_id)
  values (v_item,p_taken_at,p_amount,coalesce(p_void,false),p_supersedes,p_source_event_id) returning id into v_id;
  return v_id;
end;
$body$;

create view health.regimen_current with (security_invoker=true) as
select r.*, i.item_key, i.label as item_label,
       (select e.label from identity.entity e where e.id=r.prescribed_by) as prescribed_by_label
  from health.med_regimen r join health.item i on i.id=r.item_id
 where not exists(select 1 from health.med_regimen x where x.supersedes_id=r.id);

create function health.medication_overview() returns jsonb
language sql stable security invoker set search_path='' as $body$
select jsonb_build_object(
  'active',(select coalesce(jsonb_agg(jsonb_build_object('item',item_key,'dose',dose,'unit',dose_unit,
              'schedule',schedule,'by',prescribed_by_label,'since',since) order by item_key),'[]')
              from health.regimen_current where not stopped),
  'changes_90d',(select count(*) from health.med_regimen where recorded_at>clock_timestamp()-interval '90 days'),
  'doses_7d',(select count(*) from health.dose_record d where not d.voided
                and not exists(select 1 from health.dose_record x where x.supersedes_id=d.id)
                and d.taken_at>clock_timestamp()-interval '7 days'));
$body$;

create function health.count_sleep() returns jsonb
language sql stable security invoker set search_path='' as $body$
select jsonb_build_object('nights_7d',(select count(*) from health.sleep_current where ended_at>clock_timestamp()-interval '7 days'),
  'last_night',(select max(local_day) from health.sleep_current));
$body$;

create function health.count_medication() returns jsonb
language sql stable security invoker set search_path='' as $body$
select jsonb_build_object('active',(select count(*) from health.regimen_current where not stopped));
$body$;

update foundation.domain set purpose='Body and treatment facts: uses, cravings, pain, sleep, medication.' where domain='health';

insert into foundation.capability(area,domain,sort_order,purpose,counter,list_fns,detail_fns,contract) values
('health.sleep','health',86,'Nights: duration, stages, awakenings, score, source.',
 'health.count_sleep()',array['health.sleep_summary(date,date)']::regprocedure[],'{}',
 jsonb_build_object(
  'owner','Health owns sleep facts. The account or the bridge payload is a foundation.event; never edit it.',
  'write','health.log_sleep(started_at, ended_at, HEALTH_CONNECT|EXPORT|OWNER, event[, deep_min, light_min, rem_min, awake_min, awakenings, score, external_id, note, supersedes, void]).',
  'read','health.sleep_summary(from_day, to_day); view health.sleep_current. A night belongs to the day it ends (America/Chicago).',
  'rules','The same night from the same source is stored once (external id, else start time): replays are safe. Never invent stages or a score the source did not give.',
  'output','Nothing from Health goes into invoices, messages or documents for third parties.',
  'data_policy','Real records under pilot W6 (raw_payload {"pilot":"W6"}); tests carry {"synthetic":true}.')),
('health.medication','health',87,'What the owner takes: regimens with their changes, optional doses taken.',
 'health.count_medication()',array['health.medication_overview()']::regprocedure[],'{}',
 jsonb_build_object(
  'owner','Health owns medication facts as the owner states them; never a recommendation.',
  'write','health.add_item(key, label, MEDICATION, unit, event); health.set_regimen(item_key, event[, dose, dose_unit, schedule, prescribed_by person, since, reason]); health.stop_regimen(item_key, event[, reason, since]); health.log_dose(item_key, taken_at, event[, amount, supersedes, void]).',
  'read','health.medication_overview(); view health.regimen_current.',
  'rules','A change is a new version that replaces the current regimen; the old one stays. Record what the owner says his prescriber indicated; never suggest a dose.',
  'output','Nothing from Health goes into invoices, messages or documents for third parties.',
  'data_policy','Real records under pilot W6 (raw_payload {"pilot":"W6"}); tests carry {"synthetic":true}.'));

revoke all on all tables in schema health from public,anon,authenticated,service_role;
revoke all on all functions in schema health from public,anon,authenticated,service_role;
