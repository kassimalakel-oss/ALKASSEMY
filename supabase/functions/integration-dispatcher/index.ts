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
const enc = new TextEncoder();
const constantTimeEqual = (a: Uint8Array, b: Uint8Array) => {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a[i] ^ b[i];
  return diff === 0;
};
const toHex = (bytes: Uint8Array) => Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");
async function sign(secret: string, timestamp: string, body: string) {
  const key = await crypto.subtle.importKey("raw", enc.encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return toHex(new Uint8Array(await crypto.subtle.sign("HMAC", key, enc.encode(timestamp + "." + body))));
}
function isPublicIPv4(ip: string) {
  const p = ip.split(".").map(Number);
  if (p.length !== 4 || p.some((x) => !Number.isInteger(x) || x < 0 || x > 255)) return false;
  const [a,b,c] = p;
  if (a === 0 || a === 10 || a === 127 || a >= 224) return false;
  if (a === 100 && b >= 64 && b <= 127) return false;
  if (a === 169 && b === 254) return false;
  if (a === 172 && b >= 16 && b <= 31) return false;
  if (a === 192 && (b === 168 || (b === 0 && c === 0) || (b === 0 && c === 2))) return false;
  if (a === 198 && (b === 18 || b === 19 || (b === 51 && c === 100))) return false;
  if (a === 203 && b === 0 && c === 113) return false;
  return true;
}
function isPublicIPv6(ip: string) {
  const v = ip.toLowerCase().split("%")[0];
  // Only global-unicast 2000::/3 is accepted. Special-use and documentation ranges are blocked.
  if (!(v.startsWith("2") || v.startsWith("3"))) return false;
  if (v.startsWith("2001:db8:") || v.startsWith("2001:0db8:") ||
      v.startsWith("2001:0000:") || v.startsWith("2002:")) return false;
  return true;
}
async function assertPublicDns(host: string) {
  const answers: string[] = [];
  for (const type of ["A", "AAAA"]) {
    const response = await fetch(
      "https://dns.google/resolve?name=" + encodeURIComponent(host) + "&type=" + type,
      { headers: { accept: "application/dns-json" }, redirect: "error", signal: AbortSignal.timeout(5000) },
    );
    if (!response.ok) throw new Error("dns_lookup_failed");
    const data = await response.json();
    if (data.Status !== 0) throw new Error("dns_resolution_failed");
    for (const answer of (data.Answer ?? [])) {
      if (answer.type === 1 || answer.type === 28) answers.push(String(answer.data));
    }
  }
  if (answers.length === 0 || answers.some((ip) => ip.includes(":") ? !isPublicIPv6(ip) : !isPublicIPv4(ip))) {
    throw new Error("destination_ip_not_public");
  }
}
function safeTarget(rawUrl: string, approvedHost: string | null) {
  const target = new URL(rawUrl);
  if (target.protocol !== "https:" || target.username || target.password ||
      (target.port && target.port !== "443") || !approvedHost ||
      target.hostname.toLowerCase() !== approvedHost.toLowerCase() ||
      /^\d{1,3}(\.\d{1,3}){3}$/.test(target.hostname) || target.hostname.includes(":") ||
      target.hostname.endsWith(".local") || target.hostname.endsWith(".internal")) {
    throw new Error("destination_not_approved");
  }
  return target;
}
Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json({ success: false, error: "method_not_allowed" }, 405);
  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = projectSecretKey();
  if (!serviceKey || !url) return json({ success: false, error: "server_configuration_error" }, 500);
  const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false }, global: { fetch: serviceFetch } });
  const suppliedToken = req.headers.get("x-integration-worker-token") ?? "";
  const { data: expectedToken, error: tokenError } = await admin.rpc("integration_worker_get_scheduler_token");
  if (tokenError || typeof expectedToken !== "string" ||
      !constantTimeEqual(enc.encode(suppliedToken), enc.encode(expectedToken))) {
    return json({ success: false, error: "worker_authentication_failed" }, 403);
  }

  let limit = 20;
  try {
    const body = await req.json();
    if (body?.limit !== undefined) limit = Math.max(1, Math.min(Number(body.limit) || 20, 50));
  } catch { /* empty body is acceptable */ }

  const { data: deliveries, error: claimError } = await admin.rpc("integration_worker_claim_deliveries", { p_limit: limit });
  if (claimError) {
    console.error("integration queue claim failed", claimError.code ?? "database_error");
    return json({ success: false, error: "queue_claim_failed" }, 500);
  }
  const rows = Array.isArray(deliveries) ? deliveries : [];
  let delivered = 0, retried = 0, deadLettered = 0, blocked = 0;

  for (const item of rows) {
    const id = String(item.delivery_id);
    try {
      const { data: credential, error: secretError } = await admin.rpc("integration_worker_get_delivery_secret", {
        p_delivery_id: id,
      });
      if (secretError || !credential?.secret) throw new Error("delivery_secret_unavailable");
      const target = safeTarget(String(item.endpoint_url), credential.approved_host);
      await assertPublicDns(target.hostname);

      const envelope = JSON.stringify({
        id: item.event_key,
        type: item.event_type,
        data: item.payload,
        delivery_id: id,
      });
      const timestamp = String(Math.floor(Date.now() / 1000));
      const signature = await sign(String(credential.secret), timestamp, envelope);
      const response = await fetch(target, {
        method: "POST",
        redirect: "manual",
        signal: AbortSignal.timeout(10000),
        headers: {
          "content-type": "application/json",
          "x-integration-timestamp": timestamp,
          "x-integration-signature": "v1=" + signature,
          "x-integration-event-id": String(item.event_key),
          "x-integration-event-type": String(item.event_type),
          "idempotency-key": String(item.idempotency_key),
          "user-agent": "ALQASEMY-Integration-Dispatcher/1.0",
        },
        body: envelope,
      });
      const ok = response.status >= 200 && response.status < 300;
      const { data: finish, error: finishError } = await admin.rpc("integration_worker_finish_delivery", {
        p_delivery_id: id,
        p_success: ok,
        p_response_status: response.status,
        p_response_excerpt: "",
        p_error_code: ok ? null : (response.status >= 300 && response.status < 400 ? "redirect_rejected" : "remote_http_error"),
        p_error_message: ok ? null : "Remote endpoint returned a non-success status",
      });
      if (finishError) throw new Error("delivery_state_update_failed");
      if (finish?.status === "delivered") delivered++;
      else if (finish?.status === "dead_letter") deadLettered++;
      else retried++;
    } catch (error) {
      const message = error instanceof Error ? error.message : "delivery_failed";
      const code = message === "destination_ip_not_public" || message === "destination_not_approved" ? message : "delivery_failed";
      if (code !== "delivery_failed") blocked++;
      const { data: finish, error: finishError } = await admin.rpc("integration_worker_finish_delivery", {
        p_delivery_id: id, p_success: false, p_response_status: null, p_response_excerpt: "",
        p_error_code: code, p_error_message: "Delivery was blocked or the remote endpoint could not be reached",
      });
      if (finishError) console.error("integration delivery state update failed", finishError.code ?? "database_error");
      else if (finish?.status === "dead_letter") deadLettered++;
      else retried++;
    }
  }
  return json({ success: true, claimed: rows.length, delivered, retried, dead_lettered: deadLettered, blocked });
});