import { admin, caller, json, serve } from "../_shared/http.ts";

const MAX_MEMBERS = { memorial: 300, sohba: 12 } as const;
const MAX_CIRCLES_PER_USER = 20;
const CHALLENGES = new Set(["kahf", "mulk", "duha", "fajr", "adhkar", "sadaqa", "qiyam", "silatRahim"]);

const code = () => crypto.randomUUID().replaceAll("-", "").slice(0, 8).toUpperCase();
const clean = (v: unknown, max: number) => (typeof v === "string" ? v.replace(/[<>]/g, "").trim().slice(0, max) : "");
const isUuid = (v: unknown) => typeof v === "string" && /^[0-9a-f-]{36}$/i.test(v);

serve(async (req) => {
  const db = admin();
  const user = await caller(req, db);
  if (!user) return json({ error: "unauthorized" }, 401);
  const body = await req.json().catch(() => null);
  const circleId = isUuid(body?.circle) ? (body.circle as string) : null;

  const membership = async (id: string) =>
    (await db.from("circle_members").select("circle_id").eq("circle_id", id).eq("user_id", user.id).maybeSingle()).data !== null;

  switch (body?.action) {
    case "create": {
      const kind = body.kind === "memorial" ? "memorial" : body.kind === "sohba" ? "sohba" : null;
      const title = clean(body.title, 60);
      if (!kind || !title) return json({ error: "invalid" }, 400);
      const owned = await db.from("circles").select("id", { count: "exact", head: true }).eq("created_by", user.id);
      if ((owned.count ?? 0) >= MAX_CIRCLES_PER_USER) return json({ error: "limit" }, 429);
      const { data, error } = await db
        .from("circles")
        .insert({ kind, title, honoree: kind === "memorial" ? clean(body.honoree, 60) || null : null, invite_code: code(), created_by: user.id })
        .select("id, invite_code")
        .single();
      if (error) return json({ error: "failed" }, 500);
      await db.from("circle_members").insert({ circle_id: data.id, user_id: user.id });
      return json(data);
    }
    case "join": {
      const circle = await db.from("circles").select("id, kind").eq("invite_code", clean(body.code, 12).toUpperCase()).maybeSingle();
      if (!circle.data) return json({ error: "not_found" }, 404);
      const members = await db.from("circle_members").select("user_id", { count: "exact", head: true }).eq("circle_id", circle.data.id);
      if ((members.count ?? 0) >= MAX_MEMBERS[circle.data.kind as keyof typeof MAX_MEMBERS]) return json({ error: "full" }, 409);
      await db.from("circle_members").upsert({ circle_id: circle.data.id, user_id: user.id });
      return json({ id: circle.data.id });
    }
    case "list": {
      const mine = await db.from("circle_members").select("circle_id").eq("user_id", user.id);
      const ids = (mine.data ?? []).map((m) => m.circle_id);
      if (ids.length === 0) return json({ circles: [] });
      const circles = await db.from("circles").select("id, kind, title, honoree, invite_code, round, challenge, created_by").in("id", ids);
      const claims = await db.from("circle_claims").select("circle_id, round, juz, user_id, done").in("circle_id", ids);
      const counts = await db.from("circle_members").select("circle_id").in("circle_id", ids);
      return json({
        circles: (circles.data ?? []).map((c) => ({
          id: c.id,
          kind: c.kind,
          title: c.title,
          honoree: c.honoree,
          code: c.invite_code,
          round: c.round,
          challenge: c.challenge,
          owner: c.created_by === user.id,
          members: (counts.data ?? []).filter((m) => m.circle_id === c.id).length,
          completed: c.round - 1,
          // Who holds a juz is never sent; only whether it is free, taken, done or the caller's own.
          juz: Array.from({ length: 30 }, (_, i) => {
            const claim = (claims.data ?? []).find((x) => x.circle_id === c.id && x.round === c.round && x.juz === i + 1);
            if (!claim) return "free";
            if (claim.user_id === user.id) return claim.done ? "mineDone" : "mine";
            return claim.done ? "done" : "taken";
          }),
        })),
      });
    }
    case "claim":
    case "done":
    case "release": {
      const juz = Number(body.juz);
      if (!circleId || !Number.isInteger(juz) || juz < 1 || juz > 30) return json({ error: "invalid" }, 400);
      if (!(await membership(circleId))) return json({ error: "not_member" }, 403);
      if (body.action === "release") {
        const circle = await db.from("circles").select("round").eq("id", circleId).single();
        await db.from("circle_claims").delete().eq("circle_id", circleId).eq("round", circle.data?.round ?? 0).eq("juz", juz).eq("user_id", user.id).eq("done", false);
        return json({ ok: true });
      }
      const { data, error } = await db.rpc(body.action === "claim" ? "circle_claim" : "circle_done", { p_user: user.id, p_circle: circleId, p_juz: juz });
      return error ? json({ error: "failed" }, 409) : json({ ok: true, result: data });
    }
    case "challenge": {
      if (!circleId || !CHALLENGES.has(body.challenge)) return json({ error: "invalid" }, 400);
      const { error } = await db.from("circles").update({ challenge: body.challenge }).eq("id", circleId).eq("created_by", user.id).eq("kind", "sohba");
      return error ? json({ error: "failed" }, 500) : json({ ok: true });
    }
    case "leave": {
      if (!circleId) return json({ error: "invalid" }, 400);
      await db.from("circle_claims").delete().eq("circle_id", circleId).eq("user_id", user.id).eq("done", false);
      await db.from("circle_members").delete().eq("circle_id", circleId).eq("user_id", user.id);
      return json({ ok: true });
    }
    default:
      return json({ error: "invalid" }, 400);
  }
});
