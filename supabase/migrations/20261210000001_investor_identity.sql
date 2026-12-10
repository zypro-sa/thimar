-- بيانات هوية المساهم لتعبئة العقد: الجنسية، مكان الإقامة، رقم الهوية
alter table public.investors
  add column if not exists nationality text,
  add column if not exists residence text,
  add column if not exists national_id text;

alter table public.investors
  add constraint investors_national_id_format
  check (national_id is null or national_id ~ '^[0-9]{10}$');
