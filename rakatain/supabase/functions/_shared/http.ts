import { createClient, SupabaseClient, User } from "npm:@supabase/supabase-js@2";

// The web app calls these functions from the browser, which first sends a
// preflight and then refuses any answer that lacks these headers.
export const corsHeaders: Record<string, string> = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers": "authorization, x-client-info, apikey, content-type",
  "access-control-allow-methods": "POST, GET, OPTIONS",
};

export const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...corsHeaders, "content-type": "application/json" } });

/** Deno.serve with the browser preflight answered and CORS on every reply. */
export function serve(handler: (req: Request) => Promise<Response> | Response): void {
  Deno.serve(async (req) => {
    if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
    const res = await handler(req);
    for (const [k, v] of Object.entries(corsHeaders)) res.headers.set(k, v);
    return res;
  });
}

export const admin = (): SupabaseClient =>
  createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });

/** Resolves the caller from their bearer token, or null when it is not valid. */
export async function caller(req: Request, db: SupabaseClient): Promise<User | null> {
  const token = req.headers.get("authorization")?.replace(/^Bearer\s+/i, "");
  if (!token) return null;
  const { data, error } = await db.auth.getUser(token);
  return error ? null : data.user;
}

export async function sha256(text: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

export const scrub = (text: string) =>
  text
    .replace(/[\w.+-]+@[\w-]+\.[\w.-]+/g, "[email]")
    .replace(/(?:\+?\d[\d\s-]{6,}\d)|(?:[٠-٩][٠-٩\s-]{6,}[٠-٩])/g, "[number]")
    .replace(/https?:\/\/\S+/g, "[link]");
