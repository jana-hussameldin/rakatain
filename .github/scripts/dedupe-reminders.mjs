// Cancels the extra copies of web reminders that are still waiting to be sent.
// A copy is the same text, for the same browser, at the same minute; the
// first one scheduled is kept. Only messages that have not gone out yet are
// looked at, so nothing already delivered is touched.
//
// Env: ONESIGNAL_APP_ID, ONESIGNAL_API_KEY. DRY_RUN=1 lists without cancelling.

const { ONESIGNAL_APP_ID: appId, ONESIGNAL_API_KEY: apiKey } = process.env;
const dryRun = process.env.DRY_RUN === "1";

if (!appId || !apiKey) {
  console.error("ONESIGNAL_APP_ID and ONESIGNAL_API_KEY are required.");
  process.exit(1);
}

async function call(path, method = "GET") {
  const res = await fetch(`https://api.onesignal.com${path}`, {
    method,
    headers: { Accept: "application/json", Authorization: `Key ${apiKey}` },
  });
  const text = await res.text();
  if (!res.ok) throw new Error(`${res.status} ${text.slice(0, 300)}`);
  return text ? JSON.parse(text) : {};
}

function targetOf(n) {
  const ids = n.include_subscription_ids || n.include_player_ids;
  if (Array.isArray(ids) && ids.length) return [...ids].sort().join(",");
  return "";
}

// Messages still to be sent, oldest send time first.
const pending = [];
let offset = new Date().toISOString();
for (let page = 0; page < 400; page++) {
  const data = await call(`/notifications?app_id=${appId}&limit=50&kind=1&time_offset=${encodeURIComponent(offset)}`);
  const list = data.notifications || [];
  if (!list.length) break;
  for (const n of list) {
    if (!n.canceled && !n.completed_at && n.send_after * 1000 > Date.now()) pending.push(n);
  }
  const last = list[list.length - 1].send_after;
  const next = data.next_time_offset || (last ? new Date(last * 1000).toISOString() : "");
  if (!next || next === offset) break;
  offset = next;
}

let untargeted = 0;
const groups = new Map();
for (const n of pending) {
  const target = targetOf(n);
  if (!target) {
    untargeted++;
    continue;
  }
  const key = [target, n.send_after, JSON.stringify(n.headings || {}), JSON.stringify(n.contents || {})].join("|");
  if (!groups.has(key)) groups.set(key, []);
  groups.get(key).push(n);
}

let extra = 0;
let cancelled = 0;
for (const copies of groups.values()) {
  if (copies.length < 2) continue;
  copies.sort((a, b) => (a.queued_at || 0) - (b.queued_at || 0));
  for (const n of copies.slice(1)) {
    extra++;
    if (dryRun) continue;
    try {
      await call(`/notifications/${n.id}?app_id=${appId}`, "DELETE");
      cancelled++;
    } catch (error) {
      console.error(`${n.id}: ${error.message}`);
    }
  }
}

console.log(`Waiting to be sent: ${pending.length}`);
console.log(`Without a single browser target (left alone): ${untargeted}`);
console.log(`Extra copies found: ${extra}`);
console.log(dryRun ? "Dry run: nothing cancelled." : `Cancelled: ${cancelled}`);
