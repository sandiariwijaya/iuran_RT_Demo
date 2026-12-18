// =====================================================================
//  PENGATURAN AKTIVASI (versi sederhana, tanpa tanda tangan digital)
// =====================================================================

/// Alamat api.php BAWAAN (https). Boleh dibiarkan: alamat juga bisa diketik
/// manual di halaman aktivasi. Contoh: 'https://domainanda.com/aplikasi_RT/api.php'
const String kAktivasiUrl = 'https://DOMAIN-ANDA.com/iuranrt/api.php';

/// false = aplikasi tidak meminta kode aktivasi (mis. untuk uji coba).
const bool kWajibAktivasi = true;

/// Nomor WhatsApp / kontak admin yang ditampilkan di halaman aktivasi (boleh kosong).
const String kKontakAdmin = '';
