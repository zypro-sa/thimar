-- ===================== الإشعارات =====================
create extension if not exists pg_net with schema extensions;
create extension if not exists pg_cron;

-- إعدادات التنبيهات (صف واحد يتحكم به المالك)
create table public.notification_settings (
  id smallint primary key default 1 check (id = 1),
  remind_days integer[] not null default '{30,7,1}',
  notify_owner boolean not null default true,
  notify_investor boolean not null default true,
  notify_on_payment boolean not null default true,
  overdue_reminders boolean not null default true,
  updated_at timestamptz not null default now()
);
insert into public.notification_settings (id) values (1);

alter table public.notification_settings enable row level security;
create policy "settings: signed-in reads" on public.notification_settings for select to authenticated using (true);
create policy "settings: owner updates" on public.notification_settings for update to authenticated
  using ((select private.is_owner())) with check ((select private.is_owner()));

-- الإشعارات داخل التطبيق
create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  kind text not null,
  title text not null,
  body text,
  url text,
  related_id uuid,
  dedupe_key text unique,
  read_at timestamptz,
  created_at timestamptz not null default now()
);
create index notifications_user_idx on public.notifications (user_id, created_at desc);

alter table public.notifications enable row level security;
create policy "notifications: own reads" on public.notifications for select to authenticated
  using (user_id = (select auth.uid()));
create policy "notifications: own marks read" on public.notifications for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "notifications: own deletes" on public.notifications for delete to authenticated
  using (user_id = (select auth.uid()));
revoke update on public.notifications from authenticated;
grant update (read_at) on public.notifications to authenticated;

alter publication supabase_realtime add table public.notifications;

-- أجهزة استقبال إشعارات الجوال (Web Push)
create table public.push_subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  endpoint text not null unique,
  p256dh text not null,
  auth text not null,
  user_agent text,
  created_at timestamptz not null default now(),
  last_used_at timestamptz
);
alter table public.push_subscriptions enable row level security;
create policy "push: own all" on public.push_subscriptions for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

-- أسرار الخادم (لا يصل إليها التطبيق)
create table private.app_secrets (key text primary key, value text not null);
revoke all on private.app_secrets from public, anon, authenticated;

-- إضافة إشعار لمستخدم (مع منع التكرار)
create or replace function private.notify(
  p_user uuid, p_kind text, p_title text, p_body text, p_url text, p_related uuid, p_dedupe text
) returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_user is null then return; end if;
  insert into public.notifications (user_id, kind, title, body, url, related_id, dedupe_key)
  values (p_user, p_kind, p_title, p_body, p_url, p_related, p_dedupe)
  on conflict (dedupe_key) do nothing;
end;
$$;

-- تنبيهات الاستحقاق اليومية
create or replace function private.generate_due_notifications() returns integer
language plpgsql security definer set search_path = '' as $$
declare
  s public.notification_settings;
  today date := (now() at time zone 'Asia/Riyadh')::date;
  r record;
  d integer;
  owner_id uuid;
  n integer := 0;
  amount_txt text;
begin
  select * into s from public.notification_settings where id = 1;
  for r in
    select c.id, c.maturity_date, i.full_name, i.user_id as investor_user, b.remaining
      from public.contributions c
      join public.investors i on i.id = c.investor_id
      join public.contribution_balances b on b.contribution_id = c.id
     where c.status = 'active' and b.remaining > 0
  loop
    d := r.maturity_date - today;
    amount_txt := to_char(r.remaining, 'FM999,999,999,990') || ' ر.س';

    if d = any (s.remind_days) or d = 0 then
      if s.notify_owner then
        for owner_id in select p.id from public.profiles p where p.role = 'owner' loop
          perform private.notify(owner_id, 'due',
            case when d = 0 then 'استحقاق اليوم: ' || r.full_name else 'استحقاق بعد ' || d || ' يوماً: ' || r.full_name end,
            'المبلغ المتبقي ' || amount_txt || ' · تاريخ الاستحقاق ' || to_char(r.maturity_date, 'DD/MM/YYYY'),
            '/contributions/' || r.id, r.id, 'due:' || r.id || ':' || d || ':' || owner_id);
          n := n + 1;
        end loop;
      end if;
      if s.notify_investor and r.investor_user is not null then
        perform private.notify(r.investor_user, 'due',
          case when d = 0 then 'مساهمتك تستحق اليوم' else 'مساهمتك تستحق بعد ' || d || ' يوماً' end,
          'المبلغ المتبقي لك ' || amount_txt || ' · تاريخ الاستحقاق ' || to_char(r.maturity_date, 'DD/MM/YYYY'),
          '/contributions/' || r.id, r.id, 'due:' || r.id || ':' || d || ':' || r.investor_user);
        n := n + 1;
      end if;
    elsif d < 0 and s.overdue_reminders and s.notify_owner and ((-d) = 1 or (-d) % 7 = 0) then
      for owner_id in select p.id from public.profiles p where p.role = 'owner' loop
        perform private.notify(owner_id, 'overdue',
          'متأخر ' || (-d) || ' يوماً: ' || r.full_name,
          'المبلغ المتبقي ' || amount_txt || ' · كان الاستحقاق ' || to_char(r.maturity_date, 'DD/MM/YYYY'),
          '/contributions/' || r.id, r.id, 'overdue:' || r.id || ':' || (-d) || ':' || owner_id);
        n := n + 1;
      end loop;
    end if;
  end loop;
  return n;
end;
$$;

-- إشعار المساهم عند تسجيل دفعة له
create or replace function private.on_payment_inserted() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  s public.notification_settings;
  inv_user uuid;
begin
  select * into s from public.notification_settings where id = 1;
  if not s.notify_on_payment or new.kind = 'reversal' then return new; end if;
  select i.user_id into inv_user
    from public.contributions c join public.investors i on i.id = c.investor_id
   where c.id = new.contribution_id;
  perform private.notify(inv_user, 'payment',
    'تم تسجيل دفعة لك',
    case new.kind when 'return' then 'دفعة عائد' when 'partial' then 'سداد جزئي' when 'final' then 'سداد نهائي' else 'دفعة' end
      || ' بمبلغ ' || to_char(new.amount, 'FM999,999,999,990') || ' ر.س',
    '/contributions/' || new.contribution_id, new.contribution_id, 'payment:' || new.id);
  return new;
end;
$$;
create trigger payments_notify after insert on public.payments
  for each row execute function private.on_payment_inserted();

-- إرسال إشعار الجوال عند إضافة إشعار
create or replace function private.on_notification_inserted() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  secret text;
begin
  select value into secret from private.app_secrets where key = 'push_hook_secret';
  if secret is null then return new; end if;
  perform net.http_post(
    url := 'https://qnhckkobcrnbbbvhjuis.supabase.co/functions/v1/send-push',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', secret),
    body := jsonb_build_object('record', to_jsonb(new))
  );
  return new;
end;
$$;
create trigger notifications_push after insert on public.notifications
  for each row execute function private.on_notification_inserted();

revoke all on function private.notify(uuid, text, text, text, text, uuid, text) from public, anon, authenticated;
revoke all on function private.generate_due_notifications() from public, anon, authenticated;
revoke all on function private.on_payment_inserted() from public, anon, authenticated;
revoke all on function private.on_notification_inserted() from public, anon, authenticated;

-- كل يوم الساعة 9 صباحاً بتوقيت الرياض (6 UTC)
select cron.schedule('thimar-due-reminders', '0 6 * * *', $cron$select private.generate_due_notifications()$cron$);

-- ===================== إثبات السداد =====================
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('payment-proofs', 'payment-proofs', false, 10485760,
        array['image/jpeg', 'image/png', 'image/heic', 'image/webp', 'application/pdf'])
on conflict (id) do nothing;

-- المسار: {contribution_id}/{اسم الملف}
create policy "proofs: owner uploads" on storage.objects for insert to authenticated
  with check (bucket_id = 'payment-proofs' and (select private.is_owner()));
create policy "proofs: owner or own investor reads" on storage.objects for select to authenticated
  using (
    bucket_id = 'payment-proofs' and (
      (select private.is_owner())
      or (storage.foldername(name))[1] in (
        select c.id::text from public.contributions c
        join public.investors i on i.id = c.investor_id
        where i.user_id = (select auth.uid())
      )
    )
  );
create policy "proofs: owner deletes" on storage.objects for delete to authenticated
  using (bucket_id = 'payment-proofs' and (select private.is_owner()));

-- المالك يستطيع إرفاق الإثبات لاحقاً لدفعة مسجلة (هذا الحقل فقط)
revoke update on public.payments from authenticated;
grant update (receipt_path) on public.payments to authenticated;
create policy "payments: owner attaches proof" on public.payments for update to authenticated
  using ((select private.is_owner())) with check ((select private.is_owner()));
