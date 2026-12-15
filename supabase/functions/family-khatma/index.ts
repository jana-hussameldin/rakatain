import { admin, caller, json, serve } from "../_shared/http.ts";

const code = () => crypto.randomUUID().replaceAll("-", "").slice(0, 8).toUpperCase();

serve(async (req) => {
  const db = admin();
  const user = await caller(req, db);
  if (!user) return json({ error: "unauthorized" }, 401);
  const body = await req.json().catch(() => null);
  switch (body?.action) {
    case "create": {
      const { data, error } = await db.from("families").insert({ invite_code: code(), created_by: user.id }).select("id, invite_code").single();
      if (error) return json({ error: "failed" }, 500);
      await db.from("family_members").insert({ family_id: data.id, user_id: user.id });
      return json(data);
    }
    case "join": {
      const family = await db.from("families").select("id").eq("invite_code", String(body.code ?? "").toUpperCase()).maybeSingle();
      if (!family.data) return json({ error: "not_found" }, 404);
      await db.from("family_members").upsert({ family_id: family.data.id, user_id: user.id });
      return json({ id: family.data.id });
    }
    case "claim": {
      const juz = Number(body.juz);
      if (!Number.isInteger(juz) || juz < 1 || juz > 30) return json({ error: "invalid" }, 400);
      const member = await db.from("family_members").select("family_id").eq("user_id", user.id).limit(1).maybeSingle();
      if (!member.data) return json({ error: "no_family" }, 404);
      const { data, error } = await db.rpc("claim_juz", { p_user: user.id, p_family: member.data.family_id, p_juz: juz });
      return error ? json({ error: "failed" }, 500) : json({ claimed: data === true });
    }
    default:
      return json({ error: "invalid" }, 400);
  }
});
