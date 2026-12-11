-- التوقيع الإلكتروني للعقود (المرحلة الأولى: داخل التطبيق)
-- ١) «إرسال للتوقيع» يجمّد نص العقد المعبأ (snapshot) وبصمته (hash)
-- ٢) يوقّع كل طرف من حسابه بعد إعادة إدخال كلمة المرور (يُتحقق منها في الخادم عبر amr في JWT)،
--    أو يوقّع المساهم حضورياً على جهاز الموظف ويُسجَّل الموظف شاهداً
-- ٣) اكتمال التوقيعين يكفي للاعتماد بدل إرفاق نسخة ممسوحة

alter table public.contributions
  add column if not exists contract_snapshot jsonb,
  add column if not exists contract_hash text,
  add column if not exists sent_for_signing_at timestamptz,
  add column if not exists sent_for_signing_by uuid references auth.users (id);

create table if not exists public.contract_signatures (
  id uuid primary key default gen_random_uuid(),
  contribution_id uuid not null references public.contributions (id) on delete cascade,
  party text not null check (party in ('first', 'second')),
  signer_user uuid references auth.users (id),
  signer_name text not null,
  in_person boolean not null default false,
  witness_user uuid references auth.users (id),
  witness_name text,
  verification text not null,           -- password | in_person
  signature_png text not null,          -- صورة التوقيع base64
  contract_hash text not null,
  ip text,
  user_agent text,
  signed_at timestamptz not null default now(),
  unique (contribution_id, party)
);
alter table public.contract_signatures enable row level security;

create policy "signatures: own or permitted reads" on public.contract_signatures for select to authenticated
  using ((select private.has_perm('contributions.view'))
         or contribution_id in (
           select c.id from public.contributions c join public.investors i on i.id = c.investor_id
            where i.user_id = (select auth.uid())));
-- لا إدخال ولا تعديل ولا حذف مباشر: التوقيع عبر الدالة فقط

-- هل أُدخلت كلمة المرور خلال آخر 15 دقيقة؟
create or replace function private.recently_authenticated() returns boolean
language sql stable set search_path = '' as $$
  select exists (
    select 1 from jsonb_array_elements(coalesce((select auth.jwt()) -> 'amr', '[]'::jsonb)) a
     where a ->> 'method' in ('password', 'otp')
       and (a ->> 'timestamp')::bigint > extract(epoch from now())::bigint - 900);
$$;

-- إرسال العقد للتوقيع
create or replace function public.send_for_signing(p_id uuid, p_snapshot jsonb, p_hash text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  c public.contributions;
  inv_user uuid;
begin
  if not (private.has_perm('contributions.add') or private.has_perm('contributions.edit')) then
    raise exception 'forbidden';
  end if;
  select * into c from public.contributions where id = p_id for update;
  if not found then raise exception 'not_found'; end if;
  if c.status <> 'pending' then raise exception 'not_pending'; end if;
  if exists (select 1 from public.contract_signatures s where s.contribution_id = p_id) then
    raise exception 'already_signed';
  end if;
  if p_snapshot is null or coalesce(p_hash, '') = '' then raise exception 'invalid'; end if;
  perform set_config('thimar.signing', '1', true);
  update public.contributions
     set contract_snapshot = p_snapshot, contract_hash = p_hash,
         sent_for_signing_at = now(), sent_for_signing_by = (select auth.uid())
   where id = p_id;
  perform set_config('thimar.signing', '', true);
  select i.user_id into inv_user from public.investors i where i.id = c.investor_id;
  perform private.notify(inv_user, 'approval', 'عقد بانتظار توقيعك',
    'عقد رقم ' || coalesce(c.contract_no, '') || ' جاهز للمراجعة والتوقيع',
    '/contributions/' || p_id, p_id, 'sign-request:' || p_id || ':' || p_hash);
end;
$$;

-- توقيع العقد
create or replace function public.sign_contract(
  p_id uuid, p_party text, p_signature text, p_hash text,
  p_in_person boolean default false, p_user_agent text default null
) returns void
language plpgsql security definer set search_path = '' as $$
declare
  c public.contributions;
  inv public.investors;
  me uuid := (select auth.uid());
  my_name text;
  v_name text;
  v_signer uuid;
  v_witness uuid;
  v_witness_name text;
  v_verification text;
  v_ip text;
  done int;
  r record;
begin
  if me is null then raise exception 'forbidden'; end if;
  select * into c from public.contributions where id = p_id for update;
  if not found then raise exception 'not_found'; end if;
  if c.status <> 'pending' then raise exception 'not_pending'; end if;
  if c.contract_snapshot is null then raise exception 'not_sent'; end if;
  if p_hash is distinct from c.contract_hash then raise exception 'hash_mismatch'; end if;
  if coalesce(length(p_signature), 0) < 200 or length(p_signature) > 400000 then raise exception 'invalid_signature'; end if;
  if exists (select 1 from public.contract_signatures s where s.contribution_id = p_id and s.party = p_party) then
    raise exception 'already_signed';
  end if;
  select * into inv from public.investors where id = c.investor_id;
  select coalesce(nullif(trim(full_name), ''), email) into my_name from public.profiles where id = me;

  if p_party = 'first' then
    if not private.has_perm('contributions.approve') then raise exception 'forbidden'; end if;
    if not private.recently_authenticated() then raise exception 'reauth_required'; end if;
    v_signer := me; v_name := coalesce(c.contract_snapshot ->> 'signatory', my_name); v_verification := 'password';
  elsif p_party = 'second' then
    if coalesce(p_in_person, false) then
      if not (private.has_perm('contributions.add') or private.has_perm('contributions.edit')) then
        raise exception 'forbidden';
      end if;
      if not private.recently_authenticated() then raise exception 'reauth_required'; end if;
      v_signer := inv.user_id; v_name := inv.full_name; v_verification := 'in_person';
      v_witness := me; v_witness_name := my_name;
    else
      if inv.user_id is distinct from me then raise exception 'forbidden'; end if;
      if not private.recently_authenticated() then raise exception 'reauth_required'; end if;
      v_signer := me; v_name := inv.full_name; v_verification := 'password';
    end if;
  else
    raise exception 'invalid_party';
  end if;

  begin
    v_ip := split_part(coalesce(current_setting('request.headers', true)::json ->> 'x-forwarded-for', ''), ',', 1);
  exception when others then v_ip := null;
  end;

  insert into public.contract_signatures
    (contribution_id, party, signer_user, signer_name, in_person, witness_user, witness_name,
     verification, signature_png, contract_hash, ip, user_agent)
  values
    (p_id, p_party, v_signer, v_name, coalesce(p_in_person, false), v_witness, v_witness_name,
     v_verification, p_signature, p_hash, nullif(trim(v_ip), ''), left(p_user_agent, 300));

  select count(*) into done from public.contract_signatures where contribution_id = p_id;
  if done = 2 then
    -- اكتمل التوقيع: إشعار أصحاب صلاحية الاعتماد
    for r in select p.id from public.profiles p where p.is_active and private.perm_of(p.id, 'contributions.approve') loop
      perform private.notify(r.id, 'approval', 'عقد مكتمل التوقيع بانتظار اعتمادك: ' || coalesce(inv.full_name, ''),
        'عقد رقم ' || coalesce(c.contract_no, ''), '/contributions/' || p_id, p_id, 'signed:' || p_id || ':' || r.id);
    end loop;
  elsif p_party = 'first' then
    perform private.notify(inv.user_id, 'approval', 'وقّعت المؤسسة العقد، بانتظار توقيعك',
      'عقد رقم ' || coalesce(c.contract_no, ''), '/contributions/' || p_id, p_id, 'sign-first:' || p_id);
  end if;
end;
$$;

-- تعديل بيانات المساهمة بعد الإرسال للتوقيع: يُلغى الإرسال إن لم يوقّع أحد، ويُمنع إن وُقّع
create or replace function private.guard_signed_contract() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if coalesce(current_setting('thimar.signing', true), '') = '1' then return new; end if;
  if old.contract_snapshot is null then return new; end if;
  if (new.investor_id, new.amount, new.start_date, new.return_rate, new.duration_months,
      new.payment_frequency, new.payout_method, new.first_due_date)
     is distinct from
     (old.investor_id, old.amount, old.start_date, old.return_rate, old.duration_months,
      old.payment_frequency, old.payout_method, old.first_due_date) then
    if exists (select 1 from public.contract_signatures s where s.contribution_id = old.id) then
      raise exception 'لا يمكن تعديل بيانات مساهمة بعد توقيع عقدها';
    end if;
    new.contract_snapshot := null; new.contract_hash := null;
    new.sent_for_signing_at := null; new.sent_for_signing_by := null;
  end if;
  if (new.contract_snapshot is distinct from old.contract_snapshot or new.contract_hash is distinct from old.contract_hash)
     and new.contract_snapshot is not null then
    raise exception 'الإرسال للتوقيع يتم من التطبيق';
  end if;
  return new;
end;
$$;
create trigger contributions_guard_signed before update on public.contributions
  for each row execute function private.guard_signed_contract();


-- تعديل جدول الدفعات بعد الإرسال للتوقيع: نفس القاعدة
create or replace function private.guard_signed_schedule() returns trigger
language plpgsql security definer set search_path = '' as $$
declare cid uuid := coalesce(new.contribution_id, old.contribution_id);
begin
  if exists (select 1 from public.contributions c where c.id = cid and c.contract_snapshot is not null) then
    if exists (select 1 from public.contract_signatures s where s.contribution_id = cid) then
      raise exception 'لا يمكن تعديل جدول دفعات بعد توقيع العقد';
    end if;
    update public.contributions
       set contract_snapshot = null, contract_hash = null, sent_for_signing_at = null, sent_for_signing_by = null
     where id = cid;
  end if;
  return coalesce(new, old);
end;
$$;
create trigger payment_schedule_guard_signed after insert or update or delete on public.payment_schedule
  for each row execute function private.guard_signed_schedule();
revoke all on function private.guard_signed_schedule() from public, anon, authenticated;

-- الاعتماد: يكفي إرفاق نسخة موقّعة أو اكتمال التوقيع الإلكتروني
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
  if c.agreement_path is null
     and (select count(*) from public.contract_signatures s where s.contribution_id = p_id) < 2 then
    raise exception 'no_agreement';
  end if;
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

revoke all on function private.recently_authenticated() from public, anon;
revoke all on function private.guard_signed_contract() from public, anon, authenticated;
revoke all on function public.send_for_signing(uuid, jsonb, text) from public, anon;
revoke all on function public.sign_contract(uuid, text, text, text, boolean, text) from public, anon;
grant execute on function public.send_for_signing(uuid, jsonb, text) to authenticated;
grant execute on function public.sign_contract(uuid, text, text, text, boolean, text) to authenticated;
grant execute on function private.recently_authenticated() to authenticated;
