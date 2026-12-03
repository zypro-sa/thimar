-- عند إنشاء حساب لمساهم، يُربط تلقائياً بسجل المساهم الذي يحمل نفس البريد
create or replace function private.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name)
  values (new.id, new.raw_user_meta_data ->> 'full_name');

  update public.investors i
     set user_id = new.id
   where i.user_id is null
     and new.email is not null
     and lower(i.email) = lower(new.email);

  return new;
end;
$$;

-- وعند إضافة مساهم ببريد له حساب موجود، يُربط فوراً
create or replace function private.link_investor_to_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.user_id is null and new.email is not null then
    select u.id into new.user_id
      from auth.users u
     where lower(u.email) = lower(new.email)
       and not exists (select 1 from public.investors x where x.user_id = u.id and x.id <> new.id)
     limit 1;
  end if;
  return new;
end;
$$;

create trigger investors_link_user
  before insert or update of email on public.investors
  for each row execute function private.link_investor_to_user();

revoke all on function private.handle_new_user() from public, anon, authenticated;
revoke all on function private.link_investor_to_user() from public, anon, authenticated;
