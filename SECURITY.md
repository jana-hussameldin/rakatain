# Security

## Reporting

Please report vulnerabilities privately to the maintainer through GitHub's
"Report a vulnerability" form on this repository rather than in a public
issue. Include steps to reproduce and the affected version or commit. You
should hear back within a week.

## Model

- **On the device.** User data lives in an encrypted SQLite database whose key
  is kept in the platform keystore. Private records (repentance notes,
  personal duas, kin lists, children's progress) never enter the sync outbox.
- **On the web.** Data stays in the browser's IndexedDB for that origin. A
  strict Content Security Policy limits scripts to the site itself and the
  Flutter engine.
- **On the server.** Every table has row level security and is closed by
  default. Users reach only their own rows; deleting an account removes them.
  Admin actions (messages to everyone) are checked inside the edge function
  against the `admins` table and written to the audit log.
- **Secrets.** Only the public Supabase URL and anon key are built into the
  app. Service keys and third-party keys (email, model gateway) live in
  Supabase function secrets and GitHub Actions secrets.
- **Religious content.** Scripture is rendered from bundled data by reference;
  model output is never shown as Quran or hadith text.
