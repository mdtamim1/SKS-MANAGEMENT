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

// deno-lint-ignore no-explicit-any
async function fetchAllRows(adminClient: any, table: string, orderCol = "id") {
  const all: Record<string, unknown>[] = [];
  const pageSize = 1000;
  let from = 0;

  while (true) {
    const { data, error } = await adminClient
      .from(table)
      .select("*")
      .order(orderCol, { ascending: true })
      .range(from, from + pageSize - 1);
    if (error) {
      throw new Error(`Backup read failed on ${table}: ${error.message}`);
    }
    const batch = (data ?? []) as Record<string, unknown>[];
    all.push(...batch);
    if (batch.length < pageSize) break;
    from += pageSize;
  }

  return all;
}

// deno-lint-ignore no-explicit-any
async function listBucketFiles(adminClient: any, bucket: string) {
  const collected: { path: string; id: string | null; updated_at: string | null; size: number | null }[] = [];

  async function walk(prefix: string) {
    const { data, error } = await adminClient.storage.from(bucket).list(prefix, { limit: 1000 });
    if (error || !data) return;
    for (const item of data) {
      const fullPath = prefix ? `${prefix}/${item.name}` : item.name;
      if (item.id === null) {
        await walk(fullPath);
      } else {
        const meta = (item.metadata ?? {}) as Record<string, unknown>;
        collected.push({
          path: fullPath,
          id: item.id,
          updated_at: item.updated_at ?? null,
          size: typeof meta.size === "number" ? meta.size : null,
        });
      }
    }
  }

  await walk("");
  return collected;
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

  const backupId = crypto.randomUUID();
  const exportedAt = new Date().toISOString();

  // Ordered table specs (excludes ephemeral secret hash tables edit_grants / idempotency_keys)
  const tableSpecs: Array<[string, string]> = [
    ["app_settings", "id"],
    ["profiles", "id"],
    ["profile_sensitive_docs", "profile_id"],
    ["salary_rates", "id"],
    ["equity_share_sets", "id"],
    ["equity_shares", "id"],
    ["wallets", "id"],
    ["manager_permissions", "profile_id"],
    ["period_locks", "period_month"],
    ["approval_thresholds", "entity_type"],
    ["expense_sectors", "id"],
    ["clients", "id"],
    ["jobs", "id"],
    ["job_collections", "id"],
    ["job_bills", "id"],
    ["expenses", "id"],
    ["expense_funders", "id"],
    ["expense_splits", "id"],
    ["wallet_entries", "id"],
    ["payroll_accruals", "id"],
    ["advances", "id"],
    ["payouts", "id"],
    ["profit_allocations", "id"],
    ["owner_transactions", "id"],
    ["party_entries", "id"],
    ["approvals", "id"],
    ["audit_logs", "created_at"],
    ["notifications", "created_at"],
    ["notification_deliveries", "created_at"],
    ["ledger_owners", "created_at"],
    ["ledger_owner_txns", "created_at"],
    ["ledger_staff", "created_at"],
    ["ledger_staff_txns", "created_at"],
    ["ledger_works", "created_at"],
    ["ledger_work_txns", "created_at"],
    ["ledger_bills_expenses", "created_at"],
  ];

  const tables: Record<string, Record<string, unknown>[]> = {};
  const counts: Record<string, number> = {};

  for (const [tableName, orderCol] of tableSpecs) {
    const rows = await fetchAllRows(adminClient, tableName, orderCol);
    tables[tableName] = rows;
    counts[tableName] = rows.length;
  }

  const storageInventory = {
    vouchers: await listBucketFiles(adminClient, "vouchers"),
    avatars: await listBucketFiles(adminClient, "avatars"),
    payslips: await listBucketFiles(adminClient, "payslips"),
  };

  await adminClient.from("audit_logs").insert({
    actor_id: callerId,
    actor_name: callerProfile.full_name,
    actor_role: callerProfile.role,
    device_slot: "desktop",
    action: "export_backup",
    entity_type: "system_backup",
    entity_id: backupId,
    reason: "Super Admin manual JSON/storage inventory backup export",
    after_json: {
      backup_id: backupId,
      exported_at: exportedAt,
      row_counts: counts,
    },
  });

  return json({
    backup_id: backupId,
    schema_version: "sks-management-v1",
    exported_at: exportedAt,
    exported_by: {
      id: callerId,
      name: callerProfile.full_name,
      role: callerProfile.role,
    },
    counts,
    storage_inventory: storageInventory,
    tables,
  });
});
