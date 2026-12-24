-- Default deny: row level security is on for every table, and each table only
-- gets the policies listed here. Writes to shared tables go through functions.

-- User data mirrored from the device. Primary key (user_id, id) keeps client
-- retries idempotent; `updated_at` is the client clock used for last-write-wins.
create table public.profiles (user_id uuid not null references auth.users on delete cascade, id text not null, kind text not null check (kind in ('adult')), name text, gender text, birth_year int, avatar text, knows_letters int, memorized text, daily_limit int, updated_at bigint not null, primary key (user_id, id));
create table public.intake_answers (user_id uuid not null references auth.users on delete cascade, id text not null, profile_id text, part text not null, question int not null, answer text not null, updated_at bigint not null, primary key (user_id, id));
create table public.habit_runs (user_id uuid not null references auth.users on delete cascade, id text not null, profile_id text, title text not null, kind text not null, reference text, reason text, small_version text, reminder_minutes int, started_on text not null, state text not null, updated_at bigint not null, primary key (user_id, id));
create table public.habit_days (user_id uuid not null references auth.users on delete cascade, id text not null, run_id text not null, date text not null, state text not null, updated_at bigint not null, primary key (user_id, id));
create table public.prayer_logs (user_id uuid not null references auth.users on delete cascade, id text not null, profile_id text not null, date text not null, prayer int not null check (prayer between 0 and 4), state text not null, updated_at bigint not null, primary key (user_id, id));
create table public.read_positions (user_id uuid not null references auth.users on delete cascade, id text not null, surah int not null, ayah int not null, page int not null, updated_at bigint not null, primary key (user_id, id));
create table public.bookmarks (user_id uuid not null references auth.users on delete cascade, id text not null, surah int not null, ayah int not null, updated_at bigint not null, primary key (user_id, id));
create table public.notes (user_id uuid not null references auth.users on delete cascade, id text not null, surah int not null, ayah int not null, body text not null, updated_at bigint not null, primary key (user_id, id));
create table public.khatma_plans (user_id uuid not null references auth.users on delete cascade, id text not null, started_on text not null, total_days int not null, pages_read int not null, updated_at bigint not null, primary key (user_id, id));
create table public.hifz_items (user_id uuid not null references auth.users on delete cascade, id text not null, surah int not null, ayah int not null, stage int not null, misses int not null, due_on text not null, learned_on text, updated_at bigint not null, primary key (user_id, id));
create table public.hifz_reviews (user_id uuid not null references auth.users on delete cascade, id text not null, item_id text not null, correct int not null, source text not null, at bigint not null, updated_at bigint not null, primary key (user_id, id));
create table public.adhkar_sessions (user_id uuid not null references auth.users on delete cascade, id text not null, category text not null, date text not null, counts text not null, updated_at bigint not null, primary key (user_id, id));
create table public.events (user_id uuid not null references auth.users on delete cascade, id text not null, kind text not null, ref text, amount int not null, at bigint not null, updated_at bigint not null, primary key (user_id, id));

do $$
declare t text;
begin
  foreach t in array array['profiles','intake_answers','habit_runs','habit_days','prayer_logs','read_positions','bookmarks','notes','khatma_plans','hifz_items','hifz_reviews','adhkar_sessions','events'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy owner_all on public.%I for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid())', t);
    execute format('create index %I on public.%I (user_id, updated_at)', t || '_sync_idx', t);
  end loop;
end $$;

-- Reviewed content. Readable by anyone once approved; written only by reviewers
-- through the dashboard or the service role.
create table public.prayer_places (id uuid primary key default gen_random_uuid(), name text not null, kind text not null, note text, lat double precision not null, lng double precision not null, status text not null default 'pending', created_at timestamptz not null default now());
create table public.audio_lessons (id uuid primary key default gen_random_uuid(), title text not null, subtitle text, url text not null, rights_note text not null, status text not null default 'pending', created_at timestamptz not null default now());
create table public.charities (id uuid primary key default gen_random_uuid(), name text not null, category text, url text not null, reviewed_on text, status text not null default 'pending', created_at timestamptz not null default now());
create table public.maqraa_teachers (id uuid primary key default gen_random_uuid(), name text not null, note text, status text not null default 'pending', created_at timestamptz not null default now());
create table public.published_answers (id uuid primary key default gen_random_uuid(), topic text, question text not null, answer text not null, source text not null, status text not null default 'pending', created_at timestamptz not null default now());
create table public.dua_requests (id uuid primary key default gen_random_uuid(), body text not null, amen_count int not null default 0, status text not null default 'pending', created_at timestamptz not null default now());

do $$
declare t text;
begin
  foreach t in array array['prayer_places','audio_lessons','charities','maqraa_teachers','published_answers','dua_requests'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format($p$create policy read_approved on public.%I for select to anon, authenticated using (status = 'approved')$p$, t);
  end loop;
end $$;

-- Content suggestions: their author can see them, reviewers work through the dashboard.
create table public.submissions (id uuid primary key default gen_random_uuid(), user_id uuid references auth.users on delete set null, kind text not null, body text not null, source text, status text not null default 'pending', created_at timestamptz not null default now());
alter table public.submissions enable row level security;
create policy own_submissions on public.submissions for select to authenticated using (user_id = auth.uid());

-- Questions to scholars. The asker reads only their own; scholars never receive identity.
create table public.sheikhs (telegram_id bigint primary key, display_name text not null, licensed boolean not null default false);
alter table public.sheikhs enable row level security;
create table public.questions (id bigint generated always as identity primary key, user_id uuid not null references auth.users on delete cascade, topic text, text text not null, answer text, answered_by bigint references public.sheikhs on delete set null, created_at timestamptz not null default now(), answered_at timestamptz);
alter table public.questions enable row level security;
create policy own_questions on public.questions for select to authenticated using (user_id = auth.uid());
create table public.audit_log (id bigint generated always as identity primary key, action text not null, detail jsonb, at timestamptz not null default now());
alter table public.audit_log enable row level security;

-- Family khatma: visible to members only; one holder per juz enforced by the key.
create table public.families (id uuid primary key default gen_random_uuid(), invite_code text not null unique, created_by uuid references auth.users on delete set null, created_at timestamptz not null default now());
create table public.family_members (family_id uuid not null references public.families on delete cascade, user_id uuid not null references auth.users on delete cascade, primary key (family_id, user_id));
create table public.juz_claims (family_id uuid not null references public.families on delete cascade, juz int not null check (juz between 1 and 30), user_id uuid references auth.users on delete set null, done boolean not null default false, primary key (family_id, juz));
alter table public.families enable row level security;
alter table public.family_members enable row level security;
alter table public.juz_claims enable row level security;
create function public.is_family_member(f uuid) returns boolean language sql stable security definer set search_path = '' as $$ select exists (select 1 from public.family_members m where m.family_id = f and m.user_id = auth.uid()) $$;
create policy member_families on public.families for select to authenticated using (public.is_family_member(id));
create policy member_rows on public.family_members for select to authenticated using (public.is_family_member(family_id));
create policy member_claims on public.juz_claims for select to authenticated using (public.is_family_member(family_id));

-- Operations: service role only.
create table public.ai_providers (name text primary key, position int not null, base_url text not null, model text not null, key_env text not null, enabled boolean not null default true, fail_count int not null default 0, paused_until timestamptz);
create table public.ai_usage_daily (user_hash text not null, day date not null, requests int not null default 0, primary key (user_hash, day));
create table public.ai_cache (key text primary key, reply jsonb not null, created_at timestamptz not null default now());
create table public.feature_flags (key text primary key, enabled boolean not null default false);
alter table public.ai_providers enable row level security;
alter table public.ai_usage_daily enable row level security;
alter table public.ai_cache enable row level security;
alter table public.feature_flags enable row level security;
create policy read_flags on public.feature_flags for select to anon, authenticated using (true);

insert into public.feature_flags (key, enabled) values ('ask_sheikh', false), ('dua_requests', false), ('family_khatma', true);

-- Provider order lives in data so a provider can be swapped without an app update.
-- Model names change often: confirm each one against the provider before enabling.
insert into public.ai_providers (name, position, base_url, model, key_env, enabled) values
  ('cerebras', 1, 'https://api.cerebras.ai/v1', 'llama-3.3-70b', 'CEREBRAS_API_KEY', false),
  ('groq', 2, 'https://api.groq.com/openai/v1', 'llama-3.3-70b-versatile', 'GROQ_API_KEY', false),
  ('openrouter', 3, 'https://openrouter.ai/api/v1', 'meta-llama/llama-3.3-70b-instruct:free', 'OPENROUTER_API_KEY', false);

-- Atomic operations used by edge functions.
create function public.claim_juz(p_user uuid, p_family uuid, p_juz int) returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.family_members m where m.family_id = p_family and m.user_id = p_user) then
    raise exception 'not a member';
  end if;
  insert into public.juz_claims (family_id, juz, user_id) values (p_family, p_juz, p_user) on conflict do nothing;
  return found;
end $$;

create function public.bump_ai_usage(p_hash text, p_limit int) returns boolean language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  insert into public.ai_usage_daily (user_hash, day, requests) values (p_hash, current_date, 1)
  on conflict (user_hash, day) do update set requests = public.ai_usage_daily.requests + 1 returning requests into n;
  return n <= p_limit;
end $$;

revoke all on function public.claim_juz(uuid, uuid, int) from public, anon, authenticated;
revoke all on function public.bump_ai_usage(text, int) from public, anon, authenticated;
