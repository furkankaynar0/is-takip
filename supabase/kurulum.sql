-- İş Takip: Supabase kurulumu
-- Bu kodun tamamını Supabase > SQL Editor'e yapıştırıp "Run" ile çalıştır.
-- Birden fazla kez çalıştırmak zararsızdır.

-- 1) İşler tablosu
create table if not exists public.jobs (
  id uuid primary key,
  customer_name text not null default '',
  phone text not null default '',
  description text not null default '',
  received_at timestamptz not null,
  due_at timestamptz,
  status text not null default 'Bekliyor',
  price numeric,
  assignee text not null default '',
  photos jsonb not null default '[]'::jsonb,
  updated_at timestamptz not null,
  deleted boolean not null default false,
  server_updated_at timestamptz not null default now()
);

create index if not exists jobs_server_updated_at_idx
  on public.jobs (server_updated_at);

-- 2) Son değiştiren kazanır: daha eski bir değişiklik yenisinin üstüne yazamaz.
--    server_updated_at, uygulamaların "yeni ne var" diye sorduğu zaman damgasıdır.
create or replace function public.jobs_before_write()
returns trigger
language plpgsql
as $$
begin
  if tg_op = 'UPDATE' and new.updated_at < old.updated_at then
    return old;
  end if;
  new.server_updated_at := clock_timestamp();
  return new;
end;
$$;

drop trigger if exists jobs_before_write on public.jobs;
create trigger jobs_before_write
  before insert or update on public.jobs
  for each row execute function public.jobs_before_write();

-- 3) Yalnız giriş yapmış kullanıcılar (senin eklediğin hesaplar) erişebilir.
alter table public.jobs enable row level security;

drop policy if exists "Girisli kullanicilar isleri gorur" on public.jobs;
create policy "Girisli kullanicilar isleri gorur"
  on public.jobs for all
  to authenticated
  using (true)
  with check (true);

-- 4) Fotoğraflar için özel (herkese kapalı) depolama alanı
insert into storage.buckets (id, name, public)
values ('photos', 'photos', false)
on conflict (id) do nothing;

drop policy if exists "Girisli kullanicilar fotograf okur" on storage.objects;
create policy "Girisli kullanicilar fotograf okur"
  on storage.objects for select
  to authenticated
  using (bucket_id = 'photos');

drop policy if exists "Girisli kullanicilar fotograf yukler" on storage.objects;
create policy "Girisli kullanicilar fotograf yukler"
  on storage.objects for insert
  to authenticated
  with check (bucket_id = 'photos');

drop policy if exists "Girisli kullanicilar fotograf gunceller" on storage.objects;
create policy "Girisli kullanicilar fotograf gunceller"
  on storage.objects for update
  to authenticated
  using (bucket_id = 'photos');

drop policy if exists "Girisli kullanicilar fotograf siler" on storage.objects;
create policy "Girisli kullanicilar fotograf siler"
  on storage.objects for delete
  to authenticated
  using (bucket_id = 'photos');
