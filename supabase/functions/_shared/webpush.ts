import webpush from "npm:web-push@3";
import type { SupabaseClient } from "npm:@supabase/supabase-js@2";

// Our own web push, used when OneSignal is down or not set up. Each browser's
// subscription is kept in push_subscriptions by the push-subscribe function.
//
// Secrets: VAPID_PUBLIC_KEY, VAPID_PRIVATE_KEY, VAPID_SUBJECT.

export type Payload = { title: string; body: string; route: string; tag: string };
export type Subscription = { endpoint: string; p256dh: string; auth: string; failures: number };

const MAX_FAILURES = 3;
const PARALLEL = 25;

export function vapidReady(): boolean {
  const pub = Deno.env.get("VAPID_PUBLIC_KEY");
  const priv = Deno.env.get("VAPID_PRIVATE_KEY");
  const subject = Deno.env.get("VAPID_SUBJECT");
  if (!pub || !priv || !subject) return false;
  webpush.setVapidDetails(subject, pub, priv);
  return true;
}

/** Sends to one browser and forgets subscriptions the browser has dropped. */
export async function sendOne(db: SupabaseClient, row: Subscription, payload: Payload, ttlSeconds: number): Promise<boolean> {
  try {
    await webpush.sendNotification(
      { endpoint: row.endpoint, keys: { p256dh: row.p256dh, auth: row.auth } },
      JSON.stringify(payload),
      { TTL: ttlSeconds },
    );
    if (row.failures) await db.from("push_subscriptions").update({ failures: 0 }).eq("endpoint", row.endpoint);
    return true;
  } catch (e) {
    const status = (e as { statusCode?: number }).statusCode;
    // 404 and 410 mean the browser dropped the subscription for good.
    if (status === 404 || status === 410 || row.failures + 1 >= MAX_FAILURES) {
      await db.from("push_subscriptions").delete().eq("endpoint", row.endpoint);
    } else {
      await db.from("push_subscriptions").update({ failures: row.failures + 1 }).eq("endpoint", row.endpoint);
    }
    return false;
  }
}

/** Sends one message to many browsers, a batch at a time. */
export async function sendMany(db: SupabaseClient, rows: Subscription[], payload: Payload, ttlSeconds: number): Promise<number> {
  let sent = 0;
  for (let i = 0; i < rows.length; i += PARALLEL) {
    const results = await Promise.all(rows.slice(i, i + PARALLEL).map((r) => sendOne(db, r, payload, ttlSeconds)));
    sent += results.filter(Boolean).length;
  }
  return sent;
}

/** True when OneSignal is set up and answering, so it stays the sender. */
export async function oneSignalHealthy(): Promise<boolean> {
  const appId = Deno.env.get("ONESIGNAL_APP_ID");
  const key = Deno.env.get("ONESIGNAL_API_KEY");
  if (!appId || !key) return false;
  try {
    const res = await fetch(`https://api.onesignal.com/notifications?app_id=${appId}&limit=1`, {
      headers: { authorization: `Key ${key}` },
      signal: AbortSignal.timeout(8000),
    });
    return res.ok;
  } catch {
    return false;
  }
}
