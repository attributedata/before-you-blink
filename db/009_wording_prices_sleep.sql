-- Which wording the cat round used, the two durian prices, and last night's sleep. All belong to a run, not a person.
alter table private.blink_runs
  add column cat_wording text check (cat_wording in ('not', 'do')),
  add column price_low int check (price_low between 1 and 99),
  add column price_high int check (price_high between 1 and 99),
  add column sleep text check (sleep in ('Under 5 hours', '5 to 6 hours', '7 to 8 hours', '9 hours or more')),
  add constraint blink_runs_prices check (price_low is null or price_low < price_high);

create function pg_temp.swap(d text, a text, b text) returns text language plpgsql as $s$
begin
  if (length(d) - length(replace(d, a, ''))) <> length(a) then raise exception 'expected once: %', a; end if;
  return replace(d, a, b);
end $s$;
do $m$
declare d text;
begin
  d := pg_get_functiondef('public.blink_study(uuid,text,text,text,text,int,text[],int[],text,int,text)'::regprocedure);
  d := pg_temp.swap(d, 'p_gender text DEFAULT NULL::text)', 'p_gender text default null, p_wording text default null, p_low int default null, p_high int default null, p_sleep text default null)');
  d := pg_temp.swap(d, 'keys, ms, reaction, input, hz)', 'keys, ms, reaction, input, hz, cat_wording, price_low, price_high, sleep)');
  d := pg_temp.swap(d, 'p_input, p_hz)', 'p_input, p_hz, nullif(p_wording, ''''), p_low, p_high, nullif(p_sleep, ''''))');
  drop function public.blink_study(uuid,text,text,text,text,int,text[],int[],text,int,text);
  execute d;
  d := pg_get_functiondef('public.blink_dashboard(uuid)'::regprocedure);
  d := pg_temp.swap(d, 'x.reaction, x.keys, x.ms', 'x.reaction, x.sleep, x.keys, x.ms');
  d := pg_temp.swap(d, 'from f where gender is not null group by gender)', 'from f where gender is not null group by gender
      union all select ''sleep'', sleep, count(*), percentile_cont(0.5) within group (order by reaction) from f where sleep is not null group by sleep)');
  d := pg_temp.swap(d, '''gender'', me.gender,', '''gender'', me.gender, ''sleep'', (select sleep from f where id = me.id),');
  execute d;
end $m$;
revoke execute on function public.blink_study(uuid,text,text,text,text,int,text[],int[],text,int,text,text,int,int,text) from public, authenticated;
grant execute on function public.blink_study(uuid,text,text,text,text,int,text[],int[],text,int,text,text,int,int,text) to anon;

drop view private.blink_study_data;
create view private.blink_study_data with (security_invoker = true) as
  select r.person, p.age, p.gender, p.work, p.active, r.attempt, r.sleep, r.cat_wording, r.ms[array_position(r.keys, 'cat')] as cat_ms,
    r.price_high - r.price_low as price_gap, r.ms[array_position(r.keys, 'durian')] as durian_ms, r.reaction,
    (select sum(v) from unnest(r.ms) v) as total_ms, (select count(*) from unnest(r.ms) v where v = 1000) as misses,
    r.price_low, r.price_high, r.keys, r.ms, r.input, r.hz, r.played_on
  from private.blink_runs r join private.blink_people p on p.id = r.person;
