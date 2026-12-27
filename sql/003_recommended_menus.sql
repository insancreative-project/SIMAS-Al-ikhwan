-- SIMAS: menu rekomendasi (zakat, qurban, galeri, absensi & piket pengurus, kalender, laporan realisasi, pengingat WhatsApp)
-- Jalankan SETELAH 002_modules_and_access.sql.

insert into menus (key, label, grp) values
 ('zakat','Zakat Fitrah','Keuangan'),('qurban','Qurban','Keuangan'),
 ('galeri','Galeri Kegiatan','Kegiatan'),('kalender','Kalender Kegiatan','Kegiatan'),('laporan_kegiatan','Laporan Realisasi Kegiatan','Kegiatan'),
 ('absensi_pengurus','Absensi Pengurus','Lainnya'),('jadwal_piket','Jadwal Piket','Lainnya'),('pengingat_wa','Pengingat WhatsApp','Lainnya');

insert into role_menu_defaults (role, menu_key, can_view) values
 ('pengurus','kalender',true),('pengurus','galeri',true),('pengurus','jadwal_piket',true),
 ('jamaah','kalender',true),('jamaah','galeri',true);
-- beri akses baru ke akun yang sudah ada tanpa menimpa pengaturan admin
insert into menu_access (user_id, menu_key, can_view)
  select p.id, d.menu_key, true from profiles p join role_menu_defaults d on d.role = p.role
  where d.menu_key in ('kalender','galeri','jadwal_piket') on conflict do nothing;

create table zakat_payments (
  id uuid primary key default gen_random_uuid(), payer text not null, pay_date date not null default current_date,
  kind text not null check (kind in ('Beras','Uang')), family_members int not null default 1 check (family_members > 0),
  rice_kg numeric(8,2) check (rice_kg >= 0), amount numeric(15,2) check (amount >= 0), receiver text, note text, created_at timestamptz not null default now());
create table qurban_participants (
  id uuid primary key default gen_random_uuid(), name text not null, year int not null default extract(year from current_date)::int,
  animal text not null check (animal in ('Sapi','Kambing','Domba')), share numeric(4,2) not null default 1 check (share > 0),
  amount numeric(15,2) check (amount >= 0), paid boolean not null default false, distribution_note text, created_at timestamptz not null default now());
create table gallery_items (
  id uuid primary key default gen_random_uuid(), title text not null, activity_id uuid references activities(id) on delete set null,
  photo text not null, taken_at date default current_date, caption text, created_at timestamptz not null default now());
create table staff_attendance (
  id uuid primary key default gen_random_uuid(), user_id uuid not null references profiles(id) on delete cascade, att_date date not null default current_date,
  status text not null check (status in ('Hadir','Izin','Sakit','Alpa')), note text, created_at timestamptz not null default now(), unique (user_id, att_date));
create table piket_schedule (
  id uuid primary key default gen_random_uuid(), day_of_week smallint not null check (day_of_week between 0 and 6),
  user_id uuid not null references profiles(id) on delete cascade, task text, created_at timestamptz not null default now());

create trigger audit_zakat after insert or update or delete on zakat_payments for each row execute function write_audit();
create trigger audit_qurban after insert or update or delete on qurban_participants for each row execute function write_audit();

create function make_policies(t text, m text) returns void language plpgsql as $$
begin
  execute format('alter table %I enable row level security', t);
  execute format('create policy %I on %I for select to authenticated using (has_perm(%L,%L))', t||'_s', t, m, 'view');
  execute format('create policy %I on %I for insert to authenticated with check (has_perm(%L,%L))', t||'_i', t, m, 'create');
  execute format('create policy %I on %I for update to authenticated using (has_perm(%L,%L)) with check (has_perm(%L,%L))', t||'_u', t, m, 'edit', m, 'edit');
  execute format('create policy %I on %I for delete to authenticated using (has_perm(%L,%L))', t||'_d', t, m, 'delete');
end $$;
select make_policies('zakat_payments','zakat'), make_policies('qurban_participants','qurban'), make_policies('gallery_items','galeri'),
  make_policies('staff_attendance','absensi_pengurus'), make_policies('piket_schedule','jadwal_piket');
drop function make_policies(text, text);

-- perluas aturan baca tabel referensi untuk halaman baru
drop policy activities_s on activities;
create policy activities_s on activities for select to authenticated using (has_any(array['kegiatan','panitia','rundown','kebutuhan','evaluasi','evaluasi_rekap','kalender','galeri','laporan_kegiatan']));
drop policy students_s on students;
create policy students_s on students for select to authenticated using (has_any(array['santri','progres_santri','kehadiran','wali_murid','pengingat_wa']) or id in (select my_students()));
drop policy progress_s on student_progress;
create policy progress_s on student_progress for select to authenticated using (has_any(array['progres_santri','pengingat_wa']) or student_id in (select my_students()));

insert into zakat_payments (payer, kind, family_members, rice_kg, receiver) values ('Keluarga Bapak Hasan','Beras',4,10,'Panitia zakat');
insert into qurban_participants (name, animal, share, amount, paid) values ('Bapak Fauzi','Sapi',1,2800000,true);
