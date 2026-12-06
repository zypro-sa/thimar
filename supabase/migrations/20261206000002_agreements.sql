-- =====================================================================
-- الاتفاقيات واعتماد المساهمات
-- - قالب اتفاقية واحد: بنود ثابتة، ومتغيرات {{...}} تُملأ من بيانات كل مساهمة.
-- - المساهمة الجديدة تبدأ «بانتظار الاعتماد»، وتصبح «نشطة» فقط بعد
--   إرفاق الاتفاقية الموقعة واعتمادها من المالك أو من يملك صلاحية الاعتماد.
-- =====================================================================

-- ---------- الصلاحيات الجديدة ----------
create or replace function private.role_default_perm(r text, p text) returns boolean
language sql immutable set search_path = '' as $$
  select case
    when r = 'owner' then true
    when r = 'manager' then p in (
      'investors.view', 'investors.add', 'investors.edit',
      'contributions.view', 'contributions.add', 'contributions.edit', 'contributions.approve',
      'payments.view', 'payments.add',
      'reports.view', 'reports.export',
      'team.view')
    when r = 'employee' then p in (
      'investors.view', 'contributions.view', 'payments.view', 'payments.add')
    else false
  end
$$;

-- ---------- قالب الاتفاقية ----------
create table public.agreement_template (
  id smallint primary key default 1 check (id = 1),
  title text not null,
  intro text,
  clauses jsonb not null default '[]'::jsonb,   -- [{ "title": "...", "body": "..." }]
  closing text,
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users (id)
);
alter table public.agreement_template enable row level security;
create policy "template: signed-in reads" on public.agreement_template for select to authenticated using (true);
create policy "template: permitted updates" on public.agreement_template for update to authenticated
  using ((select private.has_perm('agreement.edit'))) with check ((select private.has_perm('agreement.edit')));

insert into public.agreement_template (id, title, intro, clauses, closing) values (1,
  'اتفاقية مساهمة',
  'إنه في يوم {{تاريخ_الاتفاقية}} تم الاتفاق بين كل من: {{اسم_المؤسسة}} (ويشار إليها بالطرف الأول)، و{{اسم_المساهم}}، جوال {{جوال_المساهم}} (ويشار إليه بالطرف الثاني)، على ما يلي:',
  '[
    {"title": "موضوع الاتفاقية", "body": "يساهم الطرف الثاني لدى الطرف الأول بمبلغ {{مبلغ_المساهمة}} ريال سعودي ({{مبلغ_المساهمة_كتابة}})، لاستثماره في أنشطة الطرف الأول في التطوير العقاري والمقاولات."},
    {"title": "مدة المساهمة", "body": "تبدأ المساهمة في {{تاريخ_المساهمة}} ومدتها {{مدة_المساهمة}}، وتنتهي في {{تاريخ_الاستحقاق}}."},
    {"title": "العائد", "body": "يستحق الطرف الثاني عائداً بنسبة {{نسبة_العائد}}% سنوياً، بقيمة إجمالية قدرها {{قيمة_العائد}} ريال عن كامل المدة، ليكون إجمالي المستحق {{الإجمالي_المستحق}} ريال."},
    {"title": "طريقة السداد", "body": "يُسدَّد المستحق للطرف الثاني وفق الآتي: {{طريقة_السداد}}، حسب جدول الدفعات المرفق بهذه الاتفاقية، بالتحويل إلى حسابه في {{بنك_المساهم}} رقم الآيبان {{آيبان_المساهم}}."},
    {"title": "الاسترداد المبكر", "body": "لا يحق للطرف الثاني طلب استرداد مبلغ المساهمة قبل تاريخ الاستحقاق إلا بموافقة كتابية من الطرف الأول، وبالشروط التي يتفق عليها الطرفان حينها."},
    {"title": "أحكام عامة", "body": "تُعد هذه الاتفاقية ومرفقاتها كلاً لا يتجزأ، ولا يُعتد بأي تعديل عليها ما لم يكن مكتوباً وموقعاً من الطرفين."}
  ]'::jsonb,
  'حُررت هذه الاتفاقية من نسختين، بيد كل طرف نسخة للعمل بموجبها.'
);

-- ---------- حالة «بانتظار الاعتماد» وبيانات الاعتماد ----------
alter table public.contributions drop constraint if exists contributions_status_check;
alter table public.contributions add constraint contributions_status_check
  check (status in ('pending', 'active', 'completed', 'cancelled'));
alter table public.contributions alter column status set default 'pending';
alter table public.contributions
  add column agreement_path text,
  add column agreement_uploaded_at timestamptz,
  add column approved_by uuid references auth.users (id),
  add column approved_at timestamptz,
  add column approval_note text;

-- صاحب صلاحية الإضافة يستطيع أيضاً إرفاق الاتفاقية لمساهمته
drop policy if exists "contributions: permitted updates" on public.contributions;
create policy "contributions: permitted updates" on public.contributions for update to authenticated
  using ((select private.has_perm('contributions.edit')) or (select private.has_perm('contributions.add'))
         or (select private.has_perm('payments.add')))
  with check ((select private.has_perm('contributions.edit')) or (select private.has_perm('contributions.add'))
              or (select private.has_perm('payments.add')));

-- حماية: التفعيل لا يتم إلا عبر الاعتماد، ولا تُعدَّل بيانات الاعتماد يدوياً
create or replace function private.guard_contribution_status() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if (select auth.uid()) is null then return new; end if;
  if coalesce(current_setting('thimar.approving', true), '') = '1' then return new; end if;
  if old.status = 'pending' and new.status = 'active' then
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
create trigger contributions_guard_status before update on public.contributions
  for each row execute function private.guard_contribution_status();

-- لا تُسجَّل دفعات على مساهمة غير معتمدة
create or replace function private.guard_payment_contribution() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from public.contributions c where c.id = new.contribution_id and c.status = 'pending') then
    raise exception 'لا يمكن تسجيل دفعة قبل اعتماد المساهمة';
  end if;
  return new;
end;
$$;
create trigger payments_guard_pending before insert on public.payments
  for each row execute function private.guard_payment_contribution();

-- اعتماد المساهمة
create or replace function public.approve_contribution(p_id uuid, p_note text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare
  c public.contributions;
  inv_user uuid;
begin
  if not private.has_perm('contributions.approve') then raise exception 'forbidden'; end if;
  select * into c from public.contributions where id = p_id for update;
  if not found then raise exception 'not_found'; end if;
  if c.status <> 'pending' then raise exception 'not_pending'; end if;
  if c.agreement_path is null then raise exception 'no_agreement'; end if;
  perform set_config('thimar.approving', '1', true);
  update public.contributions
     set status = 'active', approved_by = (select auth.uid()), approved_at = now(),
         approval_note = nullif(trim(coalesce(p_note, '')), '')
   where id = p_id;
  perform set_config('thimar.approving', '', true);
  select i.user_id into inv_user from public.investors i where i.id = c.investor_id;
  perform private.notify(inv_user, 'approval', 'تم اعتماد مساهمتك',
    'مساهمة بمبلغ ' || to_char(c.amount, 'FM999,999,999,990') || ' ر.س أصبحت نشطة',
    '/contributions/' || p_id, p_id, 'approved:' || p_id);
  perform private.notify(c.created_by, 'approval', 'تم اعتماد المساهمة',
    'أصبحت المساهمة نشطة', '/contributions/' || p_id, p_id, 'approved-creator:' || p_id);
end;
$$;

-- إرجاع المساهمة للتصحيح (تبقى بانتظار الاعتماد مع ملاحظة)
create or replace function public.return_contribution(p_id uuid, p_note text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  c public.contributions;
begin
  if not private.has_perm('contributions.approve') then raise exception 'forbidden'; end if;
  select * into c from public.contributions where id = p_id;
  if not found or c.status <> 'pending' then raise exception 'not_pending'; end if;
  perform set_config('thimar.approving', '1', true);
  update public.contributions set approval_note = nullif(trim(coalesce(p_note, '')), '') where id = p_id;
  perform set_config('thimar.approving', '', true);
  perform private.notify(c.created_by, 'approval', 'أُعيدت مساهمة للتصحيح',
    coalesce(nullif(trim(p_note), ''), 'راجع الاتفاقية المرفقة'), '/contributions/' || p_id, p_id,
    'returned:' || p_id || ':' || extract(epoch from now())::bigint);
end;
$$;

revoke all on function public.approve_contribution(uuid, text) from public, anon;
revoke all on function public.return_contribution(uuid, text) from public, anon;
grant execute on function public.approve_contribution(uuid, text) to authenticated;
grant execute on function public.return_contribution(uuid, text) to authenticated;
revoke all on function private.guard_contribution_status() from public, anon, authenticated;
revoke all on function private.guard_payment_contribution() from public, anon, authenticated;

-- تنبيه أصحاب صلاحية الاعتماد عند إرفاق اتفاقية
create or replace function private.on_agreement_uploaded() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  approver uuid;
  inv_name text;
begin
  if new.status = 'pending' and new.agreement_path is not null
     and new.agreement_path is distinct from old.agreement_path then
    select i.full_name into inv_name from public.investors i where i.id = new.investor_id;
    for approver in select p.id from public.profiles p
                     where p.role <> 'investor' and private.perm_of(p.id, 'contributions.approve')
                       and p.id is distinct from (select auth.uid()) loop
      perform private.notify(approver, 'approval', 'مساهمة بانتظار اعتمادك: ' || coalesce(inv_name, ''),
        'أُرفقت الاتفاقية الموقعة بمبلغ ' || to_char(new.amount, 'FM999,999,999,990') || ' ر.س',
        '/contributions/' || new.id, new.id, 'pending:' || new.id || ':' || approver || ':' || md5(new.agreement_path));
    end loop;
  end if;
  return new;
end;
$$;
create trigger contributions_agreement_uploaded after update of agreement_path on public.contributions
  for each row execute function private.on_agreement_uploaded();
revoke all on function private.on_agreement_uploaded() from public, anon, authenticated;

-- ---------- ملفات الاتفاقيات الموقعة ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('agreements', 'agreements', false, 15728640,
        array['application/pdf', 'image/jpeg', 'image/png', 'image/heic', 'image/webp'])
on conflict (id) do nothing;

create policy "agreements: permitted uploads" on storage.objects for insert to authenticated
  with check (bucket_id = 'agreements'
              and ((select private.has_perm('contributions.add')) or (select private.has_perm('contributions.edit'))));
create policy "agreements: permitted or own investor reads" on storage.objects for select to authenticated
  using (bucket_id = 'agreements' and (
    (select private.has_perm('contributions.view'))
    or (storage.foldername(name))[1] in (
      select c.id::text from public.contributions c join public.investors i on i.id = c.investor_id
      where i.user_id = (select auth.uid()))));
