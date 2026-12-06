-- سد ثغرة: معلّقة ← ملغاة ← نشطة دون اعتماد.
-- المساهمة الملغاة غير المعتمدة تُعاد إلى "بانتظار الاعتماد" لا إلى "نشطة".
create or replace function private.guard_contribution_status() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if (select auth.uid()) is null then return new; end if;
  if coalesce(current_setting('thimar.approving', true), '') = '1' then return new; end if;
  if new.status = 'active' and old.status is distinct from 'active'
     and (old.status = 'pending' or (old.status = 'cancelled' and old.approved_at is null)) then
    raise exception 'التفعيل يتم باعتماد المساهمة بعد إرفاق الاتفاقية';
  end if;
  if new.approved_by is distinct from old.approved_by or new.approved_at is distinct from old.approved_at then
    raise exception 'بيانات الاعتماد لا تُعدَّل يدوياً';
  end if;
  if new.agreement_path is distinct from old.agreement_path then
    new.agreement_uploaded_at := case when new.agreement_path is null then null else now() end;
  end if;
  return new;
end;
$$;
