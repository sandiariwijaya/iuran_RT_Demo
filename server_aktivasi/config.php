<?php
// =====================================================================
//  KONFIGURASI SERVER AKTIVASI IURAN RT  — isi sesuai hosting Anda
// =====================================================================
define('DB_HOST', 'localhost');
define('DB_NAME', 'nama_database');      // database MySQL (buat dulu di cPanel)
define('DB_USER', 'user_database');
define('DB_PASS', 'password_database');

// Password untuk membuka halaman admin.php — WAJIB diganti
define('ADMIN_PASSWORD', 'ganti-password-admin-ini');

// Zona waktu server
date_default_timezone_set('Asia/Jakarta');
