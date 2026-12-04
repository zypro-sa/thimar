// ينشئ حساب دخول لمساهم بكلمة مرور مؤقتة.
// يستدعيه المالك أو عضو فريق لديه صلاحية تعديل المساهمين.
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const url = Deno.env.get("SUPABASE_URL")!;
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const admin = createClient(url, serviceKey, { auth: { persistSession: false } });

  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!token) return json({ error: "unauthorized" }, 401);
  const { data: caller, error: callerErr } = await admin.auth.getUser(token);
  if (callerErr || !caller?.user) return json({ error: "unauthorized" }, 401);

  const { data: profile } = await admin.from("profiles").select("role, is_active").eq("id", caller.user.id).maybeSingle();
  if (!profile?.is_active) return json({ error: "forbidden" }, 403);
  if (profile.role !== "owner") {
    const { data: allowed } = await admin.rpc("perm_of", { p_user: caller.user.id, p: "investors.edit" });
    if (allowed !== true) return json({ error: "forbidden" }, 403);
  }

  let body: { investor_id?: string; password?: string };
  try {
    body = await req.json();
  } catch {
    return json({ error: "bad_request" }, 400);
  }
  const investorId = body.investor_id;
  const password = body.password ?? "";
  if (!investorId || password.length < 8) return json({ error: "bad_request" }, 400);

  const { data: investor } = await admin
    .from("investors")
    .select("id, full_name, email, user_id")
    .eq("id", investorId)
    .maybeSingle();
  if (!investor) return json({ error: "investor_not_found" }, 404);
  if (investor.user_id) return json({ error: "already_has_account" }, 409);
  if (!investor.email) return json({ error: "investor_has_no_email" }, 400);

  const { data: created, error: createErr } = await admin.auth.admin.createUser({
    email: investor.email,
    password,
    email_confirm: true,
    user_metadata: { full_name: investor.full_name },
  });
  if (createErr || !created?.user) {
    const msg = (createErr?.message ?? "").toLowerCase();
    return json({ error: msg.includes("already") ? "email_already_registered" : "create_failed" }, 400);
  }

  await admin.from("investors").update({ user_id: created.user.id }).eq("id", investorId).is("user_id", null);

  return json({ ok: true });
});
