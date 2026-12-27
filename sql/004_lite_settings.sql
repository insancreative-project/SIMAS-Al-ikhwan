-- SIMAS Lite: pengaturan tampilan (gambar login/banner, tagline, kota jadwal shalat)
-- Jalankan SETELAH 001, 002, 003.
alter table mosque_settings
  add column if not exists tagline text default 'Bersih • Nyaman • Makmur',
  add column if not exists city text default 'Bogor',
  add column if not exists login_image text,
  add column if not exists banner_image text;

-- Bucket publik untuk gambar login/banner (boleh dibaca siapa saja, hanya admin yang boleh mengubah)
insert into storage.buckets (id, name, public) values ('simas-public', 'simas-public', true) on conflict do nothing;
create policy public_assets_admin on storage.objects for all to authenticated
  using (bucket_id = 'simas-public' and is_admin()) with check (bucket_id = 'simas-public' and is_admin());

-- Data minimal untuk halaman login (belum login)
create or replace function public_settings()
returns table (name text, tagline text, login_image text, banner_image text)
language sql stable security definer set search_path = public as
$$ select name, tagline, login_image, banner_image from mosque_settings where id = 1 $$;
grant execute on function public_settings() to anon, authenticated;
