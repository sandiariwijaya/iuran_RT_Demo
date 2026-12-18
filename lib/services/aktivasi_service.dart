import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:android_id/android_id.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';

class InfoLisensi {
  final String kode;
  final String nama;
  final String tanggal;
  const InfoLisensi(this.kode, this.nama, this.tanggal);
}

class AktivasiGagal implements Exception {
  final String pesan;
  AktivasiGagal(this.pesan);
  @override
  String toString() => pesan;
}

/// Aktivasi sekali online (versi sederhana):
/// aplikasi mengirim kode + ID perangkat ke api.php, server mengecek kode di database,
/// jika "ok" aplikasi menyimpan status aktif di HP. Sesudahnya tidak perlu online lagi.
/// Status disimpan dengan checksum sederhana agar tidak mudah diubah manual.
class Aktivasi {
  static const _kId = 'aktivasi_device_id';
  static const _kPayload = 'aktivasi_payload';
  static const _kSig = 'aktivasi_sig';
  static const _kUrl = 'aktivasi_url';

  static bool get siapDipakai => true;

  /// URL bawaan dari config.dart (kosong jika masih contoh).
  static String get urlBawaan => kAktivasiUrl.contains('DOMAIN-ANDA') ? '' : kAktivasiUrl;

  /// URL terakhir yang dipakai / diketik, atau URL bawaan.
  static Future<String> urlTersimpan() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_kUrl) ?? urlBawaan;
  }

  /// Rapikan URL ketikan: tambah https:// dan /api.php bila perlu.
  static String rapikanUrl(String u) {
    var s = u.trim();
    if (s.isEmpty) return s;
    if (!s.startsWith('http://') && !s.startsWith('https://')) s = 'https://$s';
    if (!s.toLowerCase().endsWith('.php')) {
      s = s.endsWith('/') ? '${s}api.php' : '$s/api.php';
    }
    return s;
  }

  /// ID perangkat. Dibuat dari ANDROID_ID sehingga TETAP SAMA walaupun aplikasi
  /// dihapus lalu dipasang ulang (selama APK ditandatangani dengan kunci yang sama).
  /// Jika ANDROID_ID tidak tersedia, dibuat acak lalu disimpan.
  static Future<String> deviceId() async {
    final p = await SharedPreferences.getInstance();
    var id = p.getString(_kId);
    if (id != null && id.length >= 8) return id;
    String? aid;
    try {
      aid = await const AndroidId().getId();
    } catch (_) {
      aid = null;
    }
    if (aid != null && aid.trim().isNotEmpty) {
      final h = sha256.convert(utf8.encode('iuranrt-perangkat|${aid.trim()}')).toString().toUpperCase();
      id = 'IRT-${h.substring(0, 8)}-${h.substring(8, 16)}-${h.substring(16, 24)}';
    } else {
      final r = Random.secure();
      String hex(int n) => List.generate(n, (_) => r.nextInt(16).toRadixString(16)).join();
      id = 'IRT-${hex(8)}-${hex(8)}-${hex(8)}'.toUpperCase();
    }
    await p.setString(_kId, id);
    return id;
  }

  /// Rapikan kode ketikan: huruf besar, tanpa spasi, tanda hubung seragam.
  static String rapikanKode(String k) =>
      k.toUpperCase().replaceAll(RegExp(r'\s+'), '').replaceAll(RegExp(r'[–—_]'), '-');

  /// Checksum lokal sederhana (bukan pengaman kuat).
  static String _cek(String data) =>
      sha256.convert(utf8.encode('iuranrt-lokal-2026|$data')).toString();

  static InfoLisensi? _urai(String payload, String id) {
    final b = payload.split('|');
    // IURANRT|v2|KODE|DEVICE|NAMA|TANGGAL
    if (b.length < 6 || b[0] != 'IURANRT' || b[1] != 'v2') return null;
    if (b[3] != id) return null; // data aktivasi milik HP lain
    return InfoLisensi(b[2], b[4], b[5]);
  }

  /// Dipanggil saat aplikasi dibuka (offline). null = belum / tidak aktif.
  static Future<InfoLisensi?> cek() async {
    if (!kWajibAktivasi) return const InfoLisensi('-', 'Tanpa aktivasi', '-');
    final p = await SharedPreferences.getInstance();
    final payload = p.getString(_kPayload);
    final sig = p.getString(_kSig);
    if (payload == null || sig == null) return null;
    final id = await deviceId();
    final info = _urai(payload, id);
    if (info == null || sig != _cek(payload)) return null;
    return info;
  }

  /// Hash password verifikasi tetap (password asli tidak disimpan di kode).
  static const _hashPassword = '52b23ad1e7f4af461ce241f5dc5bf4316e71e8949528a9493d8ae20da4010383';

  /// Aktivasi offline dengan password verifikasi tetap. Tidak butuh internet.
  static Future<InfoLisensi> aktifkanPassword(String password) async {
    final h = sha256.convert(utf8.encode('iuranrt-sandi|${password.trim()}')).toString();
    if (h != _hashPassword) {
      await Future<void>.delayed(const Duration(milliseconds: 700));
      throw AktivasiGagal('Password verifikasi salah');
    }
    final id = await deviceId();
    final tgl = DateTime.now().toIso8601String().substring(0, 10);
    final payload = 'IURANRT|v2|PASSWORD|$id|Aktivasi password|$tgl';
    final p = await SharedPreferences.getInstance();
    await p.setString(_kPayload, payload);
    await p.setString(_kSig, _cek(payload));
    return _urai(payload, id)!;
  }

  /// Aktivasi online (sekali). Melempar [AktivasiGagal] bila gagal.
  /// Daftar alamat yang dicoba: jika pengguna tidak menulis http/https,
  /// coba https dulu lalu http (hosting tanpa SSL).
  static List<String> _kandidatUrl(String ketikan) {
    final t = ketikan.trim();
    final rapi = rapikanUrl(t);
    if (t.startsWith('http://') || t.startsWith('https://')) return [rapi];
    return [rapi, rapi.replaceFirst('https://', 'http://')];
  }

  static String _ringkasError(Object e) {
    final s = e.toString();
    if (s.contains('Failed host lookup')) return 'nama domain tidak ditemukan (cek ejaan alamat / internet)';
    if (s.contains('Connection refused')) return 'koneksi ditolak server';
    if (s.contains('HandshakeException') || s.contains('CERTIFICATE')) return 'sertifikat SSL/https bermasalah';
    if (s.contains('Operation not permitted') || s.contains('Permission denied')) {
      return 'izin internet aplikasi tidak aktif (build ulang APK dengan workflow terbaru)';
    }
    return s.length > 140 ? s.substring(0, 140) : s;
  }

  static Future<InfoLisensi> aktifkan(String kode, {String? url}) async {
    final ketikan = url ?? await urlTersimpan();
    if (ketikan.trim().isEmpty) throw AktivasiGagal('Isi alamat server aktivasi.');
    final id = await deviceId();
    final info0 = 'Android ${Platform.operatingSystemVersion}';
    final body = jsonEncode({
      'kode': rapikanKode(kode),
      'device_id': id,
      'info': info0.substring(0, min(120, info0.length)),
      'app': 'iuran_rt',
    });

    http.Response? res;
    var alamat = '';
    final catatan = <String>[];
    // Beberapa hosting (Imunify360 / bot-protection) menolak User-Agent yang bukan browser.
    // Coba identitas lama yang dulu berhasil, lalu identitas browser HP biasa.
    const agen = [
      'Mozilla/5.0 (Android) IuranRT/1.9.1',
      'Mozilla/5.0 (Linux; Android 13; SM-A145F) AppleWebKit/537.36 (KHTML, like Gecko) '
          'Chrome/124.0.0.0 Mobile Safari/537.36',
    ];
    bool diblokir(http.Response r) {
      final b = r.body.toLowerCase();
      return b.contains('imunify') || b.contains('bot-protection') || b.contains('access denied');
    }

    for (final u in _kandidatUrl(ketikan)) {
      final uri = Uri.tryParse(u);
      if (uri == null || uri.host.isEmpty) {
        catatan.add('$u: alamat tidak valid');
        continue;
      }
      var terhubung = false;
      for (final ua in agen) {
        try {
          final r = await http
              .post(uri,
                  headers: {
                    'Content-Type': 'application/json',
                    'Accept': 'application/json, text/plain, */*',
                    'Accept-Language': 'id-ID,id;q=0.9,en;q=0.8',
                    'User-Agent': ua,
                  },
                  body: body)
              .timeout(const Duration(seconds: 25));
          res = r;
          alamat = u;
          terhubung = true;
          if (!diblokir(r)) break; // berhasil lolos, tidak perlu coba identitas lain
        } on TimeoutException {
          catatan.add('$u: server tidak merespons (timeout)');
          break;
        } catch (e) {
          catatan.add('$u: ${_ringkasError(e)}');
          break;
        }
      }
      if (terhubung) break;
    }
    if (res != null && diblokir(res)) {
      throw AktivasiGagal('Permintaan diblokir proteksi bot hosting (Imunify360).\n'
          'Minta penyedia hosting / buka cPanel untuk mengizinkan (whitelist) alamat '
          '$alamat atau IP Anda, lalu coba lagi.');
    }
    if (res == null) {
      throw AktivasiGagal('Server tidak bisa dihubungi.\n${catatan.join('\n')}');
    }
    Map<String, dynamic> j;
    try {
      j = jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      final cuplik = res.body.length > 80 ? res.body.substring(0, 80) : res.body;
      throw AktivasiGagal('Balasan server bukan data aktivasi (HTTP ${res.statusCode}) dari $alamat.\n'
          'Pastikan alamat mengarah ke folder berisi api.php.\nIsi: $cuplik');
    }
    final sukses = j['ok'] == true || j['ok'] == 1 || j['ok'] == '1' || j['success'] == true || j['sukses'] == true;
    if (!sukses) {
      final pesan = j['pesan'] ?? j['message'] ?? j['msg'] ?? j['error'];
      if (pesan != null && '$pesan'.trim().isNotEmpty) throw AktivasiGagal('$pesan');
      // server membalas tanpa keterangan: tampilkan isi balasan agar mudah dicek
      final cuplik = res.body.length > 160 ? '${res.body.substring(0, 160)}…' : res.body;
      throw AktivasiGagal('Aktivasi ditolak server (HTTP ${res.statusCode}) dari $alamat.\n'
          'Balasan: $cuplik\n'
          'Pastikan file api.php di hosting adalah versi Iuran RT terbaru.');
    }
    String bersih(Object? v) => (v ?? '').toString().replaceAll('|', ' ').trim();
    final kodeOk = bersih(j['kode']).isEmpty ? rapikanKode(kode) : bersih(j['kode']);
    final payload = 'IURANRT|v2|$kodeOk|$id|${bersih(j['nama'])}|${bersih(j['tanggal'])}';
    final sig = _cek(payload);
    final info = _urai(payload, id)!;
    final p = await SharedPreferences.getInstance();
    await p.setString(_kUrl, alamat);
    await p.setString(_kPayload, payload);
    await p.setString(_kSig, sig);
    return info;
  }
}
