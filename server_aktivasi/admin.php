<?php
// Halaman admin kode aktivasi Iuran RT
require_once __DIR__ . '/inc.php';
// Jangan pernah di-cache
header('Cache-Control: no-store, no-cache, must-revalidate, max-age=0');
header('Pragma: no-cache');
header('Referrer-Policy: no-referrer');

/*
 * Login TANPA session PHP (beberapa hosting tidak menyimpan session/cookie dengan benar).
 * Setelah password benar dibuat "token" bertanda tangan (berlaku 8 jam) yang dibawa
 * di setiap form/link (?t=...). Jika cookie berfungsi, token juga disimpan di cookie.
 */
const LAMA_TOKEN = 8 * 3600;

function kunciToken(): string {
    return 'irt-admin|' . ADMIN_PASSWORD . '|' . DB_NAME . '|' . DB_PASS;
}
function buatToken(): string {
    $exp = time() + LAMA_TOKEN;
    return $exp . '.' . hash_hmac('sha256', (string)$exp, kunciToken());
}
function tokenSah(?string $t): bool {
    if (!$t || strpos($t, '.') === false) return false;
    [$exp, $sig] = explode('.', $t, 2);
    if (!ctype_digit($exp) || (int)$exp < time()) return false;
    return hash_equals(hash_hmac('sha256', $exp, kunciToken()), $sig);
}

$pesan = (string)($_GET['m'] ?? '');
$error = (string)($_GET['e'] ?? '');
$t = '';

/** Post/Redirect/Get: setelah POST selalu pindah ke GET agar refresh tidak mengulang aksi. */
function kembali(string $t, string $m = '', string $e = ''): void {
    $q = [];
    if ($t !== '') $q['t'] = $t;
    if ($m !== '') $q['m'] = $m;
    if ($e !== '') $q['e'] = $e;
    header('Location: admin.php' . ($q ? '?' . http_build_query($q) : ''), true, 303);
    exit;
}

if (isset($_GET['keluar'])) {
    setcookie('IRT_ADMIN_T', '', time() - 3600, '/');
    header('Location: admin.php', true, 303);
    exit;
}

if ($_SERVER['REQUEST_METHOD'] === 'POST' && isset($_POST['login_pw'])) {
    if (ADMIN_PASSWORD !== 'ganti-password-admin-ini' && hash_equals(ADMIN_PASSWORD, (string)$_POST['login_pw'])) {
        $t = buatToken();
        setcookie('IRT_ADMIN_T', $t, time() + LAMA_TOKEN, '/', '', false, true);
        kembali($t);
    }
    usleep(800000);
    kembali('', '', ADMIN_PASSWORD === 'ganti-password-admin-ini'
        ? 'Ganti dulu ADMIN_PASSWORD di config.php.'
        : 'Password salah.');
}

foreach ([$_POST['t'] ?? null, $_GET['t'] ?? null, $_COOKIE['IRT_ADMIN_T'] ?? null] as $c) {
    if (tokenSah($c)) { $t = (string)$c; break; }
}
$masuk = $t !== '';
// aksi (POST) wajib membawa token di form, bukan dari cookie saja (cegah CSRF)
$tokenForm = tokenSah($_POST['t'] ?? null);

$db = null;
if ($masuk) {
    try {
        $db = db();
        siapkan($db);
    } catch (Throwable $e) {
        $error = 'Koneksi / persiapan database gagal: ' . $e->getMessage();
        $db = null;
    }
}

function kodeAcak(): string {
    $a = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    $s = '';
    for ($i = 0; $i < 8; $i++) $s .= $a[random_int(0, strlen($a) - 1)];
    return 'IRT-' . substr($s, 0, 4) . '-' . substr($s, 4, 4);
}

// ---------- aksi (POST) → selalu diakhiri redirect ----------
if ($_SERVER['REQUEST_METHOD'] === 'POST' && isset($_POST['aksi'])) {
    if (!$masuk || !$tokenForm) kembali('', '', 'Sesi kedaluwarsa, silakan masuk lagi.');
    if (!$db) kembali($t, '', $error);
    $m = '';
    try {
        $id = (int)($_POST['id'] ?? 0);
        switch ($_POST['aksi']) {
            case 'buat':
                $kode = strtoupper(trim((string)($_POST['kode'] ?? '')));
                if ($kode === '') {
                    do {
                        $kode = kodeAcak();
                        $c = $db->prepare('SELECT COUNT(*) FROM irt_lisensi WHERE kode = ?');
                        $c->execute([$kode]);
                    } while ((int)$c->fetchColumn() > 0);
                }
                if (!preg_match('/^[A-Z0-9\-]{4,40}$/', $kode)) throw new Exception('Kode hanya huruf, angka, tanda -');
                $c = $db->prepare('SELECT COUNT(*) FROM irt_lisensi WHERE kode = ?');
                $c->execute([$kode]);
                if ((int)$c->fetchColumn() > 0) throw new Exception("Kode $kode sudah ada.");
                $sampai = trim((string)($_POST['berlaku_sampai'] ?? ''));
                $db->prepare('INSERT INTO irt_lisensi (kode, nama, maks_perangkat, aktif, berlaku_sampai, catatan, dibuat) VALUES (?, ?, ?, 1, ?, ?, NOW())')
                   ->execute([$kode, trim((string)($_POST['nama'] ?? '')), max(1, (int)($_POST['maks'] ?? 1)), $sampai === '' ? null : $sampai, trim((string)($_POST['catatan'] ?? ''))]);
                $m = "Kode $kode berhasil dibuat.";
                break;
            case 'toggle':
                $db->prepare('UPDATE irt_lisensi SET aktif = 1 - aktif WHERE id = ?')->execute([$id]);
                $m = 'Status kode diubah.';
                break;
            case 'reset':
                $db->prepare('DELETE FROM irt_aktivasi WHERE lisensi_id = ?')->execute([$id]);
                $m = 'Daftar perangkat untuk kode ini dikosongkan.';
                break;
            case 'hapus_perangkat':
                $db->prepare('DELETE FROM irt_aktivasi WHERE id = ?')->execute([$id]);
                $m = 'Perangkat dihapus.';
                break;
            case 'hapus':
                $db->prepare('DELETE FROM irt_aktivasi WHERE lisensi_id = ?')->execute([$id]);
                $db->prepare('DELETE FROM irt_lisensi WHERE id = ?')->execute([$id]);
                $m = 'Kode dihapus.';
                break;
            case 'ubah_maks':
                $db->prepare('UPDATE irt_lisensi SET maks_perangkat = ? WHERE id = ?')->execute([max(1, (int)($_POST['maks'] ?? 1)), $id]);
                $m = 'Batas perangkat diubah.';
                break;
        }
    } catch (Throwable $e) {
        kembali($t, '', $e->getMessage());
    }
    kembali($t, $m);
}

$urlApi = (isset($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off' ? 'https' : 'http') . '://' . ($_SERVER['HTTP_HOST'] ?? '') . rtrim(str_replace('\\', '/', dirname($_SERVER['SCRIPT_NAME'])), '/') . '/api.php';

$rows = [];
$perLisensi = [];
$jmlAktif = 0;
$jmlDev = 0;
if ($masuk && $db) {
    $rows = $db->query('SELECT l.*, (SELECT COUNT(*) FROM irt_aktivasi a WHERE a.lisensi_id = l.id) jml FROM irt_lisensi l ORDER BY l.id DESC')->fetchAll();
    foreach ($db->query('SELECT * FROM irt_aktivasi ORDER BY waktu DESC')->fetchAll() as $d) {
        $perLisensi[$d['lisensi_id']][] = $d;
        $jmlDev++;
    }
    foreach ($rows as $r) if ((int)$r['aktif']) $jmlAktif++;
}
$hiddenT = '<input type="hidden" name="t" value="' . h($t) . '">';
?>
<!DOCTYPE html>
<html lang="id"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex,nofollow"><meta name="theme-color" content="#2563eb">
<title>Admin Aktivasi · Iuran RT</title>
<style><?= gayaHalaman() ?></style></head><body>
<?php if ($pesan): ?><div hidden data-toast="ok" data-judul="Berhasil"><?= h($pesan) ?></div><?php endif; ?>
<?php if ($error): ?><div hidden data-toast="no" data-judul="Gagal"><?= h($error) ?></div><?php endif; ?>
<?php if (!$masuk): ?>
<div class="tengah">
  <form method="post" class="masuk" autocomplete="off">
    <div class="logo">RT</div>
    <h1>Admin Aktivasi</h1>
    <p class="sub">Iuran RT · masuk untuk mengelola kode</p>
    <div class="sandi">
      <span class="ik"><svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="11" width="18" height="11" rx="2"/><path d="M7 11V7a5 5 0 0 1 10 0v4"/></svg></span>
      <input type="password" id="pw" name="login_pw" placeholder="Password admin" required autofocus autocomplete="current-password">
      <button type="button" class="mata" id="mata" aria-label="Tampilkan password" title="Tampilkan password"></button>
    </div>
    <div class="caps" id="caps">⚠ Caps Lock aktif</div>
    <button class="btn">Masuk</button>
    <div class="kaki">🔒 Sesi berlaku 8 jam</div>
  </form>
</div>
<script>
(function(){var pw=document.getElementById('pw'),m=document.getElementById('mata'),c=document.getElementById('caps');
var buka='<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M1 12s4-8 11-8 11 8 11 8-4 8-11 8-11-8-11-8z"/><circle cx="12" cy="12" r="3"/></svg>';
var tutup='<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M17.94 17.94A10.07 10.07 0 0 1 12 20c-7 0-11-8-11-8a18.45 18.45 0 0 1 5.06-5.94"/><path d="M9.9 4.24A9.12 9.12 0 0 1 12 4c7 0 11 8 11 8a18.5 18.5 0 0 1-2.16 3.19"/><path d="M14.12 14.12a3 3 0 1 1-4.24-4.24"/><line x1="1" y1="1" x2="23" y2="23"/></svg>';
m.innerHTML=buka;
m.onclick=function(){var lihat=pw.type==='password';pw.type=lihat?'text':'password';m.innerHTML=lihat?tutup:buka;m.title=lihat?'Sembunyikan password':'Tampilkan password';pw.focus()};
var cek=function(e){if(e.getModifierState)c.style.display=e.getModifierState('CapsLock')?'block':'none'};
pw.addEventListener('keyup',cek);pw.addEventListener('keydown',cek);})();
</script>
<?php else: ?>
<div class="atas"><div class="isi">
  <div class="logo">RT</div>
  <div><h1>Admin Aktivasi Iuran RT</h1><small>Kelola kode &amp; perangkat</small></div>
  <div class="kanan"><a href="admin.php?t=<?= h(urlencode($t)) ?>">⟳ Muat ulang</a><a href="admin.php?keluar=1" onclick="var h=this.href;konfirmasi('Keluar?','Anda perlu memasukkan password lagi.','Keluar',function(){location=h});return false">Keluar</a></div>
</div></div>
<main>
<?php if ($db): ?>
  <div class="stat">
    <div><b><?= count($rows) ?></b><span>Total kode</span></div>
    <div><b style="color:var(--ok)"><?= $jmlAktif ?></b><span>Kode aktif</span></div>
    <div><b style="color:var(--p2)"><?= $jmlDev ?></b><span>Perangkat aktif</span></div>
  </div>

  <div class="kartu">
    <h2><span class="n">1</span>Alamat server untuk aplikasi</h2>
    <div class="salin"><input id="url" readonly value="<?= h($urlApi) ?>" onclick="this.select()"><button type="button" class="btn" onclick="salin('url',this)">Salin</button><a class="btn abu" href="api.php" target="_blank">Tes</a></div>
    <p class="redup ket">Isi ke kolom <b>Alamat server</b> di aplikasi. Tombol <b>Tes</b> harus menampilkan “Server aktif”.</p>
  </div>

  <div class="kartu">
    <h2><span class="n">2</span>Buat kode aktivasi</h2>
    <form method="post" class="grid">
      <?= $hiddenT ?><input type="hidden" name="aksi" value="buat">
      <label>Kode (kosong = otomatis)<input name="kode" placeholder="IRT-XXXX-XXXX"></label>
      <label>Nama pemakai / RT<input name="nama" required placeholder="RT 01 / RW 01 Kel. ..."></label>
      <label>Maks. perangkat<input type="number" name="maks" value="1" min="1"></label>
      <label>Berlaku sampai (opsional)<input type="date" name="berlaku_sampai"></label>
      <label>Catatan<input name="catatan"></label>
      <button class="btn">＋ Buat kode</button>
    </form>
    <p class="redup ket">Batas tanggal hanya dicek saat aktivasi. Setelah aktif, aplikasi berjalan offline.</p>
  </div>

  <div class="kartu">
    <h2 style="flex-wrap:wrap"><span class="n">3</span>Daftar kode <span class="redup" style="font-weight:400">(<?= count($rows) ?>)</span>
      <input class="cari" style="margin-left:auto" placeholder="Cari kode / nama…" oninput="cari(this.value)"></h2>
    <div class="daftar">
    <?php if (!$rows): ?><div class="kosong">Belum ada kode. Buat di bagian 2.</div><?php endif; ?>
    <?php foreach ($rows as $r): $aktif = (int)$r['aktif']; $kd = h($r['kode']); ?>
      <div class="item" data-cari="<?= h(strtolower($r['kode'] . ' ' . $r['nama'] . ' ' . $r['catatan'])) ?>">
        <div class="baris">
          <span class="kode" id="k<?= (int)$r['id'] ?>"><?= $kd ?></span>
          <button type="button" class="btn abu kecil" onclick="salin('k<?= (int)$r['id'] ?>',this)">Salin</button>
          <span class="lencana <?= $aktif ? 'ok' : 'no' ?>"><?= $aktif ? 'Aktif' : 'Nonaktif' ?></span>
          <span class="lencana ab"><?= (int)$r['jml'] ?>/<?= (int)$r['maks_perangkat'] ?> perangkat</span>
          <?php if ($r['berlaku_sampai']): ?><span class="lencana ab">s.d. <?= h($r['berlaku_sampai']) ?></span><?php endif; ?>
          <div class="aksi">
            <form method="post" class="maks"><?= $hiddenT ?><input type="hidden" name="aksi" value="ubah_maks"><input type="hidden" name="id" value="<?= (int)$r['id'] ?>"><input type="number" name="maks" value="<?= (int)$r['maks_perangkat'] ?>" min="1" title="Maks. perangkat"><button class="btn abu kecil">Ubah</button></form>
            <form method="post" <?= $aktif ? 'data-judul="Nonaktifkan kode?" data-konfirm="Kode ' . $kd . ' tidak bisa dipakai aktivasi baru." data-ya="Nonaktifkan"' : '' ?>><?= $hiddenT ?><input type="hidden" name="aksi" value="toggle"><input type="hidden" name="id" value="<?= (int)$r['id'] ?>"><button class="btn abu kecil"><?= $aktif ? 'Nonaktifkan' : 'Aktifkan' ?></button></form>
            <form method="post" data-judul="Reset perangkat?" data-konfirm="Semua perangkat kode <?= $kd ?> dikosongkan." data-ya="Reset"><?= $hiddenT ?><input type="hidden" name="aksi" value="reset"><input type="hidden" name="id" value="<?= (int)$r['id'] ?>"><button class="btn abu kecil">Reset perangkat</button></form>
            <form method="post" data-judul="Hapus kode?" data-konfirm="Kode <?= $kd ?> dan semua perangkatnya dihapus permanen." data-ya="Hapus"><?= $hiddenT ?><input type="hidden" name="aksi" value="hapus"><input type="hidden" name="id" value="<?= (int)$r['id'] ?>"><button class="btn merah kecil">Hapus</button></form>
          </div>
        </div>
        <div class="redup sub"><b style="color:var(--teks)"><?= h($r['nama']) ?></b><?= $r['catatan'] !== '' ? ' · ' . h($r['catatan']) : '' ?> · dibuat <?= h($r['dibuat']) ?></div>
        <?php if (!empty($perLisensi[$r['id']])): ?>
        <div class="dev">
          <?php foreach ($perLisensi[$r['id']] as $d): ?>
            <div><span>📱 <?= h($d['device_id']) ?> · <?= h($d['info']) ?> · <?= h($d['waktu']) ?></span>
              <form method="post" data-judul="Hapus perangkat?" data-konfirm="Perangkat ini harus aktivasi ulang." data-ya="Hapus"><?= $hiddenT ?><input type="hidden" name="aksi" value="hapus_perangkat"><input type="hidden" name="id" value="<?= (int)$d['id'] ?>"><button class="btn merah kecil" title="Hapus perangkat">✕</button></form></div>
          <?php endforeach; ?>
        </div>
        <?php endif; ?>
      </div>
    <?php endforeach; ?>
    <div class="kosong" id="takada" style="display:none">Tidak ada yang cocok.</div>
    </div>
  </div>
<?php endif; ?>
</main>
<?php endif; ?>
<script><?= skripHalaman() ?></script>
<script>
function cari(q){q=q.toLowerCase();var n=0;document.querySelectorAll('.item').forEach(function(i){var c=i.dataset.cari.indexOf(q)>-1;i.style.display=c?'':'none';if(c)n++});var t=document.getElementById('takada');if(t)t.style.display=n||!document.querySelector('.item')?'none':''}
if(history.replaceState&&/[?&](m|e)=/.test(location.search)){var u=new URL(location);u.searchParams.delete('m');u.searchParams.delete('e');history.replaceState(null,'',u)}
</script>
</body></html>
