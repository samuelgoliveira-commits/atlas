import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.4";

type Message = { role: "system" | "user" | "assistant"; content: string };

type RequestBody = {
  prompt?: string;
  messages?: Message[];
  use_case?: string;
  organization_id?: string;
  model?: string;
  temperature?: number;
  max_tokens?: number;
};

const corsHeaders = {
  "Access-Control-Allow-Origin": Deno.env.get("ALLOWED_ORIGIN") ?? "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-organization-id",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function errorMessage(error: unknown) {
  return error instanceof Error ? error.message : "Unexpected error";
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const authorization = req.headers.get("Authorization");
  const token = authorization?.replace(/^Bearer\s+/i, "").trim();
  if (!token) return json({ error: "authentication_required" }, 401);

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const nvidiaApiKey = Deno.env.get("NVIDIA_API_KEY");
  if (!supabaseUrl || !serviceRoleKey) return json({ error: "backend_not_configured" }, 503);
  if (!nvidiaApiKey) return json({ error: "nvidia_api_key_not_configured" }, 503);

  const admin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data: userData, error: userError } = await admin.auth.getUser(token);
  if (userError || !userData.user) return json({ error: "invalid_session" }, 401);
  const userId = userData.user.id;

  let body: RequestBody;
  try {
    body = await req.json();
  } catch {
    return json({ error: "invalid_json" }, 400);
  }

  const messages = Array.isArray(body.messages) && body.messages.length > 0
    ? body.messages
    : typeof body.prompt === "string" && body.prompt.trim().length > 0
      ? [{ role: "user" as const, content: body.prompt.trim() }]
      : [];

  if (messages.length === 0 || messages.length > 50) return json({ error: "invalid_messages" }, 400);
  if (messages.some((message) => !message || !["system", "user", "assistant"].includes(message.role) || typeof message.content !== "string" || message.content.length > 20000)) {
    return json({ error: "invalid_message_format" }, 400);
  }

  const requestedOrganization = body.organization_id ?? req.headers.get("x-organization-id");
  const { data: memberships, error: membershipError } = await admin
    .from("organization_members")
    .select("organization_id")
    .eq("user_id", userId)
    .eq("status", "active")
    .limit(100);

  if (membershipError) return json({ error: "membership_lookup_failed" }, 500);
  const organizationIds = (memberships ?? []).map((membership) => membership.organization_id);
  const organizationId = requestedOrganization
    ? organizationIds.includes(requestedOrganization) ? requestedOrganization : null
    : organizationIds.length === 1 ? organizationIds[0] : null;
  if (!organizationId) return json({ error: "active_organization_required" }, 400);

  const useCase = typeof body.use_case === "string" && body.use_case.trim().length > 0
    ? body.use_case.trim().slice(0, 100)
    : "nvidia_chat";
  const model = typeof body.model === "string" && body.model.trim().length > 0
    ? body.model.trim().slice(0, 160)
    : (Deno.env.get("NVIDIA_MODEL") ?? "deepseek-ai/deepseek-v4-flash");
  const temperature = typeof body.temperature === "number" ? Math.min(1, Math.max(0, body.temperature)) : 1;
  const maxTokens = typeof body.max_tokens === "number" ? Math.min(16384, Math.max(1, Math.floor(body.max_tokens))) : 16384;

  const input = { messages, model, temperature, max_tokens: maxTokens };
  const { data: requestRow, error: requestInsertError } = await admin
    .from("ai_requests")
    .insert({ organization_id: organizationId, requested_by: userId, use_case: useCase, input, status: "running" })
    .select("id, organization_id, status, created_at")
    .single();
  if (requestInsertError || !requestRow) return json({ error: "request_persistence_failed" }, 500);

  try {
    const response = await fetch("https://integrate.api.nvidia.com/v1/chat/completions", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${nvidiaApiKey}`,
        Accept: "application/json",
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ model, messages, temperature, top_p: 0.95, max_tokens: maxTokens, reasoning_effort: "high", seed: null, stream: false }),
    });

    const providerBody = await response.json().catch(() => ({}));
    if (!response.ok) {
      await admin.from("ai_requests").update({ status: "failed" }).eq("id", requestRow.id);
      return json({ error: "nvidia_request_failed", provider_status: response.status }, 502);
    }

    const choice = providerBody?.choices?.[0];
    const content = choice?.message?.content;
    if (typeof content !== "string") {
      await admin.from("ai_requests").update({ status: "failed" }).eq("id", requestRow.id);
      return json({ error: "invalid_nvidia_response" }, 502);
    }

    const usage = providerBody?.usage ?? {};
    const { error: usageError } = await admin.from("ai_usage_logs").insert({
      organization_id: organizationId,
      ai_request_id: requestRow.id,
      provider_model: String(providerBody?.model ?? model).slice(0, 160),
      input_tokens: Number.isInteger(usage.prompt_tokens) ? usage.prompt_tokens : null,
      output_tokens: Number.isInteger(usage.completion_tokens) ? usage.completion_tokens : null,
      cost: null,
    });
    if (usageError) {
      await admin.from("ai_requests").update({ status: "failed" }).eq("id", requestRow.id);
      return json({ error: "usage_persistence_failed" }, 500);
    }

    await admin.from("ai_requests").update({ status: "completed" }).eq("id", requestRow.id);
    return json({
      request_id: requestRow.id,
      model: providerBody?.model ?? model,
      content,
      usage: {
        input_tokens: usage.prompt_tokens ?? null,
        output_tokens: usage.completion_tokens ?? null,
        total_tokens: usage.total_tokens ?? null,
      },
    });
  } catch (error) {
    await admin.from("ai_requests").update({ status: "failed" }).eq("id", requestRow.id);
    return json({ error: "backend_provider_error", detail: errorMessage(error) }, 502);
  }
});
