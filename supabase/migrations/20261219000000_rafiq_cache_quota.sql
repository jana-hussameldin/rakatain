-- Rafiq's free path, kept in the database.
--
-- The answer cache reuses public.ai_cache, which already holds one jsonb reply
-- per key: the key is a hash of the normalised question, the cache version, the
-- app map and the tier, and the reply is the parsed answer the app draws. Only
-- general questions are cached; anything that carries the reader's own day is
-- answered fresh, because that answer is nobody else's.
--
-- This migration adds what was missing:
--   rafiq_misses   every question the cache did not hold, so the rule set grows
--                  from real traffic instead of from guesses
--   rafiq_daily    one row per day for the global spend cap
--   rafiq_take     the per-user quota (keyed to the auth user id) and the global
--                  cap, taken in one call so a burst cannot slip between them
--   rafiq_log_miss the upsert behind rafiq_misses
--
-- All of it is written by the endpoint with the service role key: RLS is on and
-- no policy grants anyone else access.

create table if not exists public.rafiq_misses (
  text text primary key,
  count int not null default 1,
  answered boolean not null default false,
  first_seen timestamptz not null default now(),
  last_seen timestamptz not null default now()
);

alter table public.rafiq_misses enable row level security;

create table if not exists public.rafiq_daily (
  day date primary key,
  model_calls int not null default 0,
  updated_at timestamptz not null default now()
);

alter table public.rafiq_daily enable row level security;

-- One question, one unit. The user row is counted first so a reader who is over
-- their own limit never touches the global counter; the global cap is checked
-- under a row lock so two requests cannot both take the last unit.
create or replace function public.rafiq_take(p_user text, p_user_limit int, p_global_limit int)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  used int;
  calls int;
begin
  if p_user is null or length(p_user) < 8 then
    return jsonb_build_object('allowed', false, 'reason', 'user');
  end if;

  insert into public.rafiq_daily (day) values (current_date) on conflict (day) do nothing;
  select model_calls into calls from public.rafiq_daily where day = current_date for update;
  if calls >= p_global_limit then
    return jsonb_build_object('allowed', false, 'reason', 'global', 'used', calls);
  end if;

  insert into public.ai_usage_daily (user_hash, day, requests) values (p_user, current_date, 1)
  on conflict (user_hash, day) do update set requests = public.ai_usage_daily.requests + 1
  returning requests into used;
  if used > p_user_limit then
    return jsonb_build_object('allowed', false, 'reason', 'user', 'used', used);
  end if;

  update public.rafiq_daily set model_calls = model_calls + 1, updated_at = now() where day = current_date;
  return jsonb_build_object('allowed', true, 'used', used, 'global', calls + 1);
end $$;

-- A question is one row: how often it was asked, when it was last asked, and
-- whether a model ever answered it. `answered` only ever turns on, so a row that
-- once got an answer keeps it even if a later attempt failed.
create or replace function public.rafiq_log_miss(p_text text, p_answered boolean)
returns void language sql security definer set search_path = '' as $$
  insert into public.rafiq_misses (text, count, answered, last_seen)
  values (left(p_text, 400), 1, coalesce(p_answered, false), now())
  on conflict (text) do update
    set count = public.rafiq_misses.count + 1,
        answered = public.rafiq_misses.answered or excluded.answered,
        last_seen = now();
$$;

revoke all on function public.rafiq_take(text, int, int) from public, anon, authenticated;
revoke all on function public.rafiq_log_miss(text, boolean) from public, anon, authenticated;
grant execute on function public.rafiq_take(text, int, int) to service_role;
grant execute on function public.rafiq_log_miss(text, boolean) to service_role;
