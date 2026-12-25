-- Two more optional questions, a version on every run, and a tally that lists players without ranking them.
alter table private.blink_people
  add column games text check (games in ('Hardly ever', 'Some weeks', 'Most weeks', 'Most days')),
  add column played_before text check (played_before in ('No', 'Yes'));
alter table private.blink_people drop constraint blink_people_check;
alter table private.blink_people add constraint blink_people_check check (coalesce(age, work, active, gender, games) is not null);
alter table private.blink_runs add column version text check (version ~ '^[0-9]+\.[0-9]+$');

create function pg_temp.swap(d text, a text, b text) returns text language plpgsql as $s$
begin
  if (length(d) - length(replace(d, a, ''))) <> length(a) then raise exception 'expected once: %', a; end if;
  return replace(d, a, b);
end $s$;
do $m$
declare d text;
begin
  d := pg_get_functiondef('public.blink_study(uuid,text,text,text,text,int,text[],int[],text,int,text,text,int,int,text)'::regprocedure);
  d := pg_temp.swap(d, 'p_sleep text DEFAULT NULL::text)', 'p_sleep text default null, p_games text default null, p_before text default null, p_version text default null)');
  d := pg_temp.swap(d, 'and nullif(p_gender, '''') is null then', 'and nullif(p_gender, '''') is null and nullif(p_games, '''') is null then');
  d := pg_temp.swap(d, 'active, gender, consent_text)', 'active, gender, games, played_before, consent_text)');
  d := pg_temp.swap(d, 'nullif(p_gender, ''''), p_consent)', 'nullif(p_gender, ''''), nullif(p_games, ''''), nullif(p_before, ''''), p_consent)');
  d := pg_temp.swap(d, 'price_low, price_high, sleep)', 'price_low, price_high, sleep, version)');
  d := pg_temp.swap(d, 'nullif(p_sleep, ''''))', 'nullif(p_sleep, ''''), nullif(p_version, ''''))');
  drop function public.blink_study(uuid,text,text,text,text,int,text[],int[],text,int,text,text,int,int,text);
  execute d;
  d := pg_get_functiondef('public.blink_dashboard(uuid)'::regprocedure);
  d := pg_temp.swap(d, 'p.gender, p.joined_on', 'p.gender, p.games, p.joined_on');
  d := pg_temp.swap(d, 'from f where sleep is not null group by sleep)', 'from f where sleep is not null group by sleep
      union all select ''games'', games, count(*), percentile_cont(0.5) within group (order by reaction) from f where games is not null group by games)');
  d := pg_temp.swap(d, '''gender'', me.gender,', '''gender'', me.gender, ''games'', me.games, ''before'', me.played_before,');
  execute d;
end $m$;
revoke execute on function public.blink_study(uuid,text,text,text,text,int,text[],int[],text,int,text,text,int,int,text,text,text,text) from public, authenticated;
grant execute on function public.blink_study(uuid,text,text,text,text,int,text[],int[],text,int,text,text,int,int,text,text,text,text) to anon;

-- For people who joined before a question existed. Fills a blank once and never changes an answer.
create function public.blink_study_answer(p_study uuid, p_question text, p_answer text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare h text := private.hash_token(p_study);
begin
  if p_question = 'gender' then update private.blink_people set gender = p_answer where study_hash = h and gender is null;
  elsif p_question = 'games' then update private.blink_people set games = p_answer where study_hash = h and games is null;
  elsif p_question = 'before' then update private.blink_people set played_before = p_answer where study_hash = h and played_before is null;
  else raise exception 'question'; end if;
  return public.blink_dashboard(p_study);
end $$;
revoke execute on function public.blink_study_answer(uuid, text, text) from public, authenticated;
grant execute on function public.blink_study_answer(uuid, text, text) to anon;

-- The tally: the ten newest names plus your own. Not a ranking.
create or replace function public.blink_board(p_token uuid default null) returns jsonb
language sql stable security definer set search_path = '' as $$
  with seen as (
    select row_number() over (order by updated_at desc) as n, name, ms, coalesce(token_hash = private.hash_token(p_token), false) as me
    from private.blink_scores where not hidden)
  select jsonb_build_object('total', (select count(*) from seen),
    'rows', coalesce((select jsonb_agg(jsonb_build_object('rank', '', 'name', name, 'ms', ms, 'me', me) order by n)
      from seen where n <= 10 or me), '[]'::jsonb))
$$;

drop view private.blink_study_data;
create view private.blink_study_data with (security_invoker = true) as
  select r.person, r.version, r.attempt, p.played_before, p.age, p.gender, p.work, p.active, p.games, r.sleep, r.input, r.hz,
    r.cat_wording, r.price_high - r.price_low as price_gap, r.reaction, (select sum(v) from unnest(r.ms) v) as total_ms,
    r.ms[array_position(r.keys, 'toast')] as toast, r.ms[array_position(r.keys, 'mozzie')] as mozzie, r.ms[array_position(r.keys, 'light')] as light,
    r.ms[array_position(r.keys, 'button')] as button, r.ms[array_position(r.keys, 'kopi')] as kopi, r.ms[array_position(r.keys, 'bus')] as bus,
    r.ms[array_position(r.keys, 'ducks')] as ducks, r.ms[array_position(r.keys, 'cat')] as cat, r.ms[array_position(r.keys, 'pop')] as pop,
    r.ms[array_position(r.keys, 'durian')] as durian, array_to_string(r.keys, ' ') as round_order, r.played_on
  from private.blink_runs r join private.blink_people p on p.id = r.person;
