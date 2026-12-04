// إرسال إشعارات الجوال (Web Push) لأجهزة المستخدم.
// تستدعيها قاعدة البيانات تلقائياً عند إضافة صف في notifications، ومعها سر داخلي.
// المفاتيح (VAPID) تُولَّد هنا أول مرة وتُحفظ في قاعدة البيانات.
import { createClient } from "npm:@supabase/supabase-js@2";
import webpush from "npm:web-push@3.6.7";

const APP_BASE = "https://thimar.zypro.sa/";

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data: secrets, error: secErr } = await admin.rpc("push_admin_get");
  if (secErr || !secrets) return json({ error: "config" }, 500);
  if (!secrets.push_hook_secret || req.headers.get("x-push-secret") !== secrets.push_hook_secret) {
    return json({ error: "unauthorized" }, 401);
  }

  let payload: { setup?: boolean; record?: Record<string, unknown> } = {};
  try {
    payload = await req.json();
  } catch {
    return json({ error: "bad_request" }, 400);
  }

  // التهيئة: توليد المفاتيح إن لم تكن موجودة
  let pub = secrets.vapid_public as string | undefined;
  let priv = secrets.vapid_private as string | undefined;
  if (!pub || !priv) {
    const keys = webpush.generateVAPIDKeys();
    await admin.rpc("push_admin_init", { p_public: keys.publicKey, p_private: keys.privateKey });
    const { data: again } = await admin.rpc("push_admin_get");
    pub = again?.vapid_public;
    priv = again?.vapid_private;
  }
  if (payload.setup) return json({ ok: true, ready: !!pub });

  const n = payload.record as
    | { id: string; user_id: string; title?: string; body?: string; url?: string; kind?: string; related_id?: string }
    | undefined;
  if (!n?.user_id) return json({ skipped: "no record" });

  webpush.setVapidDetails("mailto:info@afnaar.sa", pub!, priv!);

  const { data: subs, error } = await admin
    .from("push_subscriptions")
    .select("id, endpoint, p256dh, auth")
    .eq("user_id", n.user_id);
  if (error) return json({ error: error.message }, 500);
  if (!subs?.length) return json({ sent: 0, reason: "no devices" });

  const message = JSON.stringify({
    title: n.title ?? "ثمار",
    body: n.body ?? "",
    url: APP_BASE + "#" + (n.url ?? "/"),
    tag: `${n.kind}-${n.related_id ?? n.id}`,
  });

  let sent = 0;
  for (const s of subs) {
    try {
      await webpush.sendNotification(
        { endpoint: s.endpoint, keys: { p256dh: s.p256dh, auth: s.auth } },
        message,
        { TTL: 60 * 60 * 24 },
      );
      sent++;
      await admin.from("push_subscriptions").update({ last_used_at: new Date().toISOString() }).eq("id", s.id);
    } catch (e) {
      const code = (e as { statusCode?: number }).statusCode;
      if (code === 404 || code === 410) {
        await admin.from("push_subscriptions").delete().eq("id", s.id);
      } else {
        console.error("push failed", code, (e as Error).message);
      }
    }
  }
  return json({ sent, devices: subs.length });
});
