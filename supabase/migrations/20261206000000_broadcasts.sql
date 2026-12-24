-- Admins and broadcasts: a reviewed dua or message sent to everyone at once.
-- Everyone can read broadcasts (with or without an account); only the
-- broadcast function writes them, after checking the caller is an admin.

create table public.admins (
  user_id uuid primary key references auth.users on delete cascade,
  added_at timestamptz not null default now()
);
alter table public.admins enable row level security;
-- A signed-in user may learn whether they themselves are an admin, nothing more.
create policy self_admin on public.admins for select to authenticated using (user_id = auth.uid());

create function public.is_admin() returns boolean
  language sql stable security definer set search_path = ''
  as $$ select exists (select 1 from public.admins a where a.user_id = auth.uid()) $$;

create table public.broadcasts (
  id uuid primary key default gen_random_uuid(),
  kind text not null default 'dua' check (kind in ('dua', 'message')),
  title text check (title is null or char_length(title) <= 80),
  body text not null check (char_length(body) between 1 and 1200),
  source text check (source is null or char_length(source) <= 160),
  by_email boolean not null default false,
  created_by uuid references auth.users on delete set null,
  created_at timestamptz not null default now(),
  emailed_count int not null default 0,
  emailed_at timestamptz
);
alter table public.broadcasts enable row level security;
create policy read_broadcasts on public.broadcasts for select to anon, authenticated using (true);
create index broadcasts_recent on public.broadcasts (created_at desc);

-- People who asked not to receive broadcast emails. Owner-managed.
create table public.email_optouts (
  user_id uuid primary key references auth.users on delete cascade,
  at timestamptz not null default now()
);
alter table public.email_optouts enable row level security;
create policy owner_optout on public.email_optouts for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- After the first sign-in, make your own account an admin (replace the email):
--   insert into public.admins (user_id) select id from auth.users where email = 'you@example.com';
