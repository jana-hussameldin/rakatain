import { admin, json, serve } from "../_shared/http.ts";

// Saves or forgets a browser's push subscription. Works without an account:
// the subscription itself identifies nothing but the browser.

type Body = {
  subscription?: { endpoint?: string; keys?: { p256dh?: string; auth?: string } };
  timeZone?: string;
  remove?: string;
};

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

  const saved = await db
    .from("push_subscriptions")
    .upsert({ endpoint, p256dh, auth, time_zone: zone, failures: 0 }, { onConflict: "endpoint" });
  if (saved.error) return json({ error: "save" }, 500);
  return json({ saved: true });
});
