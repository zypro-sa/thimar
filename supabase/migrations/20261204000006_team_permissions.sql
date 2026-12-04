-- =====================================================================
-- الفريق والصلاحيات (على نمط Zypro)
-- الأدوار: owner (المالك) · manager (مدير) · employee (موظف) · investor (مساهم)
-- لكل عضو صلاحيات افتراضية حسب دوره، ويمكن تخصيصها عضواً عضواً.
-- =====================================================================

alter table public.profiles drop constraint if exists profiles_role_check;
alter table public.profiles add constraint profiles_role_check
  check (role in ('owner', 'manager', 'employee', 'investor'));
alter table public.profiles
  add column if not exists permissions jsonb not null default '{}'::jsonb,
  add column if not exists is_active boolean not null default true,
  add column if not exists job_title text,
  add column if not exists phone text,
  add column if not exists email text;

update public.profiles p set email = u.email from auth.users u where u.id = p.id and p.email is null;

-- الصلاحيات الافتراضية لكل دور
create or replace function private.role_default_perm(r text, p text) returns boolean
language sql immutable set search_path = '' as $$
  select case
    when r = 'owner' then true
    when r = 'manager' then p in (
      'investors.view', 'investors.add', 'investors.edit',
      'contributions.view', 'contributions.add', 'contributions.edit',
      'payments.view', 'payments.add',
      'reports.view', 'reports.export',
      'team.view')
    when r = 'employee' then p in (
      'investors.view', 'contributions.view', 'payments.view', 'payments.add')
    else false
  end
$$;

-- صلاحية مستخدم معيّن
create or replace function private.perm_of(p_user uuid, p text) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((
    select case when pr.role = 'owner' then true
                when pr.role = 'investor' then false
                else coalesce((pr.permissions ->> p)::boolean, private.role_default_perm(pr.role, p)) end
      from public.profiles pr where pr.id = p_user and pr.is_active
  ), false)
$$;

-- صلاحية المستخدم الحالي
create or replace function private.has_perm(p text) returns boolean
language sql stable security definer set search_path = '' as $$
  select private.perm_of((select auth.uid()), p)
$$;

-- المالك فعلي فقط إن كان حسابه مفعّلاً
create or replace function private.is_owner() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'owner' and p.is_active);
$$;

revoke all on function private.role_default_perm(text, text) from public, anon;
revoke all on function private.perm_of(uuid, text) from public, anon, authenticated;
revoke all on function private.has_perm(text) from public, anon;
grant execute on function private.role_default_perm(text, text) to authenticated;
grant execute on function private.has_perm(text) to authenticated;

-- RPC للدوال على الخادم (service_role فقط)
create or replace function public.perm_of(p_user uuid, p text) returns boolean
language sql stable security definer set search_path = '' as $$ select private.perm_of(p_user, p) $$;
revoke all on function public.perm_of(uuid, text) from public, anon, authenticated;
grant execute on function public.perm_of(uuid, text) to service_role;

-- ---------- الملفات الشخصية ----------
drop policy if exists "profiles: own or owner reads" on public.profiles;
drop policy if exists "profiles: owner updates" on public.profiles;
create policy "profiles: own or team reads" on public.profiles for select to authenticated
  using (id = (select auth.uid()) or (select private.has_perm('team.view')));
create policy "profiles: team edits" on public.profiles for update to authenticated
  using ((select private.has_perm('team.edit'))) with check ((select private.has_perm('team.edit')));

-- حماية: لا أحد يغيّر دوره أو صلاحياته بنفسه، وغير المالك لا يمس المالك ولا يمنح دور المالك
create or replace function private.guard_profile_update() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if (select auth.uid()) is null then return new; end if; -- عمليات الخادم
  if new.id = (select auth.uid())
     and (new.role is distinct from old.role or new.permissions is distinct from old.permissions
          or new.is_active is distinct from old.is_active) then
    raise exception 'لا يمكنك تعديل دورك أو صلاحياتك بنفسك';
  end if;
  if not private.is_owner() and (old.role = 'owner' or new.role = 'owner') then
    raise exception 'تعديل المالك متاح للمالك فقط';
  end if;
  if new.role is distinct from old.role and (old.role = 'investor' or new.role = 'investor') then
    raise exception 'لا يمكن تحويل حساب مساهم إلى عضو فريق أو العكس';
  end if;
  return new;
end;
$$;
drop trigger if exists profiles_guard on public.profiles;
create trigger profiles_guard before update on public.profiles
  for each row execute function private.guard_profile_update();
revoke all on function private.guard_profile_update() from public, anon, authenticated;

-- ---------- المساهمون ----------
drop policy if exists "investors: own or owner reads" on public.investors;
drop policy if exists "investors: owner inserts" on public.investors;
drop policy if exists "investors: owner updates" on public.investors;
create policy "investors: own or permitted reads" on public.investors for select to authenticated
  using (user_id = (select auth.uid()) or (select private.has_perm('investors.view')));
create policy "investors: permitted inserts" on public.investors for insert to authenticated
  with check ((select private.has_perm('investors.add')));
create policy "investors: permitted updates" on public.investors for update to authenticated
  using ((select private.has_perm('investors.edit'))) with check ((select private.has_perm('investors.edit')));

-- ---------- المساهمات ----------
drop policy if exists "contributions: own or owner reads" on public.contributions;
drop policy if exists "contributions: owner inserts" on public.contributions;
drop policy if exists "contributions: owner updates" on public.contributions;
create policy "contributions: own or permitted reads" on public.contributions for select to authenticated
  using ((select private.has_perm('contributions.view'))
         or investor_id in (select i.id from public.investors i where i.user_id = (select auth.uid())));
create policy "contributions: permitted inserts" on public.contributions for insert to authenticated
  with check ((select private.has_perm('contributions.add')));
create policy "contributions: permitted updates" on public.contributions for update to authenticated
  using ((select private.has_perm('contributions.edit')) or (select private.has_perm('payments.add')))
  with check ((select private.has_perm('contributions.edit')) or (select private.has_perm('payments.add')));

-- ---------- الدفعات ----------
drop policy if exists "payments: own or owner reads" on public.payments;
drop policy if exists "payments: owner inserts" on public.payments;
drop policy if exists "payments: owner attaches proof" on public.payments;
create policy "payments: own or permitted reads" on public.payments for select to authenticated
  using ((select private.has_perm('payments.view')) or contribution_id in (
    select c.id from public.contributions c join public.investors i on i.id = c.investor_id
    where i.user_id = (select auth.uid())));
create policy "payments: permitted inserts" on public.payments for insert to authenticated
  with check ((select private.has_perm('payments.add')));
create policy "payments: permitted attach proof" on public.payments for update to authenticated
  using ((select private.has_perm('payments.add'))) with check ((select private.has_perm('payments.add')));

-- ---------- إثباتات السداد ----------
drop policy if exists "proofs: owner uploads" on storage.objects;
drop policy if exists "proofs: owner or own investor reads" on storage.objects;
create policy "proofs: permitted uploads" on storage.objects for insert to authenticated
  with check (bucket_id = 'payment-proofs' and (select private.has_perm('payments.add')));
create policy "proofs: permitted or own investor reads" on storage.objects for select to authenticated
  using (bucket_id = 'payment-proofs' and (
    (select private.has_perm('payments.view'))
    or (storage.foldername(name))[1] in (
      select c.id::text from public.contributions c join public.investors i on i.id = c.investor_id
      where i.user_id = (select auth.uid()))));

-- ---------- التنبيهات: «المالك» تشمل الفريق المخوّل برؤية المساهمات ----------
create or replace function private.generate_due_notifications() returns integer
language plpgsql security definer set search_path = '' as $$
declare
  s public.notification_settings;
  today date := (now() at time zone 'Asia/Riyadh')::date;
  r record;
  d integer;
  staff_id uuid;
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
        for staff_id in select p.id from public.profiles p
                         where p.role <> 'investor' and private.perm_of(p.id, 'contributions.view') loop
          perform private.notify(staff_id, 'due',
            case when d = 0 then 'استحقاق اليوم: ' || r.full_name else 'استحقاق بعد ' || d || ' يوماً: ' || r.full_name end,
            'المبلغ المتبقي ' || amount_txt || ' · تاريخ الاستحقاق ' || to_char(r.maturity_date, 'DD/MM/YYYY'),
            '/contributions/' || r.id, r.id, 'due:' || r.id || ':' || d || ':' || staff_id);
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
      for staff_id in select p.id from public.profiles p
                       where p.role <> 'investor' and private.perm_of(p.id, 'contributions.view') loop
        perform private.notify(staff_id, 'overdue',
          'متأخر ' || (-d) || ' يوماً: ' || r.full_name,
          'المبلغ المتبقي ' || amount_txt || ' · كان الاستحقاق ' || to_char(r.maturity_date, 'DD/MM/YYYY'),
          '/contributions/' || r.id, r.id, 'overdue:' || r.id || ':' || (-d) || ':' || staff_id);
        n := n + 1;
      end loop;
    end if;
  end loop;
  return n;
end;
$$;
revoke all on function private.generate_due_notifications() from public, anon, authenticated;
