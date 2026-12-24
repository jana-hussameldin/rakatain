-- Browsers subscribed to gentle reminders. Written only by the push-subscribe
-- function; nobody reads it from the app.
create table public.push_subscriptions (
  endpoint text primary key check (char_length(endpoint) <= 1000),
  p256dh text not null check (char_length(p256dh) <= 200),
  auth text not null check (char_length(auth) <= 100),
  time_zone text not null default 'Africa/Cairo' check (char_length(time_zone) <= 64),
  last_slot text,
  failures int not null default 0,
  created_at timestamptz not null default now()
);
alter table public.push_subscriptions enable row level security;

-- Every half hour, ask push-nudge to send whatever reminder is due. Needs the
-- pg_cron and pg_net extensions; replace the project ref and the secret:
--
--   select cron.schedule('push-nudge', '*/30 * * * *', $$
--     select net.http_post(
--       url := 'https://<project-ref>.supabase.co/functions/v1/push-nudge',
--       headers := jsonb_build_object('x-cron-secret', '<PUSH_CRON_SECRET>')
--     )
--   $$);
