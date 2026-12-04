// إدارة أعضاء الفريق: إضافة عضو، تعديل بياناته، تغيير كلمة مروره، إيقافه أو تفعيله.
// الإضافة تحتاج صلاحية team.add، والباقي team.edit. المالك له كل شيء.
//
//   { action: "create", email, name, role: "manager" | "employee", job_title?, phone?, password }
//   { action: "update", user_id, name?, job_title?, phone?, email? }
//   { action: "update_self", name?, job_title?, phone?, email? }   ← أي مستخدم لنفسه
//   { action: "set_password", user_id, password }
//   { action: "set_active", user_id, active }
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
const clean = (v: unknown) => {
  if (v === undefined) return undefined;
  const s = String(v ?? "").trim();
  return s.length ? s : null;
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  const { data: auth, error: authErr } = await admin.auth.getUser(token);
  if (authErr || !auth?.user) return json({ error: "unauthorized" }, 401);
  const meId = auth.user.id;
  const { data: me } = await admin.from("profiles").select("role, is_active").eq("id", meId).maybeSingle();
  if (!me?.is_active) return json({ error: "inactive" }, 403);
  const isOwner = me.role === "owner";
  const can = async (p: string) => {
    if (isOwner) return true;
    const { data } = await admin.rpc("perm_of", { p_user: meId, p });
    return data === true;
  };

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json({ error: "bad_request" }, 400);
  }
  const action = String(body.action ?? "");

  const emailRe = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
  // تغيير البريد: حساب الدخول + الملف + سجل المساهم إن وُجد
  const changeEmail = async (userId: string, raw: unknown) => {
    const email = String(raw ?? "").trim().toLowerCase();
    if (!emailRe.test(email)) return "invalid_email";
    const { data: cur } = await admin.from("profiles").select("email").eq("id", userId).maybeSingle();
    if (cur?.email === email) return null;
    const { error } = await admin.auth.admin.updateUserById(userId, { email, email_confirm: true });
    if (error) return (error.message ?? "").toLowerCase().includes("already") ? "email_already_registered" : "update_failed";
    await admin.from("profiles").update({ email }).eq("id", userId);
    await admin.from("investors").update({ email }).eq("user_id", userId);
    return null;
  };

  // ---------- تعديل بياناتي ----------
  if (action === "update_self") {
    const patch: Record<string, unknown> = {};
    if (me.role !== "investor") {
      for (const [k, col] of [["name", "full_name"], ["job_title", "job_title"], ["phone", "phone"]] as const) {
        const v = clean(body[k]);
        if (v !== undefined) patch[col] = v;
      }
    }
    if (Object.keys(patch).length) await admin.from("profiles").update(patch).eq("id", meId);
    if (patch.full_name) await admin.auth.admin.updateUserById(meId, { user_metadata: { full_name: patch.full_name } });
    if (body.email !== undefined) {
      const err = await changeEmail(meId, body.email);
      if (err) return json({ error: err }, 400);
    }
    return json({ ok: true });
  }

  // ---------- إضافة عضو ----------
  if (action === "create") {
    if (!(await can("team.add"))) return json({ error: "forbidden" }, 403);
    const email = String(body.email ?? "").trim().toLowerCase();
    const name = String(body.name ?? "").trim();
    const role = String(body.role ?? "employee");
    const password = String(body.password ?? "");
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return json({ error: "invalid_email" }, 400);
    if (!name) return json({ error: "name_required" }, 400);
    if (!["manager", "employee"].includes(role)) return json({ error: "invalid_role" }, 400);
    if (password.length < 8) return json({ error: "weak_password" }, 400);

    const { data: created, error } = await admin.auth.admin.createUser({
      email, password, email_confirm: true, user_metadata: { full_name: name },
    });
    if (error || !created?.user) {
      const msg = (error?.message ?? "").toLowerCase();
      return json({ error: msg.includes("already") ? "email_already_registered" : "create_failed" }, 400);
    }
    // الملف يُنشأ تلقائياً بدور مساهم؛ نحوّله لعضو فريق
    await admin.from("profiles").update({
      role, full_name: name, email, job_title: clean(body.job_title) ?? null, phone: clean(body.phone) ?? null,
      permissions: {},
    }).eq("id", created.user.id);
    // لا يرتبط عضو الفريق بسجل مساهم
    await admin.from("investors").update({ user_id: null }).eq("user_id", created.user.id);
    return json({ ok: true, user_id: created.user.id });
  }

  // باقي الإجراءات على عضو موجود
  const userId = String(body.user_id ?? "");
  if (!userId) return json({ error: "bad_request" }, 400);
  const { data: target } = await admin.from("profiles").select("role").eq("id", userId).maybeSingle();
  if (!target) return json({ error: "not_found" }, 404);
  if (target.role === "investor") return json({ error: "not_team_member" }, 400);
  if (target.role === "owner" && !isOwner) return json({ error: "forbidden" }, 403);
  if (!(await can("team.edit"))) return json({ error: "forbidden" }, 403);

  if (action === "update") {
    const patch: Record<string, unknown> = {};
    for (const [k, col] of [["name", "full_name"], ["job_title", "job_title"], ["phone", "phone"]] as const) {
      const v = clean(body[k]);
      if (v !== undefined) patch[col] = v;
    }
    if (Object.keys(patch).length) await admin.from("profiles").update(patch).eq("id", userId);
    if (patch.full_name) await admin.auth.admin.updateUserById(userId, { user_metadata: { full_name: patch.full_name } });
    if (body.email !== undefined) {
      const err = await changeEmail(userId, body.email);
      if (err) return json({ error: err }, 400);
    }
    return json({ ok: true });
  }

  if (action === "set_password") {
    const password = String(body.password ?? "");
    if (password.length < 8) return json({ error: "weak_password" }, 400);
    const { error } = await admin.auth.admin.updateUserById(userId, { password });
    return error ? json({ error: "update_failed" }, 400) : json({ ok: true });
  }

  if (action === "set_active") {
    if (userId === meId) return json({ error: "cannot_change_self" }, 400);
    if (target.role === "owner") return json({ error: "cannot_disable_owner" }, 400);
    const active = body.active === true;
    await admin.from("profiles").update({ is_active: active }).eq("id", userId);
    // الإيقاف يمنع الدخول أيضاً
    await admin.auth.admin.updateUserById(userId, { ban_duration: active ? "none" : "876000h" });
    return json({ ok: true });
  }

  return json({ error: "unknown_action" }, 400);
});
