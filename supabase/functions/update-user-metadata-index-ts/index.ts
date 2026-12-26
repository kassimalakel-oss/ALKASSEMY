import { serve } from "https://deno.land/std@0.224.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function jsonResponse(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return jsonResponse({ success: false, error: "Method not allowed" }, 405);

  try {
    const authorization = req.headers.get("Authorization");
    if (!authorization?.startsWith("Bearer ")) {
      return jsonResponse({ success: false, error: "Missing bearer token" }, 401);
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!supabaseUrl || !anonKey || !serviceRoleKey) {
      return jsonResponse({ success: false, error: "Server configuration is incomplete" }, 500);
    }

    const callerClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authorization } },
      auth: { autoRefreshToken: false, persistSession: false },
    });
    const { data: callerData, error: callerError } = await callerClient.auth.getUser();
    if (callerError || !callerData.user) {
      return jsonResponse({ success: false, error: "Invalid caller session" }, 401);
    }

    let body: unknown;
    try {
      body = await req.json();
    } catch {
      return jsonResponse({ success: false, error: "Invalid JSON body" }, 400);
    }
    const userId = (body as { user_id?: unknown } | null)?.user_id;
    if (typeof userId !== "string" || userId.trim().length === 0) {
      return jsonResponse({ success: false, error: "user_id is required" }, 400);
    }

    // The database derives role and permissions from the active company role.
    // Client-supplied role/permission values are deliberately ignored.
    const { data: payload, error: payloadError } = await callerClient.rpc(
      "get_user_metadata_sync_payload_v1",
      { p_user_id: userId },
    );
    if (payloadError || !payload || typeof payload !== "object") {
      const status = payloadError?.code === "42501" ? 403 : 400;
      return jsonResponse({
        success: false,
        error: payloadError?.message ?? "Unable to derive authoritative role metadata",
      }, status);
    }

    const derived = payload as {
      user_id?: string;
      role?: string;
      permissions?: unknown;
    };
    if (derived.user_id !== userId || typeof derived.role !== "string" ||
        !Array.isArray(derived.permissions) ||
        !derived.permissions.every((permission) => typeof permission === "string")) {
      return jsonResponse({ success: false, error: "Invalid role metadata payload" }, 500);
    }

    const adminClient = createClient(supabaseUrl, serviceRoleKey, {
      auth: { autoRefreshToken: false, persistSession: false },
    });
    const { data: targetData, error: targetError } =
      await adminClient.auth.admin.getUserById(userId);
    if (targetError || !targetData.user) {
      return jsonResponse({ success: false, error: "Target Auth user was not found" }, 404);
    }

    const updatedMetadata = {
      ...(targetData.user.app_metadata ?? {}),
      role: derived.role,
      permissions: derived.permissions,
      updated_by: callerData.user.id,
      updated_at: new Date().toISOString(),
    };
    const { error: updateError } = await adminClient.auth.admin.updateUserById(
      userId,
      { app_metadata: updatedMetadata },
    );
    if (updateError) {
      return jsonResponse({ success: false, error: updateError.message }, 400);
    }

    return jsonResponse({
      success: true,
      user_id: userId,
      role: derived.role,
      permission_count: derived.permissions.length,
    });
  } catch (error) {
    const message = error instanceof Error ? error.message : "Unexpected server error";
    return jsonResponse({ success: false, error: message }, 500);
  }
});
