-- Before you blink. Lives in the same Supabase project as Hold the light, in its own tables.
-- Nothing public can read these tables. The page only reaches them through the functions granted to anon below.
create table private.blink_scores (
  id uuid primary key default gen_random_uuid(),
  token_hash text not null unique,
  name text not null check (char_length(name) between 1 and 22),
  ms int not null check (ms between 0 and 10000),
  hidden boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index blink_rank on private.blink_scores (ms, updated_at) where not hidden;
alter table private.blink_scores enable row level security;

create table private.blink_feedback (
  id uuid primary key default gen_random_uuid(),
  rating text check (rating in ('Loved it', 'It was alright', 'Not for me')),
  comment text check (char_length(comment) <= 600),
  created_at timestamptz not null default now(),
  check (rating is not null or comment is not null)
);
alter table private.blink_feedback enable row level security;

create table private.blink_enquiries (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 60),
  company text check (char_length(company) <= 80),
  phone text check (phone ~ '^\+?[0-9]{8,15}$'),
  email text check (email ~* '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' and char_length(email) <= 120),
  topics text[] not null default '{}' check (cardinality(topics) <= 6),
  note text check (char_length(note) <= 500),
  consent_text text not null,
  consented_at timestamptz not null default now(),
  alerted_at timestamptz,
  alert_tries int not null default 0,
  alert_error text,
  check (phone is not null or email is not null)
);
alter table private.blink_enquiries enable row level security;

-- Who gets told about an enquiry. Kept here so no one's address sits in the public code.
create table private.blink_recipients (
  email text primary key check (email ~ '^[^@[:space:],]+@[^@[:space:],]+\.[^@[:space:],]+$')
);
alter table private.blink_recipients enable row level security;

create function public.blink_board(p_token uuid default null) returns jsonb
language sql stable security definer set search_path = '' as $$
  with ranked as (
    select row_number() over (order by ms, updated_at) as rank, name, ms, coalesce(token_hash = private.hash_token(p_token), false) as me
    from private.blink_scores where not hidden)
  select jsonb_build_object('total', (select count(*) from ranked),
    'rows', coalesce((select jsonb_agg(jsonb_build_object('rank', rank, 'name', name, 'ms', ms, 'me', me) order by rank)
      from ranked where rank <= 10 or me), '[]'::jsonb))
$$;

-- The total is added up here from the ten rounds and checked against what the game can produce. Best run per browser is kept.
create function public.blink_log(p_token uuid, p_name text, p_keys text[], p_ms int[]) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare n text; total int;
begin
  if p_token is null then raise exception 'token'; end if;
  n := btrim(regexp_replace(regexp_replace(coalesce(p_name, ''), '[[:cntrl:]<>@/\\{}|]', '', 'g'), '\s+', ' ', 'g'));
  if char_length(n) not between 1 and 22 or n ~* '(https?|www\.|\.com|\.sg)' or n ~ '[0-9]([ -]?[0-9]){6,}' then raise exception 'name'; end if;
  if exists (select 1 from private.blocked_words w where regexp_replace(lower(n), '[^[:alnum:]]', '', 'g') like '%' || w.word || '%') then raise exception 'name'; end if;
  if cardinality(p_keys) is distinct from 10 or cardinality(p_ms) is distinct from 10
     or (select count(distinct k) from unnest(p_keys) k where k in ('toast','kopi','mozzie','button','ducks','bus','light','cat','pop')) <> 9
     or exists (select 1 from unnest(p_keys, p_ms) r(k, v) where k is null or v is null or v not between 0 and 1000
       or k not in ('toast','kopi','mozzie','button','ducks','bus','light','cat','pop')
       or (k in ('toast','mozzie','light') and v < 100)
       or (k in ('ducks','cat','pop') and v < 250)
       or (k = 'button' and v not in (0, 1000)))
  then raise exception 'run'; end if;
  if (select count(*) from private.blink_scores where updated_at > now() - interval '1 minute') >= 60 then raise exception 'busy'; end if;
  select sum(v) into total from unnest(p_ms) v;
  insert into private.blink_scores as s (token_hash, name, ms) values (private.hash_token(p_token), n, total)
  on conflict (token_hash) do update set name = excluded.name,
    updated_at = case when excluded.ms < s.ms then now() else s.updated_at end,
    ms = least(s.ms, excluded.ms);
  return public.blink_board(p_token);
end $$;

create function public.blink_remove(p_token uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  delete from private.blink_scores where token_hash = private.hash_token(p_token);
  return public.blink_board(p_token);
end $$;

create function public.blink_feedback(p_rating text, p_comment text) returns boolean
language plpgsql security definer set search_path = '' as $$
declare r text := nullif(btrim(coalesce(p_rating, '')), '');
  k text := nullif(btrim(regexp_replace(coalesce(p_comment, ''), '[<>]', '', 'g')), '');
begin
  if r is null and k is null then raise exception 'empty'; end if;
  if r is not null and r not in ('Loved it', 'It was alright', 'Not for me') then raise exception 'rating'; end if;
  if char_length(k) > 600 then raise exception 'comment'; end if;
  if (select count(*) from private.blink_feedback where created_at > now() - interval '1 minute') >= 30 then raise exception 'busy'; end if;
  insert into private.blink_feedback (rating, comment) values (r, k);
  return true;
end $$;

create function public.blink_enquire(p_name text, p_company text, p_phone text, p_email text, p_topics text[], p_note text, p_consent text) returns boolean
language plpgsql security definer set search_path = '' as $$
declare n text := btrim(regexp_replace(coalesce(p_name, ''), '[[:cntrl:]<>]', '', 'g'));
  c text := nullif(btrim(regexp_replace(coalesce(p_company, ''), '[[:cntrl:]<>]', '', 'g')), '');
  t text := nullif(regexp_replace(coalesce(p_phone, ''), '[^0-9+]', '', 'g'), '');
  e text := nullif(lower(btrim(coalesce(p_email, ''))), '');
  k text := nullif(btrim(regexp_replace(coalesce(p_note, ''), '[<>]', '', 'g')), '');
  s text[] := coalesce(p_topics, '{}');
begin
  if char_length(n) not between 1 and 60 or char_length(c) > 80 then raise exception 'name'; end if;
  if t is null and e is null then raise exception 'contact'; end if;
  if t is not null and t !~ '^\+?[0-9]{8,15}$' then raise exception 'phone'; end if;
  if e is not null and (e !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' or char_length(e) > 120) then raise exception 'email'; end if;
  if char_length(k) > 500 then raise exception 'note'; end if;
  if cardinality(s) > 6 or exists (select 1 from unnest(s) x where x is null or char_length(x) > 60) then raise exception 'topics'; end if;
  if char_length(coalesce(p_consent, '')) not between 10 and 300 then raise exception 'consent'; end if;
  if (select count(*) from private.blink_enquiries where consented_at > now() - interval '1 minute') >= 20 then raise exception 'busy'; end if;
  insert into private.blink_enquiries (name, company, phone, email, topics, note, consent_text) values (n, c, t, e, s, k, p_consent);
  return true;
end $$;

revoke execute on function public.blink_board(uuid), public.blink_log(uuid, text, text[], int[]), public.blink_remove(uuid),
  public.blink_feedback(text, text), public.blink_enquire(text, text, text, text, text[], text, text) from public, authenticated;
grant execute on function public.blink_board(uuid), public.blink_log(uuid, text, text[], int[]), public.blink_remove(uuid),
  public.blink_feedback(text, text), public.blink_enquire(text, text, text, text, text[], text, text) to anon;

-- Hands an enquiry over for emailing exactly once. At most 100 a day.
create function public.blink_claim(p_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare c private.blink_enquiries; team jsonb;
begin
  perform pg_advisory_xact_lock(hashtext('blink'));
  select coalesce(jsonb_agg(email order by email), '[]') into team from private.blink_recipients;
  if jsonb_array_length(team) = 0 then return null; end if;
  select * into c from private.blink_enquiries where id = p_id and alerted_at is null and alert_tries < 5 and consented_at > now() - interval '7 days';
  if not found or (select count(*) from private.blink_enquiries where alerted_at > now() - interval '1 day') >= 100 then return null; end if;
  update private.blink_enquiries set alerted_at = now(), alert_tries = alert_tries + 1, alert_error = null where id = p_id;
  return jsonb_build_object('team', team, 'name', c.name, 'company', c.company, 'phone', c.phone, 'email', c.email, 'topics', c.topics, 'note', c.note);
end $$;
create function public.blink_release(p_id uuid, p_error text) returns void
language sql security definer set search_path = '' as $$
  update private.blink_enquiries set alerted_at = null, alert_error = left(p_error, 300) where id = p_id
$$;
revoke execute on function public.blink_claim(uuid), public.blink_release(uuid, text) from public, anon, authenticated;
grant execute on function public.blink_claim(uuid), public.blink_release(uuid, text) to service_role;

create function private.blink_ask(p_id uuid) returns void
language sql security definer set search_path = '' as $$
  select net.http_post(url := 'https://qjfxvgbdyhhyfgcblmfe.supabase.co/functions/v1/blink-enquiry',
    body := jsonb_build_object('id', p_id), headers := '{"Content-Type":"application/json"}'::jsonb)
$$;
create function private.on_blink_enquiry() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform private.blink_ask(new.id);
  return new;
end $$;
create trigger blink_alert after insert on private.blink_enquiries for each row execute function private.on_blink_enquiry();

-- Tries again every 15 minutes for anything not sent yet.
select cron.schedule('blink-alerts', '*/15 * * * *', $$select private.blink_ask(id) from private.blink_enquiries
  where alerted_at is null and alert_tries < 5 and consented_at between now() - interval '7 days' and now() - interval '2 minutes' limit 20$$);
