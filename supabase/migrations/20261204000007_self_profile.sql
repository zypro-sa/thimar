-- كل مستخدم يعدّل بياناته الأساسية بنفسه (الاسم، الجوال، المسمى).
-- الدور والصلاحيات والحالة محمية بالـ trigger، والبريد يتغير عبر دالة الخادم فقط.
create policy "profiles: own updates" on public.profiles for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

create or replace function private.guard_profile_update() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if (select auth.uid()) is null then return new; end if; -- عمليات الخادم
  if new.email is distinct from old.email then
    raise exception 'تغيير البريد يتم من شاشة الملف الشخصي';
  end if;
  if new.id = (select auth.uid())
     and (new.role is distinct from old.role or new.permissions is distinct from old.permissions
          or new.is_active is distinct from old.is_active) then
    raise exception 'لا يمكنك تعديل دورك أو صلاحياتك بنفسك';
  end if;
  if new.id <> (select auth.uid()) and not private.is_owner() and (old.role = 'owner' or new.role = 'owner') then
    raise exception 'تعديل المالك متاح للمالك فقط';
  end if;
  if new.role is distinct from old.role and (old.role = 'investor' or new.role = 'investor') then
    raise exception 'لا يمكن تحويل حساب مساهم إلى عضو فريق أو العكس';
  end if;
  return new;
end;
$$;
revoke all on function private.guard_profile_update() from public, anon, authenticated;
