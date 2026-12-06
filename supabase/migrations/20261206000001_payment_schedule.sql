-- =====================================================================
-- جدول الدفعات لكل مساهمة
-- التكرار: maturity (دفعة واحدة) · monthly · quarterly · semiannual · annual · custom (يدوي)
-- الطريقة: periodic_return (عائد دوري ورأس المال في النهاية) · equal (أقساط متساوية)
-- الدفعات المسجلة تُخصم تلقائياً من أقدم قسط غير مسدد.
-- =====================================================================

alter table public.contributions
  add column payment_frequency text not null default 'maturity'
    check (payment_frequency in ('maturity', 'monthly', 'quarterly', 'semiannual', 'annual', 'custom')),
  add column payout_method text not null default 'periodic_return'
    check (payout_method in ('periodic_return', 'equal')),
  add column first_due_date date;

create table public.payment_schedule (
  id uuid primary key default gen_random_uuid(),
  contribution_id uuid not null references public.contributions (id) on delete cascade,
  seq integer not null,
  due_date date not null,
  amount numeric(14, 2) not null check (amount > 0),
  principal_part numeric(14, 2) not null default 0,
  return_part numeric(14, 2) not null default 0,
  unique (contribution_id, seq)
);
create index payment_schedule_due_idx on public.payment_schedule (due_date);

alter table public.payment_schedule enable row level security;
create policy "schedule: visible with contribution" on public.payment_schedule for select to authenticated
  using (contribution_id in (select c.id from public.contributions c));
create policy "schedule: permitted inserts" on public.payment_schedule for insert to authenticated
  with check ((select private.has_perm('contributions.add')) or (select private.has_perm('contributions.edit')));
create policy "schedule: permitted updates" on public.payment_schedule for update to authenticated
  using ((select private.has_perm('contributions.add')) or (select private.has_perm('contributions.edit')))
  with check ((select private.has_perm('contributions.add')) or (select private.has_perm('contributions.edit')));
create policy "schedule: permitted deletes" on public.payment_schedule for delete to authenticated
  using ((select private.has_perm('contributions.add')) or (select private.has_perm('contributions.edit')));

-- توليد الجدول (يطابق ScheduleCalc في التطبيق)
create or replace function private.build_schedule(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  c public.contributions;
  step integer;
  dates date[] := '{}';
  d date;
  k integer;
  n integer;
  months_k integer;
  prev date;
  ret numeric;
  acc_ret numeric := 0;
  acc_amt numeric := 0;
  acc_pr numeric := 0;
  amt numeric;
  pr numeric;
begin
  select * into c from public.contributions where id = p_id;
  if not found or c.payment_frequency = 'custom' then return; end if;
  delete from public.payment_schedule where contribution_id = p_id;

  if c.payment_frequency = 'maturity' then
    insert into public.payment_schedule (contribution_id, seq, due_date, amount, principal_part, return_part)
    values (p_id, 1, c.maturity_date, c.total_due, c.amount, c.return_amount);
    return;
  end if;

  step := case c.payment_frequency when 'monthly' then 1 when 'quarterly' then 3 when 'semiannual' then 6 else 12 end;
  k := 1;
  loop
    if c.first_due_date is null then
      d := (c.start_date + make_interval(months => step * k))::date;
    else
      d := (c.first_due_date + make_interval(months => step * (k - 1)))::date;
    end if;
    exit when d >= c.maturity_date;
    dates := dates || d;
    k := k + 1;
  end loop;
  dates := dates || c.maturity_date;
  n := array_length(dates, 1);

  prev := c.start_date;
  for k in 1..n loop
    if c.payout_method = 'equal' then
      if k < n then
        amt := round(c.total_due / n, 2);
        pr := round(amt * c.amount / c.total_due, 2);
      else
        amt := c.total_due - acc_amt;
        pr := c.amount - acc_pr;
      end if;
    else
      if k < n then
        -- العائد يتوزع حسب عدد الأشهر التي يغطيها كل قسط
        months_k := greatest(((extract(year from dates[k]) * 12 + extract(month from dates[k]))
                              - (extract(year from prev) * 12 + extract(month from prev)))::integer, 1);
        ret := round(c.return_amount * months_k / c.duration_months, 2);
        amt := ret;
        pr := 0;
      else
        ret := c.return_amount - acc_ret;
        amt := ret + c.amount;
        pr := c.amount;
      end if;
      acc_ret := acc_ret + ret;
    end if;
    acc_amt := acc_amt + amt;
    acc_pr := acc_pr + pr;
    if amt > 0 then
      insert into public.payment_schedule (contribution_id, seq, due_date, amount, principal_part, return_part)
      values (p_id, k, dates[k], amt, pr, amt - pr);
    end if;
    prev := dates[k];
  end loop;
end;
$$;

create or replace function private.on_contribution_schedule() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'UPDATE' and exists (select 1 from public.payments p where p.contribution_id = new.id) then
    return new; -- بعد تسجيل دفعات يُعدَّل الجدول يدوياً فقط
  end if;
  perform private.build_schedule(new.id);
  return new;
end;
$$;
create trigger contributions_schedule_ins after insert on public.contributions
  for each row execute function private.on_contribution_schedule();
create trigger contributions_schedule_upd after update of amount, start_date, return_rate, duration_months,
  payment_frequency, payout_method, first_due_date on public.contributions
  for each row execute function private.on_contribution_schedule();

-- إعادة توليد يدوية من التطبيق (قبل تسجيل أي دفعة)
create or replace function public.regenerate_schedule(p_contribution uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not (private.has_perm('contributions.add') or private.has_perm('contributions.edit')) then
    raise exception 'forbidden';
  end if;
  if exists (select 1 from public.payments p where p.contribution_id = p_contribution) then
    raise exception 'has_payments';
  end if;
  perform private.build_schedule(p_contribution);
end;
$$;
revoke all on function public.regenerate_schedule(uuid) from public, anon;
grant execute on function public.regenerate_schedule(uuid) to authenticated;
revoke all on function private.build_schedule(uuid) from public, anon, authenticated;
revoke all on function private.on_contribution_schedule() from public, anon, authenticated;

-- حالة كل قسط بعد توزيع المدفوع عليه من الأقدم
create view public.schedule_status with (security_invoker = true) as
with x as (
  select s.*,
         coalesce(b.paid, 0) as total_paid,
         sum(s.amount) over (partition by s.contribution_id order by s.seq) as cum
    from public.payment_schedule s
    left join public.contribution_balances b on b.contribution_id = s.contribution_id
)
select x.id, x.contribution_id, x.seq, x.due_date, x.amount, x.principal_part, x.return_part,
       least(x.amount, greatest(0, x.total_paid - (x.cum - x.amount)))::numeric(14, 2) as paid_amount,
       (x.amount - least(x.amount, greatest(0, x.total_paid - (x.cum - x.amount))))::numeric(14, 2) as remaining,
       case
         when x.total_paid >= x.cum then 'paid'
         when x.due_date < (now() at time zone 'Asia/Riyadh')::date then 'overdue'
         when x.total_paid > x.cum - x.amount then 'partial'
         when x.due_date = (now() at time zone 'Asia/Riyadh')::date then 'due'
         else 'upcoming'
       end as status
  from x;

-- القسط القادم وعدد المتأخر لكل مساهمة
create view public.contribution_next_due with (security_invoker = true) as
select s.contribution_id,
       count(*) filter (where s.status = 'overdue') as overdue_count,
       count(*) as installments,
       (array_agg(s.due_date order by s.seq) filter (where s.status <> 'paid'))[1] as next_due_date,
       (array_agg(s.remaining order by s.seq) filter (where s.status <> 'paid'))[1] as next_due_amount
  from public.schedule_status s
 group by s.contribution_id;

revoke all on public.payment_schedule, public.schedule_status, public.contribution_next_due from anon;
grant select on public.schedule_status, public.contribution_next_due to authenticated;

-- ---------- التنبيه قبل كل قسط ----------
alter table public.notification_settings
  add column installment_remind_days integer[] not null default '{3}';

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

  -- ١) الاستحقاق النهائي لكل مساهمة
  for r in
    select c.id, c.maturity_date, i.full_name, i.user_id as investor_user, b.remaining,
           coalesce(nd.installments, 1) as installments
      from public.contributions c
      join public.investors i on i.id = c.investor_id
      join public.contribution_balances b on b.contribution_id = c.id
      left join public.contribution_next_due nd on nd.contribution_id = c.id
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
    elsif d < 0 and r.installments <= 1 and s.overdue_reminders and s.notify_owner and ((-d) = 1 or (-d) % 7 = 0) then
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

  -- ٢) الأقساط الدورية (للمساهمات التي لها أكثر من قسط)، عدا القسط الأخير (يغطيه الاستحقاق)
  for r in
    select ss.id as sid, ss.contribution_id, ss.seq, ss.due_date, ss.remaining, i.full_name,
           i.user_id as investor_user, nd.installments
      from public.schedule_status ss
      join public.contribution_next_due nd on nd.contribution_id = ss.contribution_id
      join public.contributions c on c.id = ss.contribution_id
      join public.investors i on i.id = c.investor_id
     where c.status = 'active' and ss.status <> 'paid' and nd.installments > 1 and ss.seq < nd.installments
  loop
    d := r.due_date - today;
    amount_txt := to_char(r.remaining, 'FM999,999,999,990') || ' ر.س';
    if d = any (s.installment_remind_days) or d = 0 then
      if s.notify_owner then
        for staff_id in select p.id from public.profiles p
                         where p.role <> 'investor' and private.perm_of(p.id, 'contributions.view') loop
          perform private.notify(staff_id, 'installment',
            case when d = 0 then 'دفعة مستحقة اليوم: ' || r.full_name else 'دفعة بعد ' || d || ' يوماً: ' || r.full_name end,
            'القسط ' || r.seq || ' من ' || r.installments || ' · ' || amount_txt || ' · ' || to_char(r.due_date, 'DD/MM/YYYY'),
            '/contributions/' || r.contribution_id, r.contribution_id, 'inst:' || r.sid || ':' || d || ':' || staff_id);
          n := n + 1;
        end loop;
      end if;
      if s.notify_investor and r.investor_user is not null then
        perform private.notify(r.investor_user, 'installment',
          case when d = 0 then 'دفعتك مستحقة اليوم' else 'دفعتك القادمة بعد ' || d || ' يوماً' end,
          'القسط ' || r.seq || ' من ' || r.installments || ' · ' || amount_txt || ' · ' || to_char(r.due_date, 'DD/MM/YYYY'),
          '/contributions/' || r.contribution_id, r.contribution_id, 'inst:' || r.sid || ':' || d || ':' || r.investor_user);
        n := n + 1;
      end if;
    elsif d < 0 and s.overdue_reminders and s.notify_owner and ((-d) = 1 or (-d) % 7 = 0) then
      for staff_id in select p.id from public.profiles p
                       where p.role <> 'investor' and private.perm_of(p.id, 'contributions.view') loop
        perform private.notify(staff_id, 'overdue',
          'قسط متأخر ' || (-d) || ' يوماً: ' || r.full_name,
          'القسط ' || r.seq || ' من ' || r.installments || ' · المتبقي ' || amount_txt,
          '/contributions/' || r.contribution_id, r.contribution_id, 'inst-overdue:' || r.sid || ':' || (-d) || ':' || staff_id);
        n := n + 1;
      end loop;
    end if;
  end loop;
  return n;
end;
$$;
revoke all on function private.generate_due_notifications() from public, anon, authenticated;

-- المساهمات الحالية: دفعة واحدة عند الاستحقاق
do $$
declare r record;
begin
  for r in select id from public.contributions loop
    perform private.build_schedule(r.id);
  end loop;
end $$;
