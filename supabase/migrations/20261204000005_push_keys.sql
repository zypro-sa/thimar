-- مفاتيح إشعارات الجوال تُولَّد على الخادم وتُحفظ فيه، ولا تمر عبر أي شخص.
create extension if not exists pgcrypto with schema extensions;

-- إعدادات عامة يقرؤها التطبيق (المفتاح العام للإشعارات فقط)
create table public.app_config (key text primary key, value text not null);
alter table public.app_config enable row level security;
create policy "config: signed-in reads" on public.app_config for select to authenticated using (true);

-- سر داخلي بين قاعدة البيانات ودالة الإرسال
insert into private.app_secrets (key, value)
values ('push_hook_secret', encode(extensions.gen_random_bytes(32), 'hex'))
on conflict (key) do nothing;

-- تقرؤها دالة الإرسال فقط (service_role)
create or replace function public.push_admin_get() returns jsonb
language sql security definer set search_path = '' as $$
  select jsonb_object_agg(key, value) from private.app_secrets;
$$;

create or replace function public.push_admin_init(p_public text, p_private text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  insert into private.app_secrets (key, value) values ('vapid_public', p_public), ('vapid_private', p_private)
  on conflict (key) do nothing;
  insert into public.app_config (key, value)
  select 'vapid_public', value from private.app_secrets where key = 'vapid_public'
  on conflict (key) do update set value = excluded.value;
end;
$$;

revoke all on function public.push_admin_get() from public, anon, authenticated;
revoke all on function public.push_admin_init(text, text) from public, anon, authenticated;
grant execute on function public.push_admin_get() to service_role;
grant execute on function public.push_admin_init(text, text) to service_role;
