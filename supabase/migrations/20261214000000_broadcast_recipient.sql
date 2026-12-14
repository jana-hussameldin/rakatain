-- A broadcast may go to one reader instead of everyone. Readers see the ones
-- sent to all and the ones sent to them, never someone else's.
alter table public.broadcasts add column to_user uuid references auth.users on delete cascade;

drop policy read_broadcasts on public.broadcasts;
create policy read_broadcasts on public.broadcasts for select to anon, authenticated
  using (to_user is null or to_user = auth.uid());

create index broadcasts_to_user on public.broadcasts (to_user) where to_user is not null;
