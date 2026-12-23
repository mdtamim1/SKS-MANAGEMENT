import { createClient } from "jsr:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
};

function json(data: unknown, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "GET" && req.method !== "POST") {
    return json({ error: "Method not allowed" }, 405);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !serviceRoleKey) {
    return json({ error: "Server configuration missing" }, 500);
  }

  const adminClient = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data: existing, error: readErr } = await adminClient
    .from("app_keepalive_heartbeats")
    .select("id, last_ping_at, ping_count, source")
    .eq("id", 1)
    .maybeSingle();

  if (readErr) {
    return json({ status: "error", message: readErr.message }, 500);
  }

  const now = new Date();
  const prevAt = existing?.last_ping_at ? new Date(existing.last_ping_at) : null;
  const elapsedMs = prevAt ? now.getTime() - prevAt.getTime() : Number.MAX_SAFE_INTEGER;

  // Throttle writes to at most once per hour while always executing a genuine DB query
  if (!existing || elapsedMs >= 60 * 60 * 1000) {
    const nextCount = Number(existing?.ping_count ?? 0) + 1;
    const sourceHeader = req.headers.get("x-keepalive-source")?.slice(0, 64) ?? "scheduled_ping";
    const { data: updated, error: writeErr } = await adminClient
      .from("app_keepalive_heartbeats")
      .upsert(
        {
          id: 1,
          last_ping_at: now.toISOString(),
          ping_count: nextCount,
          source: sourceHeader,
        },
        { onConflict: "id" },
      )
      .select("last_ping_at, ping_count")
      .single();

    if (writeErr) {
      return json({ status: "error", message: writeErr.message }, 500);
    }

    return json({
      status: "alive",
      ping_count: updated.ping_count,
      last_ping_at: updated.last_ping_at,
    });
  }

  return json({
    status: "alive",
    ping_count: existing.ping_count,
    last_ping_at: existing.last_ping_at,
  });
});
