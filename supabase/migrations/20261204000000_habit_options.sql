-- Habits picked from the catalogue or written by the user, with a daily
-- amount and a chosen length. Existing rows keep working: every column is
-- optional and the app falls back to a 40-day daily check.
alter table public.habit_runs add column if not exists habit_key text;
alter table public.habit_runs add column if not exists unit text check (unit is null or unit in ('once', 'count', 'pages'));
alter table public.habit_runs add column if not exists target int check (target is null or target between 1 and 100000);
alter table public.habit_runs add column if not exists days int check (days is null or days between 1 and 365);
alter table public.habit_days add column if not exists count int check (count is null or count between 0 and 100000);
