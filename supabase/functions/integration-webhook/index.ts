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
  status,
  headers: { "content-type": "application/json", "cache-control": "no-store" },
});
const hexToBytes = (hex: string) => {
  if (!/^[0-9a-f]{64}$/i.test(hex)) throw new Error("invalid_signature_format");
  return new Uint8Array(hex.match(/.{2}/g)!.map((byte) => parseInt(byte, 16)));
};
const constantTimeEqual = (a: Uint8Array, b: Uint8Array) => {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a[i] ^ b[i];
  return diff === 0;
};
async function verifyHmac(secret: string, timestamp: string, rawBody: string, signature: string) {
  const supplied = signature.startsWith("v1=") ? signature.slice(3) : "";
  const key = await crypto.subtle.importKey(
    "raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"],
  );
  const expected = new Uint8Array(await crypto.subtle.sign(
    "HMAC", key, new TextEncoder().encode(timestamp + "." + rawBody),
  ));
  return constantTimeEqual(expected, hexToBytes(supplied));
}
Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 204 });
  if (req.method !== "POST") return json({ success: false, error: "method_not_allowed" }, 405);

  const endpointId = new URL(req.url).pathname.split("/").filter(Boolean).at(-1) ?? "";
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(endpointId)) {
    return json({ success: false, error: "invalid_endpoint" }, 404);
  }
  const timestamp = req.headers.get("x-integration-timestamp") ?? "";
  const signature = req.headers.get("x-integration-signature") ?? "";
  const eventId = req.headers.get("x-integration-event-id") ?? "";
  const eventType = req.headers.get("x-integration-event-type") ?? "provider.event";
  if (!/^\d{10}$/.test(timestamp) || !eventId || eventId.length > 200 ||
      !/^[a-zA-Z0-9._:-]{1,160}$/.test(eventType)) {
    return json({ success: false, error: "missing_or_invalid_signature_headers" }, 400);
  }
  const declaredLength = Number(req.headers.get("content-length") ?? "0");
  if (declaredLength > 524288) return json({ success: false, error: "payload_too_large" }, 413);
  const rawBody = await req.text();
  if (new TextEncoder().encode(rawBody).length > 524288) return json({ success: false, error: "payload_too_large" }, 413);

  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = projectSecretKey();
  if (!url || !serviceKey) return json({ success: false, error: "server_configuration_error" }, 500);
  const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false }, global: { fetch: serviceFetch } });

  try {
    const { data: endpoint, error } = await admin.rpc("integration_worker_get_inbound_endpoint", {
      p_endpoint_id: endpointId,
    });
    if (error || !endpoint || endpoint.direction !== "inbound" || !endpoint.is_enabled ||
        !endpoint.integration_id || !endpoint.secret) {
      return json({ success: false, error: "endpoint_unavailable" }, 404);
    }
    const now = Math.floor(Date.now() / 1000);
    const replayWindow = Math.max(30, Math.min(Number(endpoint.replay_window_seconds) || 300, 900));
    if (Math.abs(now - Number(timestamp)) > replayWindow) {
      return json({ success: false, error: "timestamp_outside_replay_window" }, 401);
    }
    let valid = false;
    try { valid = await verifyHmac(String(endpoint.secret), timestamp, rawBody, signature); } catch { valid = false; }
    if (!valid) return json({ success: false, error: "invalid_signature" }, 401);

    let payload: Record<string, unknown>;
    try {
      const parsed = JSON.parse(rawBody);
      if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) throw new Error("object_required");
      payload = parsed as Record<string, unknown>;
    } catch {
      return json({ success: false, error: "invalid_json_payload" }, 400);
    }

    const { data: result, error: recordError } = await admin.rpc("integration_worker_record_inbound_event", {
      p_endpoint_id: endpointId,
      p_event_key: eventId,
      p_event_type: eventType,
      p_payload: payload,
      p_occurred_at: new Date(Number(timestamp) * 1000).toISOString(),
    });
    if (recordError) {
      console.error("integration webhook persistence failed", recordError.code ?? "database_error");
      return json({ success: false, error: "event_persistence_failed" }, 500);
    }
    return json({ success: true, accepted: true, duplicate: Boolean(result?.duplicate) }, 202);
  } catch (error) {
    console.error("integration webhook processing failed", error instanceof Error ? error.message : "unknown");
    return json({ success: false, error: "webhook_processing_failed" }, 500);
  }
});