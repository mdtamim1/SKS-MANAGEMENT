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

  if (aal !== "aal2") {
    return json({ error: "MFA_REQUIRED: Super Admin requires AAL2 TOTP verification" }, 403);
  }
  if (!sessionId) {
    return json({ error: "SESSION_ID_MISSING" }, 403);
  }

  const adminClient = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const callerId = userData.user.id;

  const { data: callerProfile, error: profErr } = await adminClient
    .from("profiles")
    .select("id, full_name, role, status")
    .eq("id", callerId)
    .single();

  if (profErr || !callerProfile || callerProfile.role !== "super_admin" || callerProfile.status !== "active") {
    return json({ error: "FORBIDDEN: Active Super Admin role required" }, 403);
  }

  const { data: callerSession, error: sessErr } = await adminClient
    .from("user_device_sessions")
    .select("id, device_slot, is_active")
    .eq("user_id", callerId)
    .eq("auth_session_id", sessionId)
    .eq("is_active", true)
    .single();

  if (sessErr || !callerSession || callerSession.device_slot !== "desktop") {
    return json({ error: "FORBIDDEN: Active Super Admin desktop session required" }, 403);
  }

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json({ error: "Invalid JSON body" }, 400);
  }

  const action = String(body.action ?? "");

  async function writeAudit(act: string, entityType: string, entityId: string, reason: string | null, beforeJson: unknown, afterJson: unknown) {
    await adminClient.from("audit_logs").insert({
      actor_id: callerId,
      actor_name: callerProfile!.full_name,
      actor_role: callerProfile!.role,
      device_slot: callerSession!.device_slot,
      action: act,
      entity_type: entityType,
      entity_id: entityId,
      reason,
      before_json: beforeJson,
      after_json: afterJson,
    });
  }

  if (action === "create_user") {
    const email = String(body.email ?? "").trim().toLowerCase();
    const password = String(body.password ?? "");
    const fullName = String(body.full_name ?? "").trim();
    const staffCode = String(body.staff_code ?? "").trim();
    const role = String(body.role ?? "").trim();
    const designation = body.designation ? String(body.designation).trim() : null;
    const phone = body.phone ? String(body.phone).trim() : null;
    const nidNumber = body.nid_number ? String(body.nid_number).trim() : null;
    const monthlyRate = typeof body.monthly_rate_paisa === "number" ? body.monthly_rate_paisa : null;

    if (!email || password.length < 8 || !fullName || !staffCode) {
      return json({ error: "email, password (>=8 chars), full_name, and staff_code are required" }, 400);
    }
    if (!["super_admin", "owner", "manager", "staff"].includes(role)) {
      return json({ error: "Invalid role" }, 400);
    }

    const { data: createdAuth, error: createAuthErr } = await adminClient.auth.admin.createUser({
      email,
      password,
      email_confirm: true,
    });

    if (createAuthErr || !createdAuth?.user) {
      return json({ error: createAuthErr?.message ?? "Failed to create auth user" }, 400);
    }

    const newUid = createdAuth.user.id;
    const { data: profileRow, error: insProfErr } = await adminClient
      .from("profiles")
      .insert({
        id: newUid,
        staff_code: staffCode,
        full_name: fullName,
        role,
        designation,
        phone,
        email,
        status: "active",
      })
      .select()
      .single();

    if (insProfErr) {
      await adminClient.auth.admin.deleteUser(newUid);
      return json({ error: insProfErr.message }, 400);
    }

    if (nidNumber) {
      await adminClient.from("profile_sensitive_docs").upsert({
        profile_id: newUid,
        nid_number: nidNumber,
      });
    }

    if (monthlyRate !== null && ["staff", "manager"].includes(role)) {
      await adminClient.from("salary_rates").insert({
        profile_id: newUid,
        monthly_rate_paisa: monthlyRate,
        effective_from: new Date().toISOString().slice(0, 10),
        notes: "Initial provisioned rate",
        created_by: callerId,
      });
    }

    if (role === "manager") {
      await adminClient.from("manager_permissions").upsert({
        profile_id: newUid,
      });
    }

    await writeAudit("admin_create_user", "profile", newUid, "User provisioned by Super Admin", null, profileRow);
    return json({ user: profileRow }, 201);
  }

  if (action === "update_user") {
    const targetUserId = String(body.target_user_id ?? "");
    if (!targetUserId) return json({ error: "target_user_id required" }, 400);

    const { data: beforeProf, error: getErr } = await adminClient
      .from("profiles")
      .select("*")
      .eq("id", targetUserId)
      .single();

    if (getErr || !beforeProf) return json({ error: "Target user not found" }, 404);

    const updates: Record<string, unknown> = { updated_at: new Date().toISOString() };
    if (typeof body.full_name === "string" && body.full_name.trim()) updates.full_name = body.full_name.trim();
    if (typeof body.designation === "string") updates.designation = body.designation.trim() || null;
    if (typeof body.phone === "string") updates.phone = body.phone.trim() || null;
    if (typeof body.role === "string") {
      if (!["super_admin", "owner", "manager", "staff"].includes(body.role)) {
        return json({ error: "Invalid role" }, 400);
      }
      if (targetUserId === callerId && body.role !== "super_admin") {
        return json({ error: "Cannot demote self" }, 400);
      }
      updates.role = body.role;
    }
    if (typeof body.status === "string") {
      if (!["active", "suspended", "archived"].includes(body.status)) {
        return json({ error: "Invalid status" }, 400);
      }
      if (targetUserId === callerId && body.status !== "active") {
        return json({ error: "Cannot suspend or archive self" }, 400);
      }
      updates.status = body.status;
    }

    const { data: afterProf, error: updErr } = await adminClient
      .from("profiles")
      .update(updates)
      .eq("id", targetUserId)
      .select()
      .single();

    if (updErr) return json({ error: updErr.message }, 400);

    if (typeof body.nid_number === "string") {
      await adminClient.from("profile_sensitive_docs").upsert({
        profile_id: targetUserId,
        nid_number: body.nid_number.trim() || null,
        updated_at: new Date().toISOString(),
      });
    }

    // Revoke all sessions immediately on suspension, archival, or role change
    const statusChangedOut = afterProf.status !== "active";
    const roleChanged = afterProf.role !== beforeProf.role;
    if (statusChangedOut || roleChanged) {
      await adminClient
        .from("user_device_sessions")
        .update({
          is_active: false,
          revoked_at: new Date().toISOString(),
          revoked_reason: statusChangedOut ? `account_${afterProf.status}` : "role_changed",
        })
        .eq("user_id", targetUserId)
        .eq("is_active", true);
    }

    await writeAudit("admin_update_user", "profile", targetUserId, String(body.reason ?? "Admin profile update"), beforeProf, afterProf);
    return json({ user: afterProf });
  }

  if (action === "reset_password") {
    const targetUserId = String(body.target_user_id ?? "");
    const newPassword = String(body.new_password ?? "");
    if (!targetUserId || newPassword.length < 8) {
      return json({ error: "target_user_id and new_password (>=8 chars) required" }, 400);
    }

    const { error: pwErr } = await adminClient.auth.admin.updateUserById(targetUserId, {
      password: newPassword,
    });
    if (pwErr) return json({ error: pwErr.message }, 400);

    await writeAudit("admin_reset_password", "profile", targetUserId, String(body.reason ?? "Admin password reset"), null, { password_reset: true });
    return json({ ok: true });
  }

  if (action === "force_logout") {
    const targetSessionId = String(body.session_id ?? "");
    const reason = String(body.reason ?? "admin_force_logout");
    if (!targetSessionId) return json({ error: "session_id required" }, 400);

    const { data: revoked, error: revErr } = await adminClient
      .from("user_device_sessions")
      .update({
        is_active: false,
        revoked_at: new Date().toISOString(),
        revoked_reason: reason,
      })
      .eq("id", targetSessionId)
      .select()
      .single();

    if (revErr || !revoked) return json({ error: revErr?.message ?? "Session not found" }, 404);

    await writeAudit("admin_force_logout", "user_device_session", targetSessionId, reason, { is_active: true }, { is_active: false, revoked_reason: reason });
    return json({ session: revoked });
  }

  if (action === "list_sessions") {
    const { data: sessions, error: listErr } = await adminClient
      .from("user_device_sessions")
      .select("id, user_id, device_slot, device_label, is_active, created_at, revoked_at, revoked_reason, profiles!inner(full_name, staff_code, role, email)")
      .order("is_active", { ascending: false })
      .order("created_at", { ascending: false })
      .limit(100);

    if (listErr) return json({ error: listErr.message }, 400);
    return json({ sessions });
  }

  return json({ error: `Unsupported action: ${action}` }, 400);
});
