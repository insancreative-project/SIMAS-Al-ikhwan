-- SIMAS: kolom logo masjid yang bisa diganti dari menu Pengaturan. Aman dijalankan berulang.
-- Jalankan setelah 004.
alter table mosque_settings add column if not exists logo_image text;
drop function if exists public_settings();
create function public_settings()
returns table (name text, tagline text, login_image text, banner_image text, logo_image text)
language sql stable security definer set search_path = public as
$$ select name, tagline, login_image, banner_image, logo_image from mosque_settings where id = 1 $$;
grant execute on function public_settings() to anon, authenticated;
