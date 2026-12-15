import { admin, caller, json, serve } from "../_shared/http.ts";

// Every user table references auth.users with cascade, so removing the auth user
// removes all of their rows. The test in supabase/tests proves it.
serve(async (req) => {
  const db = admin();
  const user = await caller(req, db);
  if (!user) return json({ error: "unauthorized" }, 401);
  const { error } = await db.auth.admin.deleteUser(user.id);
  if (error) return json({ error: "failed" }, 500);
  await db.from("audit_log").insert({ action: "account_deleted" });
  return json({ ok: true });
});
