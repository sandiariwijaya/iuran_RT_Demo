# Iuran RT – Aplikasi Android (Flutter)

Aplikasi kas/iuran RT: data warga (import Excel), peta rumah kotak-kotak, rincian iuran
(asli/kontrak), seksi penerima uang, pembayaran (denah & tabel, zoom/geser), pengeluaran,
laporan + diagram, ekspor XLSX/PDF, backup otomatis setiap login.

## Build APK lewat GitHub (tanpa install Flutter di komputer)
1. Buat repository baru di GitHub (boleh private).
2. Upload SEMUA isi zip ini ke root repository (folder `lib`, `assets`, `.github`, `pubspec.yaml`, dst).
   - Pastikan folder `.github/workflows/build.yml` ikut ter-upload (folder berawalan titik kadang tersembunyi).
3. Buka tab **Actions** → workflow **Build APK Iuran RT** berjalan otomatis
   (atau klik **Run workflow**).
4. Setelah selesai (± 8–12 menit), buka run tersebut → bagian **Artifacts**:
   - `iuran-rt-apk` → berisi `iuran-rt.apk` untuk di-install di HP.
   - `screenshot-emulator` → screenshot aplikasi yang dijalankan di emulator Android GitHub
     (login otomatis admin/admin, lalu beberapa halaman) + `logcat.txt` jika ada error.

Folder `android/` dibuat otomatis oleh workflow (`flutter create`), jadi tidak perlu di-upload.

## Login awal
- Username: `admin` – Password: `admin` → segera ganti di **Pengaturan → Ubah password**.
- Role **admin**: semua akses (hapus, pengaturan, pengguna). Role **petugas**: input pembayaran & pengeluaran.

## Alur pemakaian singkat
1. **Rincian Iuran**: atur rincian (Kas RT, Sampah, Ronda, dst), nominal warga ASLI & KONTRAK, dan seksi penerimanya.
2. **Data Warga** → ikon ⬇ download form Excel → isi (1 rumah 1–3 nama, status ASLI/KONTRAK) → ikon ⬆ upload.
3. **Peta Rumah** → atur jumlah kotak horizontal × vertikal → ketuk kotak → pilih rumah (atau label Jalan/Fasum).
4. **Pembayaran** → tab *Denah Warga* (ketuk rumah) atau *Tabel Warga* → pilih bulan → simpan.
   Kotak/baris yang menunggak tampil tulisan **NUNGGAK x BLN**.
5. **Pengeluaran** per seksi per bulan (+ pemasukan lain & rekap tahunan).
6. **Laporan**: pilih bulan & jenis laporan, diagram otomatis, ekspor XLSX / PDF (ikon unduh).

## Lokasi file
- Ekspor & backup disimpan di `Download/IuranRT/` (jika HP mengizinkan), bila tidak di folder aplikasi.
- Backup otomatis: `backup_iuran_rt.json` (nama selalu sama, ditimpa setiap login).
  Pulihkan lewat **Pengaturan → Backup → Pulihkan**.

## Aktivasi (kode dari hosting sendiri, versi sederhana)
Saat pertama dibuka setelah install, aplikasi meminta **alamat server + kode aktivasi** (butuh internet sekali).
Server ada di folder `server_aktivasi/` (baca `server_aktivasi/BACA_DULU.md`). Untuk uji coba tanpa
server, set `kWajibAktivasi = false` di `lib/config.dart`.
