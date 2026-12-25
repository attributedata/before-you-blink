-- Ten different games: Durian replaces the repeated round. Pages opened before the change can still send a repeat for a short while.
create function private.blink_ok(p_keys text[], p_ms int[]) returns boolean
language sql stable set search_path = '' as $$
  select cardinality(p_keys) = 10 and cardinality(p_ms) = 10
    and (select count(distinct k) from unnest(p_keys) k) >= case when now() < '2026-12-25 16:00+08' then 9 else 10 end
    and not exists (select 1 from unnest(p_keys, p_ms) r(k, v) where k is null or v is null or v not between 0 and 1000
      or k not in ('toast','kopi','mozzie','button','ducks','bus','light','cat','pop','durian')
      or (k in ('toast','mozzie','light') and v < 100) or (k in ('ducks','cat','pop','durian') and v < 250) or (k = 'button' and v not in (0, 1000)))
$$;

create or replace function public.blink_log(p_token uuid, p_name text, p_keys text[], p_ms int[]) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare n text; total int;
begin
  if p_token is null then raise exception 'token'; end if;
  n := btrim(regexp_replace(regexp_replace(coalesce(p_name, ''), '[[:cntrl:]<>@/\\{}|]', '', 'g'), '\s+', ' ', 'g'));
  if char_length(n) not between 1 and 22 or n ~* '(https?|www\.|\.com|\.sg)' or n ~ '[0-9]([ -]?[0-9]){6,}' then raise exception 'name'; end if;
  if exists (select 1 from private.blocked_words w where regexp_replace(lower(n), '[^[:alnum:]]', '', 'g') like '%' || w.word || '%') then raise exception 'name'; end if;
  if private.blink_ok(p_keys, p_ms) is not true then raise exception 'run'; end if;
  if (select count(*) from private.blink_scores where updated_at > now() - interval '1 minute') >= 60 then raise exception 'busy'; end if;
  select sum(v) into total from unnest(p_ms) v;
  insert into private.blink_scores as s (token_hash, name, ms) values (private.hash_token(p_token), n, total)
  on conflict (token_hash) do update set name = excluded.name,
    updated_at = case when excluded.ms < s.ms then now() else s.updated_at end,
    ms = least(s.ms, excluded.ms);
  return public.blink_board(p_token);
end $$;

create or replace function public.blink_study(p_study uuid, p_age text, p_work text, p_active text, p_consent text,
  p_attempt int, p_keys text[], p_ms int[], p_input text, p_hz int) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare who uuid; h text := private.hash_token(p_study);
begin
  if p_study is null then raise exception 'token'; end if;
  if private.blink_ok(p_keys, p_ms) is not true then raise exception 'run'; end if;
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

-- The dashboard, for people in the study. Group results stay null until ten people are behind them.
-- Everyone is compared on their earliest run, so practice doesn't tilt it.
create function public.blink_dashboard(p_study uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare me private.blink_people; mine int; n int; r jsonb;
begin
  select * into me from private.blink_people where study_hash = private.hash_token(p_study);
  if not found then return jsonb_build_object('in', false, 'people', (select count(*) from private.blink_people)); end if;
  select reaction into mine from private.blink_runs where person = me.id and reaction is not null order by attempt limit 1;
  with f as materialized (select distinct on (p.id) p.id, p.age, p.work, p.active, p.joined_on, x.reaction, x.keys, x.ms
      from private.blink_people p join private.blink_runs x on x.person = p.id where x.reaction is not null order by p.id, x.attempt),
    g as (select 'age' as dim, age as label, count(*) as c, percentile_cont(0.5) within group (order by reaction) as mid from f where age is not null group by age
      union all select 'work', work, count(*), percentile_cont(0.5) within group (order by reaction) from f where work is not null group by work
      union all select 'active', active, count(*), percentile_cont(0.5) within group (order by reaction) from f where active is not null group by active),
    rounds as (select k, percentile_cont(0.5) within group (order by v) filter (where v < 1000) as mid, count(distinct id) as c, avg((v = 1000)::int) as missed
      from f, unnest(f.keys, f.ms) u(k, v) group by k),
    own as (select k, percentile_cont(0.5) within group (order by v) filter (where v < 1000) as mid from private.blink_runs x, unnest(x.keys, x.ms) u(k, v) where x.person = me.id group by k),
    days as (select d, (select count(*) from f where joined_on <= d) as c, (select percentile_cont(0.5) within group (order by reaction) from f where joined_on <= d) as mid
      from (select distinct joined_on as d from f order by d desc limit 60) q)
  select (select count(*) from f), jsonb_build_object('in', true,
    'people', (select count(*) from f), 'runs', (select count(*) from private.blink_runs),
    'me', jsonb_build_object('age', me.age, 'work', me.work, 'active', me.active, 'first', mine,
      'runs', (select coalesce(jsonb_agg(jsonb_build_object('attempt', attempt, 'ms', reaction) order by attempt), '[]') from private.blink_runs where person = me.id and reaction is not null)),
    'groups', (select coalesce(jsonb_agg(jsonb_build_object('dim', dim, 'label', label, 'n', c, 'ms', case when c >= 10 then round(mid::numeric) end)), '[]') from g),
    'games', (select jsonb_agg(jsonb_build_object('k', o.k, 'me', round(o.mid::numeric), 'ms', case when s.c >= 10 then round(s.mid::numeric) end, 'missed', case when s.c >= 10 then round(100 * s.missed) end))
      from own o left join rounds s using (k)),
    'days', (select coalesce(jsonb_agg(jsonb_build_object('d', d, 'n', c, 'ms', case when c >= 10 then round(mid::numeric) end) order by d), '[]') from days))
    into n, r;
  if n >= 10 then
    r := r || (select jsonb_build_object('all', round((percentile_cont(0.5) within group (order by reaction))::numeric),
        'quicker', case when mine is not null then round(100.0 * count(*) filter (where reaction > mine) / greatest(count(*) - 1, 1)) end)
      from (select distinct on (person) reaction from private.blink_runs where reaction is not null order by person, attempt) q)
      || jsonb_build_object('spread', (select jsonb_agg(jsonb_build_object('from', b, 'n', c) order by b) from
        (select least(greatest(reaction / 50 * 50, 100), 600) as b, count(*) as c from
          (select distinct on (person) reaction from private.blink_runs where reaction is not null order by person, attempt) q group by 1) z));
  end if;
  return r;
end $$;
revoke execute on function public.blink_dashboard(uuid) from public, authenticated;
grant execute on function public.blink_dashboard(uuid) to anon;
