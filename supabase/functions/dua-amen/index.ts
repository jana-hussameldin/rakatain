import { admin, caller, json, serve } from "../_shared/http.ts";

serve(async (req) => {
  const db = admin();
  const user = await caller(req, db);
  if (!user) return json({ error: "unauthorized" }, 401);
  const body = await req.json().catch(() => null);
  const id = String(body?.id ?? "");
  const row = await db.from("dua_requests").select("amen_count").eq("id", id).eq("status", "approved").maybeSingle();
  if (!row.data) return json({ error: "not_found" }, 404);
  // A second amen from the same reader is accepted but not counted again.
  const first = await db.from("dua_amens").insert({ dua_id: id, user_id: user.id });
  if (first.error) return json({ ok: true, counted: false });
  await db.from("dua_requests").update({ amen_count: row.data.amen_count + 1 }).eq("id", id);
  return json({ ok: true, counted: true });
});
