# Rafiq: what changed

Everything below is the Rafiq assistant only. Nothing in `android/`, `ios/`, the
home-screen widget or notifications was touched.

**Second round.** This copy supersedes the earlier one. Added since the first
zip: the signed-out lane on the endpoint, the device id the app keeps for it,
and the launch patch for `lib/main.dart`. The other files from the first zip
(`answers.dart`, `app_ar.arb`, `rafiq_rules.dart`, `reader_context.dart` and the
migration) are unchanged and are not repeated here.

## Files added or changed

| Path | What it is |
| --- | --- |
| `web/api/rafiq.js` | Rewritten endpoint: a session or a device id, exact-match cache, per-user, signed-out and global quotas, miss log, free lanes first with one retry, SSE streaming, stable prompt prefix, low thinking level, sized `maxOutputTokens`, scripture guard, cheap/deep tiers. |
| `lib/main.dart` | The import and `unawaited(container.read(localAnswererProvider.future))`, so the mushaf word index is built in an isolate at launch instead of on the first search. The exact diff is also in `patches/main-dart-prime-index.patch`. |
| `supabase/migrations/20261219000000_rafiq_cache_quota.sql` | Adds `rafiq_misses`, `rafiq_daily`, `rafiq_take()` and `rafiq_log_miss()`; the answer cache reuses the existing `ai_cache` and the per-user counter reuses `ai_usage_daily`. |
| `lib/features/rafiq/rafiq_stream.dart` | New: the SSE client (events `delta` / `reset` / `done` / `error`), `RafiqAnswer`, the session token and the device header, and the 9s first-byte / 10s idle / 20s total limits. |
| `lib/features/rafiq/rafiq_rules.dart` | New: the confidence rule for a device answer, and the question-shape gate (ليه، إزاي، هل، حكم، يجوز، معنى، ما رأي، اشرحلي). |
| `lib/features/rafiq/reader_context.dart` | Rewritten: `ReaderFacts` read once and cached in `readerFactsProvider`, plus a pure `describeReader()` that adds the lines that move with the clock. |
| `lib/features/rafiq/rafiq_screen.dart` | Rules-first pipeline, the answer painted as it streams, "اسأل رفيق أكتر" on every local answer, the cached snapshot, the device id kept for the signed-out lane, and the mushaf index built in an isolate. |
| `lib/core/content/answers.dart` | Additive only: `bareWord()`, `primeMushafIndex()`, and `subjectKeyLength` / `subjectKeys` on `LocalAnswer` so the confidence rule can see how strong the match was. `answer()` returns exactly what it returned before. |
| `lib/l10n/app_ar.arb` | One new string: `rafiqAskMore` = "اسأل رفيق أكتر". |

Two files above are outside the list I was given: `lib/core/content/answers.dart`
and `lib/l10n/app_ar.arb`. Both changes are additive and cannot change existing
behaviour, and both were needed: the mushaf word index lives inside
`LocalAnswerer`, and the new button needs a string. Say the word and I will move
the index into a wrapper instead, at the cost of two copies of the search code.

## Files to delete

* `supabase/functions/rafiq/index.ts` — **delete it.** It is a second
  implementation on Llama with a different response shape (`{reply, surah, ayah,
  route}`); pointed at, it would silently drop every verse card. The app has
  always called the Vercel endpoint, so the Vercel one stays and this goes.

After that deletion, `public.ai_providers` and `public.bump_ai_usage()` have no
reader left. They are harmless; I did not drop them because a migration that
drops tables is not something to do blind. `ai_cache` and `ai_usage_daily` are
reused by the new code and must stay.

## The order a question takes now

1. Safety (distress) and logging a prayer: always on the device.
2. A ruling word: the model, with evidence search, then the scholars (19906, 107).
3. A divine name written in full: the name card, on the device.
4. A fixed command or an intent with its own answer: on the device.
5. "Where do I find ...": the app map, on the device.
6. The curated subjects (56) and the mushaf's own words: on the device, when the
   confidence rule holds — a subject key of 4+ letters or two keys, or two 3+
   letter terms whose hits are the three shortest verses.
7. A dua, dhikr or hadith found by its own words: on the device.
8. Anything left, and any question of the forms above with no curated subject:
   the model. If it cannot answer, the device's best answer, then an honest miss.

Every device answer carries "اسأل رفيق أكتر", which goes straight to the model
with the same question.

## What is genuinely free, and where the first real cost is

Measured today from the providers' own pages, not from memory:

* **OpenRouter free models**: 20 requests/minute and **50 requests/day**;
  **1,000/day** once the account has bought $10 of credits once
  (openrouter.ai/pricing).
* **Gemini free tier**: a real free usage tier, limits per model, requests per
  day reset at midnight Pacific. Search grounding on Gemini 3 and newer is
  capped at **1,500 grounded requests/day per project** on the developer API
  (ai.google.dev/gemini-api/docs/rate-limits). The free tier's data-use terms
  are not the paid tier's; check them before pointing it at anything private.
* **Cerebras**: free tier metered per organisation in tokens with two buckets
  (uncached and total). Their docs are explicit that a request reserves the
  output budget up front — about 16K tokens if you do not set
  `max_completion_tokens`, which is why the endpoint always sets it
  (inference-docs.cerebras.ai/support/rate-limits).
* **Groq**: a free plan with per-model RPM / RPD / TPM / TPD limits, visible on
  the console's limits page; the numbers move, so read them there
  (console.groq.com/docs/rate-limits).

So: four free lanes, each with its own daily ceiling. The cache and the rules are
what keep the common question from ever reaching them — a repeated general
question is answered from `ai_cache` for nothing, and the whole device path costs
nothing at all.

The first real money is the first question that exceeds a lane's daily tokens,
and at that point it is per-token: Groq and Cerebras pay-as-you-go, or Gemini
Tier 1 (a ~$5 prepay). Vercel function invocations and Supabase rows and egress
leave their free tiers at their own thresholds, well after the model lanes do.

200 million users cannot be served by free tiers, and I will not pretend
otherwise: at 30 questions a day each, that is billions of model calls. What the
design does is (a) make the rules and the cache path free and unlimited, (b) cap
the model path per reader (30/day) and globally (20,000 calls/day), and (c) fall
back to the device answer when either cap is hit, so the bill is a number she
chooses rather than a surprise. `RAFIQ_USER_DAILY` and `RAFIQ_GLOBAL_DAILY` are
those two dials.

## Two lanes for who is asking

A signed-in reader is identified by their Supabase JWT and gets 30 answers a day.
A signed-out reader is identified by a device id the app generates once and keeps
in its own settings, and gets 8 a day. That cap is one named constant,
`ANON_DAILY` at the top of the endpoint, `RAFIQ_ANON_DAILY` in env, and setting it
to 0 closes the lane. The id is hashed with SHA-256 before it reaches the
database, and both lanes write the same quota row through the same `rafiq_take()`,
so the global cap and the `local:true` degradation work the same for both. The
cache sits in front of both, keyed on the question and the context, never on who
asked.

## Deployment

1. Run the migration.
2. Delete `supabase/functions/rafiq/`.
3. Set on Vercel: `SUPABASE_URL`, `SUPABASE_ANON_KEY`,
   `SUPABASE_SERVICE_ROLE_KEY`, and the lane keys `GROQ_API_KEY`,
   `CEREBRAS_API_KEY`, `OPENROUTER_API_KEY`, `GEMINI_API_KEY`. Optional:
   `SUPABASE_JWT_SECRET` (verifies tokens without a round trip),
   `RAFIQ_USER_DAILY`, `RAFIQ_ANON_DAILY`, `RAFIQ_GLOBAL_DAILY`,
   `RAFIQ_ORIGINS`.
4. Ship the app with the endpoint change. An older build sends no token, no
   device id and no `Accept` header, so it gets a 401 and quietly falls back to
   the device answers it already had; there is no crash, but the model is not
   reached from it until the new build is out.

## What I could not do

* **No Flutter here.** There is no SDK in this environment, so `flutter analyze`
  and `flutter test` were not run. The Dart was written against the real files
  and checked by hand; it is not compiler-verified. The JavaScript endpoint was
  run against stubbed providers: streaming, cache hit, quota refusal, missing
  token, one-lane failure, retry on a second provider, scripture rejection with
  reset, and the plain-JSON path all behave as described.
* **Streaming on the web build.** `package:http` buffers a response in the
  browser, so on the web the answer appears when it is finished, not token by
  token; on the phone builds it streams. The fix is a `fetch`-based client behind
  a conditional import — worth doing, but it is not something I could compile
  here, so I did not write it blind.
* **`lib/main.dart` was not mine to change**, so it comes as its own patch in
  this zip rather than inside the feature: the import and the single call. That
  is the whole diff; nothing else in the file moved.
* **Not run against the real providers.** Model names are the ones her project
  already uses (`llama-3.3-70b`, `llama-3.3-70b-versatile`,
  `llama-3.1-8b-instant`, `meta-llama/llama-3.3-70b-instruct:free`,
  `gemini-3.8-flash`), each overridable by env. Confirm each against the console
  before relying on it; provider model names move.
