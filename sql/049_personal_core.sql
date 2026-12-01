-- Canonical clean-build migration 049 / Ariel OS Beta 4.
-- Gate P1 (owner 2026-12-01 08:44 CST, HEALTH_PERSONAL_V1 / DECISIONS H0-01):
-- the Personal domain's first pieces: goals, preferences and life events.
--   * Goals: a title, why it matters, and a status history.
--   * Preferences: the owner's tastes as key + value; a new value replaces
--     the old one, the history stays. Not to be confused with
--     foundation.owner_rule (how agents behave).
--   * Life events: what marks the owner's history, with an approximate date,
--     a closed kind and the people involved (from Identity). What it meant
--     goes to Therapy.
--   * Facts in the owner's words; never inferred.
--   * Append-only. Corrections are new rows.
--   * Real data needs a pilot that covers personal (050).

create schema personal;
revoke all on schema personal from public,anon,authenticated,service_role;

create function personal.require_event(p_event_id uuid) returns void
language plpgsql stable security invoker set search_path='' as $body$
declare v_payload jsonb;
begin
  select e.raw_payload into v_payload from foundation.event e where e.id=p_event_id;
  if v_payload is null or not foundation.event_admitted(v_payload)
     or (v_payload ? 'pilot' and not exists(select 1 from foundation.pilot p
           where p.pilot=v_payload->>'pilot' and p.closed_at is null and 'personal'=any(p.domains))) then
    raise exception 'Personal facts must come from an admitted event (synthetic, or a pilot that covers personal)'
      using errcode='22023';
  end if;
end;
$body$;

create table personal.goal (
  id uuid primary key default gen_random_uuid(),
  goal_key text not null unique check (goal_key ~ '^[a-z0-9][a-z0-9._-]{2,79}$'),
  title text not null check (length(btrim(title)) between 1 and 120),
  why text check (why is null or length(btrim(why)) between 1 and 400),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp()
);

create table personal.goal_status (
  id uuid primary key default gen_random_uuid(),
  goal_id uuid not null references personal.goal(id),
  status text not null check (status in ('ACTIVE','PAUSED','DONE','DROPPED')),
  note text check (note is null or length(btrim(note)) between 1 and 300),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp(),
  unique (goal_id,source_event_id,status)
);

create table personal.preference (
  id uuid primary key default gen_random_uuid(),
  pref_key text not null check (pref_key ~ '^[a-z0-9][a-z0-9._-]{2,79}$'),
  value text check (value is null or length(btrim(value)) between 1 and 400),
  retired boolean not null default false,
  supersedes_id uuid unique references personal.preference(id),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp(),
  check (retired = (value is null))
);
create unique index preference_first on personal.preference(pref_key) where supersedes_id is null;

create table personal.life_event (
  id uuid primary key default gen_random_uuid(),
  event_key text not null check (event_key ~ '^[a-z0-9][a-z0-9._:-]{2,79}$'),
  title text not null check (length(btrim(title)) between 1 and 120),
  kind text not null check (kind in ('LOSS','RELATIONSHIP','FAMILY','HOME','WORK','HEALTH','MILESTONE','OTHER')),
  occurred_on date,
  date_precision text not null default 'UNKNOWN' check (date_precision in ('DAY','MONTH','YEAR','UNKNOWN')),
  note text check (note is null or length(btrim(note)) between 1 and 400),
  tags text[] not null default '{}' check (cardinality(tags)<=8),
  supersedes_id uuid unique references personal.life_event(id),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp(),
  check ((occurred_on is null) = (date_precision='UNKNOWN'))
);
create unique index life_event_first on personal.life_event(event_key) where supersedes_id is null;

create table personal.life_event_person (
  event_key text not null,
  entity_id uuid not null references identity.entity(id),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp(),
  primary key (event_key,entity_id)
);

alter table personal.goal enable row level security;
alter table personal.goal_status enable row level security;
alter table personal.preference enable row level security;
alter table personal.life_event enable row level security;
alter table personal.life_event_person enable row level security;

create trigger goal_append_only before update or delete on personal.goal
  for each row execute function foundation.deny_canonical_mutation();
create trigger goal_status_append_only before update or delete on personal.goal_status
  for each row execute function foundation.deny_canonical_mutation();
create trigger preference_append_only before update or delete on personal.preference
  for each row execute function foundation.deny_canonical_mutation();
create trigger life_event_append_only before update or delete on personal.life_event
  for each row execute function foundation.deny_canonical_mutation();
create trigger life_event_person_append_only before update or delete on personal.life_event_person
  for each row execute function foundation.deny_canonical_mutation();

-- A goal starts ACTIVE. Same key, same goal.
create function personal.set_goal(p_goal_key text, p_title text, p_source_event_id uuid, p_why text default null)
returns uuid
language plpgsql security invoker set search_path='' as $body$
declare v_id uuid;
begin
  perform personal.require_event(p_source_event_id);
  select id into v_id from personal.goal where goal_key=lower(btrim(p_goal_key));
  if v_id is not null then return v_id; end if;
  insert into personal.goal(goal_key,title,why,source_event_id)
  values (lower(btrim(p_goal_key)),btrim(p_title),nullif(btrim(p_why),''),p_source_event_id) returning id into v_id;
  insert into personal.goal_status(goal_id,status,source_event_id) values (v_id,'ACTIVE',p_source_event_id);
  return v_id;
end;
$body$;

create function personal.goal_set_status(p_goal_key text, p_status text, p_source_event_id uuid, p_note text default null)
returns text
language plpgsql security invoker set search_path='' as $body$
declare v_id uuid; v_cur text;
begin
  perform personal.require_event(p_source_event_id);
  select id into v_id from personal.goal where goal_key=lower(btrim(p_goal_key));
  if v_id is null then raise exception 'Unknown goal %',p_goal_key using errcode='22023'; end if;
  select status into v_cur from personal.goal_status where goal_id=v_id order by recorded_at desc, id desc limit 1;
  if v_cur=p_status then return 'UNCHANGED'; end if;
  insert into personal.goal_status(goal_id,status,note,source_event_id)
  values (v_id,p_status,nullif(btrim(p_note),''),p_source_event_id);
  return p_status;
end;
$body$;

-- A preference: new value replaces the current one; null value retires it.
create function personal.set_preference(p_pref_key text, p_value text, p_source_event_id uuid) returns uuid
language plpgsql security invoker set search_path='' as $body$
declare v_key text:=lower(btrim(p_pref_key)); v_cur personal.preference%rowtype; v_id uuid; v_val text:=nullif(btrim(p_value),'');
begin
  perform personal.require_event(p_source_event_id);
  select p.* into v_cur from personal.preference p
   where p.pref_key=v_key and not exists(select 1 from personal.preference x where x.supersedes_id=p.id);
  if found and v_cur.value is not distinct from v_val then return v_cur.id; end if;
  if not found and v_val is null then raise exception 'Nothing to retire for %',v_key using errcode='22023'; end if;
  insert into personal.preference(pref_key,value,retired,supersedes_id,source_event_id)
  values (v_key,v_val,v_val is null,v_cur.id,p_source_event_id) returning id into v_id;
  return v_id;
end;
$body$;

-- A life event. Same key, same event; a correction passes p_correct=true and replaces the current version.
create function personal.record_life_event(p_event_key text, p_title text, p_kind text, p_source_event_id uuid,
  p_occurred_on date default null, p_date_precision text default null, p_note text default null,
  p_tags text[] default '{}', p_correct boolean default false) returns uuid
language plpgsql security invoker set search_path='' as $body$
declare v_key text:=lower(btrim(p_event_key)); v_cur uuid; v_id uuid;
begin
  perform personal.require_event(p_source_event_id);
  select l.id into v_cur from personal.life_event l
   where l.event_key=v_key and not exists(select 1 from personal.life_event x where x.supersedes_id=l.id);
  if v_cur is not null and not p_correct then return v_cur; end if;
  if v_cur is null and p_correct then raise exception 'Nothing to correct for %',v_key using errcode='22023'; end if;
  insert into personal.life_event(event_key,title,kind,occurred_on,date_precision,note,tags,supersedes_id,source_event_id)
  values (v_key,btrim(p_title),p_kind,p_occurred_on,
          coalesce(p_date_precision,case when p_occurred_on is null then 'UNKNOWN' else 'DAY' end),
          nullif(btrim(p_note),''),
          coalesce((select array_agg(distinct lower(btrim(t))) from unnest(p_tags) t where btrim(t)<>''),'{}'),
          v_cur,p_source_event_id)
  returning id into v_id;
  return v_id;
end;
$body$;

create function personal.add_person(p_event_key text, p_entity_id uuid, p_source_event_id uuid) returns text
language plpgsql security invoker set search_path='' as $body$
begin
  perform personal.require_event(p_source_event_id);
  if not exists(select 1 from personal.life_event where event_key=lower(btrim(p_event_key))) then
    raise exception 'Unknown life event %',p_event_key using errcode='22023';
  end if;
  if not exists(select 1 from identity.entity where id=p_entity_id and kind='person') then
    raise exception 'A person from Identity' using errcode='22023';
  end if;
  insert into personal.life_event_person(event_key,entity_id,source_event_id)
  values (lower(btrim(p_event_key)),p_entity_id,p_source_event_id) on conflict do nothing;
  return case when found then 'LINKED' else 'DUPLICATE' end;
end;
$body$;

create view personal.goal_current with (security_invoker=true) as
select g.id as goal_id, g.goal_key, g.title, g.why,
       (select s.status from personal.goal_status s where s.goal_id=g.id order by s.recorded_at desc, s.id desc limit 1) as status,
       (select max(s.recorded_at) from personal.goal_status s where s.goal_id=g.id) as status_at
  from personal.goal g;

create view personal.preference_current with (security_invoker=true) as
select p.pref_key, p.value, p.recorded_at as since, p.id
  from personal.preference p
 where not p.retired and not exists(select 1 from personal.preference x where x.supersedes_id=p.id);

create view personal.life_event_current with (security_invoker=true) as
select l.*, (select coalesce(array_agg(i.label order by i.label),'{}') from personal.life_event_person lp
               join identity.entity i on i.id=lp.entity_id where lp.event_key=l.event_key) as people
  from personal.life_event l
 where not exists(select 1 from personal.life_event x where x.supersedes_id=l.id);

-- The owner's life at a glance: active goals, current preferences, life events in date order.
create function personal.life_overview() returns jsonb
language sql stable security invoker set search_path='' as $body$
select jsonb_build_object(
  'goals',(select coalesce(jsonb_agg(jsonb_build_object('key',goal_key,'title',title,'status',status) order by goal_key),'[]')
             from personal.goal_current where status in ('ACTIVE','PAUSED')),
  'preferences',(select coalesce(jsonb_agg(jsonb_build_object('key',pref_key,'value',value) order by pref_key),'[]')
             from personal.preference_current),
  'life_events',(select coalesce(jsonb_agg(jsonb_build_object('key',event_key,'title',title,'kind',kind,
             'on',occurred_on,'precision',date_precision,'people',people) order by occurred_on nulls last, event_key),'[]')
             from personal.life_event_current));
$body$;

create function personal.count_records() returns jsonb
language sql stable security invoker set search_path='' as $body$
select jsonb_build_object(
  'active_goals',(select count(*) from personal.goal_current where status='ACTIVE'),
  'preferences',(select count(*) from personal.preference_current),
  'life_events',(select count(*) from personal.life_event_current));
$body$;

-- event_uses: Personal rows citing an event count as uses (patch in place).
do $m$
declare d text; f constant text:=$s$c.table_schema in ('foundation','identity','work','office','finance','therapy','health')$s$;
begin
  d:=pg_get_functiondef('foundation.event_uses(uuid)'::regprocedure);
  if (length(d)-length(replace(d,f,'')))/length(f)<>1 then
    raise exception '049: expected 1 match in foundation.event_uses';
  end if;
  execute replace(d,f,$s$c.table_schema in ('foundation','identity','work','office','finance','therapy','health','personal')$s$);
end;
$m$;

-- Registration.
insert into foundation.domain(domain,sort_order,purpose,open_when) values
('personal',58,'Life outside work: goals, tastes, life events.',
 'A goal, a taste or a life event; feelings go to Therapy.');
-- Keep the entry index small (R1, see X1-01): shorter Health lines too.
update foundation.domain
   set purpose='Body and treatment facts.',
       open_when='A use, craving, pain, sleep or medication; meaning goes to Therapy.'
 where domain='health';
insert into foundation.capability(area,domain,sort_order,purpose,counter,list_fns,detail_fns,contract) values
('personal.life','personal',88,'Goals, preferences and life events in the owner''s words.',
 'personal.count_records()',array['personal.life_overview()']::regprocedure[],'{}',
 jsonb_build_object(
  'owner','Personal owns facts about the owner''s life outside work. The account itself is a foundation.event; never edit it.',
  'write','personal.set_goal(goal_key, title, event[, why]); personal.goal_set_status(goal_key, ACTIVE|PAUSED|DONE|DROPPED, event[, note]); personal.set_preference(pref_key, value|null, event); personal.record_life_event(event_key, title, kind, event[, occurred_on, date_precision, note, tags[], correct]); personal.add_person(event_key, identity person, event).',
  'read','personal.life_overview(); views personal.goal_current, personal.preference_current, personal.life_event_current.',
  'classes','Life event kinds: LOSS, RELATIONSHIP, FAMILY, HOME, WORK, HEALTH, MILESTONE, OTHER. Date precision: DAY, MONTH, YEAR, UNKNOWN.',
  'rules','Only what the owner said; never infer a goal, taste or event. People live in Identity and are linked, not copied. What an event meant goes to Therapy. A preference here is a taste; how agents should behave is foundation.owner_rule.',
  'output','Nothing from Personal goes into invoices, messages or documents for third parties, nor becomes a fact of another domain.',
  'data_policy','Synthetic only until the owner opens a pilot that covers personal.'));

revoke all on all tables in schema personal from public,anon,authenticated,service_role;
revoke all on all functions in schema personal from public,anon,authenticated,service_role;
