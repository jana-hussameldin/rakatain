import { admin, caller, json, scrub, serve } from "../_shared/http.ts";
import { sendMany, type Subscription, vapidReady } from "../_shared/webpush.ts";

// Sends a dua or a short message to everyone. The row is what the app shows in
// its inbox; email goes out only when asked and only when a provider is set.
//
// Secrets: RESEND_API_KEY and BROADCAST_FROM (e.g. "ركعتين <hello@your-domain>").
// Without them the broadcast is still published in the app and the reply says
// that no email was sent. ONESIGNAL_APP_ID and ONESIGNAL_API_KEY add a push
// notification: to every subscriber, or to the one reader it is addressed to.

const MAX_BODY = 1200;
const BATCH = 100;

type Body = {
  action?: "send" | "email_pref";
  kind?: string;
  title?: string;
  body?: string;
  source?: string;
  email?: boolean;
  to?: string;
  receive?: boolean;
};

serve(async (req) => {
  if (req.method !== "POST") return json({ error: "method" }, 405);
  const db = admin();
  const user = await caller(req, db);
  if (!user) return json({ error: "unauthorized" }, 401);

  const input = (await req.json().catch(() => null)) as Body | null;

  // Anyone signed in can read or change whether broadcast emails reach them.
  if (input?.action === "email_pref") {
    if (typeof input.receive === "boolean") {
      if (input.receive) await db.from("email_optouts").delete().eq("user_id", user.id);
      else await db.from("email_optouts").upsert({ user_id: user.id });
    }
    const out = await db.from("email_optouts").select("user_id").eq("user_id", user.id).maybeSingle();
    return json({ receive: !out.data });
  }

  const isAdmin = await db.from("admins").select("user_id").eq("user_id", user.id).maybeSingle();
  if (!isAdmin.data) return json({ error: "forbidden" }, 403);

  const text = input?.body?.trim() ?? "";
  if (!text || text.length > MAX_BODY) return json({ error: "body" }, 400);
  const kind = input?.kind === "message" ? "message" : "dua";
  const title = input?.title?.trim().slice(0, 80) || null;
  const source = input?.source?.trim().slice(0, 160) || null;
  const to = input?.to?.trim().toLowerCase() || "";
  const recipient = to ? await userByEmail(db, to) : null;
  if (to && !recipient) return json({ error: "recipient" }, 404);
  const wantsEmail = input?.email === true && !recipient;

  const inserted = await db
    .from("broadcasts")
    .insert({ kind, title, body: text, source, by_email: wantsEmail, created_by: user.id, to_user: recipient })
    .select("id, created_at")
    .single();
  if (inserted.error) return json({ error: "insert" }, 500);
  await db.from("audit_log").insert({ action: "broadcast", detail: { id: inserted.data.id, kind, email: wantsEmail } });

  let emailed = 0;
  let emailStatus = "skipped";
  if (wantsEmail) {
    const key = Deno.env.get("RESEND_API_KEY");
    const from = Deno.env.get("BROADCAST_FROM");
    if (!key || !from) {
      emailStatus = "not_configured";
    } else {
      emailed = await sendEmails(db, key, from, { title, body: text, source });
      emailStatus = "sent";
      await db
        .from("broadcasts")
        .update({ emailed_count: emailed, emailed_at: new Date().toISOString() })
        .eq("id", inserted.data.id);
    }
  }
  let pushed = await sendPush({ title, body: text, kind }, recipient);
  // OneSignal missing or failing: our own subscriptions carry the message.
  if (pushed !== "sent" && vapidReady()) {
    let query = db.from("push_subscriptions").select("endpoint, p256dh, auth, failures");
    if (recipient) query = query.eq("user_id", recipient);
    const { data } = await query;
    const heading = title ?? (kind === "dua" ? "دعوة من ركعتين" : "رسالة من ركعتين");
    const count = await sendMany(db, (data ?? []) as Subscription[], {
      title: heading,
      body: text.slice(0, 300),
      route: "/messages",
      tag: `broadcast-${inserted.data.id}`,
    }, 86_400);
    pushed = `backup:${count}`;
  }
  await db.from("broadcasts").update({ push_status: pushed }).eq("id", inserted.data.id);
  return json({ id: inserted.data.id, emailed, email: emailStatus, push: pushed });
});

async function userByEmail(db: ReturnType<typeof admin>, email: string): Promise<string | null> {
  for (let page = 1; ; page++) {
    const { data, error } = await db.auth.admin.listUsers({ page, perPage: 1000 });
    if (error || !data.users.length) return null;
    const hit = data.users.find((u) => u.email?.toLowerCase() === email);
    if (hit) return hit.id;
    if (data.users.length < 1000) return null;
  }
}

// The app signs each browser in to OneSignal with the reader's account id,
// so one reader can be reached by that id.
async function sendPush(
  m: { title: string | null; body: string; kind: string },
  recipient: string | null,
): Promise<string> {
  const appId = Deno.env.get("ONESIGNAL_APP_ID");
  const key = Deno.env.get("ONESIGNAL_API_KEY");
  if (!appId || !key) return "not_configured";
  const audience = recipient
    ? { include_aliases: { external_id: [recipient] } }
    : { included_segments: ["Total Subscriptions"] };
  const heading = m.title ?? (m.kind === "dua" ? "دعوة من ركعتين" : "رسالة من ركعتين");
  const content = m.body.slice(0, 300);
  const res = await fetch("https://api.onesignal.com/notifications?c=push", {
    method: "POST",
    headers: { authorization: `Key ${key}`, "content-type": "application/json" },
    body: JSON.stringify({
      app_id: appId,
      target_channel: "push",
      ...audience,
      headings: { en: heading, ar: heading },
      contents: { en: content, ar: content },
      url: "https://rakatain-website.vercel.app/#/messages",
    }),
  });
  if (res.ok) return "sent";
  console.error("onesignal", res.status, scrub(await res.text()));
  return "failed";
}

async function sendEmails(
  db: ReturnType<typeof admin>,
  key: string,
  from: string,
  message: { title: string | null; body: string; source: string | null },
): Promise<number> {
  const optouts = new Set(
    ((await db.from("email_optouts").select("user_id")).data ?? []).map((r: { user_id: string }) => r.user_id),
  );
  const recipients: string[] = [];
  for (let page = 1; ; page++) {
    const { data, error } = await db.auth.admin.listUsers({ page, perPage: 1000 });
    if (error || !data.users.length) break;
    for (const u of data.users) {
      if (u.email && u.email_confirmed_at && !optouts.has(u.id)) recipients.push(u.email);
    }
    if (data.users.length < 1000) break;
  }

  const subject = message.title ?? "دعوة من ركعتين";
  const html = template(message);
  let sent = 0;
  for (let i = 0; i < recipients.length; i += BATCH) {
    const batch = recipients.slice(i, i + BATCH).map((to) => ({ from, to: [to], subject, html }));
    const res = await fetch("https://api.resend.com/emails/batch", {
      method: "POST",
      headers: { authorization: `Bearer ${key}`, "content-type": "application/json" },
      body: JSON.stringify(batch),
    });
    if (res.ok) sent += batch.length;
    else console.error("resend", res.status, scrub(await res.text()));
  }
  return sent;
}

const escape = (s: string) =>
  s.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]!);

function template(m: { title: string | null; body: string; source: string | null }): string {
  return `<!doctype html><html lang="ar" dir="rtl"><body style="margin:0;background:#FAF6EE;font-family:Tahoma,Arial,sans-serif;color:#2E2720">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0"><tr><td align="center" style="padding:32px 16px">
<table role="presentation" width="100%" style="max-width:520px;background:#FFFDF8;border:1px solid #E9DFCD;border-radius:16px">
<tr><td style="padding:28px 28px 8px;text-align:center;color:#A9844F;font-size:14px">ركعتين</td></tr>
${m.title ? `<tr><td style="padding:0 28px;text-align:center;font-size:18px;font-weight:bold">${escape(m.title)}</td></tr>` : ""}
<tr><td style="padding:16px 28px;text-align:center;font-size:20px;line-height:1.9">${escape(m.body).replace(/\n/g, "<br>")}</td></tr>
${m.source ? `<tr><td style="padding:0 28px 8px;text-align:center;color:#7C705F;font-size:13px">${escape(m.source)}</td></tr>` : ""}
<tr><td style="padding:16px 28px 28px;text-align:center;color:#7C705F;font-size:12px">وصلتك الرسالة دي لأنك عندك حساب في ركعتين. تقدر توقف رسائل الإيميل من الإعدادات.</td></tr>
</table></td></tr></table></body></html>`;
}
