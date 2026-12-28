import "jsr:@supabase/functions-js/edge-runtime.d.ts";

const MODEL = "gemini-3.8-flash";
const MAX_REQUEST_BYTES = 512 * 1024;
const MAX_CONTENTS = 40;
const MAX_PARTS_PER_CONTENT = 16;
const MAX_TEXT_LENGTH = 64 * 1024;
const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json; charset=utf-8",
};

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: CORS_HEADERS,
  });
}

function validateContents(value: unknown): value is Array<Record<string, unknown>> {
  if (!Array.isArray(value) || value.length === 0 || value.length > MAX_CONTENTS) {
    return false;
  }

  return value.every((content) => {
    if (!content || typeof content !== "object") return false;
    const parts = (content as Record<string, unknown>).parts;
    if (!Array.isArray(parts) || parts.length === 0 || parts.length > MAX_PARTS_PER_CONTENT) {
      return false;
    }
    return parts.every((part) => {
      if (!part || typeof part !== "object") return false;
      const text = (part as Record<string, unknown>).text;
      return typeof text === "string" && text.length > 0 && text.length <= MAX_TEXT_LENGTH;
    });
  });
}

function safeGenerationConfig(value: unknown): Record<string, unknown> {
  const source = value && typeof value === "object"
    ? value as Record<string, unknown>
    : {};
  const requestedTokens = Number(source.maxOutputTokens ?? 2048);
  const maxOutputTokens = Number.isFinite(requestedTokens)
    ? Math.max(256, Math.min(Math.trunc(requestedTokens), 4096))
    : 2048;

  const safeConfig: Record<string, unknown> = { maxOutputTokens };

  const temperature = Number(source.temperature);
  if (Number.isFinite(temperature) && temperature >= 0 && temperature <= 2) {
    safeConfig.temperature = temperature;
  }

  const topP = Number(source.topP);
  if (Number.isFinite(topP) && topP > 0 && topP <= 1) {
    safeConfig.topP = topP;
  }

  if (source.responseMimeType === "application/json") {
    safeConfig.responseMimeType = "application/json";
  }

  return safeConfig;
}

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: CORS_HEADERS });
  }
  if (request.method !== "POST") {
    return jsonResponse({ error: "method_not_allowed" }, 405);
  }

  // Supabase's gateway validates the user's JWT because verify_jwt is enabled.
  // Requiring the header here also prevents accidental unauthenticated invocation.
  const authorization = request.headers.get("authorization") ?? "";
  if (!/^Bearer\s+\S+/i.test(authorization)) {
    return jsonResponse({ error: "unauthorized" }, 401);
  }

  const apiKey = Deno.env.get("GEMINI_API_KEY")?.trim();
  if (!apiKey) {
    return jsonResponse({ error: "ai_service_not_configured" }, 503);
  }

  const declaredLength = Number(request.headers.get("content-length") ?? "0");
  if (declaredLength > MAX_REQUEST_BYTES) {
    return jsonResponse({ error: "request_too_large" }, 413);
  }

  let payload: Record<string, unknown>;
  try {
    const raw = await request.text();
    if (new TextEncoder().encode(raw).byteLength > MAX_REQUEST_BYTES) {
      return jsonResponse({ error: "request_too_large" }, 413);
    }
    payload = JSON.parse(raw) as Record<string, unknown>;
  } catch {
    return jsonResponse({ error: "invalid_json" }, 400);
  }

  if (!validateContents(payload.contents)) {
    return jsonResponse({ error: "invalid_contents" }, 400);
  }

  const body = {
    contents: payload.contents,
    generationConfig: safeGenerationConfig(payload.generationConfig),
  };
  const endpoint = `https://generativelanguage.googleapis.com/v1beta/models/${MODEL}:generateContent`;

  for (let attempt = 0; attempt < 2; attempt++) {
    const startedAt = Date.now();
    const controller = new AbortController();
    const timeout = setTimeout(() => controller.abort(), 15_000);
    try {
      const upstream = await fetch(endpoint, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "x-goog-api-key": apiKey,
        },
        body: JSON.stringify(body),
        signal: controller.signal,
      });

      if (upstream.ok) {
        const result = await upstream.json();
        const candidates = Array.isArray(result?.candidates)
          ? result.candidates
          : [];
        console.info("AI gateway: Gemini request succeeded.", {
          model: MODEL,
          latencyMs: Date.now() - startedAt,
          candidateCount: candidates.length,
          finishReason: candidates[0]?.finishReason ?? null,
        });
        return jsonResponse(result, 200);
      }

      if (upstream.status === 401 || upstream.status === 403) {
        console.error("AI gateway: Gemini credentials rejected.");
        return jsonResponse({ error: "ai_provider_authentication_failed" }, 503);
      }

      const retryable = upstream.status === 429 || upstream.status >= 500;
      if (retryable && attempt < 1) {
        await upstream.body?.cancel();
        await new Promise((resolve) => setTimeout(resolve, 400 * (attempt + 1)));
        continue;
      }

      console.error(`AI gateway: Gemini returned HTTP ${upstream.status}.`);
      return jsonResponse(
        { error: upstream.status === 429 ? "ai_provider_rate_limited" : "ai_provider_request_failed" },
        upstream.status === 429 ? 429 : 502,
      );
    } catch (error) {
      if (attempt < 1) {
        await new Promise((resolve) => setTimeout(resolve, 350 * (attempt + 1)));
        continue;
      }
      console.error("AI gateway: upstream request failed.", error instanceof Error ? error.name : "unknown");
      return jsonResponse({ error: "ai_provider_unavailable" }, 503);
    } finally {
      clearTimeout(timeout);
    }
  }

  return jsonResponse({ error: "ai_provider_unavailable" }, 503);
});
