-- ثمار: الجداول الأساسية والصلاحيات
create schema if not exists private;
grant usage on schema private to authenticated;
-- المالك يرى ويدير كل شيء، والمساهم يرى بياناته فقط.

-- ========== المستخدمون ==========
create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  full_name text,
  role text not null default 'investor' check (role in ('owner', 'investor')),
  created_at timestamptz not null default now()
);

-- هل المستخدم الحالي هو المالك؟
create or replace function private.is_owner()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid()) and p.role = 'owner'
  );
$$;

-- إنشاء ملف تلقائي لكل مستخدم جديد (دوره مساهم افتراضياً)
create or replace function private.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name)
  values (new.id, new.raw_user_meta_data ->> 'full_name');
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function private.handle_new_user();

-- ========== المساهمون ==========
create table public.investors (
  id uuid primary key default gen_random_uuid(),
  user_id uuid unique references auth.users (id) on delete set null,
  full_name text not null,
  phone text,
  email text,
  relation text,          -- صلة القرابة أو المعرفة
  bank_name text,
  iban text,
  notes text,
  created_at timestamptz not null default now()
);

-- ========== المساهمات ==========
-- نسبة العائد عن كامل مدة المساهمة
create table public.contributions (
  id uuid primary key default gen_random_uuid(),
  investor_id uuid not null references public.investors (id) on delete restrict,
  amount numeric(14, 2) not null check (amount > 0),
  start_date date not null,
  return_rate numeric(6, 3) not null check (return_rate >= 0),
  duration_months integer not null check (duration_months > 0),
  maturity_date date generated always as
    ((start_date + make_interval(months => duration_months))::date) stored,
  return_amount numeric(14, 2) generated always as
    (round(amount * return_rate / 100, 2)) stored,
  total_due numeric(14, 2) generated always as
    (amount + round(amount * return_rate / 100, 2)) stored,
  status text not null default 'active' check (status in ('active', 'completed', 'cancelled')),
  notes text,
  created_at timestamptz not null default now(),
  created_by uuid default auth.uid() references auth.users (id)
);

create index contributions_investor_idx on public.contributions (investor_id);
create index contributions_maturity_idx on public.contributions (maturity_date);

-- ========== الدفعات ==========
-- لا تُعدَّل ولا تُحذف؛ التصحيح بحركة عكسية (reversal) بمبلغ سالب
create table public.payments (
  id uuid primary key default gen_random_uuid(),
  contribution_id uuid not null references public.contributions (id) on delete restrict,
  amount numeric(14, 2) not null,
  paid_on date not null default current_date,
  kind text not null check (kind in ('return', 'partial', 'final', 'reversal')),
  method text not null default 'bank_transfer',
  reference text,
  receipt_path text,
  notes text,
  created_at timestamptz not null default now(),
  created_by uuid default auth.uid() references auth.users (id),
  constraint payments_amount_sign check (
    (kind = 'reversal' and amount < 0) or (kind <> 'reversal' and amount > 0)
  )
);

create index payments_contribution_idx on public.payments (contribution_id);

-- ========== كم حصل وكم متبقي ==========
create view public.contribution_balances
with (security_invoker = true)
as
select
  c.id as contribution_id,
  c.investor_id,
  c.total_due,
  coalesce(sum(p.amount), 0)::numeric(14, 2) as paid,
  (c.total_due - coalesce(sum(p.amount), 0))::numeric(14, 2) as remaining
from public.contributions c
left join public.payments p on p.contribution_id = c.id
group by c.id;

-- ========== الصلاحيات (RLS) ==========
alter table public.profiles enable row level security;
alter table public.investors enable row level security;
alter table public.contributions enable row level security;
alter table public.payments enable row level security;

-- profiles
create policy "profiles: own or owner reads"
  on public.profiles for select to authenticated
  using (id = (select auth.uid()) or (select private.is_owner()));
create policy "profiles: owner updates"
  on public.profiles for update to authenticated
  using ((select private.is_owner())) with check ((select private.is_owner()));

-- investors
create policy "investors: own or owner reads"
  on public.investors for select to authenticated
  using (user_id = (select auth.uid()) or (select private.is_owner()));
create policy "investors: owner inserts"
  on public.investors for insert to authenticated
  with check ((select private.is_owner()));
create policy "investors: owner updates"
  on public.investors for update to authenticated
  using ((select private.is_owner())) with check ((select private.is_owner()));

-- contributions
create policy "contributions: own or owner reads"
  on public.contributions for select to authenticated
  using (
    (select private.is_owner())
    or investor_id in (select i.id from public.investors i where i.user_id = (select auth.uid()))
  );
create policy "contributions: owner inserts"
  on public.contributions for insert to authenticated
  with check ((select private.is_owner()));
create policy "contributions: owner updates"
  on public.contributions for update to authenticated
  using ((select private.is_owner())) with check ((select private.is_owner()));

-- payments: قراءة وإضافة فقط
create policy "payments: own or owner reads"
  on public.payments for select to authenticated
  using (
    (select private.is_owner())
    or contribution_id in (
      select c.id from public.contributions c
      join public.investors i on i.id = c.investor_id
      where i.user_id = (select auth.uid())
    )
  );
create policy "payments: owner inserts"
  on public.payments for insert to authenticated
  with check ((select private.is_owner()));

-- لا صلاحيات للزوار غير المسجلين
revoke all on public.profiles, public.investors, public.contributions, public.payments, public.contribution_balances from anon;
revoke execute on function private.is_owner() from anon;
revoke all on function private.is_owner() from public;
grant execute on function private.is_owner() to authenticated;
revoke all on function private.handle_new_user() from public, anon, authenticated;
