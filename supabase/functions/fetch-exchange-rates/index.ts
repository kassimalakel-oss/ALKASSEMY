import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const SUPPORTED_CURRENCIES = ["USD","SAR","YER","EUR","AED","EGP","OMR","KWD","QAR","BHD","GBP","JPY","CNY"];
const headers = {
  "Content-Type": "application/json",
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, Authorization, apikey",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers });

async function fetchUsdRates() {
  const key = Deno.env.get("EXCHANGE_RATE_API_KEY");
  const sources = [
    ...(key ? [{ name: "ExchangeRate-API", code: "EXCHANGE_RATE_API", url: `https://v6.exchangerate-api.com/v6/${key}/latest/USD`, parse: (d: any) => d?.conversion_rates }] : []),
    { name: "OpenER-API", code: "OPEN_ER_API", url: "https://open.er-api.com/v6/latest/USD", parse: (d: any) => d?.rates },
  ];
  for (const source of sources) {
    try {
      const response = await fetch(source.url, { headers: { Accept: "application/json" } });
      if (!response.ok) continue;
      const payload = await response.json();
      const rates = source.parse(payload);
      const updatedUnix = Number(payload?.time_last_update_unix);
      const ageSeconds = Math.floor(Date.now() / 1000) - updatedUnix;
      if (rates && typeof rates === "object" && Number(rates.USD) === 1 &&
          Number.isFinite(updatedUnix) && ageSeconds >= -600 && ageSeconds <= 48 * 60 * 60) {
        return {
          source: source.name,
          sourceCode: source.code,
          rates,
          providerTimestamp: new Date(updatedUnix * 1000).toISOString(),
        };
      }
    } catch (error) {
      console.error(`Rate source ${source.name} failed`, error);
    }
  }
  throw new Error("All exchange-rate providers failed");
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers });
  if (req.method !== "POST") return json({ success: false, error: "Method not allowed" }, 405);
  const authorization = req.headers.get("Authorization");
  if (!authorization?.startsWith("Bearer ")) return json({ success: false, error: "Authentication required" }, 401);

  const url = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !anonKey || !serviceKey) return json({ success: false, error: "Server configuration is incomplete" }, 500);

  try {
    const authClient = createClient(url, anonKey, { auth: { persistSession: false, autoRefreshToken: false } });
    const token = authorization.slice("Bearer ".length);
    const { data: authData, error: authError } = await authClient.auth.getUser(token);
    if (authError || !authData.user) return json({ success: false, error: "Invalid session" }, 401);

    const body = await req.json();
    const companyId = String(body?.company_id ?? "").trim();
    if (!companyId) return json({ success: false, error: "company_id is required; cross-tenant defaults are forbidden" }, 400);

    const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
    const { data: membership, error: membershipError } = await admin.from("user_profiles")
      .select("id, company_id, is_active").eq("id", authData.user.id)
      .eq("company_id", companyId).eq("is_active", true).maybeSingle();
    if (membershipError || !membership) return json({ success: false, error: "User is not an active member of this company" }, 403);

    const { data: settings, error: settingsError } = await admin.from("company_settings")
      .select("base_currency_code").eq("company_id", companyId).maybeSingle();
    if (settingsError || !settings?.base_currency_code) return json({ success: false, error: "Company base currency is not configured" }, 409);

    const baseCode = String(settings.base_currency_code).toUpperCase();
    // International feeds do not represent Yemen's regional cash-market quotes.
    if (baseCode === "YER") return json({
      success: false, code: "LOCAL_YER_MARKET_REQUIRED",
      error: "YER rates require a selected local market and verified quote",
      base_currency: baseCode, updated: 0,
    }, 200);

    const { data: currencies, error: currenciesError } = await admin.from("currencies")
      .select("id, code").in("code", SUPPORTED_CURRENCIES).eq("is_active", true);
    if (currenciesError || !currencies) return json({ success: false, error: "Failed to load active currencies" }, 500);

    const byCode = new Map<string, any>(currencies.map((c: any) => [String(c.code).toUpperCase(), c]));
    const base = byCode.get(baseCode);
    if (!base) return json({ success: false, error: `Base currency ${baseCode} is not active` }, 409);

    const provider = await fetchUsdRates();
    const usdPerBase = Number(provider.rates[baseCode]);
    if (!Number.isFinite(usdPerBase) || usdPerBase <= 0) return json({ success: false, error: `No valid provider rate for ${baseCode}` }, 502);

    const timestamp = new Date().toISOString();
    const quotes: Array<Record<string, unknown>> = [];
    const currenciesUpdated: string[] = [];
    const skipped: string[] = [];
    const failed: Array<{ currency: string; error: string }> = [];

    for (const code of SUPPORTED_CURRENCIES) {
      if (code === baseCode) continue;
      if (code === "YER") {
        skipped.push("YER: verified local-market quote required");
        continue;
      }
      const target = byCode.get(code);
      const usdPerTarget = Number(provider.rates[code]);
      if (!target || !Number.isFinite(usdPerTarget) || usdPerTarget <= 0) {
        skipped.push(`${code}: provider rate unavailable or currency inactive`);
        continue;
      }

      // Provider rates are units of each currency per USD. The ratio therefore
      // yields target-currency units per one company-base-currency unit.
      const rate = usdPerTarget / usdPerBase;
      if (!Number.isFinite(rate) || rate <= 0) {
        failed.push({ currency: code, error: "Calculated rate is invalid" });
        continue;
      }

      quotes.push({
        from_currency_id: base.id,
        to_currency_id: target.id,
        exchange_rate: Number(rate.toPrecision(12)),
        rate_type: "SPOT",
        source: provider.sourceCode,
        effective_from: timestamp,
        notes: `Automated quote ${provider.source}; base=${baseCode}; provider_at=${provider.providerTimestamp}`,
      });
      currenciesUpdated.push(`${baseCode}/${code}`);
    }

    // A refresh is all-or-nothing: no company can be left with a partially
    // updated set of spot quotes if one currency fails validation or writing.
    let updated = 0;
    if (quotes.length > 0 && failed.length === 0) {
      const { data: batchResult, error: batchError } = await admin.rpc(
        "upsert_company_exchange_rates_batch",
        {
          p_company_id: companyId,
          p_rates: quotes,
          p_changed_by: authData.user.id,
        },
      );
      if (batchError) {
        failed.push({ currency: "BATCH", error: batchError.message });
        currenciesUpdated.length = 0;
      } else {
        updated = Number(batchResult?.updated ?? 0);
        if (updated !== quotes.length) {
          failed.push({
            currency: "BATCH",
            error: "Database did not confirm every quote in the batch",
          });
          updated = 0;
          currenciesUpdated.length = 0;
        }
      }
    }

    return json({
      success: failed.length === 0 && updated > 0,
      source: provider.source,
      base_currency: baseCode,
      updated,
      currencies: currenciesUpdated,
      skipped,
      failed,
      timestamp,
      provider_timestamp: provider.providerTimestamp,
    }, failed.length > 0 ? 502 : 200);
  } catch (error) {
    console.error("fetch-exchange-rates failed", error);
    return json({ success: false, error: error instanceof Error ? error.message : "Unexpected error", timestamp: new Date().toISOString() }, 500);
  }
});
