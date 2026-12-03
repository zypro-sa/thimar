-- نسبة العائد سنوية: العائد = المبلغ × النسبة ÷ 100 × (المدة بالأشهر ÷ 12)
drop view if exists public.contribution_balances;

alter table public.contributions drop column total_due;
alter table public.contributions drop column return_amount;

alter table public.contributions
  add column return_amount numeric(14, 2) generated always as
    (round(amount * return_rate / 100 * duration_months / 12, 2)) stored;
alter table public.contributions
  add column total_due numeric(14, 2) generated always as
    (amount + round(amount * return_rate / 100 * duration_months / 12, 2)) stored;

comment on column public.contributions.return_rate is 'نسبة العائد السنوية (%)';

create view public.contribution_balances with (security_invoker = true) as
select c.id as contribution_id, c.investor_id, c.total_due,
  coalesce(sum(p.amount), 0)::numeric(14, 2) as paid,
  (c.total_due - coalesce(sum(p.amount), 0))::numeric(14, 2) as remaining
from public.contributions c left join public.payments p on p.contribution_id = c.id
group by c.id;

revoke all on public.contribution_balances from anon;
grant select on public.contribution_balances to authenticated;
