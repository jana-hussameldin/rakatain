-- The backup push subscriptions may belong to an account, so a message for one
-- reader can reach them without OneSignal. Rows without an account still get
-- messages sent to everyone.
alter table public.push_subscriptions add column user_id uuid references auth.users on delete set null;
create index push_subscriptions_user on public.push_subscriptions (user_id) where user_id is not null;
