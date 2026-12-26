// supabase/functions/fetch-exchange-rates/index.ts
import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

// ✅ مفاتيح API متعددة (احتياط)
const API_SOURCES = [
  {
    name: "ExchangeRate-API",
    url: `https://v6.exchangerate-api.com/v6/${Deno.env.get("EXCHANGE_RATE_API_KEY")}/latest/USD`,
    parse: (data) => data.conversion_rates,
  },
  // ✅ مصدر احتياطي مجاني
  {
    name: "Open Exchange Rates",
    url: `https://open.er-api.com/v6/latest/USD`,
    parse: (data) => data.rates,
  },
];

serve(async (req) => {
  const supabase = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!
  );

  let rates = null;
  let sourceName = "";

  // ✅ تجربة المصادر بالترتيب
  for (const source of API_SOURCES) {
    try {
      const response = await fetch(source.url);
      const data = await response.json();
      
      if (data.result === "success" || data.rates) {
        rates = source.parse(data);
        sourceName = source.name;
        break;
      }
    } catch (e) {
      console.log(`Failed to fetch from ${source.name}: ${e.message}`);
    }
  }

  if (!rates) {
    return new Response(JSON.stringify({ error: "All API sources failed" }), {
      status: 500,
    });
  }

  // ✅ تحديث الأسعار في قاعدة البيانات
  const updatedCurrencies = [];
  
  for (const [code, rate] of Object.entries(rates)) {
    if (code === "USD") continue; // USD is base, rate = 1

    const { error } = await supabase
      .from("currencies")
      .update({ 
        exchange_rate: rate, 
        updated_at: new Date().toISOString() 
      })
      .eq("code", code)
      .eq("is_active", true);

    if (!error) {
      // ✅ تسجيل التاريخ
      await supabase.from("exchange_rate_history").insert({
        currency_code: code,
        base_currency_code: "USD",
        rate: rate,
        source: sourceName,
      });
      updatedCurrencies.push(code);
    }
  }

  return new Response(JSON.stringify({
    success: true,
    source: sourceName,
    updated: updatedCurrencies.length,
    currencies: updatedCurrencies,
    timestamp: new Date().toISOString(),
  }), {
    headers: { "Content-Type": "application/json" },
    status: 200,
  });
});