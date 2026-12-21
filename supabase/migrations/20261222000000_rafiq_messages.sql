-- Rafiq's conversation, synced like the rest of the reader's data so the same
-- chat shows on every device signed in to the account. Only its owner can read
-- or change it.
create table if not exists public.rafiq_messages (
  user_id uuid not null references auth.users on delete cascade,
  id text not null,
  mine int not null,
  body text not null,
  ask text,
  rich int not null,
  at bigint not null,
  updated_at bigint not null,
  primary key (user_id, id)
);

alter table public.rafiq_messages enable row level security;

drop policy if exists owner_all on public.rafiq_messages;
create policy owner_all on public.rafiq_messages for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

create index if not exists rafiq_messages_sync_idx on public.rafiq_messages (user_id, updated_at);
