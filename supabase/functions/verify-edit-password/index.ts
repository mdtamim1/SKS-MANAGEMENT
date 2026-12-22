import { createClient } from "jsr:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(data: unknown, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function decodeJwtPayload(token: string): Record<string, unknown> | null {
  try {
    const parts = token.split(".");
    if (parts.length !== 3) return null;
    const b64 = parts[1].replace(/-/g, "+").replace(/_/g, "/");
    const padded = b64 + "=".repeat((4 - (b64.length % 4)) % 4);
    return JSON.parse(atob(padded));
  } catch {
    return null;
  }
}

function toHex(bytes: Uint8Array): string {
  return Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");
}

async function sha256Hex(input: string): Promise<string> {
  const data = new TextEncoder().encode(input);
  const digest = await crypto.subtle.digest("SHA-256", data);
  return toHex(new Uint8Array(digest));
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return json({ error: "Method not allowed" }, 405);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

  if (!supabaseUrl || !supabaseAnonKey || !serviceRoleKey) {
    return json({ error: "Server configuration missing" }, 500);
  }

  const authHeader = req.headers.get("Authorization") ?? "";
  const token = authHeader.replace(/^Bearer\s+/i, "").trim();
  if (!token) {
    return json({ error: "Missing Authorization header" }, 401);
  }

  const callerClient = createClient(supabaseUrl, supabaseAnonKey, {
    global: { headers: { Authorization: `Bearer ${token}` } },
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data: userData, error: userErr } = await callerClient.auth.getUser(token);
  if (userErr || !userData?.user) {
    return json({ error: "Invalid or expired token" }, 401);
  }

  const claims = decodeJwtPayload(token);
  const aal = typeof claims?.aal === "string" ? claims.aal : "";
  const sessionId = typeof claims?.session_id === "string" ? claims.session_id : "";
  if (!sessionId) {
    return json({ error: "SESSION_ID_MISSING" }, 403);
  }

  const adminClient = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const callerId = userData.user.id;

  const { data: callerProfile, error: profErr } = await adminClient
    .from("profiles")
    .select("id, email, role, status")
    .eq("id", callerId)
    .single();

  if (
    profErr ||
    !callerProfile ||
    callerProfile.status !== "active" ||
    !["super_admin", "owner", "manager"].includes(callerProfile.role)
  ) {
    return json({ error: "FORBIDDEN: Only active Owner, Manager, or Super Admin can request edit grants" }, 403);
  }

  if (callerProfile.role === "super_admin" && aal !== "aal2") {
    return json({ error: "MFA_REQUIRED: Super Admin requires AAL2 verification" }, 403);
  }

  const { data: activeSess } = await adminClient
    .from("user_device_sessions")
    .select("id")
    .eq("user_id", callerId)
    .eq("auth_session_id", sessionId)
    .eq("is_active", true)
    .maybeSingle();

  if (!activeSess) {
    return json({ error: "SESSION_REVOKED: Active device session not found" }, 401);
  }

  const body = (await req.json().catch(() => ({}))) as Record<string, unknown>;
  const password = String(body.password ?? "");
  const targetTable = String(body.target_table ?? "");
  const targetId = String(body.target_id ?? "");
  const reason = String(body.reason ?? "").trim();
  const payload = body.payload;

  if (!["jobs", "expenses"].includes(targetTable)) {
    return json({ error: "Unsupported target_table" }, 400);
  }
  if (!targetId || reason.length < 10 || !password) {
    return json({ error: "Password, target_id, and reason (>= 10 characters) are required" }, 400);
  }
  if (typeof payload !== "object" || payload === null || Array.isArray(payload)) {
    return json({ error: "Edit payload object is required" }, 400);
  }

  // Enforce 5 failed attempts in 15 minutes rate limit
  const cutoffIso = new Date(Date.now() - 15 * 60 * 1000).toISOString();
  const { count: failedCount, error: countErr } = await adminClient
    .from("edit_auth_attempts")
    .select("id", { count: "exact", head: true })
    .eq("user_id", callerId)
    .eq("succeeded", false)
    .gte("attempted_at", cutoffIso);

  if (countErr) {
    return json({ error: "Unable to verify attempt quota" }, 500);
  }

  const failures = failedCount ?? 0;
  if (failures >= 5) {
    return json(
      {
        error: "TOO_MANY_ATTEMPTS: 5 wrong passwords entered. Please wait 15 minutes before trying again.",
        cooldown_minutes: 15,
      },
      429,
    );
  }

  // Verify caller's real password via isolated non-persisting auth client
  const verifyClient = createClient(supabaseUrl, supabaseAnonKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data: pwData, error: pwErr } = await verifyClient.auth.signInWithPassword({
    email: callerProfile.email,
    password,
  });

  const tempAccessToken = pwData?.session?.access_token;
  if (tempAccessToken) {
    try {
      await adminClient.auth.admin.signOut(tempAccessToken);
    } catch {
      // Best-effort cleanup of verification-only session
    }
  }

  const passwordValid = !pwErr && pwData?.user?.id === callerId;
  await adminClient.from("edit_auth_attempts").insert({
    user_id: callerId,
    succeeded: passwordValid,
  });

  if (!passwordValid) {
    const remaining = Math.max(0, 5 - (failures + 1));
    return json(
      {
        error: `INVALID_PASSWORD: Incorrect password. ${remaining} attempt(s) remaining before 15-minute cooldown.`,
        remaining_attempts: remaining,
      },
      401,
    );
  }

  const rawBytes = crypto.getRandomValues(new Uint8Array(32));
  const grantToken = toHex(rawBytes);
  const grantHash = await sha256Hex(grantToken);

  const { data: grantMeta, error: grantErr } = await adminClient.rpc("issue_edit_grant", {
    p_user_id: callerId,
    p_auth_session_id: sessionId,
    p_target_table: targetTable,
    p_target_id: targetId,
    p_payload: payload,
    p_grant_hash: grantHash,
    p_ttl_seconds: 120,
  });

  if (grantErr || !grantMeta) {
    return json(
      { error: grantErr?.message ?? "Failed to issue edit grant" },
      400,
    );
  }

  return json({
    grant_token: grantToken,
    target_version: grantMeta.target_version,
    expires_at: grantMeta.expires_at,
  });
});
