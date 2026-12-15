import { admin, caller, json, scrub, serve } from "../_shared/http.ts";

const KINDS = new Set(["info", "place", "dua_request", "report"]);

// Everything lands in the review queue. Nothing here is ever published directly.
serve(async (req) => {
  const db = admin();
  const user = await caller(req, db);
  if (!user) return json({ error: "unauthorized" }, 401);
  const body = await req.json().catch(() => null);
  const kind = body?.kind;
  const text = typeof body?.body === "string" ? scrub(body.body).slice(0, 1000).trim() : "";
  if (!KINDS.has(kind) || !text) return json({ error: "invalid" }, 400);
  const { count } = await db.from("submissions").select("id", { count: "exact", head: true }).eq("user_id", user.id).gte("created_at", new Date(Date.now() - 86400000).toISOString());
  if ((count ?? 0) >= 10) return json({ error: "limit" }, 429);
  const { error } = await db.from("submissions").insert({ user_id: user.id, kind, body: text, source: typeof body?.source === "string" ? body.source.slice(0, 300) : null });
  return error ? json({ error: "failed" }, 500) : json({ ok: true });
});
