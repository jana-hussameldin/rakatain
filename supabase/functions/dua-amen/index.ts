import { admin, caller, json, serve } from "../_shared/http.ts";

serve(async (req) => {
  const db = admin();
  const user = await caller(req, db);
  if (!user) return json({ error: "unauthorized" }, 401);
  const body = await req.json().catch(() => null);
  const row = await db.from("dua_requests").select("amen_count").eq("id", body?.id).eq("status", "approved").maybeSingle();
  if (!row.data) return json({ error: "not_found" }, 404);
  await db.from("dua_requests").update({ amen_count: row.data.amen_count + 1 }).eq("id", body.id);
  return json({ ok: true });
});
