-- Circles: a memorial khatma for someone who passed away, or a small group of
-- friends sharing a khatma and a weekly challenge. Rows are read and written by
-- the circles edge function only; members never see each other's identity.
create table public.circles (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('memorial', 'sohba')),
  title text not null check (char_length(title) between 1 and 60),
  honoree text check (char_length(honoree) <= 60),
  invite_code text not null unique,
  round int not null default 1,
  challenge text,
  created_by uuid references auth.users on delete set null,
  created_at timestamptz not null default now()
);
create table public.circle_members (
  circle_id uuid not null references public.circles on delete cascade,
  user_id uuid not null references auth.users on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (circle_id, user_id)
);
create table public.circle_claims (
  circle_id uuid not null references public.circles on delete cascade,
  round int not null,
  juz int not null check (juz between 1 and 30),
  user_id uuid references auth.users on delete set null,
  done boolean not null default false,
  primary key (circle_id, round, juz)
);
create index circle_members_user on public.circle_members (user_id);

alter table public.circles enable row level security;
alter table public.circle_members enable row level security;
alter table public.circle_claims enable row level security;

-- One holder per juz per round; the round moves on once all thirty are read.
create function public.circle_claim(p_user uuid, p_circle uuid, p_juz int) returns boolean language plpgsql security definer set search_path = '' as $$
declare r int;
begin
  if not exists (select 1 from public.circle_members m where m.circle_id = p_circle and m.user_id = p_user) then
    raise exception 'not a member';
  end if;
  select round into r from public.circles where id = p_circle for update;
  insert into public.circle_claims (circle_id, round, juz, user_id) values (p_circle, r, p_juz, p_user) on conflict do nothing;
  return found;
end $$;

create function public.circle_done(p_user uuid, p_circle uuid, p_juz int) returns int language plpgsql security definer set search_path = '' as $$
declare r int; left_count int;
begin
  select round into r from public.circles where id = p_circle for update;
  update public.circle_claims set done = true
    where circle_id = p_circle and round = r and juz = p_juz and user_id = p_user;
  if not found then raise exception 'not yours'; end if;
  select 30 - count(*) into left_count from public.circle_claims where circle_id = p_circle and round = r and done;
  if left_count = 0 then
    update public.circles set round = r + 1 where id = p_circle;
  end if;
  return r;
end $$;

revoke all on function public.circle_claim(uuid, uuid, int) from public, anon, authenticated;
revoke all on function public.circle_done(uuid, uuid, int) from public, anon, authenticated;

insert into public.feature_flags (key, enabled) values ('circles', true) on conflict (key) do nothing;
