-- Gender joins the optional questions. Small gender groups are never counted out loud: the dashboard only gets a number at ten people.
alter table private.blink_people add column gender text check (gender in ('Female', 'Male', 'Another gender'));
alter table private.blink_people drop constraint blink_people_check;
alter table private.blink_people add constraint blink_people_check check (age is not null or work is not null or active is not null or gender is not null);

create function pg_temp.swap(d text, a text, b text) returns text language plpgsql as $s$
begin
  if (length(d) - length(replace(d, a, ''))) <> length(a) then raise exception 'expected once: %', a; end if;
  return replace(d, a, b);
end $s$;
do $m$
declare d text;
begin
  d := pg_get_functiondef('public.blink_study(uuid,text,text,text,text,int,text[],int[],text,int)'::regprocedure);
  d := pg_temp.swap(d, 'p_hz integer)', 'p_hz integer, p_gender text default null)');
  d := pg_temp.swap(d, 'and nullif(p_active, '''') is null then', 'and nullif(p_active, '''') is null and nullif(p_gender, '''') is null then');
  d := pg_temp.swap(d, 'active, consent_text)', 'active, gender, consent_text)');
  d := pg_temp.swap(d, 'nullif(p_active, ''''), p_consent)', 'nullif(p_active, ''''), nullif(p_gender, ''''), p_consent)');
  drop function public.blink_study(uuid,text,text,text,text,int,text[],int[],text,int);
  execute d;
  d := pg_get_functiondef('public.blink_dashboard(uuid)'::regprocedure);
  d := pg_temp.swap(d, 'p.active, p.joined_on', 'p.active, p.gender, p.joined_on');
  d := pg_temp.swap(d, 'from f where active is not null group by active)', 'from f where active is not null group by active
      union all select ''gender'', gender, count(*), percentile_cont(0.5) within group (order by reaction) from f where gender is not null group by gender)');
  d := pg_temp.swap(d, '''label'', label, ''n'', c,', '''label'', label, ''n'', case when dim <> ''gender'' or c >= 10 then c end,');
  d := pg_temp.swap(d, '''active'', me.active,', '''active'', me.active, ''gender'', me.gender,');
  execute d;
end $m$;
revoke execute on function public.blink_study(uuid,text,text,text,text,int,text[],int[],text,int,text) from public, authenticated;
grant execute on function public.blink_study(uuid,text,text,text,text,int,text[],int[],text,int,text) to anon;

-- For people who joined before the question existed.
create function public.blink_study_gender(p_study uuid, p_gender text) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  update private.blink_people set gender = p_gender where study_hash = private.hash_token(p_study) and gender is null;
  return public.blink_dashboard(p_study);
end $$;
revoke execute on function public.blink_study_gender(uuid, text) from public, authenticated;
grant execute on function public.blink_study_gender(uuid, text) to anon;

drop view private.blink_study_data;
create view private.blink_study_data with (security_invoker = true) as
  select r.person, p.age, p.gender, p.work, p.active, r.attempt, r.reaction, (select sum(v) from unnest(r.ms) v) as total_ms,
    (select count(*) from unnest(r.ms) v where v = 1000) as misses, r.keys, r.ms, r.input, r.hz, r.played_on
  from private.blink_runs r join private.blink_people p on p.id = r.person;
