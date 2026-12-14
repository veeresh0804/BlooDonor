import { createClient } from "https://esm.sh/@supabase/supabase-js@2.119.0";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type, x-supabase-api-version",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

export function clientReply(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...cors,
      "Content-Type": "application/json",
      "Cache-Control": "no-store",
    },
  });
}

export async function authenticatedRequest(req: Request) {
  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: cors });
  }
  if (req.method !== "POST") {
    return clientReply({ error: "Method not allowed" }, 405);
  }
  const bearer = req.headers.get("Authorization");
  if (!bearer?.startsWith("Bearer ")) {
    return clientReply({ error: "Authentication required" }, 401);
  }
  const url = Deno.env.get("SUPABASE_URL");
  const publicKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serverKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !publicKey || !serverKey) {
    return clientReply({ error: "Service is unavailable" }, 503);
  }
  const options = { auth: { persistSession: false, autoRefreshToken: false } };
  const { data, error } = await createClient(url, publicKey, options)
    .auth.getUser(bearer.slice(7));
  if (error || !data.user) {
    return clientReply({ error: "Authentication required" }, 401);
  }
  return { userId: data.user.id, db: createClient(url, serverKey, options) };
}

export async function readClientInput(
  req: Request,
): Promise<Record<string, unknown> | null> {
  const reader = req.body?.getReader();
  if (!reader) return null;
  try {
    const buffer = new Uint8Array(2048);
    let length = 0;
    for (;;) {
      const { value, done } = await reader.read();
      if (done) break;
      if (length + value.length > buffer.length) {
        await reader.cancel();
        return null;
      }
      buffer.set(value, length);
      length += value.length;
    }
    const input: unknown = JSON.parse(
      new TextDecoder("utf-8", { fatal: true }).decode(
        buffer.subarray(0, length),
      ),
    );
    if (!input || typeof input !== "object" || Array.isArray(input)) {
      return null;
    }
    return input as Record<string, unknown>;
  } catch {
    return null;
  } finally {
    reader.releaseLock();
  }
}
