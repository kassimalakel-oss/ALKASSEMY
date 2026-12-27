import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.0";


function projectSecretKey(): string {
  const raw = Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}";
  try {
    const keys = JSON.parse(raw);
    if (typeof keys?.default === "string" && keys.default.length > 20) return keys.default;
  } catch { /* legacy project key fallback */ }
  return Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
}
function projectPublishableKey(): string {
  const raw = Deno.env.get("SUPABASE_PUBLISHABLE_KEYS") ?? "{}";
  try {
    const keys = JSON.parse(raw);
    if (typeof keys?.default === "string" && keys.default.length > 20) return keys.default;
  } catch { /* legacy project key fallback */ }
  return Deno.env.get("SUPABASE_ANON_KEY") ?? "";
}
const serviceFetch: typeof fetch = (input, init = {}) => {
  const headers = new Headers(init.headers);
  headers.delete("Authorization");
  return fetch(input, { ...init, headers });
};

const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status, headers: { "content-type": "application/json", "cache-control": "no-store" },
});
Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json({ success: false, error: "method_not_allowed" }, 405);
  const authorization = req.headers.get("authorization") ?? "";
  if (!authorization.startsWith("Bearer ")) return json({ success: false, error: "authentication_required" }, 401);
  const token = authorization.slice(7);
  const url = Deno.env.get("SUPABASE_URL");
  const anonKey = projectPublishableKey();
  const serviceKey = projectSecretKey();
  if (!url || !anonKey || !serviceKey) return json({ success: false, error: "server_configuration_error" }, 500);
  try {
    const userClient = createClient(url, anonKey, {
      auth: { persistSession: false, autoRefreshToken: false },
      global: { headers: { Authorization: "Bearer " + token } },
    });
    const { data: authData, error: authError } = await userClient.auth.getUser(token);
    if (authError || !authData.user) return json({ success: false, error: "invalid_session" }, 401);
    const body = await req.json();
    const companyId = String(body?.company_id ?? "");
    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(companyId)) {
      return json({ success: false, error: "company_id_required" }, 400);
    }
    const { data: authorized, error: permissionError } = await userClient.rpc("integration_authorize_worker_bootstrap", {
      p_company_id: companyId,
    });
    if (permissionError || authorized !== true) return json({ success: false, error: "integration_manage_permission_required" }, 403);

    const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false }, global: { fetch: serviceFetch } });
    const { data: jobId, error: scheduleError } = await admin.rpc("integration_worker_schedule_cron");
    if (scheduleError) {
      console.error("integration scheduler activation failed", scheduleError.code ?? "database_error");
      return json({ success: false, error: "scheduler_activation_failed" }, 500);
    }
    return json({ success: true, scheduler: "active", interval: "every_minute", job_id: jobId });
  } catch (error) {
    console.error("integration scheduler bootstrap failed", error instanceof Error ? error.message : "unknown");
    return json({ success: false, error: "scheduler_bootstrap_failed" }, 500);
  }
});