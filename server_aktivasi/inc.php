<?php
// Fungsi bersama untuk api.php & admin.php (jangan dibuka langsung)
require_once __DIR__ . '/config.php';

function db(): PDO {
    static $pdo = null;
    if ($pdo === null) {
        $pdo = new PDO(
            'mysql:host=' . DB_HOST . ';dbname=' . DB_NAME . ';charset=utf8mb4',
            DB_USER, DB_PASS,
            [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION, PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC]
        );
    }
    return $pdo;
}

/** Membuat tabel (sekali saja, otomatis). */
function siapkan(PDO $db): void {
    $db->exec("CREATE TABLE IF NOT EXISTS irt_pengaturan (
        kunci VARCHAR(50) NOT NULL PRIMARY KEY,
        nilai TEXT NOT NULL
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4");
    $db->exec("CREATE TABLE IF NOT EXISTS irt_lisensi (
        id INT AUTO_INCREMENT PRIMARY KEY,
        kode VARCHAR(40) NOT NULL UNIQUE,
        nama VARCHAR(150) NOT NULL DEFAULT '',
        maks_perangkat INT NOT NULL DEFAULT 1,
        aktif TINYINT(1) NOT NULL DEFAULT 1,
        berlaku_sampai DATE NULL,
        catatan VARCHAR(255) NOT NULL DEFAULT '',
        dibuat DATETIME NOT NULL
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4");
    $db->exec("CREATE TABLE IF NOT EXISTS irt_aktivasi (
        id INT AUTO_INCREMENT PRIMARY KEY,
        lisensi_id INT NOT NULL,
        device_id VARCHAR(80) NOT NULL,
        info VARCHAR(255) NOT NULL DEFAULT '',
        ip VARCHAR(45) NOT NULL DEFAULT '',
        waktu DATETIME NOT NULL,
        UNIQUE KEY uk_lisensi_device (lisensi_id, device_id)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4");

}

function pengaturan(PDO $db, string $k): ?string {
    $st = $db->prepare('SELECT nilai FROM irt_pengaturan WHERE kunci=?');
    $st->execute([$k]);
    $v = $st->fetchColumn();
    return $v === false ? null : $v;
}

function setPengaturan(PDO $db, string $k, string $v): void {
    $st = $db->prepare('REPLACE INTO irt_pengaturan (kunci, nilai) VALUES (?, ?)');
    $st->execute([$k, $v]);
}

function jsonOut(array $data, int $kode = 200): void {
    http_response_code($kode);
    header('Content-Type: application/json; charset=utf-8');
    echo json_encode($data, JSON_UNESCAPED_UNICODE);
    exit;
}

function h($s): string { return htmlspecialchars((string)$s, ENT_QUOTES, 'UTF-8'); }

function ipKlien(): string { return substr($_SERVER['REMOTE_ADDR'] ?? '', 0, 45); }

/** Tampilan bersama (CSS modern, rapat) untuk semua halaman web aktivasi. */
function gayaHalaman(): string {
    return <<<CSS
:root{--p:#2563eb;--p2:#7c3aed;--bg:#f1f5f9;--kartu:#fff;--teks:#0f172a;--redup:#64748b;--garis:#e2e8f0;--ok:#16a34a;--no:#dc2626;--wr:#d97706;--rad:12px}
*{box-sizing:border-box}html,body{margin:0}
body{font-family:Inter,system-ui,-apple-system,"Segoe UI",Roboto,sans-serif;background:var(--bg);color:var(--teks);font-size:13.5px;line-height:1.3}
p{margin:0}a{color:var(--p);text-decoration:none}
.atas{background:linear-gradient(120deg,var(--p),var(--p2));color:#fff;padding:10px 14px 46px}
.atas .isi{max-width:1100px;margin:auto;display:flex;align-items:center;gap:10px;flex-wrap:wrap}
.logo{width:34px;height:34px;border-radius:10px;background:rgba(255,255,255,.18);display:grid;place-items:center;font-weight:800;font-size:13px;letter-spacing:.5px;flex:none}
.atas h1{font-size:15.5px;margin:0;font-weight:700;line-height:1.15}.atas small{opacity:.85;display:block;font-size:11.5px;line-height:1.2}
.atas .kanan{margin-left:auto;display:flex;gap:6px}
.atas .kanan a{color:#fff;background:rgba(255,255,255,.16);padding:5px 11px;border-radius:999px;font-size:12.5px}
.atas .kanan a:hover{background:rgba(255,255,255,.28)}
main{max-width:1100px;margin:-36px auto 20px;padding:0 12px}
.kartu{background:var(--kartu);border-radius:var(--rad);padding:11px 13px;margin-bottom:10px;box-shadow:0 1px 2px rgba(15,23,42,.04),0 4px 14px rgba(15,23,42,.06)}
.kartu h2{margin:0 0 7px;font-size:14px;display:flex;align-items:center;gap:7px;line-height:1.2}
.kartu h2 .n{width:21px;height:21px;border-radius:7px;background:#eef2ff;color:var(--p);display:grid;place-items:center;font-size:11px;flex:none}
.stat{display:grid;grid-template-columns:repeat(3,1fr);gap:8px;margin-bottom:10px}
.stat div{background:var(--kartu);border-radius:var(--rad);padding:9px 12px;box-shadow:0 4px 14px rgba(15,23,42,.06)}
.stat b{display:block;font-size:20px;line-height:1.05}.stat span{color:var(--redup);font-size:11.5px}
input,select,button,textarea{font:inherit;color:inherit}
input,select{width:100%;padding:7px 10px;border:1px solid var(--garis);border-radius:9px;background:#f8fafc;outline:none;transition:.15s;line-height:1.2}
input:focus{border-color:var(--p);background:#fff;box-shadow:0 0 0 3px rgba(37,99,235,.15)}
label{font-size:11.5px;color:var(--redup);display:block;line-height:1.2}label input{margin-top:3px;color:var(--teks)}
.btn{display:inline-flex;align-items:center;justify-content:center;gap:5px;border:0;border-radius:9px;padding:7px 12px;background:var(--p);color:#fff;cursor:pointer;font-weight:600;white-space:nowrap;line-height:1.2;transition:.15s}
.btn:hover{filter:brightness(1.07)}.btn:active{transform:scale(.97)}.btn.abu{background:#eef2f7;color:#334155}.btn.merah{background:#fee2e2;color:var(--no)}
.btn.kecil{padding:4px 8px;font-size:11.5px;border-radius:7px}
.btn[disabled]{opacity:.65;pointer-events:none}
.btn .putar{width:13px;height:13px;border:2px solid currentColor;border-right-color:transparent;border-radius:50%;animation:putar .7s linear infinite}
@keyframes putar{to{transform:rotate(360deg)}}
.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(160px,1fr));gap:7px;align-items:end}
.salin{display:flex;gap:6px}.salin input{font-family:ui-monospace,Consolas,monospace;font-size:12.5px}
.redup{color:var(--redup);font-size:11.5px;line-height:1.25}
.ket{margin-top:6px}
code{font-family:ui-monospace,Consolas,monospace}
.lencana{display:inline-block;padding:2px 8px;border-radius:999px;font-size:10.5px;font-weight:700;line-height:1.4}
.lencana.ok{background:#dcfce7;color:var(--ok)}.lencana.no{background:#fee2e2;color:var(--no)}.lencana.ab{background:#f1f5f9;color:var(--redup)}
.daftar{display:grid;gap:7px}
.item{border:1px solid var(--garis);border-radius:10px;padding:8px 11px}
.item .baris{display:flex;flex-wrap:wrap;align-items:center;gap:5px 10px}
.item .kode{font-family:ui-monospace,Consolas,monospace;font-weight:800;font-size:14px;letter-spacing:.4px}
.item .aksi{margin-left:auto;display:flex;flex-wrap:wrap;gap:4px}
.item form{display:inline}
.item .sub{margin-top:2px}
.dev{margin-top:5px;border-top:1px dashed var(--garis);padding-top:5px;display:grid;gap:2px}
.dev div{display:flex;align-items:center;gap:6px;font-size:11.5px;color:var(--redup)}
.dev div span{flex:1;overflow-wrap:anywhere}
.maks{display:inline-flex;gap:3px;align-items:center}.maks input{width:54px;padding:3px 6px}
.cari{max-width:230px;padding:5px 9px}
.kosong{text-align:center;padding:14px;color:var(--redup)}
.tengah{min-height:100vh;display:grid;place-items:center;padding:16px;background:radial-gradient(circle at 20% 15%,#60a5fa 0,transparent 40%),radial-gradient(circle at 85% 85%,#c084fc 0,transparent 45%),linear-gradient(135deg,var(--p),var(--p2))}
.masuk{width:100%;max-width:340px;background:rgba(255,255,255,.96);backdrop-filter:blur(10px);border-radius:18px;padding:22px 20px 18px;box-shadow:0 20px 50px rgba(0,0,0,.25);text-align:center;animation:muncul .35s ease}
@keyframes muncul{from{opacity:0;transform:translateY(12px) scale(.98)}}
.masuk .logo{width:56px;height:56px;margin:0 auto 9px;border-radius:16px;background:linear-gradient(135deg,var(--p),var(--p2));color:#fff;font-size:18px;box-shadow:0 8px 20px rgba(37,99,235,.35)}
.masuk h1{font-size:18px;margin:0;line-height:1.2}.masuk .sub{margin:2px 0 14px;color:var(--redup);font-size:12.5px}
.masuk .btn{width:100%;padding:10px;margin-top:10px;background:linear-gradient(120deg,var(--p),var(--p2));box-shadow:0 6px 16px rgba(37,99,235,.3)}
.masuk .kaki{margin-top:12px;font-size:11px;color:var(--redup)}
.sandi{position:relative;text-align:left}
.sandi .ik{position:absolute;left:11px;top:50%;transform:translateY(-50%);color:var(--redup);pointer-events:none;display:flex}
.sandi input{padding:10px 40px 10px 36px}
.mata{position:absolute;right:5px;top:50%;transform:translateY(-50%);border:0;background:none;padding:6px;border-radius:8px;cursor:pointer;color:var(--redup);display:flex}
.mata:hover{background:#eef2f7;color:var(--p)}
.caps{display:none;font-size:11px;color:var(--wr);margin-top:4px;text-align:left}
.status{font-size:40px;line-height:1;margin-bottom:4px}
/* ---------- notifikasi (toast) ---------- */
#toast{position:fixed;top:12px;right:12px;z-index:9999;display:grid;gap:7px;width:min(340px,calc(100vw - 24px))}
.tst{display:flex;gap:9px;align-items:flex-start;background:#fff;border-radius:11px;padding:9px 10px 9px 11px;box-shadow:0 10px 30px rgba(15,23,42,.18);border-left:4px solid var(--p);position:relative;overflow:hidden;animation:tMasuk .3s cubic-bezier(.2,.9,.3,1.2)}
.tst.out{animation:tKeluar .25s ease forwards}
@keyframes tMasuk{from{opacity:0;transform:translateX(40px)}}
@keyframes tKeluar{to{opacity:0;transform:translateX(40px);height:0;padding:0;margin:0}}
.tst .ti{width:22px;height:22px;border-radius:50%;display:grid;place-items:center;color:#fff;font-size:12px;font-weight:800;flex:none;background:var(--p)}
.tst b{display:block;font-size:13px;line-height:1.2}.tst span{font-size:12px;color:var(--redup);line-height:1.25;overflow-wrap:anywhere}
.tst .tx{flex:1}.tst .tt{border:0;background:none;cursor:pointer;color:var(--redup);font-size:15px;line-height:1;padding:0 2px}
.tst .bar{position:absolute;left:0;bottom:0;height:3px;background:currentColor;opacity:.25;animation:bar linear forwards}
@keyframes bar{from{width:100%}to{width:0}}
.tst.ok{border-color:var(--ok);color:var(--ok)}.tst.ok .ti{background:var(--ok)}
.tst.no{border-color:var(--no);color:var(--no)}.tst.no .ti{background:var(--no)}
.tst.wr{border-color:var(--wr);color:var(--wr)}.tst.wr .ti{background:var(--wr)}
.tst.in{color:var(--p)}
.tst b{color:var(--teks)}
/* ---------- dialog konfirmasi ---------- */
.lapis{position:fixed;inset:0;background:rgba(15,23,42,.45);backdrop-filter:blur(3px);display:grid;place-items:center;z-index:9998;padding:16px;animation:pudar .2s}
@keyframes pudar{from{opacity:0}}
.dialog{background:#fff;border-radius:16px;padding:18px 18px 14px;width:min(340px,100%);text-align:center;box-shadow:0 20px 50px rgba(0,0,0,.3);animation:muncul .25s ease}
.dialog .di{width:46px;height:46px;border-radius:50%;margin:0 auto 8px;display:grid;place-items:center;font-size:22px;background:#fee2e2;color:var(--no)}
.dialog h3{margin:0 0 3px;font-size:15.5px}.dialog p{color:var(--redup);font-size:12.5px;margin:0 0 13px}
.dialog .tb{display:flex;gap:7px}.dialog .tb .btn{flex:1;padding:9px}
.dialog .tb .btn.hapus{background:var(--no);color:#fff}
@media(max-width:600px){.item .aksi{margin-left:0;width:100%}.stat{gap:6px}.stat div{padding:8px 10px}.stat b{font-size:18px}}
CSS;
}

/** Skrip bersama: notifikasi toast, dialog konfirmasi, salin, tombol memuat. */
function skripHalaman(): string {
    return <<<'JS'
(function(){
var ikon={ok:'✓',no:'!',wr:'!',in:'i'};
window.toast=function(jenis,judul,isi,lama){
  var w=document.getElementById('toast');if(!w){w=document.createElement('div');w.id='toast';document.body.appendChild(w)}
  lama=lama||(jenis==='no'?6000:3500);
  var t=document.createElement('div');t.className='tst '+jenis;t.setAttribute('role','status');
  t.innerHTML='<div class="ti">'+(ikon[jenis]||'i')+'</div><div class="tx"><b></b><span></span></div><button class="tt" aria-label="Tutup">×</button><div class="bar" style="animation-duration:'+lama+'ms"></div>';
  t.querySelector('b').textContent=judul;t.querySelector('span').textContent=isi||'';
  var tutup=function(){if(t.classList.contains('out'))return;t.classList.add('out');setTimeout(function(){t.remove()},260)};
  t.querySelector('.tt').onclick=tutup;var id=setTimeout(tutup,lama);
  t.onmouseenter=function(){clearTimeout(id);t.querySelector('.bar').style.animationPlayState='paused'};
  t.onmouseleave=function(){t.querySelector('.bar').style.animationPlayState='running';id=setTimeout(tutup,1500)};
  w.appendChild(t);
};
window.konfirmasi=function(judul,isi,ya,lanjut){
  var l=document.createElement('div');l.className='lapis';
  l.innerHTML='<div class="dialog" role="dialog"><div class="di">!</div><h3></h3><p></p><div class="tb"><button type="button" class="btn abu">Batal</button><button type="button" class="btn hapus"></button></div></div>';
  l.querySelector('h3').textContent=judul;l.querySelector('p').textContent=isi;l.querySelector('.hapus').textContent=ya||'Ya, lanjutkan';
  var tutup=function(){l.remove();document.removeEventListener('keydown',esc)};
  var esc=function(e){if(e.key==='Escape')tutup()};document.addEventListener('keydown',esc);
  l.onclick=function(e){if(e.target===l)tutup()};
  l.querySelector('.abu').onclick=tutup;
  l.querySelector('.hapus').onclick=function(){tutup();lanjut()};
  document.body.appendChild(l);l.querySelector('.abu').focus();
};
window.salin=function(id,b){var e=document.getElementById(id),v=e.value!==undefined?e.value:e.textContent;
  var ok=function(){toast('ok','Tersalin',v,2200)};
  if(navigator.clipboard&&window.isSecureContext){navigator.clipboard.writeText(v).then(ok,function(){toast('no','Gagal menyalin','Salin manual.')})}
  else{var t=document.createElement('textarea');t.value=v;document.body.appendChild(t);t.select();try{document.execCommand('copy');ok()}catch(x){toast('no','Gagal menyalin','Salin manual.')}t.remove()}};
document.addEventListener('submit',function(e){
  var f=e.target;
  if(f.dataset.konfirm&&!f.dataset.oke){e.preventDefault();
    konfirmasi(f.dataset.judul||'Yakin?',f.dataset.konfirm,f.dataset.ya,function(){f.dataset.oke='1';f.requestSubmit?f.requestSubmit():f.submit()});return}
  var b=f.querySelector('button:not([type=button])');
  if(b){setTimeout(function(){b.disabled=true;if(!b.classList.contains('kecil'))b.insertAdjacentHTML('afterbegin','<i class="putar"></i>')},0)}
},true);
document.querySelectorAll('[data-toast]').forEach(function(d){toast(d.dataset.toast,d.dataset.judul,d.textContent)});
})();
JS;
}
