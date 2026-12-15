-- What the admin dashboard reads: who opened the app on which day, who has
-- notifications on, and whether each broadcast reached the push service.
-- Readers write only their own rows, through the two functions below.

create table public.daily_active (
  user_id uuid not null references auth.users on delete cascade,
  day date not null,
  platform text not null default 'web' check (char_length(platform) <= 16),
  opens int not null default 1,
  primary key (user_id, day)
);
alter table public.daily_active enable row level security;
create index daily_active_day on public.daily_active (day);

create table public.push_status (
  user_id uuid primary key references auth.users on delete cascade,
  enabled boolean not null,
  platform text not null default 'web' check (char_length(platform) <= 16),
  updated_at timestamptz not null default now()
);
alter table public.push_status enable row level security;

alter table public.broadcasts add column push_status text;

create function public.mark_active(p_platform text, p_push boolean)
  returns void language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := auth.uid();
  tag text := left(coalesce(p_platform, 'web'), 16);
begin
  if me is null then return; end if;
  insert into public.daily_active (user_id, day, platform)
    values (me, (now() at time zone 'Africa/Cairo')::date, tag)
    on conflict (user_id, day) do update set opens = public.daily_active.opens + 1, platform = excluded.platform;
  if p_push is not null then
    insert into public.push_status (user_id, enabled, platform) values (me, p_push, tag)
      on conflict (user_id) do update set enabled = excluded.enabled, platform = excluded.platform, updated_at = now();
  end if;
end $$;
revoke all on function public.mark_active(text, boolean) from public, anon;
grant execute on function public.mark_active(text, boolean) to authenticated;

create function public.admin_stats()
  returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  today date := (now() at time zone 'Africa/Cairo')::date;
  since_ms bigint := (extract(epoch from now() - interval '30 days') * 1000)::bigint;
  result jsonb;
begin
  if not public.is_admin() then raise exception 'forbidden' using errcode = '42501'; end if;

  select jsonb_build_object(
    'accounts', (select count(*) from auth.users),
    'new_7', (select count(*) from auth.users where created_at >= now() - interval '7 days'),
    'new_30', (select count(*) from auth.users where created_at >= now() - interval '30 days'),
    'active_1', (select count(*) from public.daily_active where day = today),
    'active_7', (select count(distinct user_id) from public.daily_active where day > today - 7),
    'active_30', (select count(distinct user_id) from public.daily_active where day > today - 30),
    'opens_30', (select coalesce(sum(opens), 0) from public.daily_active where day > today - 30),
    'push_on', (select count(*) from public.push_status where enabled),
    'push_off', (select count(*) from public.push_status where not enabled),
    'push_devices', (select count(*) from public.push_subscriptions),
    'platforms', (
      select coalesce(jsonb_object_agg(platform, n), '{}'::jsonb)
      from (select platform, count(distinct user_id) n from public.daily_active where day > today - 30 group by platform) p
    ),
    'days', (
      select coalesce(jsonb_agg(jsonb_build_object('day', d.day, 'active', coalesce(a.n, 0), 'joined', coalesce(j.n, 0)) order by d.day), '[]'::jsonb)
      from (select g::date as day from generate_series(today - 13, today, interval '1 day') g) d
      left join (select day, count(*) n from public.daily_active group by day) a on a.day = d.day
      left join (
        select (created_at at time zone 'Africa/Cairo')::date as day, count(*) n from auth.users group by 1
      ) j on j.day = d.day
    ),
    'features', jsonb_build_object(
      'prayers', (select count(*) from public.prayer_logs where updated_at >= since_ms),
      'reading', (select count(*) from public.read_positions where updated_at >= since_ms),
      'adhkar', (select count(*) from public.adhkar_sessions where updated_at >= since_ms),
      'habits', (select count(*) from public.habit_days where updated_at >= since_ms),
      'hifz', (select count(*) from public.hifz_reviews where updated_at >= since_ms),
      'notes', (select count(*) from public.notes where updated_at >= since_ms)
    ),
    'broadcasts_total', (select count(*) from public.broadcasts),
    'broadcasts', (
      select coalesce(jsonb_agg(b order by b.created_at desc), '[]'::jsonb)
      from (
        select br.id, br.kind, br.title, br.body, br.created_at, br.push_status, br.emailed_count, u.email as to_email
        from public.broadcasts br left join auth.users u on u.id = br.to_user
        order by br.created_at desc limit 40
      ) b
    )
  ) into result;
  return result;
end $$;
revoke all on function public.admin_stats() from public, anon;
grant execute on function public.admin_stats() to authenticated;
