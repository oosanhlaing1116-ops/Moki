import webpush from "npm:web-push@3.6.7";
import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "https://oosanhlaing1116-ops.github.io",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-moki-webhook-secret",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
};

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return Response.json({ error: "Method not allowed" }, { status: 405, headers: corsHeaders });

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  let serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!serviceKey) {
    try { serviceKey = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") || "{}").default; } catch { /* no secret map */ }
  }
  if (!supabaseUrl || !serviceKey) return Response.json({ error: "Server credentials unavailable" }, { status: 503, headers: corsHeaders });

  const admin = createClient(supabaseUrl, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data: config, error: configError } = await admin.rpc("moki_get_push_config");
  if (configError || !config?.webhook_secret || !config?.vapid_private_key) {
    console.error("Moki push config unavailable:", configError?.message || "missing vault values");
    return Response.json({ error: "Push secrets are not configured in Vault" }, { status: 503, headers: corsHeaders });
  }

  let event: any;
  try { event = await req.json(); } catch { return Response.json({ error: "Invalid JSON" }, { status: 400, headers: corsHeaders }); }

  let recipientId: string;
  let notificationBody: string;
  let notificationTag: string;

  if (event?.action === "test") {
    const authorization = req.headers.get("Authorization") || "";
    const token = authorization.startsWith("Bearer ") ? authorization.slice(7) : "";
    if (!token) return Response.json({ error: "Sign in required" }, { status: 401, headers: corsHeaders });
    const { data: authData, error: authError } = await admin.auth.getUser(token);
    if (authError || !authData?.user?.id) return Response.json({ error: "Invalid session" }, { status: 401, headers: corsHeaders });
    recipientId = authData.user.id;
    notificationBody = "Moki Test Push — ဒီ Device သို့ Push Notification ပို့စမ်းထားပါသည်။";
    notificationTag = "moki-test-" + crypto.randomUUID();
  } else {
    if (req.headers.get("x-moki-webhook-secret") !== config.webhook_secret) {
      return Response.json({ error: "Unauthorized" }, { status: 401, headers: corsHeaders });
    }
    const row = event?.record;
    if (event?.type !== "INSERT" || event?.table !== "notifications" || event?.schema !== "public" || !row?.user_id || !row?.id) {
      return Response.json({ ignored: true }, { headers: corsHeaders });
    }
    recipientId = row.user_id;
    notificationBody = String(row.message || "Moki မှ Notification အသစ်ရရှိသည်။").slice(0, 180);
    notificationTag = "moki-" + String(row.id);
  }

  // Suspended or missing profiles must never receive test or webhook push notifications.
  const { data: recipientProfile, error: profileError } = await admin
    .from("profiles").select("account_status").eq("id", recipientId).maybeSingle();
  if (profileError) {
    console.error("Moki push recipient status lookup failed:", profileError.message);
    return Response.json({ error: "Could not verify recipient account status" }, { status: 500, headers: corsHeaders });
  }
  if (!recipientProfile || recipientProfile.account_status !== "active") {
    return Response.json({ sent: 0, failed: 0, reason: "Recipient account is not active" }, { headers: corsHeaders });
  }

  const { data: preferencesRow, error: preferencesError } = await admin
    .from("moki_user_settings").select("preferences").eq("user_id", recipientId).maybeSingle();
  if (preferencesError) {
    console.error("Moki push preference lookup failed:", preferencesError.message);
    return Response.json({ error: "Could not verify push preference" }, { status: 500, headers: corsHeaders });
  }
  if (preferencesRow?.preferences?.push_notifications === false) {
    return Response.json({ sent: 0, failed: 0, reason: "Push notifications disabled by recipient" }, { headers: corsHeaders });
  }

  const { data: rows, error } = await admin.from("moki_push_subscriptions")
    .select("endpoint,subscription").eq("user_id", recipientId);
  if (error) return Response.json({ error: "Could not load push subscriptions" }, { status: 500, headers: corsHeaders });
  if (!rows?.length) return Response.json({ sent: 0, failed: 0, reason: "No registered devices" }, { headers: corsHeaders });

  const vapidPublic = "BEE9alClwX17xg-8mZ-sQghuxsSbFdSES00imrpM_ulkjEZsBSCwlmx_HMkcxk83iQ8CP2K5c44Q04C2ndnYsss";
  webpush.setVapidDetails("https://oosanhlaing1116-ops.github.io/Moki/", vapidPublic, config.vapid_private_key);
  const payload = JSON.stringify({
    title: "Moki",
    body: notificationBody,
    url: "https://oosanhlaing1116-ops.github.io/Moki/#alerts",
    tag: notificationTag,
  });

  let sent = 0, failed = 0;
  for (const item of rows) {
    try {
      await webpush.sendNotification(item.subscription, payload);
      sent++;
    } catch (err) {
      failed++;
      const status = Number((err as any)?.statusCode || 0);
      if (status === 404 || status === 410) {
        await admin.from("moki_push_subscriptions").delete().eq("endpoint", item.endpoint);
      } else {
        console.error("Push delivery failed:", status || "unknown");
      }
    }
  }
  return Response.json({ sent, failed }, { headers: corsHeaders });
});
