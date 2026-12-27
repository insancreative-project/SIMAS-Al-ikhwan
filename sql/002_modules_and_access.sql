-- SIMAS Tahap 2+: akses menu per pengguna (diatur admin), seluruh modul, evaluasi kegiatan.
-- Jalankan SETELAH 001_foundation.sql.

drop table if exists role_permissions cascade;
drop policy if exists ann_read on announcements;
drop policy if exists ann_write on announcements;
drop policy if exists kajian_read on kajian_schedules;
drop policy if exists kajian_write on kajian_schedules;

-- ========== AKSES MENU ==========
create table menus (key text primary key, label text not null, grp text not null);
insert into menus (key, label, grp) values
 ('pemasukan','Pemasukan','Keuangan'),('pengeluaran','Pengeluaran','Keuangan'),('laporan_keuangan','Laporan Keuangan','Keuangan'),('kategori_keuangan','Kategori Keuangan','Keuangan'),
 ('inventaris','Inventaris','Inventaris'),('peralatan','Penggunaan Peralatan','Inventaris'),('perawatan','Perawatan Barang','Inventaris'),
 ('kegiatan','Kegiatan','Kegiatan'),('panitia','Kepanitiaan','Kegiatan'),('rundown','Rundown Acara','Kegiatan'),('kebutuhan','Kebutuhan & Checklist','Kegiatan'),('evaluasi_rekap','Rekap Evaluasi Jamaah','Kegiatan'),
 ('santri','Data Santri','Pendidikan'),('wali_murid','Akun Wali Murid','Pendidikan'),('progres_santri','Progress Pengajian','Pendidikan'),('kehadiran','Kehadiran Santri','Pendidikan'),('anak_saya','Perkembangan Anak Saya','Pendidikan'),
 ('pengumuman','Pengumuman','Informasi'),('kajian','Jadwal Kajian','Informasi'),('artikel','Artikel Dakwah','Informasi'),('donasi','Program Donasi','Informasi'),('petugas_jumat','Petugas Jumat','Informasi'),
 ('evaluasi','Evaluasi & Masukan Kegiatan','Lainnya'),('supplier','Supplier','Lainnya'),('notifikasi','Notifikasi','Lainnya');

create table menu_access (
  user_id uuid not null references profiles(id) on delete cascade,
  menu_key text not null references menus(key) on delete cascade,
  can_view boolean not null default true, can_create boolean not null default false,
  can_edit boolean not null default false, can_delete boolean not null default false,
  primary key (user_id, menu_key));
create table role_menu_defaults (
  role app_role not null, menu_key text not null references menus(key) on delete cascade,
  can_view boolean not null default true, can_create boolean not null default false,
  can_edit boolean not null default false, can_delete boolean not null default false,
  primary key (role, menu_key));

insert into role_menu_defaults (role, menu_key, can_view, can_create) values
 ('pengurus','pengumuman',true,false),('pengurus','kajian',true,false),('pengurus','kegiatan',true,true),('pengurus','panitia',true,false),
 ('pengurus','rundown',true,false),('pengurus','kebutuhan',true,false),('pengurus','artikel',true,false),('pengurus','donasi',true,false),
 ('pengurus','petugas_jumat',true,false),('pengurus','notifikasi',true,false),('pengurus','inventaris',true,false),('pengurus','peralatan',true,true),
 ('pengurus','evaluasi_rekap',true,false),
 ('jamaah','pengumuman',true,false),('jamaah','kajian',true,false),('jamaah','kegiatan',true,false),('jamaah','artikel',true,false),
 ('jamaah','donasi',true,false),('jamaah','petugas_jumat',true,false),('jamaah','notifikasi',true,false),('jamaah','anak_saya',true,false),
 ('jamaah','evaluasi',true,true);

create function has_perm(m text, a text) returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(is_admin(), false) or exists (
    select 1 from menu_access x join profiles p on p.id = x.user_id and p.is_active
    where x.user_id = auth.uid() and x.menu_key = m
      and case a when 'view' then x.can_view when 'create' then x.can_create when 'edit' then x.can_edit else x.can_delete end) $$;
create function has_any(m text[]) returns boolean language sql stable as $$
  select exists (select 1 from unnest(m) k where has_perm(k, 'view')) $$;

create function _apply_template(uid uuid) returns void language plpgsql security definer set search_path = public as $$
begin
  delete from menu_access where user_id = uid;
  insert into menu_access (user_id, menu_key, can_view, can_create, can_edit, can_delete)
    select uid, d.menu_key, d.can_view, d.can_create, d.can_edit, d.can_delete
    from role_menu_defaults d join profiles p on p.id = uid and p.role = d.role;
end $$;
revoke execute on function _apply_template(uuid) from public, anon, authenticated;

create function reset_menu_access(uid uuid) returns void language plpgsql security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'Hanya admin'; end if;
  perform _apply_template(uid);
end $$;

create function apply_role_template() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' or new.role is distinct from old.role then perform _apply_template(new.id); end if;
  return null;
end $$;
create trigger profile_template after insert or update of role on profiles for each row execute function apply_role_template();

alter table menus enable row level security;
alter table menu_access enable row level security;
alter table role_menu_defaults enable row level security;
create policy menus_read on menus for select to authenticated using (true);
create policy access_read on menu_access for select to authenticated using (user_id = auth.uid() or is_admin());
create policy access_admin on menu_access for all to authenticated using (is_admin()) with check (is_admin());
create policy defaults_admin on role_menu_defaults for all to authenticated using (is_admin()) with check (is_admin());

-- ========== TABEL MODUL ==========
create sequence trx_seq; create sequence inv_seq; create sequence snt_seq;

create table transaction_categories (id serial primary key, type text not null check (type in ('income','expense')), name text not null, unique (type, name), created_at timestamptz not null default now());
create table suppliers (id uuid primary key default gen_random_uuid(), name text not null, contact text, phone text, address text, category text, products text, price_note text, active boolean not null default true, created_at timestamptz not null default now());

create table financial_transactions (
  id uuid primary key default gen_random_uuid(),
  trx_no text unique not null default ('TRX-' || to_char(now(),'YYMMDD') || '-' || lpad(nextval('trx_seq')::text, 4, '0')),
  type text not null check (type in ('income','expense')),
  trx_date date not null default current_date,
  category_id int references transaction_categories(id),
  amount numeric(15,2) not null check (amount > 0),
  method text, party text, supplier_id uuid references suppliers(id), description text, attachment text,
  status text not null default 'disahkan' check (status in ('menunggu','disahkan','dibatalkan')),
  cancel_reason text,
  created_by uuid default auth.uid() references profiles(id) on delete set null,
  created_at timestamptz not null default now());
create index on financial_transactions (trx_date); create index on financial_transactions (type, status);

create table inventory_items (
  id uuid primary key default gen_random_uuid(),
  code text unique not null default ('INV-' || lpad(nextval('inv_seq')::text, 4, '0')),
  name text not null, category text, quantity int not null default 1 check (quantity >= 0),
  purchase_date date, price numeric(15,2), location text,
  condition text not null default 'Baik' check (condition in ('Sangat baik','Baik','Perlu perawatan','Rusak ringan','Rusak berat','Tidak dapat digunakan')),
  photo text, pic text, supplier_id uuid references suppliers(id), maintenance_note text, next_maintenance date,
  created_at timestamptz not null default now());
create table inventory_loans (
  id uuid primary key default gen_random_uuid(), item_id uuid not null references inventory_items(id) on delete cascade,
  borrower text not null, use_date date not null default current_date, activity text, qty int not null default 1 check (qty > 0),
  cond_before text, cond_after text, return_date date, damage_note text, pic text, created_at timestamptz not null default now());
create table inventory_maintenance (
  id uuid primary key default gen_random_uuid(), item_id uuid not null references inventory_items(id) on delete cascade,
  service_date date not null default current_date, action text not null, cost numeric(15,2), technician text, created_at timestamptz not null default now());

create table activities (
  id uuid primary key default gen_random_uuid(), name text not null, type text, description text, goal text,
  event_date date not null, start_time time, end_time time, location text, pic text,
  status text not null default 'Rencana' check (status in ('Rencana','Berjalan','Selesai','Dibatalkan')),
  budget numeric(15,2) not null default 0, actual_cost numeric(15,2) not null default 0, target_participants int, documentation text,
  created_by uuid default auth.uid() references profiles(id) on delete set null, created_at timestamptz not null default now());
create index on activities (event_date);
create table activity_committees (id uuid primary key default gen_random_uuid(), activity_id uuid not null references activities(id) on delete cascade, name text not null, position text, phone text, task text,
  status text not null default 'Belum dikerjakan' check (status in ('Belum dikerjakan','Sedang dikerjakan','Selesai')), created_at timestamptz not null default now());
create table activity_rundowns (id uuid primary key default gen_random_uuid(), activity_id uuid not null references activities(id) on delete cascade, start_time time, duration_min int, agenda text not null, pic text, note text, created_at timestamptz not null default now());
create table activity_requirements (id uuid primary key default gen_random_uuid(), activity_id uuid not null references activities(id) on delete cascade, category text, item text not null, qty int, est_cost numeric(15,2), supplier_id uuid references suppliers(id), pic text,
  status text not null default 'Belum dikerjakan' check (status in ('Belum dikerjakan','Sedang dikerjakan','Selesai')), created_at timestamptz not null default now());
create table activity_feedback (
  id uuid primary key default gen_random_uuid(), activity_id uuid not null references activities(id) on delete cascade,
  user_id uuid not null default auth.uid() references profiles(id) on delete cascade,
  rating smallint not null check (rating between 1 and 5), comment text, question text, reply text, created_at timestamptz not null default now());
create index on activity_feedback (activity_id);

create table students (
  id uuid primary key default gen_random_uuid(), student_code text unique not null default ('SNT-' || lpad(nextval('snt_seq')::text, 4, '0')),
  full_name text not null, photo text, birth_place text, birth_date date, gender text check (gender in ('Laki-laki','Perempuan')), address text,
  father_name text, mother_name text, guardian_phone text, join_date date default current_date, teacher_name text, active boolean not null default true, created_at timestamptz not null default now());
create table student_guardians (id uuid primary key default gen_random_uuid(), student_id uuid not null references students(id) on delete cascade, user_id uuid not null references profiles(id) on delete cascade, unique (student_id, user_id), created_at timestamptz not null default now());
create table student_progress (
  id uuid primary key default gen_random_uuid(), student_id uuid not null references students(id) on delete cascade,
  progress_date date not null default current_date, method text, level text, last_page int not null default 0 check (last_page >= 0),
  target_pages int not null default 40 check (target_pages > 0), reading_ability text, teacher_note text, next_target text, status text, created_at timestamptz not null default now());
create index on student_progress (student_id, progress_date);
create table student_attendance (id uuid primary key default gen_random_uuid(), student_id uuid not null references students(id) on delete cascade, att_date date not null default current_date,
  status text not null check (status in ('Hadir','Izin','Sakit','Alpa')), note text, created_at timestamptz not null default now(), unique (student_id, att_date));

create table articles (id uuid primary key default gen_random_uuid(), title text not null, category text, body text not null, cover text, published_at date not null default current_date, created_at timestamptz not null default now());
create table donation_programs (id uuid primary key default gen_random_uuid(), title text not null, description text, target_amount numeric(15,2), collected_amount numeric(15,2) not null default 0, deadline date, bank_info text, is_active boolean not null default true, created_at timestamptz not null default now());
create table jumat_duties (id uuid primary key default gen_random_uuid(), duty_date date not null, khatib text, imam text, muadzin text, theme text, created_at timestamptz not null default now());
create table notifications (id uuid primary key default gen_random_uuid(), user_id uuid references profiles(id) on delete cascade, title text not null, body text, created_at timestamptz not null default now());

-- transaksi keuangan tidak boleh dihapus (koreksi lewat pembatalan + audit)
create function block_delete() returns trigger language plpgsql as $$ begin raise exception 'Transaksi tidak boleh dihapus, gunakan pembatalan.'; end $$;
create trigger no_delete_tx before delete on financial_transactions for each row execute function block_delete();

create trigger audit_tx after insert or update or delete on financial_transactions for each row execute function write_audit();
create trigger audit_items after insert or update or delete on inventory_items for each row execute function write_audit();
create trigger audit_activities after insert or update or delete on activities for each row execute function write_audit();
create trigger audit_students after insert or update or delete on students for each row execute function write_audit();
create trigger audit_progress after insert or update or delete on student_progress for each row execute function write_audit();
create trigger audit_access after insert or update or delete on menu_access for each row execute function write_audit();

-- ========== RLS ==========
create function make_policies(t text, m text, sel boolean default true) returns void language plpgsql as $$
begin
  execute format('alter table %I enable row level security', t);
  if sel then execute format('create policy %I on %I for select to authenticated using (has_perm(%L,%L))', t||'_s', t, m, 'view'); end if;
  execute format('create policy %I on %I for insert to authenticated with check (has_perm(%L,%L))', t||'_i', t, m, 'create');
  execute format('create policy %I on %I for update to authenticated using (has_perm(%L,%L)) with check (has_perm(%L,%L))', t||'_u', t, m, 'edit', m, 'edit');
  execute format('create policy %I on %I for delete to authenticated using (has_perm(%L,%L))', t||'_d', t, m, 'delete');
end $$;

select make_policies('inventory_loans','peralatan'), make_policies('inventory_maintenance','perawatan'),
  make_policies('activity_committees','panitia'), make_policies('activity_rundowns','rundown'), make_policies('activity_requirements','kebutuhan'),
  make_policies('student_guardians','wali_murid'), make_policies('kajian_schedules','kajian'), make_policies('articles','artikel'),
  make_policies('donation_programs','donasi'), make_policies('jumat_duties','petugas_jumat');
-- tabel dengan aturan baca khusus (dipakai sebagai referensi oleh menu lain)
select make_policies('suppliers','supplier',false), make_policies('inventory_items','inventaris',false), make_policies('activities','kegiatan',false),
  make_policies('transaction_categories','kategori_keuangan',false), make_policies('announcements','pengumuman',false),
  make_policies('notifications','notifikasi',false), make_policies('students','santri',false),
  make_policies('student_progress','progres_santri',false), make_policies('student_attendance','kehadiran',false);

create function my_students() returns setof uuid language sql stable security definer set search_path = public as $$
  select student_id from student_guardians where user_id = auth.uid() $$;

create policy suppliers_s on suppliers for select to authenticated using (has_perm('supplier','view') or is_staff());
create policy items_s on inventory_items for select to authenticated using (has_any(array['inventaris','peralatan','perawatan']));
create policy activities_s on activities for select to authenticated using (has_any(array['kegiatan','panitia','rundown','kebutuhan','evaluasi','evaluasi_rekap']));
create policy categories_s on transaction_categories for select to authenticated using (true);
create policy ann_s on announcements for select to authenticated using (has_perm('pengumuman','view') and (audience = 'public' or is_staff()));
create policy notif_s on notifications for select to authenticated using (is_admin() or (has_perm('notifikasi','view') and (user_id is null or user_id = auth.uid())));
create policy students_s on students for select to authenticated using (has_any(array['santri','progres_santri','kehadiran','wali_murid']) or id in (select my_students()));
create policy progress_s on student_progress for select to authenticated using (has_perm('progres_santri','view') or student_id in (select my_students()));
create policy attendance_s on student_attendance for select to authenticated using (has_perm('kehadiran','view') or student_id in (select my_students()));

alter table financial_transactions enable row level security;
create policy tx_s on financial_transactions for select to authenticated using (has_perm(case type when 'income' then 'pemasukan' else 'pengeluaran' end,'view') or has_perm('laporan_keuangan','view') and status = 'disahkan');
create policy tx_i on financial_transactions for insert to authenticated with check (has_perm(case type when 'income' then 'pemasukan' else 'pengeluaran' end,'create'));
create policy tx_u on financial_transactions for update to authenticated using (has_perm(case type when 'income' then 'pemasukan' else 'pengeluaran' end,'edit')) with check (has_perm(case type when 'income' then 'pemasukan' else 'pengeluaran' end,'edit'));

alter table activity_feedback enable row level security;
create policy fb_s on activity_feedback for select to authenticated using (user_id = auth.uid() or has_perm('evaluasi_rekap','view'));
create policy fb_i on activity_feedback for insert to authenticated with check (user_id = auth.uid() and has_perm('evaluasi','create'));
create policy fb_u on activity_feedback for update to authenticated using (has_perm('evaluasi_rekap','edit')) with check (has_perm('evaluasi_rekap','edit'));
create policy fb_d on activity_feedback for delete to authenticated using (has_perm('evaluasi_rekap','delete'));

drop function make_policies(text, text, boolean);

-- Storage (foto, kuitansi, dokumen)
insert into storage.buckets (id, name, public) values ('simas','simas',false) on conflict do nothing;
create policy simas_files on storage.objects for all to authenticated using (bucket_id = 'simas') with check (bucket_id = 'simas');

-- ========== SEED ==========
insert into transaction_categories (type, name) values
 ('income','Infaq Jumat'),('income','Infaq harian'),('income','Infaq kotak amal'),('income','Infaq pembangunan'),('income','Donasi jamaah'),('income','Zakat'),('income','Wakaf'),('income','Sumbangan kegiatan'),('income','Pendapatan lainnya'),
 ('expense','Operasional masjid'),('expense','Listrik dan air'),('expense','Kebersihan'),('expense','Perawatan bangunan'),('expense','Pembelian peralatan'),('expense','Kegiatan kajian'),('expense','Kegiatan sosial'),('expense','Pendidikan'),('expense','Honorarium'),('expense','Pengeluaran lainnya');
insert into suppliers (name, contact, phone, category, products) values
 ('Toko Berkah Elektronik','Pak Rudi','081200000001','Elektronik','Sound system, mikrofon, kabel'),
 ('Katering Barokah','Bu Siti','081200000002','Konsumsi','Nasi box, snack');
insert into inventory_items (name, category, quantity, purchase_date, price, location, condition, pic) values
 ('Mikrofon Wireless','Sound system',2,'2025-03-10',1500000,'Ruang sound','Baik','Pak Andi'),
 ('Karpet Sajadah','Perlengkapan',20,'2024-08-01',250000,'Gudang','Sangat baik','Pak Budi'),
 ('Proyektor','Elektronik',1,'2023-05-12',4500000,'Ruang sekretariat','Perlu perawatan','Sekretaris');
insert into activities (name, type, event_date, start_time, location, pic, budget, target_participants) values
 ('Peringatan Maulid Nabi','Hari besar', current_date + 14, '19:30', 'Ruang utama', 'Ketua DKM', 5000000, 200),
 ('Santunan Anak Yatim','Sosial', current_date + 30, '09:00', 'Aula masjid', 'Bidang Sosial', 3000000, 50);
insert into students (full_name, gender, father_name, mother_name, guardian_phone, teacher_name) values
 ('Ahmad Fauzan','Laki-laki','Bapak Fauzi','Ibu Aisyah','081300000001','Ustadzah Rini'),
 ('Zahra Nabila','Perempuan','Bapak Hasan','Ibu Nurul','081300000002','Ustadzah Rini');
insert into student_progress (student_id, method, level, last_page, target_pages, reading_ability, teacher_note, next_target, status)
 select id, 'Iqra', '3', 15, 40, 'Cukup lancar', 'Sudah cukup lancar membaca huruf bersambung.', 'Selesaikan jilid 3', 'Berjalan' from students where full_name = 'Ahmad Fauzan';
insert into financial_transactions (type, category_id, amount, method, party, description)
 select 'income', id, 2500000, 'Tunai', 'Kotak amal Jumat', 'Infaq Jumat pekan ini' from transaction_categories where type='income' and name='Infaq Jumat';
insert into financial_transactions (type, category_id, amount, method, party, description)
 select 'expense', id, 850000, 'Transfer', 'PLN', 'Tagihan listrik' from transaction_categories where type='expense' and name='Listrik dan air';
insert into jumat_duties (duty_date, khatib, imam, muadzin, theme) values (current_date + (5 - extract(dow from current_date)::int + 7) % 7, 'Ustadz Hasan','Ustadz Ahmad','Pak Andi','Menjaga Silaturahmi');

-- Terapkan template menu ke akun yang sudah ada
select _apply_template(id) from profiles;
