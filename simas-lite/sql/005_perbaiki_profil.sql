-- SIMAS: perbaiki "Profil tidak ditemukan". Aman dijalankan berulang kali.
-- Prasyarat: tabel profiles sudah ada (SQL 001 berhasil). Jika muncul error 'relation "profiles" does not exist',
-- jalankan dulu 001 s.d. 004 secara berurutan.

-- 1) Pasang ulang pemicu pembuat profil otomatis untuk akun baru
create or replace function handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into profiles (id, full_name)
  values (new.id, coalesce(nullif(left(new.raw_user_meta_data->>'full_name', 120), ''), new.email))
  on conflict (id) do nothing;
  return new;
end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users for each row execute function handle_new_user();

-- 2) Buatkan profil untuk semua akun yang sudah terdaftar tetapi belum punya profil
insert into profiles (id, full_name)
  select id, coalesce(nullif(left(raw_user_meta_data->>'full_name', 120), ''), email) from auth.users
  on conflict (id) do nothing;

-- 3) Beri menu bawaan peran ke akun yang belum punya akses sama sekali (hanya jika SQL 002 sudah dijalankan)
do $$ begin
  if to_regproc('_apply_template(uuid)') is not null then
    perform _apply_template(p.id) from profiles p where not exists (select 1 from menu_access m where m.user_id = p.id) and p.role <> 'admin';
  end if;
end $$;

-- 4) Jadikan akun Anda admin: GANTI email di bawah, lalu jalankan baris ini
-- update profiles set role = 'admin' where id = (select id from auth.users where email = 'email-anda@contoh.com');

-- Pemeriksaan: jumlah akun harus sama dengan jumlah profil
select (select count(*) from auth.users) as akun, (select count(*) from profiles) as profil;
