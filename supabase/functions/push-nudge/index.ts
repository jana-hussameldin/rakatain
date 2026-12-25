import { admin, json } from "../_shared/http.ts";
import { oneSignalHealthy, sendOne, type Subscription, vapidReady } from "../_shared/webpush.ts";
import nudges from "./nudges.json" with { type: "json" };

// The backup for daily reminders. OneSignal sends them normally; when it is
// not answering, this sends the reminder that is due in each reader's own
// time zone. Called every half hour by pg_cron; each slot reaches a browser
// at most once a day.
//
// Secrets: VAPID_PUBLIC_KEY, VAPID_PRIVATE_KEY, VAPID_SUBJECT (a mailto: or
// https: contact) and PUSH_CRON_SECRET, which the cron call sends back.

type Nudge = { title: string; body: string; route: string };
// `days` limits a slot to some weekdays (0 = Sunday), by the reader's local date.
type Slot = { id: string; hour: number; minute: number; days?: number[]; messages: Nudge[]; friday?: Nudge[] };

const slots = nudges.slots as Slot[];
const WINDOW_MINUTES = 30;

function localClock(zone: string, now: Date) {
  const parts = new Intl.DateTimeFormat("en-CA", {
    timeZone: zone,
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
    hourCycle: "h23",
  }).formatToParts(now);
  const get = (type: string) => parts.find((p) => p.type === type)?.value ?? "0";
  return { day: `${get("year")}-${get("month")}-${get("day")}`, minutes: Number(get("hour")) * 60 + Number(get("minute")) };
}

function dueSlot(minutes: number, day: string): Slot | undefined {
  const weekday = new Date(`${day}T00:00:00Z`).getUTCDay();
  return slots.find((s) => {
    const start = s.hour * 60 + s.minute;
    if (s.days && !s.days.includes(weekday)) return false;
    return minutes >= start && minutes < start + WINDOW_MINUTES;
  });
}

// The day picks the message, so a slot never repeats two days in a row.
// Fridays carry their own lines for the slots that have them.
function pick(slot: Slot, day: string): Nudge {
  const date = new Date(`${day}T00:00:00Z`);
  const index = Math.floor(date.getTime() / 86_400_000);
  const list = date.getUTCDay() === 5 && slot.friday ? slot.friday : slot.messages;
  return list[index % list.length];
}

Deno.serve(async (req) => {
  if (req.headers.get("x-cron-secret") !== Deno.env.get("PUSH_CRON_SECRET")) return json({ error: "forbidden" }, 403);
  if (await oneSignalHealthy()) return json({ sent: 0, sender: "onesignal" });
  if (!vapidReady()) return json({ error: "vapid_not_configured" }, 500);

  const db = admin();
  const { data: rows, error } = await db.from("push_subscriptions").select("*");
  if (error) return json({ error: "read" }, 500);

  const now = new Date();
  let sent = 0;
  for (const row of rows ?? []) {
    const clock = localClock(row.time_zone, now);
    const slot = dueSlot(clock.minutes, clock.day);
    // Only the kinds of reminder this reader turned on.
    if (!slot || !(row.kinds ?? ["dhikr"]).includes(slot.id)) continue;
    const mark = `${clock.day}:${slot.id}`;
    if (row.last_slot === mark) continue;

    const nudge = pick(slot, clock.day);
    if (await sendOne(db, row as Subscription, { ...nudge, tag: slot.id }, WINDOW_MINUTES * 60)) {
      await db.from("push_subscriptions").update({ last_slot: mark }).eq("endpoint", row.endpoint);
      sent++;
    }
  }
  return json({ sent, sender: "backup" });
});
