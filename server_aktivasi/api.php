<?php
// Endpoint aktivasi yang dipanggil aplikasi Iuran RT (sekali, saat pertama install).
require_once __DIR__ . '/inc.php';

header('Access-Control-Allow-Origin: *');
if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    // Dibuka dari browser: tampilkan halaman status (untuk mengetes alamat dari HP).
    $dbOk = true; $dbPesan = '';
    try { siapkan(db()); } catch (Throwable $e) { $dbOk = false; $dbPesan = $e->getMessage(); }
    $https = isset($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off';
    $url = ($https ? 'https' : 'http') . '://' . ($_SERVER['HTTP_HOST'] ?? '') . ($_SERVER['SCRIPT_NAME'] ?? '');
    header('Content-Type: text/html; charset=utf-8');
    header('Cache-Control: no-store');
    ?>
<!DOCTYPE html>
<html lang="id"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex,nofollow"><title>Server Aktivasi · Iuran RT</title>
<style><?= gayaHalaman() ?></style></head><body>
<div class="tengah"><div class="masuk">
  <div class="status"><?= $dbOk ? '✅' : '⚠️' ?></div>
  <h1><?= $dbOk ? 'Server aktif' : 'Server aktif, database bermasalah' ?></h1>
  <p class="sub">Server aktivasi Iuran RT · PHP <?= h(PHP_VERSION) ?></p>
  <?php if ($dbOk): ?><div hidden data-toast="ok" data-judul="Server aktif">Database tersambung.</div>
  <?php else: ?><div hidden data-toast="no" data-judul="Database gagal"><?= h($dbPesan) ?> — periksa config.php.</div><?php endif; ?>
  <label style="text-align:left">Alamat untuk aplikasi (sentuh untuk salin)
    <input id="url" readonly value="<?= h($url) ?>" onclick="this.select();salin('url')"></label>
  <p class="redup" style="margin-top:8px"><?= $https ? 'Koneksi aman (https).' : 'Catatan: alamat ini http (tanpa SSL). Aplikasi tetap bisa memakainya.' ?></p>
  <a class="btn" href="admin.php">Buka halaman admin</a>
</div></div>
<script><?= skripHalaman() ?></script>
</body></html>
<?php
    exit;
}

function gagal(string $pesan): void {
    usleep(800000); // perlambat tebak-tebakan kode
    jsonOut(['ok' => false, 'pesan' => $pesan]);
}

try {
    $in = json_decode(file_get_contents('php://input'), true);
    if (!is_array($in)) $in = $_POST;
    $kode = strtoupper(preg_replace('/\s+/', '', (string)($in['kode'] ?? '')));
    $dev  = trim((string)($in['device_id'] ?? ''));
    $info = substr(trim((string)($in['info'] ?? '')), 0, 250);

    if ($kode === '' || strlen($kode) > 40) gagal('Kode aktivasi tidak valid');
    if (!preg_match('/^[A-Za-z0-9\-]{8,80}$/', $dev)) gagal('ID perangkat tidak valid');

    $db = db();
    siapkan($db);

    $st = $db->prepare('SELECT * FROM irt_lisensi WHERE kode = ?');
    $st->execute([$kode]);
    $l = $st->fetch();
    if (!$l) gagal('Kode aktivasi tidak ditemukan');
    if (!(int)$l['aktif']) gagal('Kode aktivasi sudah dinonaktifkan. Hubungi admin.');
    if (!empty($l['berlaku_sampai']) && $l['berlaku_sampai'] < date('Y-m-d')) {
        gagal('Kode aktivasi sudah kedaluwarsa. Hubungi admin.');
    }

    $st = $db->prepare('SELECT id FROM irt_aktivasi WHERE lisensi_id = ? AND device_id = ?');
    $st->execute([$l['id'], $dev]);
    $ada = $st->fetchColumn();

    if ($ada) {
        $db->prepare('UPDATE irt_aktivasi SET waktu = NOW(), ip = ?, info = ? WHERE id = ?')
           ->execute([ipKlien(), $info, $ada]);
    } else {
        $st = $db->prepare('SELECT COUNT(*) FROM irt_aktivasi WHERE lisensi_id = ?');
        $st->execute([$l['id']]);
        $terpakai = (int)$st->fetchColumn();
        if ($terpakai >= (int)$l['maks_perangkat']) {
            gagal('Kode ini sudah dipakai di ' . $terpakai . ' perangkat (batas ' . (int)$l['maks_perangkat'] . '). Hubungi admin untuk reset.');
        }
        $db->prepare('INSERT INTO irt_aktivasi (lisensi_id, device_id, info, ip, waktu) VALUES (?, ?, ?, ?, NOW())')
           ->execute([$l['id'], $dev, $info, ipKlien()]);
    }

    // Versi sederhana: cukup balas "ok" + data kode (tanpa tanda tangan digital).
    jsonOut([
        'ok' => true,
        'pesan' => 'Aktivasi berhasil',
        'kode' => $kode,
        'nama' => (string)$l['nama'],
        'tanggal' => date('Y-m-d'),
        'app' => 'IURANRT',
    ]);
} catch (Throwable $e) {
    jsonOut(['ok' => false, 'pesan' => 'Server error: ' . $e->getMessage()], 500);
}
