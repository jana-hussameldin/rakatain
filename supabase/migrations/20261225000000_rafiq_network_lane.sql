-- A second counter for signed-out questions, keyed to a hash of the network
-- address, so new device ids made by a script do not get fresh quota. It counts
-- only its own row: the global cap is taken once, by rafiq_take.
create or replace function public.rafiq_take_lane(p_key text, p_limit int)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  used int;
begin
  if p_key is null or length(p_key) < 8 then
    return jsonb_build_object('allowed', false);
  end if;
  insert into public.ai_usage_daily (user_hash, day, requests) values (p_key, current_date, 1)
  on conflict (user_hash, day) do update set requests = public.ai_usage_daily.requests + 1
  returning requests into used;
  return jsonb_build_object('allowed', used <= p_limit, 'used', used);
end $$;

revoke all on function public.rafiq_take_lane(text, int) from public, anon, authenticated;
grant execute on function public.rafiq_take_lane(text, int) to service_role;

-- One amen per reader per dua, so the count reflects people, not taps.
create table if not exists public.dua_amens (
  dua_id uuid not null references public.dua_requests on delete cascade,
  user_id uuid not null references auth.users on delete cascade,
  at timestamptz not null default now(),
  primary key (dua_id, user_id)
);
alter table public.dua_amens enable row level security;
