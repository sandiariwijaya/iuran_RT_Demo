# Server Aktivasi Iuran RT (versi sederhana)

Aplikasi menghubungi server sekali saat pertama dibuka setelah install: mengirim kode + ID perangkat,
server mengecek kode di database lalu menjawab "ok". Sesudahnya aplikasi berjalan offline.
Versi ini TANPA tanda tangan digital (paling mudah dipasang, cocok untuk PHP 7.2), tetapi kurang
aman dibanding versi bertanda tangan.

## Pasang di hosting
1. cPanel → MySQL Databases: buat database + user, beri ALL PRIVILEGES.
2. Upload isi folder ini (`api.php`, `admin.php`, `inc.php`, `config.php`, `.htaccess`)
   ke mis. `public_html/aplikasi_RT/`.
3. Edit `config.php`: isi DB_NAME, DB_USER, DB_PASS dan ganti ADMIN_PASSWORD.
4. Buka `https://domainanda.com/aplikasi_RT/admin.php` → login. Tabel dibuat otomatis.
5. Bagian 2: buat kode (mis. `IRT-7KQ2-M9PX`) → berikan ke pemakai.

## Di aplikasi
Halaman aktivasi: ketik alamat server (mis. `domainanda.com/aplikasi_RT`) + kode → AKTIFKAN.
(Opsional: isi `kAktivasiUrl` di `lib/config.dart` supaya alamat terisi otomatis.)

## Catatan
- Maks. perangkat per kode diatur di admin.php; install ulang = perangkat baru (reset di admin.php bila penuh).
- Menonaktifkan kode hanya mencegah aktivasi baru; HP yang sudah aktif tetap jalan offline.
- Http dan https sama-sama didukung; https lebih disarankan.
