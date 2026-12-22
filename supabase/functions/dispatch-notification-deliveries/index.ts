import { createClient } from "jsr:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-cron-secret",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(data: unknown, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function moneyFormat(paisa: number): string {
  const neg = paisa < 0;
  const abs = Math.abs(paisa);
  const whole = Math.floor(abs / 100);
  const frac = String(abs % 100).padStart(2, "0");
  const s = String(whole);
  let grouped = s;
  if (s.length > 3) {
    const last3 = s.slice(-3);
    let rest = s.slice(0, -3);
    const chunks: string[] = [];
    while (rest.length > 2) {
      chunks.unshift(rest.slice(-2));
      rest = rest.slice(0, -2);
    }
    if (rest.length > 0) chunks.unshift(rest);
    grouped = `${chunks.join(",")},${last3}`;
  }
  return `${neg ? "−" : ""}৳${grouped}.${frac}`;
}

function escapeHtml(raw: string): string {
  return raw
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;");
}

function buildEmailHtml(
  notif: Record<string, unknown>,
  profile: Record<string, unknown>,
): { subject: string; html: string; text: string } {
  const titleEn = String(notif.title_en ?? "SKS MANAGEMENT Notification");
  const titleBn = String(notif.title_bn ?? "");
  const bodyEn = String(notif.body_en ?? "");
  const bodyBn = String(notif.body_bn ?? "");
  const category = String(notif.category ?? "system");
  const meta = (notif.metadata as Record<string, unknown>) ?? {};
  const name = String(profile.full_name ?? "Team Member");
  const staffCode = String(profile.staff_code ?? "");

  if (category === "payout_received") {
    const payoutNo = String(meta.payout_no ?? "");
    const gross = Number(meta.gross_settled_paisa ?? 0);
    const rec = Number(meta.advance_recovered_paisa ?? 0);
    const cash = Number(meta.cash_paid_paisa ?? 0);
    const channel = String(meta.channel ?? "Cash");
    const payoutDate = String(meta.payout_date ?? "");

    const subject = `SKS MANAGEMENT • Payment Receipt ${payoutNo} (${moneyFormat(cash)})`;
    const html = `
      <div style="font-family:Inter,Arial,sans-serif;background:#F7F6F2;padding:24px;color:#0F1B2D;">
        <div style="max-width:560px;margin:0 auto;background:#FFFFFF;border:1px solid #D9D6CE;border-radius:6px;padding:24px;">
          <div style="border-bottom:2px solid #9A7B3F;padding-bottom:12px;margin-bottom:16px;">
            <strong style="font-size:15px;letter-spacing:0.6px;color:#0F1B2D;">SKS MANAGEMENT</strong>
            <div style="font-size:12px;color:#5A6577;">Official Salary / Payout Receipt • ${escapeHtml(payoutNo)}</div>
          </div>
          <p style="margin:0 0 8px;font-size:14px;">Dear <strong>${escapeHtml(name)}</strong> (${escapeHtml(staffCode)}),</p>
          <p style="margin:0 0 6px;font-size:13.5px;color:#0F1B2D;">${escapeHtml(bodyEn)}</p>
          <p style="margin:0 0 16px;font-size:13.5px;color:#4A5568;">${escapeHtml(bodyBn)}</p>
          <table style="width:100%;border-collapse:collapse;font-size:13px;border:1px solid #D9D6CE;">
            <tr style="background:#F0EEE8;"><td style="padding:8px 10px;border-bottom:1px solid #D9D6CE;">Payout Date</td><td style="padding:8px 10px;border-bottom:1px solid #D9D6CE;text-align:right;font-weight:600;">${escapeHtml(payoutDate)}</td></tr>
            <tr><td style="padding:8px 10px;border-bottom:1px solid #D9D6CE;">Payment Channel</td><td style="padding:8px 10px;border-bottom:1px solid #D9D6CE;text-align:right;font-weight:600;">${escapeHtml(channel)}</td></tr>
            <tr><td style="padding:8px 10px;border-bottom:1px solid #D9D6CE;">Gross Settled</td><td style="padding:8px 10px;border-bottom:1px solid #D9D6CE;text-align:right;font-family:monospace;">${escapeHtml(moneyFormat(gross))}</td></tr>
            <tr><td style="padding:8px 10px;border-bottom:1px solid #D9D6CE;">Advance Recovered</td><td style="padding:8px 10px;border-bottom:1px solid #D9D6CE;text-align:right;font-family:monospace;">${escapeHtml(moneyFormat(rec))}</td></tr>
            <tr style="background:#EBF5F0;"><td style="padding:10px;font-weight:700;">Net Cash Paid</td><td style="padding:10px;text-align:right;font-weight:700;color:#1F6F4A;font-family:monospace;">${escapeHtml(moneyFormat(cash))}</td></tr>
          </table>
          <p style="margin:16px 0 0;font-size:11.5px;color:#5A6577;">You can view and download your PDF salary slip inside the SKS MANAGEMENT mobile app.</p>
        </div>
      </div>`;
    const text = `SKS MANAGEMENT — Receipt ${payoutNo}\nRecipient: ${name} (${staffCode})\nDate: ${payoutDate}\nChannel: ${channel}\nGross Settled: ${moneyFormat(gross)}\nAdvance Recovered: ${moneyFormat(rec)}\nNet Cash Paid: ${moneyFormat(cash)}\n\n${bodyBn}`;
    return { subject, html, text };
  }

  const subject = `SKS MANAGEMENT • ${titleEn}`;
  const html = `
    <div style="font-family:Inter,Arial,sans-serif;background:#F7F6F2;padding:24px;color:#0F1B2D;">
      <div style="max-width:560px;margin:0 auto;background:#FFFFFF;border:1px solid #D9D6CE;border-radius:6px;padding:24px;">
        <strong style="font-size:15px;">SKS MANAGEMENT</strong>
        <h3 style="margin:10px 0 6px;font-size:16px;">${escapeHtml(titleEn)}</h3>
        ${titleBn ? `<p style="margin:0 0 10px;font-size:14px;color:#4A5568;">${escapeHtml(titleBn)}</p>` : ""}
        <p style="margin:0 0 6px;font-size:13.5px;">Hello ${escapeHtml(name)} (${escapeHtml(staffCode)}),</p>
        <p style="margin:0 0 8px;font-size:13.5px;">${escapeHtml(bodyEn)}</p>
        ${bodyBn ? `<p style="margin:0;font-size:13px;color:#4A5568;">${escapeHtml(bodyBn)}</p>` : ""}
      </div>
    </div>`;
  const text = `${titleEn}\n${titleBn}\n\n${bodyEn}\n${bodyBn}`;
  return { subject, html, text };
}

function base64UrlEncode(input: Uint8Array | string): string {
  const bytes = typeof input === "string" ? new TextEncoder().encode(input) : input;
  let bin = "";
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

function pemToArrayBuffer(pem: string): ArrayBuffer {
  const b64 = pem
    .replace(/-----BEGIN PRIVATE KEY-----/g, "")
    .replace(/-----END PRIVATE KEY-----/g, "")
    .replace(/\s+/g, "");
  const bin = atob(b64);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
  return bytes.buffer;
}

async function getFcmAccessToken(serviceAccountJson: string): Promise<{
  projectId: string;
  accessToken: string;
}> {
  const sa = JSON.parse(serviceAccountJson) as {
    project_id: string;
    client_email: string;
    private_key: string;
  };
  const nowSec = Math.floor(Date.now() / 1000);
  const header = base64UrlEncode(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claim = base64UrlEncode(
    JSON.stringify({
      iss: sa.client_email,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: "https://oauth2.googleapis.com/token",
      iat: nowSec,
      exp: nowSec + 3600,
    }),
  );
  const signingInput = `${header}.${claim}`;
  const cryptoKey = await crypto.subtle.importKey(
    "pkcs8",
    pemToArrayBuffer(sa.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sig = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    cryptoKey,
    new TextEncoder().encode(signingInput),
  );
  const jwt = `${signingInput}.${base64UrlEncode(new Uint8Array(sig))}`;

  const tokenResp = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: jwt,
    }),
  });

  if (!tokenResp.ok) {
    throw new Error(`Google OAuth error (${tokenResp.status}): ${await tokenResp.text()}`);
  }
  const tokenData = (await tokenResp.json()) as { access_token: string };
  return { projectId: sa.project_id, accessToken: tokenData.access_token };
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
  const cronSecret = Deno.env.get("DISPATCH_CRON_SECRET");
  const resendApiKey = Deno.env.get("RESEND_API_KEY");
  const resendFrom =
    Deno.env.get("RESEND_FROM_EMAIL") ?? "SKS MANAGEMENT <noreply@sks-management.app>";
  const fcmSaJson = Deno.env.get("FCM_SERVICE_ACCOUNT_JSON");

  if (!supabaseUrl || !supabaseAnonKey || !serviceRoleKey) {
    return json({ error: "Server configuration missing" }, 500);
  }

  const adminClient = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  // Authorize via CRON secret / service_role OR authenticated Owner/Manager/Super Admin JWT
  const reqCron = req.headers.get("x-cron-secret") ?? "";
  const authHeader = req.headers.get("Authorization") ?? "";
  const bearer = authHeader.replace(/^Bearer\s+/i, "").trim();

  let authorized = Boolean(cronSecret && reqCron === cronSecret) || bearer === serviceRoleKey;
  if (!authorized && bearer) {
    const callerClient = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: `Bearer ${bearer}` } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: userData } = await callerClient.auth.getUser(bearer);
    if (userData?.user) {
      const { data: prof } = await adminClient
        .from("profiles")
        .select("role, status")
        .eq("id", userData.user.id)
        .single();
      if (prof && prof.status === "active" && ["super_admin", "owner", "manager"].includes(prof.role)) {
        authorized = true;
      }
    }
  }

  if (!authorized) {
    return json({ error: "Unauthorized dispatcher invocation" }, 401);
  }

  const body = (await req.json().catch(() => ({}))) as Record<string, unknown>;
  const limit = Math.min(50, Math.max(1, Number(body.limit ?? 25)));
  const nowIso = new Date().toISOString();

  const { data: queue, error: qErr } = await adminClient
    .from("notification_deliveries")
    .select(
      "id, notification_id, channel, status, attempt_count, notifications!inner(id, recipient_id, category, title_en, title_bn, body_en, body_bn, metadata)",
    )
    .in("status", ["queued", "failed"])
    .in("channel", ["email", "fcm_push"])
    .lt("attempt_count", 5)
    .or(`next_retry_at.is.null,next_retry_at.lte.${nowIso}`)
    .order("created_at", { ascending: true })
    .limit(limit);

  if (qErr) {
    return json({ error: qErr.message }, 500);
  }

  if (!queue || queue.length === 0) {
    return json({ processed: 0, sent: 0, failed: 0, skipped: 0 });
  }

  let fcmAuth: { projectId: string; accessToken: string } | null = null;
  let fcmInitError: string | null = null;
  if (fcmSaJson) {
    try {
      fcmAuth = await getFcmAccessToken(fcmSaJson);
    } catch (e) {
      fcmInitError = String(e);
    }
  }

  let sent = 0;
  let failed = 0;
  let skipped = 0;

  for (const row of queue) {
    const notif = row.notifications as unknown as Record<string, unknown>;
    const recipientId = String(notif.recipient_id);
    const nextAttempt = Number(row.attempt_count ?? 0) + 1;
    const backoffMinutes = Math.pow(2, nextAttempt);
    const nextRetry = new Date(Date.now() + backoffMinutes * 60 * 1000).toISOString();

    await adminClient
      .from("notification_deliveries")
      .update({ status: "processing", updated_at: new Date().toISOString() })
      .eq("id", row.id);

    const { data: recipient } = await adminClient
      .from("profiles")
      .select("id, full_name, staff_code, email, status")
      .eq("id", recipientId)
      .single();

    if (!recipient || recipient.status !== "active") {
      await adminClient
        .from("notification_deliveries")
        .update({
          status: "skipped",
          attempt_count: nextAttempt,
          last_error: "Recipient missing or inactive",
          next_retry_at: null,
          updated_at: new Date().toISOString(),
        })
        .eq("id", row.id);
      skipped++;
      continue;
    }

    if (row.channel === "email") {
      if (!resendApiKey) {
        await adminClient
          .from("notification_deliveries")
          .update({
            status: "failed",
            attempt_count: nextAttempt,
            last_error: "RESEND_API_KEY secret not configured on Supabase project",
            next_retry_at: null,
            updated_at: new Date().toISOString(),
          })
          .eq("id", row.id);
        failed++;
        continue;
      }

      try {
        const msg = buildEmailHtml(notif, recipient);
        const resp = await fetch("https://api.resend.com/emails", {
          method: "POST",
          headers: {
            Authorization: `Bearer ${resendApiKey}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({
            from: resendFrom,
            to: [recipient.email],
            subject: msg.subject,
            html: msg.html,
            text: msg.text,
          }),
        });

        if (!resp.ok) {
          throw new Error(`Resend HTTP ${resp.status}: ${await resp.text()}`);
        }
        const sentBody = (await resp.json()) as { id?: string };
        await adminClient
          .from("notification_deliveries")
          .update({
            status: "sent",
            attempt_count: nextAttempt,
            provider_message_id: sentBody.id ?? null,
            last_error: null,
            next_retry_at: null,
            updated_at: new Date().toISOString(),
          })
          .eq("id", row.id);
        sent++;
      } catch (err) {
        await adminClient
          .from("notification_deliveries")
          .update({
            status: "failed",
            attempt_count: nextAttempt,
            last_error: String(err).slice(0, 500),
            next_retry_at: nextRetry,
            updated_at: new Date().toISOString(),
          })
          .eq("id", row.id);
        failed++;
      }
      continue;
    }

    if (row.channel === "fcm_push") {
      if (!fcmSaJson) {
        await adminClient
          .from("notification_deliveries")
          .update({
            status: "failed",
            attempt_count: nextAttempt,
            last_error: "FCM_SERVICE_ACCOUNT_JSON secret not configured on Supabase project",
            next_retry_at: null,
            updated_at: new Date().toISOString(),
          })
          .eq("id", row.id);
        failed++;
        continue;
      }

      if (!fcmAuth) {
        await adminClient
          .from("notification_deliveries")
          .update({
            status: "failed",
            attempt_count: nextAttempt,
            last_error: fcmInitError ?? "Unable to mint FCM OAuth token",
            next_retry_at: nextRetry,
            updated_at: new Date().toISOString(),
          })
          .eq("id", row.id);
        failed++;
        continue;
      }

      const { data: sessTokens } = await adminClient
        .from("user_device_sessions")
        .select("fcm_token")
        .eq("user_id", recipientId)
        .eq("is_active", true)
        .not("fcm_token", "is", null);

      const tokens = (sessTokens ?? [])
        .map((s) => String(s.fcm_token ?? "").trim())
        .filter((t) => t.length > 0);

      if (tokens.length === 0) {
        await adminClient
          .from("notification_deliveries")
          .update({
            status: "skipped",
            attempt_count: nextAttempt,
            last_error: "No active FCM device token registered for recipient",
            next_retry_at: null,
            updated_at: new Date().toISOString(),
          })
          .eq("id", row.id);
        skipped++;
        continue;
      }

      try {
        let lastMsgId: string | null = null;
        for (const fcmToken of tokens) {
          const pushResp = await fetch(
            `https://fcm.googleapis.com/v1/projects/${fcmAuth.projectId}/messages:send`,
            {
              method: "POST",
              headers: {
                Authorization: `Bearer ${fcmAuth.accessToken}`,
                "Content-Type": "application/json",
              },
              body: JSON.stringify({
                message: {
                  token: fcmToken,
                  notification: {
                    title: String(notif.title_en ?? "SKS MANAGEMENT"),
                    body: String(notif.body_en ?? ""),
                  },
                  data: {
                    category: String(notif.category ?? "system"),
                    notification_id: String(notif.id),
                  },
                },
              }),
            },
          );
          if (!pushResp.ok) {
            throw new Error(`FCM HTTP ${pushResp.status}: ${await pushResp.text()}`);
          }
          const pData = (await pushResp.json()) as { name?: string };
          lastMsgId = pData.name ?? lastMsgId;
        }

        await adminClient
          .from("notification_deliveries")
          .update({
            status: "sent",
            attempt_count: nextAttempt,
            provider_message_id: lastMsgId,
            last_error: null,
            next_retry_at: null,
            updated_at: new Date().toISOString(),
          })
          .eq("id", row.id);
        sent++;
      } catch (err) {
        await adminClient
          .from("notification_deliveries")
          .update({
            status: "failed",
            attempt_count: nextAttempt,
            last_error: String(err).slice(0, 500),
            next_retry_at: nextRetry,
            updated_at: new Date().toISOString(),
          })
          .eq("id", row.id);
        failed++;
      }
    }
  }

  return json({
    processed: queue.length,
    sent,
    failed,
    skipped,
  });
});
