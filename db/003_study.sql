-- Optional reaction time study. Answers are bands, not exact values, and no name, email or board pass is stored with them.
-- Dates only, no times, so a row can't be matched to a board entry by when it was made.
create table private.blink_people (
  id uuid primary key default gen_random_uuid(),
  study_hash text not null unique,
  age text check (age in ('18 to 24','25 to 34','35 to 44','45 to 54','55 to 64','65 and over')),
  work text check (work in ('Desk or computer','On my feet or with my hands','Driving or machinery','Caring, teaching or serving','Studying','Retired or not working')),
  active text check (active in ('Hardly at all','Under 1 hour','1 to 2.5 hours','Over 2.5 hours')),
  consent_text text not null,
  joined_on date not null default (now() at time zone 'Asia/Singapore')::date,
  check (age is not null or work is not null or active is not null)
);
alter table private.blink_people enable row level security;

create table private.blink_runs (
  id uuid primary key default gen_random_uuid(),
  person uuid not null references private.blink_people on delete cascade,
  attempt int not null check (attempt between 1 and 10000),
  keys text[] not null,
  ms int[] not null,
  reaction int,  -- average of the toast, mozzie and light rounds that were hit
  input text check (input in ('touch','mouse','pen','keyboard')),
  hz int check (hz between 20 and 400),
  played_on date not null default (now() at time zone 'Asia/Singapore')::date,
  unique (person, attempt)
);
alter table private.blink_runs enable row level security;

-- Group results, only for groups of ten or more. Uses each person's earliest run, so practice doesn't tilt it.
create function public.blink_findings(p_study uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  with f as (select distinct on (p.id) p.id, p.age, p.active, r.reaction from private.blink_people p join private.blink_runs r on r.person = p.id
      where r.reaction is not null order by p.id, r.attempt),
    me as (select * from private.blink_people where study_hash = private.hash_token(p_study)),
    g as (
      select 1 as o, 'Everyone' as label, count(*) as n, percentile_cont(0.5) within group (order by reaction) as mid from f
      union all select 2, 'Age ' || (select age from me), count(*), percentile_cont(0.5) within group (order by reaction) from f where age = (select age from me)
      union all select 3, 'As active as you', count(*), percentile_cont(0.5) within group (order by reaction) from f where active = (select active from me))
  select jsonb_build_object('people', (select count(*) from private.blink_people), 'in', exists (select 1 from me),
    'groups', coalesce((select jsonb_agg(jsonb_build_object('label', label, 'n', n, 'ms', round(mid::numeric)) order by o) from g where n >= 10 and label is not null), '[]'::jsonb))
$$;

create function public.blink_study(p_study uuid, p_age text, p_work text, p_active text, p_consent text,
  p_attempt int, p_keys text[], p_ms int[], p_input text, p_hz int) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare who uuid; h text := private.hash_token(p_study); names text[] := array['toast','kopi','mozzie','button','ducks','bus','light','cat','pop'];
begin
  if p_study is null then raise exception 'token'; end if;
  if cardinality(p_keys) is distinct from 10 or cardinality(p_ms) is distinct from 10
     or (select count(distinct k) from unnest(p_keys) k where k = any (names)) <> 9
     or exists (select 1 from unnest(p_keys, p_ms) r(k, v) where k is null or v is null or v not between 0 and 1000 or k <> all (names)
       or (k in ('toast','mozzie','light') and v < 100) or (k in ('ducks','cat','pop') and v < 250) or (k = 'button' and v not in (0, 1000)))
  then raise exception 'run'; end if;
  if (select count(*) from private.blink_runs where played_on = (now() at time zone 'Asia/Singapore')::date) >= 5000 then raise exception 'busy'; end if;
  select id into who from private.blink_people where study_hash = h;
  if who is null then
    if char_length(coalesce(p_consent, '')) not between 10 and 400 then raise exception 'consent'; end if;
    if nullif(p_age, '') is null and nullif(p_work, '') is null and nullif(p_active, '') is null then raise exception 'empty'; end if;
    insert into private.blink_people (study_hash, age, work, active, consent_text)
      values (h, nullif(p_age, ''), nullif(p_work, ''), nullif(p_active, ''), p_consent) returning id into who;
  end if;
  if (select count(*) from private.blink_runs where person = who) < 50 then
    insert into private.blink_runs (person, attempt, keys, ms, reaction, input, hz)
      values (who, p_attempt, p_keys, p_ms, (select round(avg(v)) from unnest(p_keys, p_ms) r(k, v) where k in ('toast','mozzie','light') and v < 1000), p_input, p_hz)
      on conflict (person, attempt) do nothing;
  end if;
  return public.blink_findings(p_study);
end $$;

create function public.blink_study_leave(p_study uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  delete from private.blink_people where study_hash = private.hash_token(p_study);
  return public.blink_findings(p_study);
end $$;

revoke execute on function public.blink_findings(uuid), public.blink_study(uuid, text, text, text, text, int, text[], int[], text, int), public.blink_study_leave(uuid) from public, authenticated;
grant execute on function public.blink_findings(uuid), public.blink_study(uuid, text, text, text, text, int, text[], int[], text, int), public.blink_study_leave(uuid) to anon;

-- One flat table for analysis: select * from private.blink_study_data;
create view private.blink_study_data with (security_invoker = true) as
  select r.person, p.age, p.work, p.active, r.attempt, r.reaction, (select sum(v) from unnest(r.ms) v) as total_ms,
    (select count(*) from unnest(r.ms) v where v = 1000) as misses, r.keys, r.ms, r.input, r.hz, r.played_on
  from private.blink_runs r join private.blink_people p on p.id = r.person;
