import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.0";

function secretKey(): string {
  const raw = Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}";
  try {
    const parsed = JSON.parse(raw);
    if (typeof parsed?.default === "string" && parsed.default.length > 20) return parsed.default;
  } catch { /* fall through to legacy server key */ }
  return Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
}
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status, headers: { "content-type": "application/json", "cache-control": "no-store" },
});
const encoder = new TextEncoder();
function constantTimeEqual(a: string, b: string): boolean {
  const x = encoder.encode(a), y = encoder.encode(b);
  if (x.length !== y.length) return false;
  let diff = 0;
  for (let i = 0; i < x.length; i++) diff |= x[i] ^ y[i];
  return diff === 0;
}
Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json({ success: false, error: "method_not_allowed" }, 405);
  const url = Deno.env.get("SUPABASE_URL"), key = secretKey();
  if (!url || !key) return json({ success: false, error: "server_configuration_error" }, 500);
  const admin = createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } });
  const supplied = req.headers.get("x-integration-worker-token") ?? "";
  const { data: expected, error: tokenError } = await admin.rpc("integration_worker_get_scheduler_token");
  if (tokenError || typeof expected !== "string" || !constantTimeEqual(supplied, expected)) {
    return json({ success: false, error: "worker_authentication_failed" }, 403);
  }

  let limit = 25;
  try {
    const body = await req.json();
    if (body?.limit !== undefined) limit = Math.max(1, Math.min(Number(body.limit) || 25, 50));
  } catch { /* use bounded default */ }

  const { data: claimed, error: claimError } = await admin.rpc("integration_worker_claim_inbound_jobs", { p_limit: limit });
  if (claimError) return json({ success: false, error: "claim_failed" }, 500);

  const jobs = Array.isArray(claimed) ? claimed : [];
  const counts = { processed: 0, staged_financial: 0, ignored: 0, retried: 0, dead_lettered: 0, lease_lost: 0 };

  for (const job of jobs) {
    const jobId = String(job.job_id), lockToken = String(job.lock_token);
    try {
      const { data: result, error } = await admin.rpc("integration_worker_apply_master_event", {
        p_job_id: jobId, p_lock_token: lockToken,
      });
      if (error) throw new Error(error.code ?? "master_adapter_failed");

      if (result?.supported === true) {
        const { data: finished, error: finishError } = await admin.rpc("integration_worker_finish_inbound_job", {
          p_job_id: jobId, p_lock_token: lockToken, p_status: "processed", p_result: result,
        });
        if (finishError) throw new Error(finishError.code ?? "finish_state_failed");
        if (finished !== true) { counts.lease_lost++; continue; }
        counts.processed++;
        continue;
      }

      const financial = /invoice|voucher|return|payment|receipt|credit_note|debit_note/i.test(String(job.event_type));
      if (financial) {
        const { data: staged, error: stageError } = await admin.rpc("integration_worker_stage_financial_event", {
          p_job_id: jobId, p_lock_token: lockToken,
        });
        if (stageError) throw new Error(stageError.code ?? "financial_staging_failed");
        const { data: finished, error: finishError } = await admin.rpc("integration_worker_finish_inbound_job", {
          p_job_id: jobId, p_lock_token: lockToken, p_status: "processed", p_result: staged ?? {},
        });
        if (finishError) throw new Error(finishError.code ?? "finish_staged_job_failed");
        if (finished !== true) { counts.lease_lost++; continue; }
        counts.staged_financial++;
      } else {
        const { data: finished, error: finishError } = await admin.rpc("integration_worker_finish_inbound_job", {
          p_job_id: jobId, p_lock_token: lockToken, p_status: "ignored",
          p_error_code: "unsupported_event_type",
          p_error_message: "No registered adapter handles this event type.",
          p_result: result ?? {},
        });
        if (finishError) throw new Error(finishError.code ?? "finish_state_failed");
        if (finished !== true) { counts.lease_lost++; continue; }
        counts.ignored++;
      }
    } catch (error) {
      const message = error instanceof Error ? error.message : "inbound_processing_failed";
      const { data: finished, error: finishError } = await admin.rpc("integration_worker_finish_inbound_job", {
        p_job_id: jobId, p_lock_token: lockToken, p_status: "retry",
        p_error_code: "adapter_processing_failed", p_error_message: message.slice(0, 500), p_result: {},
      });
      if (finishError) {
        console.error("inbound job finish failed", finishError.code ?? "db_error");
      } else if (finished !== true) {
        counts.lease_lost++;
      } else if (Number(job.attempt_count) >= Number(job.max_attempts)) {
        counts.dead_lettered++;
      } else {
        counts.retried++;
      }
    }
  }
  return json({ success: true, claimed: jobs.length, ...counts });
});