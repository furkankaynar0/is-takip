-- DMK Takip: Supabase kurulumu
-- Bu kodun tamamını Supabase > SQL Editor'e yapıştırıp "Run" ile çalıştır.
-- Birden fazla kez çalıştırmak zararsızdır (eski sürümün kodunu
-- çalıştırdıysan bunu da çalıştırman yeterli).

-- 1) Tüm kayıtlar (işler, cariler, revizyonlar, malzemeler, stok hareketleri)
create table if not exists public.records (
  id uuid primary key,
  tbl text not null,
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null,
  deleted boolean not null default false,
  server_updated_at timestamptz not null default now()
);

create index if not exists records_server_updated_at_idx
  on public.records (server_updated_at);
create index if not exists records_tbl_idx on public.records (tbl);

-- 2) Son değiştiren kazanır: daha eski bir değişiklik yenisinin üstüne yazamaz.
--    server_updated_at, uygulamaların "yeni ne var" diye sorduğu zaman damgasıdır.
create or replace function public.records_before_write()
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

drop trigger if exists records_before_write on public.records;
create trigger records_before_write
  before insert or update on public.records
  for each row execute function public.records_before_write();

-- 3) Yalnız giriş yapmış kullanıcılar (senin eklediğin hesaplar) erişebilir.
alter table public.records enable row level security;

-- Yeni projelerde tablolara API erişimi otomatik verilmeyebilir; giriş yapan
-- kullanıcılara açıkça ver (satır güvenliği yine de geçerlidir).
grant usage on schema public to anon, authenticated;
-- anon yalnızca bağlantı denemesi için; satır güvenliği yüzünden hiçbir satır görmez.
grant select on public.records to anon;
grant select, insert, update, delete on public.records to authenticated;

drop policy if exists "Girisli kullanicilar kayitlari gorur" on public.records;
create policy "Girisli kullanicilar kayitlari gorur"
  on public.records for all
  to authenticated
  using (true)
  with check (true);

-- 4) Dosya yedekleri için özel (herkese kapalı) depolama alanı
insert into storage.buckets (id, name, public, file_size_limit)
values ('files', 'files', false, 52428800)
on conflict (id) do nothing;

drop policy if exists "Girisli kullanicilar dosya okur" on storage.objects;
create policy "Girisli kullanicilar dosya okur"
  on storage.objects for select
  to authenticated
  using (bucket_id = 'files');

drop policy if exists "Girisli kullanicilar dosya yukler" on storage.objects;
create policy "Girisli kullanicilar dosya yukler"
  on storage.objects for insert
  to authenticated
  with check (bucket_id = 'files');

drop policy if exists "Girisli kullanicilar dosya gunceller" on storage.objects;
create policy "Girisli kullanicilar dosya gunceller"
  on storage.objects for update
  to authenticated
  using (bucket_id = 'files');

drop policy if exists "Girisli kullanicilar dosya siler" on storage.objects;
create policy "Girisli kullanicilar dosya siler"
  on storage.objects for delete
  to authenticated
  using (bucket_id = 'files');
