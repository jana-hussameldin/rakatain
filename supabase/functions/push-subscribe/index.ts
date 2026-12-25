import { admin, caller, json, serve } from "../_shared/http.ts";

// Saves or forgets a browser's backup push subscription. Works without an
// account; with one, the browser is linked to it.

type Body = {
  subscription?: { endpoint?: string; keys?: { p256dh?: string; auth?: string } };
  timeZone?: string;
  remove?: string;
  kinds?: unknown;
};

// The slots the backup may send, as named in push-nudge/nudges.json.
const KINDS = new Set(["qiyam", "morning", "dhikr", "surah", "evening", "hadith", "mulk", "sleep"]);

const validZone = (zone: string) => {
  try {
    new Intl.DateTimeFormat("en", { timeZone: zone });
    return true;
  } catch {
    return false;
  }
};

serve(async (req) => {
  if (req.method !== "POST") return json({ error: "method" }, 405);
  const input = (await req.json().catch(() => null)) as Body | null;
  const db = admin();

  if (typeof input?.remove === "string") {
    await db.from("push_subscriptions").delete().eq("endpoint", input.remove);
    return json({ removed: true });
  }

  const endpoint = input?.subscription?.endpoint ?? "";
  const p256dh = input?.subscription?.keys?.p256dh ?? "";
  const auth = input?.subscription?.keys?.auth ?? "";
  if (!endpoint.startsWith("https://") || !p256dh || !auth) return json({ error: "subscription" }, 400);
  const zone = input?.timeZone && validZone(input.timeZone) ? input.timeZone : "Africa/Cairo";
  // Older app versions send no kinds; they get the essentials only.
  const kinds = Array.isArray(input?.kinds)
    ? [...new Set(input.kinds.map(String).filter((k) => KINDS.has(k)))]
    : ["dhikr"];

  // Signed-in readers are linked, so a message meant for them alone reaches
  // this browser too; a bad or missing token just leaves it unlinked.
  const user = req.headers.get("authorization") ? await caller(req, db) : null;
  const saved = await db
    .from("push_subscriptions")
    .upsert(
      { endpoint, p256dh, auth, time_zone: zone, kinds, failures: 0, ...(user ? { user_id: user.id } : {}) },
      { onConflict: "endpoint" },
    );
  if (saved.error) return json({ error: "save" }, 500);
  return json({ saved: true });
});
