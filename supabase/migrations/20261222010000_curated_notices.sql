-- Reminders an admin adds from the app: a dua or a line that joins the daily
-- companion notices at a moment of the day, for a Hijri month, a range of
-- dates, or always, on a rhythm of every few days. It can come in addition to
-- that moment's usual notice, take its place, or (an empty "skip") hold it
-- back on its days.
--
-- Everyone may read the active rows, without who wrote them: they are the
-- notices every device plans. Nobody writes the table directly; the functions
-- below do, and only for an admin. Inactive rows are seen only by admins,
-- through curated_list().

create table if not exists public.curated_notices (
  id uuid primary key default gen_random_uuid(),
  title text check (title is null or char_length(title) <= 80),
  body text not null default '' check (char_length(body) <= 700),
  source text check (source is null or char_length(source) <= 160),
  slot text not null check (slot in ('morning', 'midday', 'noon', 'evening', 'maghrib', 'night', 'lastThird')),
  mode text not null default 'add' check (mode in ('add', 'replace', 'skip')),
  every_days int not null default 14 check (every_days between 1 and 60),
  hijri_month int check (hijri_month between 1 and 12),
  starts_on date,
  ends_on date,
  active boolean not null default true,
  created_by uuid references auth.users on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (ends_on is null or starts_on is null or ends_on >= starts_on),
  check (mode = 'skip' or char_length(btrim(body)) >= 1)
);

alter table public.curated_notices enable row level security;

drop policy if exists read_active on public.curated_notices;
create policy read_active on public.curated_notices for select to anon, authenticated using (active);

-- Who wrote a row and when stay with the admin: the app reads only the
-- columns it plans from.
revoke all on public.curated_notices from anon, authenticated;
grant select (id, title, body, source, slot, mode, every_days, hijri_month, starts_on, ends_on, active)
  on public.curated_notices to anon, authenticated;

-- The same for broadcasts: who sent one, to whom, and the email counts are
-- not for every reader.
revoke all on public.broadcasts from anon, authenticated;
grant select (id, kind, title, body, source, created_at) on public.broadcasts to anon, authenticated;

create index if not exists curated_notices_active on public.curated_notices (active, updated_at desc);

-- Every row, active or not, for the admin screen.
create or replace function public.curated_list()
returns setof public.curated_notices language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'forbidden' using errcode = '42501'; end if;
  return query select * from public.curated_notices order by updated_at desc limit 500;
end $$;

-- Creates or updates one row. The checks on the table hold the shape; this
-- holds who may write.
create or replace function public.curated_save(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  row_id uuid;
begin
  if not public.is_admin() then raise exception 'forbidden' using errcode = '42501'; end if;
  row_id := nullif(p->>'id', '')::uuid;
  if row_id is null then
    insert into public.curated_notices (title, body, source, slot, mode, every_days, hijri_month, starts_on, ends_on, active, created_by)
    values (
      nullif(btrim(p->>'title'), ''),
      coalesce(btrim(p->>'body'), ''),
      nullif(btrim(p->>'source'), ''),
      p->>'slot',
      coalesce(p->>'mode', 'add'),
      coalesce((p->>'every_days')::int, 14),
      nullif(p->>'hijri_month', '')::int,
      nullif(p->>'starts_on', '')::date,
      nullif(p->>'ends_on', '')::date,
      coalesce((p->>'active')::boolean, true),
      auth.uid()
    )
    returning id into row_id;
  else
    update public.curated_notices set
      title = nullif(btrim(p->>'title'), ''),
      body = coalesce(btrim(p->>'body'), ''),
      source = nullif(btrim(p->>'source'), ''),
      slot = p->>'slot',
      mode = coalesce(p->>'mode', 'add'),
      every_days = coalesce((p->>'every_days')::int, 14),
      hijri_month = nullif(p->>'hijri_month', '')::int,
      starts_on = nullif(p->>'starts_on', '')::date,
      ends_on = nullif(p->>'ends_on', '')::date,
      active = coalesce((p->>'active')::boolean, true),
      updated_at = now()
    where id = row_id;
    if not found then raise exception 'not found' using errcode = 'P0002'; end if;
  end if;
  return row_id;
end $$;

create or replace function public.curated_delete(p_id uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'forbidden' using errcode = '42501'; end if;
  delete from public.curated_notices where id = p_id;
  return found;
end $$;

revoke all on function public.curated_list() from public, anon;
revoke all on function public.curated_save(jsonb) from public, anon;
revoke all on function public.curated_delete(uuid) from public, anon;
grant execute on function public.curated_list() to authenticated;
grant execute on function public.curated_save(jsonb) to authenticated;
grant execute on function public.curated_delete(uuid) to authenticated;
