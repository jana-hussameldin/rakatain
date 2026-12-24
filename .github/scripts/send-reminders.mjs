// Schedules the next day of web reminders with OneSignal. Each message goes
// out once, at the slot's local time in every subscriber's own time zone, so
// one run a day is enough and nothing of ours needs to stay online.
//
// Env: ONESIGNAL_APP_ID, ONESIGNAL_API_KEY, SITE_URL (where the web app is
// served). ONESIGNAL_SEGMENT overrides the audience; TEST=1 sends a single
// reminder immediately instead of the day's schedule.
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";

const { ONESIGNAL_APP_ID: appId, ONESIGNAL_API_KEY: apiKey, SITE_URL: site } = process.env;
const segment = process.env.ONESIGNAL_SEGMENT || "Total Subscriptions";
const ZONE = "Africa/Cairo";
const DAY_MS = 86_400_000;

if (!appId || !apiKey || !site) {
  console.error("ONESIGNAL_APP_ID, ONESIGNAL_API_KEY and SITE_URL are required.");
  process.exit(1);
}

const { slots } = JSON.parse(
  readFileSync(new URL("../../supabase/functions/push-nudge/nudges.json", import.meta.url), "utf8"),
);

function localNow(zone) {
  const parts = Object.fromEntries(
    new Intl.DateTimeFormat("en-CA", {
      timeZone: zone,
      year: "numeric",
      month: "2-digit",
      day: "2-digit",
      hour: "2-digit",
      minute: "2-digit",
      hourCycle: "h23",
    })
      .formatToParts(new Date())
      .map((p) => [p.type, p.value]),
  );
  return { day: `${parts.year}-${parts.month}-${parts.day}`, minutes: Number(parts.hour) * 60 + Number(parts.minute) };
}

function shiftDay(day, by) {
  return new Date(Date.parse(`${day}T00:00:00Z`) + by * DAY_MS).toISOString().slice(0, 10);
}

// The day picks the message, so a slot never repeats two days in a row;
// Fridays carry their own lines where a slot has them.
function pick(slot, day) {
  const date = new Date(`${day}T00:00:00Z`);
  const list = date.getUTCDay() === 5 && slot.friday?.length ? slot.friday : slot.messages;
  return list[Math.floor(date.getTime() / DAY_MS) % list.length];
}

function clock(slot) {
  const hour12 = slot.hour % 12 || 12;
  return `${hour12}:${String(slot.minute).padStart(2, "0")}${slot.hour < 12 ? "AM" : "PM"}`;
}

// A stable id per day and slot, so a rerun never sends the same reminder twice.
function idFor(key) {
  const h = createHash("sha1").update(key).digest("hex");
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-5${h.slice(13, 16)}-a${h.slice(17, 20)}-${h.slice(20, 32)}`;
}

async function send(nudge, extra) {
  const res = await fetch("https://api.onesignal.com/notifications?c=push", {
    method: "POST",
    headers: { "Content-Type": "application/json", Authorization: `Key ${apiKey}` },
    body: JSON.stringify({
      app_id: appId,
      target_channel: "push",
      included_segments: [segment],
      headings: { en: nudge.title, ar: nudge.title },
      contents: { en: nudge.body, ar: nudge.body },
      url: `${site.replace(/\/$/, "")}/#${nudge.route}`,
      ...extra,
    }),
  });
  const text = await res.text();
  if (!res.ok) throw new Error(`${res.status} ${text}`);
  return text;
}

const now = localNow(ZONE);

if (process.env.TEST === "1") {
  const slot = slots.find((s) => s.id === "morning");
  console.log(await send(pick(slot, now.day), {}));
  process.exit(0);
}

// Slots still ahead today go out today; the rest belong to tomorrow.
let failed = 0;
for (const slot of slots) {
  const day = slot.hour * 60 + slot.minute > now.minutes ? now.day : shiftDay(now.day, 1);
  const weekday = new Date(`${day}T00:00:00Z`).getUTCDay();
  if (slot.days && !slot.days.includes(weekday)) continue;
  try {
    await send(pick(slot, day), {
      delayed_option: "timezone",
      delivery_time_of_day: clock(slot),
      throttle_rate_per_minute: 0,
      web_push_topic: slot.id,
      external_id: idFor(`${day}:${slot.id}`),
    });
    console.log(`${day} ${slot.id} at ${clock(slot)}: scheduled`);
  } catch (error) {
    failed++;
    console.error(`${day} ${slot.id}: ${error.message}`);
  }
}
process.exit(failed ? 1 : 0);
