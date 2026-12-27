# SIMAS Lite – Sistem Informasi Manajemen Masjid

Satu file `index.html` (tanpa build, tanpa npm). Backend tetap Supabase. Semua menu dan pengaturan hak akses sama seperti v3.1.

## Isi folder
- `index.html` – seluruh aplikasi (CSS + JavaScript)
- `config.js` – alamat dan kunci Supabase (satu-satunya file yang wajib diisi)
- `assets/login.jpg` – gambar bawaan halaman login dan banner
- `assets/logo.png` – logo bawaan (Al-Ikhwan) di sidebar dan login; `icon-192/512.png` untuk ikon aplikasi
- `sql/` – 001 s.d. 004 dan 006, jalankan berurutan (005 hanya bila perlu) di Supabase SQL Editor
- `manifest.webmanifest`, `icon.svg` – agar bisa dipasang di layar utama HP

## Langkah
1. **Supabase**: buat proyek, lalu jalankan `sql/001`, `002`, `003`, `004` berurutan (005 hanya jika muncul 'Profil tidak ditemukan') di SQL Editor.
   Jika sebelumnya sudah menjalankan 001–003 (versi v3.1), cukup jalankan **004**. Data lama tetap dipakai.
2. **Config**: isi `config.js` dengan Project URL dan kunci anon/publishable (Project Settings → API). Jangan pakai service_role.
3. **Auth**: untuk uji coba matikan *Confirm email* (Authentication → Providers → Email).
4. **Jalankan di komputer**: buka terminal di folder ini, lalu `python3 -m http.server 8080` dan buka `http://localhost:8080`.
5. **Admin pertama**: daftar lewat halaman login, lalu di SQL Editor:
   `update profiles set role='admin' where id=(select id from auth.users where email='email-anda');`
   Keluar dan masuk lagi.
6. **Online**: unggah seluruh folder ke hosting statis apa pun (Netlify Drop, GitHub Pages, Cloudflare Pages, hosting sekolah). Tidak perlu pengaturan rute. Setelah itu isi Site URL di Supabase (Authentication → URL Configuration).

## Mengganti logo
Masuk sebagai admin → **Pengaturan Masjid** → bagian Gambar → *Logo masjid* → pilih berkas (disarankan persegi) → *Unggah & pakai*. Logo langsung berganti di sidebar dan halaman login. Mengganti logo bawaan secara permanen: timpa `assets/logo.png` (dan `icon-192.png`, `icon-512.png`). Pengaturan logo memerlukan `sql/006_logo.sql`.

## Mengganti gambar login
Masuk sebagai admin → **Pengaturan Masjid** → bagian Gambar → pilih berkas → *Unggah & pakai*. Tombol *Kembalikan bawaan* memulihkan `assets/login.jpg`. Banner Beranda diatur di tempat yang sama.

## Merawat / menambah menu
Semua menu didefinisikan sebagai data di bagian `const MODULES` pada `index.html` (nama kolom, jenis isian, tabel). Menambah menu baru:
1. Buat tabel di SQL dan pasang kebijakan RLS (contoh ada di `sql/003`).
2. Tambahkan baris ke tabel `menus` (SQL) dan satu entri di `MODULES`.
3. Atur izin pengguna di **Pengguna & Hak Akses**.

Bagian `index.html`: Helper → MODULES → Login → Kerangka → Router → Beranda → Modul generik → Laporan → Kalender → Realisasi → WhatsApp → Pengguna → Pengaturan.

## Masalah umum
| Gejala | Solusi |
|---|---|
| "SIMAS belum dikonfigurasi" | Isi `config.js`, muat ulang (Ctrl+F5). |
| "Profil tidak ditemukan" | Jalankan `sql/005_perbaiki_profil.sql` (aman diulang), lalu jadikan akun admin dengan perintah `update profiles ...` di baris 4 file itu, muat ulang. |
| Jadwal shalat tidak muncul | Perlu internet; kota diatur di Pengaturan Masjid. |
| Gambar login tidak bisa diunggah | Pastikan SQL 004 sudah dijalankan dan Anda masuk sebagai admin. |
| Menu tidak muncul | Hak akses belum diberikan di Pengguna & Hak Akses. |
