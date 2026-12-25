-- The backup push sends only the reminder kinds the reader turned on. Every
-- browser starts on the essentials: one dhikr reminder.
alter table public.push_subscriptions add column if not exists kinds text[] not null default '{dhikr}';
update public.push_subscriptions set kinds = '{dhikr}';
