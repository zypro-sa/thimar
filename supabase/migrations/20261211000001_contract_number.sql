-- رقم عقد تسلسلي لكل مساهمة بصيغة سنة-تسلسل: 2026-0001 (يبدأ التسلسل من 1 كل سنة)
create table if not exists private.contract_counters (
  year int primary key,
  last int not null default 0
);

alter table public.contributions add column if not exists contract_no text;

create or replace function private.assign_contract_no() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  y int := extract(year from (now() at time zone 'Asia/Riyadh'))::int;
  n int;
begin
  if new.contract_no is null then
    insert into private.contract_counters (year, last) values (y, 1)
      on conflict (year) do update set last = private.contract_counters.last + 1
      returning last into n;
    new.contract_no := y::text || '-' || lpad(n::text, 4, '0');
  end if;
  return new;
end;
$$;

create trigger contributions_contract_no before insert on public.contributions
  for each row execute function private.assign_contract_no();

-- ترقيم المساهمات الحالية حسب تاريخ إنشائها
do $$
declare r record; y int; n int;
begin
  for r in select id, created_at from public.contributions where contract_no is null order by created_at loop
    y := extract(year from (r.created_at at time zone 'Asia/Riyadh'))::int;
    insert into private.contract_counters (year, last) values (y, 1)
      on conflict (year) do update set last = private.contract_counters.last + 1
      returning last into n;
    update public.contributions set contract_no = y::text || '-' || lpad(n::text, 4, '0') where id = r.id;
  end loop;
end $$;

create unique index if not exists contributions_contract_no_key on public.contributions (contract_no);

-- لا يُعدَّل رقم العقد بعد إنشائه
create or replace function private.keep_contract_no() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  new.contract_no := old.contract_no;
  return new;
end;
$$;
create trigger contributions_keep_contract_no before update of contract_no on public.contributions
  for each row execute function private.keep_contract_no();

