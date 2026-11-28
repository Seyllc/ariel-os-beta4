-- Canonical clean-build migration 042 / Ariel OS Beta 4.
-- Gate T1 (owner 2026-11-27 19:33 CST, THERAPY_V1 / DECISIONS T0-01): the
-- Therapy domain's core. The owner's account stays a foundation.event; Therapy
-- keeps episodes (the unit of evidence) and statements in closed classes.
--   * One happening is one episode however many times it is told: each event
--     belongs to at most one episode (therapy.episode_source).
--   * A statement has one of six classes and, optionally, a slot of the
--     episode frame. Written in the owner's words, not as an AI summary.
--   * Append-only. A correction is a new statement that supersedes the old
--     one; nothing is edited.
--   * No walls between domains: any agent may read Therapy when the
--     conversation makes it relevant. Nothing from Therapy goes into an
--     output for third parties (invoices, messages, documents).
--   * Real Therapy data needs a pilot that covers therapy; until the owner
--     authorizes it, Therapy takes synthetic events only.

create schema therapy;
revoke all on schema therapy from public,anon,authenticated,service_role;

create function therapy.require_event(p_event_id uuid) returns void
language plpgsql stable security invoker set search_path='' as $body$
declare v_payload jsonb;
begin
  select e.raw_payload into v_payload from foundation.event e where e.id=p_event_id;
  if v_payload is null or not foundation.event_admitted(v_payload)
     or (v_payload ? 'pilot' and not exists(select 1 from foundation.pilot p
           where p.pilot=v_payload->>'pilot' and p.closed_at is null and 'therapy'=any(p.domains))) then
    raise exception 'Therapy evidence must be an admitted event (synthetic, or a pilot that covers therapy)'
      using errcode='22023';
  end if;
end;
$body$;

create table therapy.episode (
  id uuid primary key default gen_random_uuid(),
  episode_key text not null unique check (episode_key ~ '^[a-z0-9][a-z0-9._:-]{2,79}$'),
  title text not null check (length(btrim(title)) between 1 and 120),
  occurred_on date,
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp()
);

-- Every account (event) of an episode. An event tells one episode at most.
create table therapy.episode_source (
  episode_id uuid not null references therapy.episode(id),
  event_id uuid not null unique references foundation.event(id),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp(),
  primary key (episode_id,event_id)
);

create table therapy.statement (
  id uuid primary key default gen_random_uuid(),
  episode_id uuid not null references therapy.episode(id),
  class text not null check (class in ('REPORTED_FACT','STATE','BEHAVIOR','OWNER_INTERPRETATION','DECISION','PROGRESS')),
  frame_slot text check (frame_slot is null or frame_slot in
    ('CONTEXT','FIRST_CHANGE','URGE','INTERPRETATION','DECISION','BEHAVIOR','IMMEDIATE_EFFECT','LATER_EFFECT')),
  body text not null check (length(btrim(body)) between 1 and 600),
  tags text[] not null default '{}' check (cardinality(tags)<=8),
  supersedes_id uuid unique references therapy.statement(id),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp(),
  unique (episode_id,source_event_id,class,body)
);

create table therapy.episode_person (
  episode_id uuid not null references therapy.episode(id),
  entity_id uuid not null references identity.entity(id),
  source_event_id uuid not null references foundation.event(id),
  recorded_at timestamptz not null default clock_timestamp(),
  primary key (episode_id,entity_id)
);

alter table therapy.episode enable row level security;
alter table therapy.episode_source enable row level security;
alter table therapy.statement enable row level security;
alter table therapy.episode_person enable row level security;

create trigger episode_append_only before update or delete on therapy.episode
  for each row execute function foundation.deny_canonical_mutation();
create trigger episode_source_append_only before update or delete on therapy.episode_source
  for each row execute function foundation.deny_canonical_mutation();
create trigger statement_append_only before update or delete on therapy.statement
  for each row execute function foundation.deny_canonical_mutation();
create trigger episode_person_append_only before update or delete on therapy.episode_person
  for each row execute function foundation.deny_canonical_mutation();

-- A new episode. Its first account is the event that opens it. Same key, same episode.
create function therapy.open_episode(p_episode_key text, p_title text, p_source_event_id uuid,
  p_occurred_on date default null) returns uuid
language plpgsql security invoker set search_path='' as $body$
declare v_id uuid; v_other uuid;
begin
  perform therapy.require_event(p_source_event_id);
  select id into v_id from therapy.episode where episode_key=p_episode_key;
  if v_id is not null then return v_id; end if;
  select episode_id into v_other from therapy.episode_source where event_id=p_source_event_id;
  if v_other is not null then
    raise exception 'This event already tells another episode; link the retelling instead of opening a new one'
      using errcode='22023';
  end if;
  insert into therapy.episode(episode_key,title,occurred_on,source_event_id)
  values (p_episode_key,btrim(p_title),p_occurred_on,p_source_event_id) returning id into v_id;
  insert into therapy.episode_source(episode_id,event_id,source_event_id)
  values (v_id,p_source_event_id,p_source_event_id);
  return v_id;
end;
$body$;

-- A retelling: another event that tells the same episode. Never a new episode.
create function therapy.link_account(p_episode_id uuid, p_event_id uuid, p_source_event_id uuid default null)
returns text
language plpgsql security invoker set search_path='' as $body$
declare v_other uuid;
begin
  perform therapy.require_event(p_event_id);
  perform therapy.require_event(coalesce(p_source_event_id,p_event_id));
  if not exists(select 1 from therapy.episode where id=p_episode_id) then
    raise exception 'Unknown episode' using errcode='22023';
  end if;
  select episode_id into v_other from therapy.episode_source where event_id=p_event_id;
  if v_other=p_episode_id then return 'DUPLICATE'; end if;
  if v_other is not null then
    raise exception 'This event already tells another episode' using errcode='22023';
  end if;
  insert into therapy.episode_source(episode_id,event_id,source_event_id)
  values (p_episode_id,p_event_id,coalesce(p_source_event_id,p_event_id));
  return 'LINKED';
end;
$body$;

create function therapy.add_statement(p_episode_id uuid, p_class text, p_body text, p_source_event_id uuid,
  p_frame_slot text default null, p_tags text[] default '{}', p_supersedes uuid default null) returns uuid
language plpgsql security invoker set search_path='' as $body$
declare v_id uuid; v_old therapy.statement%rowtype;
begin
  perform therapy.require_event(p_source_event_id);
  if not exists(select 1 from therapy.episode where id=p_episode_id) then
    raise exception 'Unknown episode' using errcode='22023';
  end if;
  if p_supersedes is not null then
    select * into v_old from therapy.statement where id=p_supersedes;
    if not found or v_old.episode_id<>p_episode_id then
      raise exception 'A correction replaces a statement of the same episode' using errcode='22023';
    end if;
  end if;
  select id into v_id from therapy.statement
   where episode_id=p_episode_id and source_event_id=p_source_event_id and class=p_class and body=btrim(p_body);
  if v_id is not null then return v_id; end if;
  if p_supersedes is not null and exists(select 1 from therapy.statement where supersedes_id=p_supersedes) then
    raise exception 'That statement was already corrected; correct the current one' using errcode='22023';
  end if;
  insert into therapy.statement(episode_id,class,frame_slot,body,tags,supersedes_id,source_event_id)
  values (p_episode_id,p_class,p_frame_slot,btrim(p_body),
          coalesce((select array_agg(distinct lower(btrim(t))) from unnest(p_tags) t where btrim(t)<>''),'{}'),
          p_supersedes,p_source_event_id)
  returning id into v_id;
  return v_id;
end;
$body$;

create function therapy.add_person(p_episode_id uuid, p_entity_id uuid, p_source_event_id uuid) returns text
language plpgsql security invoker set search_path='' as $body$
begin
  perform therapy.require_event(p_source_event_id);
  if not exists(select 1 from identity.entity where id=p_entity_id and kind='person') then
    raise exception 'A person from Identity' using errcode='22023';
  end if;
  insert into therapy.episode_person(episode_id,entity_id,source_event_id)
  values (p_episode_id,p_entity_id,p_source_event_id) on conflict do nothing;
  return case when found then 'LINKED' else 'DUPLICATE' end;
end;
$body$;

-- Current statements: those not corrected by a later one.
create view therapy.statement_current with (security_invoker=true) as
select s.* from therapy.statement s
 where not exists(select 1 from therapy.statement x where x.supersedes_id=s.id);

create view therapy.episode_brief with (security_invoker=true) as
select e.id as episode_id, e.episode_key, e.title, e.occurred_on,
       (select count(*) from therapy.episode_source x where x.episode_id=e.id) as accounts,
       (select count(*) from therapy.statement_current s where s.episode_id=e.id) as statements,
       (select array_agg(distinct t) from therapy.statement_current s, unnest(s.tags) t where s.episode_id=e.id) as tags,
       greatest(e.recorded_at,(select max(s.recorded_at) from therapy.statement s where s.episode_id=e.id)) as last_change
  from therapy.episode e;

create function therapy.episode_timeline(p_episode_id uuid) returns jsonb
language sql stable security invoker set search_path='' as $body$
select jsonb_build_object(
  'episode',(select to_jsonb(b) from therapy.episode_brief b where b.episode_id=p_episode_id),
  'accounts',(select coalesce(jsonb_agg(jsonb_build_object('event_id',x.event_id,'at',e.occurred_at,
                'excerpt',left(e.raw_text,200)) order by e.occurred_at nulls last),'[]')
                from therapy.episode_source x join foundation.event e on e.id=x.event_id where x.episode_id=p_episode_id),
  'statements',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'class',s.class,'slot',s.frame_slot,
                'body',s.body,'tags',s.tags,'corrects',s.supersedes_id) order by s.recorded_at),'[]')
                from therapy.statement_current s where s.episode_id=p_episode_id),
  'people',(select coalesce(jsonb_agg(jsonb_build_object('entity_id',p.entity_id,'label',i.label)),'[]')
                from therapy.episode_person p join identity.entity i on i.id=p.entity_id where p.episode_id=p_episode_id));
$body$;

create function therapy.count_episodes() returns jsonb
language sql stable security invoker set search_path='' as $body$
select jsonb_build_object(
  'episodes',(select count(*) from therapy.episode),
  'episodes_30d',(select count(*) from therapy.episode where recorded_at>clock_timestamp()-interval '30 days'));
$body$;

-- event_uses: Therapy rows citing an event count as uses (patch in place).
do $m$
declare d text; f constant text:=$s$c.table_schema in ('foundation','identity','work','office','finance')$s$;
begin
  d:=pg_get_functiondef('foundation.event_uses(uuid)'::regprocedure);
  if (length(d)-length(replace(d,f,'')))/length(f)<>1 then
    raise exception '042: expected 1 match in foundation.event_uses';
  end if;
  execute replace(d,f,$s$c.table_schema in ('foundation','identity','work','office','finance','therapy')$s$);
end;
$m$;

-- Registration.
insert into foundation.domain(domain,sort_order,purpose,open_when) values
('therapy',60,'Inner life: episodes, statements; later hypotheses and interventions.',
 'The owner talks about how he felt, reacted or behaved, or asks for therapist mode. Not for incidental emotion elsewhere.');
insert into foundation.capability(area,domain,sort_order,purpose,counter,list_fns,detail_fns,contract) values
('therapy.episodes','therapy',90,'Episodes and their statements in the owner''s words.',
 'therapy.count_episodes()','{}',array['therapy.episode_timeline(uuid)']::regprocedure[],
 jsonb_build_object(
  'owner','Therapy owns interpretations of the owner''s inner life. The account itself is a foundation.event; never edit it.',
  'write','therapy.open_episode(episode_key, title, event[, occurred_on]); therapy.link_account(episode, retelling_event[, event]); therapy.add_statement(episode, class, body, event[, frame_slot, tags[], supersedes]); therapy.add_person(episode, identity person, event).',
  'classes','REPORTED_FACT, STATE, BEHAVIOR, OWNER_INTERPRETATION, DECISION, PROGRESS. Frame slots: CONTEXT, FIRST_CHANGE, URGE, INTERPRETATION, DECISION, BEHAVIOR, IMMEDIATE_EFFECT, LATER_EFFECT. Topic goes in tags.',
  'rules','One happening is one episode however many times it is told: link a retelling, do not open a new episode. Statements in the owner''s words, not summaries. A correction is a new statement with supersedes. Crisis first: attend the person before recording anything. Incidental emotion in another conversation is not a reason to write.',
  'output','Nothing from Therapy goes into invoices, messages or documents for third parties, nor becomes a fact of another domain.',
  'data_policy','Synthetic only until the owner opens a pilot that covers therapy.'));

revoke all on all tables in schema therapy from public,anon,authenticated,service_role;
revoke all on all functions in schema therapy from public,anon,authenticated,service_role;
