-- SIMAS Tahap 1: fondasi (auth, role, permission, RLS, audit, info publik)
-- Jalankan di Supabase Dashboard > SQL Editor.

create type app_role as enum ('admin', 'pengurus', 'jamaah');

-- Jabatan / bidang kepengurusan
create table roles (
  id serial primary key,
  name text not null unique,
  base_role app_role not null default 'pengurus',
  created_at timestamptz not null default now()
);

create table role_permissions (
  id serial primary key,
  role_id int not null references roles(id) on delete cascade,
  module text not null,
  can_view boolean not null default false,
  can_create boolean not null default false,
  can_edit boolean not null default false,
  can_delete boolean not null default false,
  unique (role_id, module)
);

create table profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text check (char_length(full_name) <= 120),
  phone text check (phone is null or phone ~ '^[0-9+ -]{6,20}$'),
  role app_role not null default 'jamaah',
  jabatan_id int references roles(id) on delete set null,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index on profiles (role);

create table mosque_settings (
  id int primary key default 1 check (id = 1),
  name text not null default 'Masjid',
  address text,
  opening_balance numeric(15,2) not null default 0,
  updated_at timestamptz not null default now()
);
insert into mosque_settings (id) values (1);

create table announcements (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(title) between 3 and 200),
  body text not null,
  audience text not null default 'public' check (audience in ('public', 'internal')),
  published_at timestamptz not null default now(),
  created_by uuid references profiles(id) on delete set null
);
create index on announcements (published_at desc);

create table kajian_schedules (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  speaker text,
  day_of_week smallint not null check (day_of_week between 0 and 6),
  start_time time not null,
  location text,
  is_active boolean not null default true
);

create table audit_logs (
  id bigserial primary key,
  table_name text not null,
  record_id text,
  action text not null,
  old_data jsonb,
  new_data jsonb,
  actor uuid,
  created_at timestamptz not null default now()
);

-- Helper (security definer agar tidak rekursif terhadap RLS)
create function current_app_role() returns app_role
language sql stable security definer set search_path = public as
$$ select role from profiles where id = auth.uid() and is_active $$;

create function is_admin() returns boolean
language sql stable security definer set search_path = public as
$$ select coalesce(current_app_role() = 'admin', false) $$;

create function is_staff() returns boolean
language sql stable security definer set search_path = public as
$$ select coalesce(current_app_role() in ('admin', 'pengurus'), false) $$;

-- Pengguna baru otomatis menjadi jamaah
create function handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into profiles (id, full_name)
  values (new.id, nullif(left(new.raw_user_meta_data->>'full_name', 120), ''));
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function handle_new_user();

-- Non-admin tidak boleh mengubah role/jabatan/status sendiri
create function guard_profile_update() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if not is_admin() then
    new.role := old.role; new.jabatan_id := old.jabatan_id; new.is_active := old.is_active;
  end if;
  new.updated_at := now();
  return new;
end $$;
create trigger guard_profile before update on profiles
  for each row execute function guard_profile_update();

-- Audit log generik
create function write_audit() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into audit_logs (table_name, record_id, action, old_data, new_data, actor)
  values (tg_table_name, coalesce((to_jsonb(new)->>'id'), (to_jsonb(old)->>'id')), tg_op,
          case when tg_op <> 'INSERT' then to_jsonb(old) end,
          case when tg_op <> 'DELETE' then to_jsonb(new) end, auth.uid());
  return coalesce(new, old);
end $$;
create trigger audit_profiles after insert or update or delete on profiles for each row execute function write_audit();
create trigger audit_announcements after insert or update or delete on announcements for each row execute function write_audit();
create trigger audit_role_permissions after insert or update or delete on role_permissions for each row execute function write_audit();

-- RLS
alter table roles enable row level security;
alter table role_permissions enable row level security;
alter table profiles enable row level security;
alter table mosque_settings enable row level security;
alter table announcements enable row level security;
alter table kajian_schedules enable row level security;
alter table audit_logs enable row level security;

create policy roles_read on roles for select to authenticated using (true);
create policy roles_admin on roles for all to authenticated using (is_admin()) with check (is_admin());

create policy perms_read on role_permissions for select to authenticated
  using (is_admin() or role_id = (select jabatan_id from profiles where id = auth.uid()));
create policy perms_admin on role_permissions for all to authenticated using (is_admin()) with check (is_admin());

create policy profiles_self_read on profiles for select to authenticated using (id = auth.uid() or is_staff());
create policy profiles_self_update on profiles for update to authenticated using (id = auth.uid() or is_admin()) with check (id = auth.uid() or is_admin());
create policy profiles_admin_delete on profiles for delete to authenticated using (is_admin());

create policy settings_read on mosque_settings for select to authenticated using (true);
create policy settings_admin on mosque_settings for update to authenticated using (is_admin()) with check (is_admin());

create policy ann_read on announcements for select to authenticated using (audience = 'public' or is_staff());
create policy ann_write on announcements for all to authenticated using (is_staff()) with check (is_staff());

create policy kajian_read on kajian_schedules for select to authenticated using (true);
create policy kajian_write on kajian_schedules for all to authenticated using (is_staff()) with check (is_staff());

create policy audit_admin on audit_logs for select to authenticated using (is_admin());

-- Seed: jabatan + izin modul + contoh informasi
insert into roles (name) values ('Ketua DKM'), ('Sekretaris'), ('Bendahara'), ('Bidang Pendidikan'),
  ('Bidang Sarana dan Prasarana'), ('Bidang Dakwah'), ('Bidang Sosial');
insert into role_permissions (role_id, module, can_view, can_create, can_edit)
  select id, m, true, name in ('Ketua DKM','Sekretaris'), name in ('Ketua DKM')
  from roles, unnest(array['kegiatan','informasi']) m;
insert into role_permissions (role_id, module, can_view, can_create, can_edit)
  select id, 'keuangan', true, true, true from roles where name in ('Ketua DKM','Bendahara');
insert into kajian_schedules (title, speaker, day_of_week, start_time, location) values
  ('Kajian Subuh', 'Ustadz Ahmad', 0, '05:15', 'Ruang utama'),
  ('Kajian Tafsir', 'Ustadz Fauzi', 3, '19:30', 'Ruang utama'),
  ('Kajian Ba''da Jumat', 'Ustadz Hasan', 5, '13:00', 'Ruang utama');
insert into announcements (title, body) values
  ('Selamat datang di SIMAS', 'Sistem informasi masjid kini dapat diakses jamaah dan pengurus secara digital.');

-- Menjadikan akun admin pertama (ganti email, jalankan setelah akun terdaftar):
-- update profiles set role = 'admin' where id = (select id from auth.users where email = 'admin@contoh.com');
