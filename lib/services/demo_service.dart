import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import '../db/repo.dart';
import '../models.dart';
import '../state/app_state.dart';
import '../utils/format.dart';

/// Semua kebutuhan VERSI DEMO: tanpa aktivasi & login, data contoh,
/// teks pita dan gambar air (watermark) untuk file ekspor.
class DemoService {
  static const teksPita = 'Aplikasi Demo - Warung Aplikasi Madiun - 081330209797';
  static const teksWatermark = 'Aplikasi Demo - Warung Aplikasi Madiun';
  static const _kunciTerisi = 'demo_terisi_v1';

  // =================================================================
  //  MASUK OTOMATIS (pengganti halaman login)
  // =================================================================
  static Future<void> masukOtomatis(AppState s) async {
    AppUser? admin;
    try {
      for (final u in await Repo.users()) {
        if (u.role == 'admin') {
          admin = u;
          break;
        }
      }
    } catch (_) {}
    s.user = admin ?? AppUser(username: 'demo', nama: 'Pengguna Demo', role: 'admin');
  }

  /// Isi data demo saat aplikasi pertama kali dibuka.
  static Future<void> siapkan(AppState s) async {
    final p = await SharedPreferences.getInstance();
    if (p.getBool(_kunciTerisi) ?? false) return;
    final ada = await Repo.rumahAll();
    if (ada.isEmpty) await isiDataDemo(s);
    await p.setBool(_kunciTerisi, true);
  }

  // =================================================================
  //  DATA DEMO: 60 penduduk, iuran 2 bulan, aneka pengeluaran
  // =================================================================
  static const List<String> _nama = [
    'Sugeng Riyadi', 'Wahyuni', 'Bambang Hartono', 'Sri Lestari', 'Dimas Hartono',
    'Agus Salim', 'Ratna Dewi', 'Joko Susilo', 'Endang Sulastri', 'Eko Prasetyo',
    'Hendra Wijaya', 'Mulyani', 'Rizky Hendra', 'Puji Astuti', 'Teguh Santoso',
    'Siti Rohmah', 'Suparno', 'Yuliani', 'Andi Saputra', 'Bagus Wicaksono',
    'Rina Marlina', 'Dwi Cahyono', 'Nur Aini', 'Sutrisno', 'Budi Santoso',
    'Siti Aminah', 'Heru Purnomo', 'Lilik Indrawati', 'Fajar Nugroho', 'Imam Syafii',
    'Kartini', 'Rudi Hermawan', 'Dewi Kusuma', 'Slamet Riyanto', 'Tri Wahyuni',
    'Ahmad Fauzi', 'Lina Marlina', 'Wawan Setiawan', 'Yanto Prabowo', 'Sumarni',
    'Gunawan', 'Erna Wati', 'Purwanto', 'Sulastri', 'Darmaji',
    'Rahmat Hidayat', 'Anik Suryani', 'Nanda Pratama', 'Supriyadi', 'Umi Kulsum',
    'Hadi Sucipto', 'Ningsih', 'Arif Rahman', 'Maya Sari', 'Kurniawan',
    'Sri Wahyuni', 'Yoga Pratama', 'Didik Setiawan', 'Anita Rahayu', 'Bayu Aji',
  ];

  // blok, nomor, jumlah nama, status, bebas, ikut arisan, keterangan
  static const List<(String, String, int, String, bool, bool, String)> _rumah = [
    ('A', '1', 2, 'ASLI', false, true, 'Ketua RT'),
    ('A', '2', 3, 'ASLI', false, true, 'Bendahara'),
    ('A', '3', 2, 'ASLI', false, true, ''),
    ('A', '4', 2, 'ASLI', false, false, ''),
    ('A', '5', 1, 'KONTRAK', false, false, ''),
    ('A', '6', 2, 'ASLI', false, true, ''),
    ('A', '7', 2, 'ASLI', false, true, ''),
    ('A', '8', 3, 'ASLI', false, false, ''),
    ('A', '9', 2, 'ASLI', false, true, ''),
    ('A', '10', 2, 'ASLI', false, true, ''),
    ('A', '11', 2, 'KONTRAK', false, false, ''),
    ('A', '12', 1, 'ASLI', false, false, ''),
    ('B', '1', 2, 'ASLI', false, true, ''),
    ('B', '2', 2, 'ASLI', false, true, ''),
    ('B', '3', 3, 'ASLI', false, false, ''),
    ('B', '4', 1, 'KONTRAK', false, false, ''),
    ('B', '5-1', 2, 'ASLI', false, true, ''),
    ('B', '5-2', 1, 'KONTRAK', false, false, 'Penghuni ke-2 di B5'),
    ('B', '6', 2, 'ASLI', false, true, ''),
    ('B', '7', 2, 'ASLI', true, false, 'Lansia, bebas iuran (keputusan rapat)'),
    ('B', '8', 2, 'ASLI', false, true, ''),
    ('B', '9', 1, 'KONTRAK', false, false, ''),
    ('B', '10', 2, 'ASLI', false, false, ''),
    ('C', '1', 2, 'ASLI', false, true, ''),
    ('C', '2', 3, 'KONTRAK', false, false, 'Kos 3 kamar'),
    ('C', '3', 2, 'ASLI', false, true, ''),
    ('C', '4', 2, 'ASLI', false, false, ''),
    ('C', '5', 2, 'ASLI', false, true, ''),
    ('C', '6', 3, 'KONTRAK', false, false, ''),
    ('C', '7', 2, 'ASLI', false, false, ''),
  ];

  static Future<void> isiDataDemo(AppState s) async {
    // Kosongkan semua data (sekaligus menyiapkan user admin bawaan).
    await Repo.importAll({});
    await masukOtomatis(s);

    final now = DateTime.now();
    final bulanIni = periodeKey(now.year, now.month);
    final bulanLalu = geserPeriode(bulanIni, -1);
    final petugas = s.user?.username ?? 'admin';

    s.update((x) {
      x.namaRt = 'RT 05 / RW 03';
      x.alamat = 'Perumahan Griya Demo Asri';
      x.kota = 'Kel. Contoh, Kota Madiun';
      x.ketua = 'Sugeng Riyadi';
      x.bendahara = 'Bambang Hartono';
      x.mulaiIuran = bulanLalu;
      x.batasNunggak = 2;
      x.lewatBendahara = false;
      x.arisanPenerima = 2;
      x.petaZoom = 18;
    });

    // ---------- seksi ----------
    final daftarSeksi = [
      Seksi(nama: 'Kas RT (Bendahara)', pj: 'Bambang Hartono', warna: 0xFF1565C0, saldoAwal: 1250000),
      Seksi(nama: 'Kebersihan', pj: 'Agus Salim', warna: 0xFF2E7D32, saldoAwal: 350000),
      Seksi(nama: 'Keamanan', pj: 'Joko Susilo', warna: 0xFFEF6C00, saldoAwal: 400000),
      Seksi(nama: 'Sosial', pj: 'Ratna Dewi', warna: 0xFF8E24AA, saldoAwal: 600000),
      Seksi(nama: 'Arisan', pj: 'Sri Lestari', warna: 0xFFAD1457, saldoAwal: 200000),
    ];
    for (final x in daftarSeksi) {
      await Repo.saveSeksi(x);
    }
    final seksi = {for (final x in await Repo.seksi()) x.nama: x.id!};
    final sKas = seksi['Kas RT (Bendahara)']!;
    final sBersih = seksi['Kebersihan']!;
    final sAman = seksi['Keamanan']!;
    final sSosial = seksi['Sosial']!;
    final sArisan = seksi['Arisan']!;
    s.update((x) => x.seksiBendahara = sKas);

    // ---------- rincian iuran ----------
    final daftarKomp = [
      Komponen(nama: 'Kas RT', nominalAsli: 10000, nominalKontrak: 15000, seksiId: sKas, urut: 1),
      Komponen(nama: 'Sampah', nominalAsli: 15000, nominalKontrak: 15000, seksiId: sBersih, urut: 2),
      Komponen(nama: 'Keamanan / Ronda', nominalAsli: 10000, nominalKontrak: 10000, seksiId: sAman, urut: 3),
      Komponen(nama: 'Dana Sosial', nominalAsli: 5000, nominalKontrak: 5000, seksiId: sSosial, urut: 4),
      Komponen(nama: 'Arisan', nominalAsli: 50000, nominalKontrak: 50000, seksiId: sArisan, urut: 5, opsional: true),
    ];
    for (final k in daftarKomp) {
      await Repo.saveKomponen(k);
    }
    final komp = await Repo.komponen();
    final arisan = komp.firstWhere((k) => k.opsional);

    // ---------- warga (60 orang) ----------
    var ni = 0;
    for (var i = 0; i < _rumah.length; i++) {
      final d = _rumah[i];
      final nama = _nama.sublist(ni, ni + d.$3);
      ni += d.$3;
      // catatan: no_rumah di database harus unik (tanpa melihat blok),
      // jadi huruf blok ditulis langsung di nomor: A1, B5-1, dst.
      await Repo.saveRumah(Rumah(
        noRumah: '${d.$1}${d.$2}',
        status: d.$4,
        bebas: d.$5,
        keterangan: d.$7,
        hp: '0813${(30000000 + i * 1234567).toString().substring(0, 8)}',
        nama: nama,
        ikut: d.$6 ? {arisan.id!} : <int>{},
      ));
    }
    final rumah = await Repo.rumahAll();

    // ---------- pembayaran 2 bulan ----------
    final rnd = math.Random(5);
    String tgl(String periode, int hari) {
      final y = periodeTahun(periode), m = periodeBulan(periode);
      var h = math.min(28, math.max(1, hari));
      if (periode == bulanIni && h > now.day) h = now.day;
      return tglIso(DateTime(y, m, h));
    }

    final pesertaLunas = {bulanLalu: 0, bulanIni: 0};
    for (var i = 0; i < rumah.length; i++) {
      final r = rumah[i];
      if (r.bebas) continue;
      final tarif = komp.where((k) => k.berlaku(r)).fold<int>(0, (a, k) => a + k.nominal(r.status));
      if (tarif <= 0) continue;
      final ikutArisan = arisan.berlaku(r);
      for (final per in [bulanLalu, bulanIni]) {
        // pola: sebagian besar lunas, beberapa kurang, beberapa belum bayar
        final lalu = per == bulanLalu;
        final belum = lalu ? (i == 10 || i == 21) : (i % 3 == 2 || i == 10 || i == 21);
        if (belum) continue;
        // yang "kurang bayar" dipilih dari bukan peserta arisan
        final kurang = !ikutArisan && (lalu ? i == 14 : (i == 3 || i == 26));
        final jumlah = kurang ? (tarif ~/ 2 ~/ 1000) * 1000 : tarif;
        if (!kurang && ikutArisan) pesertaLunas[per] = pesertaLunas[per]! + 1;
        await Repo.simpanBayar(
          r, komp, per, jumlah, tgl(per, 2 + rnd.nextInt(lalu ? 24 : 14)),
          kurang ? 'Bayar separuh dulu' : '', petugas,
        );
      }
    }

    // ---------- pengeluaran & pemasukan lain ----------
    final kas = <(String, String, int?, String, int, int, String)>[
      // periode, jenis, seksi, uraian, jumlah, hari, keterangan
      (bulanLalu, 'MASUK', sKas, 'Sumbangan donatur warga', 250000, 10, 'Hamba Allah'),
      (bulanLalu, 'KELUAR', sBersih, 'Honor petugas sampah', 350000, 5, ''),
      (bulanLalu, 'KELUAR', sBersih, 'Kantong sampah & sapu lidi', 85000, 12, ''),
      (bulanLalu, 'KELUAR', sAman, 'Honor satpam malam', 400000, 5, ''),
      (bulanLalu, 'KELUAR', sAman, 'Senter & baterai pos ronda', 65000, 18, ''),
      (bulanLalu, 'KELUAR', sSosial, 'Santunan warga sakit', 200000, 14, 'Bpk. Rizky Hendra (A7)'),
      (bulanLalu, 'KELUAR', sKas, 'Fotokopi undangan rapat', 25000, 8, ''),
      (bulanLalu, 'KELUAR', sKas, 'Konsumsi rapat RT', 150000, 9, ''),
      (bulanLalu, 'KELUAR', sKas, 'Listrik pos ronda', 50000, 20, ''),
      (bulanIni, 'KELUAR', sBersih, 'Honor petugas sampah', 350000, 5, ''),
      (bulanIni, 'KELUAR', sBersih, 'Perbaikan gerobak sampah', 120000, 10, ''),
      (bulanIni, 'KELUAR', sAman, 'Honor satpam malam', 400000, 5, ''),
      (bulanIni, 'KELUAR', sSosial, 'Takziah / duka cita warga', 300000, 3, 'Keluarga Bpk. Purwanto (B10)'),
      (bulanIni, 'KELUAR', sKas, 'ATK & buku kas', 45000, 2, ''),
      (bulanIni, 'KELUAR', sKas, 'Konsumsi kerja bakti', 175000, 7, ''),
      (bulanIni, 'KELUAR', sKas, 'Listrik pos ronda', 50000, 15, ''),
    ];
    for (final k in kas) {
      await Repo.saveKas(Kas(
        tanggal: tgl(k.$1, k.$6),
        jenis: k.$2,
        seksiId: k.$3,
        uraian: k.$4,
        jumlah: k.$5,
        keterangan: k.$7,
      ));
    }
    // penyaluran dari bendahara ke seksi sosial
    await Repo.saveTransfer(Transfer(
        tanggal: tgl(bulanIni, 8), dariSeksi: sKas, keSeksi: sSosial, jumlah: 150000,
        keterangan: 'Tambahan dana sosial'));

    // ---------- arisan: 2 penerima per bulan ----------
    final peserta = rumah.where((r) => arisan.berlaku(r)).toList();
    var urut = 0;
    for (final per in [bulanLalu, bulanIni]) {
      final pot = pesertaLunas[per]! * arisan.nominalAsli;
      final perOrang = (pot ~/ 2 ~/ 1000) * 1000;
      if (perOrang <= 0) continue;
      for (var j = 0; j < 2 && urut < peserta.length; j++, urut++) {
        final r = peserta[urut];
        await Repo.simpanDapat(
          ArisanDapat(
            komponenId: arisan.id!,
            rumahId: r.id!,
            putaran: 1,
            periode: per,
            tanggal: tgl(per, per == bulanLalu ? 25 : 15),
            jumlah: perOrang,
          ),
          catatKas: true,
          kasSeksi: sArisan,
          uraian: '${arisan.nama} ${periodePendek(per)} - ${r.judul} ${r.namaIsi.isEmpty ? '' : r.namaIsi.first}',
        );
      }
    }

    // ---------- peta lokasi: 1 alamat = 1 titik ----------
    const meter = 15.0;
    final dLat = meter / 111320.0;
    final dLng = meter / (111320.0 * math.cos(s.petaLat * math.pi / 180));
    final titik = <TitikPeta>[];
    final sudah = <String>{};
    final barisBlok = {'A': -2.0, 'B': 0.0, 'C': 2.0};
    for (final r in rumah) {
      if (!sudah.add(r.kunciAlamat)) continue;
      final blok = r.dasar.isEmpty ? 'A' : r.dasar.substring(0, 1);
      final no = int.tryParse(r.dasar.substring(1)) ?? 1;
      titik.add(TitikPeta(
        jenis: 'rumah',
        rumahId: r.id,
        lat: s.petaLat - (barisBlok[blok] ?? 0) * dLat,
        lng: s.petaLng + (no - 6.5) * dLng,
      ));
    }
    titik.add(TitikPeta(jenis: 'pos', label: 'Pos Ronda', lat: s.petaLat - 1 * dLat, lng: s.petaLng - 7.5 * dLng));
    titik.add(TitikPeta(jenis: 'mushola', label: 'Mushola Al-Ikhlas', lat: s.petaLat + 1 * dLat, lng: s.petaLng + 7.5 * dLng));
    await Repo.resetPeta();
    await Repo.simpanTitikBanyak(titik);

    s.touch();
  }

  // =================================================================
  //  GAMBAR AIR (WATERMARK)
  // =================================================================
  static ({Uint8List png, int w, int h})? _cache;

  /// PNG transparan berisi teks miring abu-abu.
  static ({Uint8List png, int w, int h}) gambarWatermark() {
    final c = _cache;
    if (c != null) return c;
    final font = img.arial48;
    var lebar = 0;
    for (final ch in teksWatermark.codeUnits) {
      lebar += font.characters[ch]?.xAdvance ?? 26;
    }
    final dasar = img.Image(width: lebar + 20, height: font.lineHeight + 20, numChannels: 4);
    final warna = img.ColorRgba8(110, 110, 110, 255);
    // digambar 2x bergeser 1px agar tampak tebal
    img.drawString(dasar, teksWatermark, font: font, x: 10, y: 10, color: warna);
    img.drawString(dasar, teksWatermark, font: font, x: 11, y: 10, color: warna);
    var miring = img.copyRotate(dasar, angle: -30, interpolation: img.Interpolation.linear);
    for (final p in miring) {
      if (p.a > 0) p.a = (p.a * 0.38).round();
    }
    final hasil = (png: Uint8List.fromList(img.encodePng(miring)), w: miring.width, h: miring.height);
    _cache = hasil;
    return hasil;
  }

  /// Tambahkan gambar air ke setiap sheet file Excel (.xlsx).
  /// Jika gagal, file asli dikembalikan apa adanya.
  static List<int> watermarkXlsx(List<int> bytes) {
    try {
      final arsip = ZipDecoder().decodeBytes(bytes);
      final isi = <String, List<int>>{};
      for (final f in arsip) {
        if (f.isFile) isi[f.name] = f.content as List<int>;
      }
      final ctNama = '[Content_Types].xml';
      if (!isi.containsKey(ctNama)) return bytes;
      var ct = utf8.decode(isi[ctNama]!);
      final wm = gambarWatermark();
      isi['xl/media/demo_watermark.png'] = wm.png;
      if (!ct.contains('Extension="png"')) {
        ct = ct.replaceFirst('<Default ', '<Default Extension="png" ContentType="image/png"/><Default ');
      }
      final reSheet = RegExp(r'^xl/worksheets/(sheet\d+)\.xml$');
      var n = 0;
      for (final nama in isi.keys.toList()) {
        final m = reSheet.firstMatch(nama);
        if (m == null) continue;
        var xml = utf8.decode(isi[nama]!);
        if (xml.contains('<drawing ')) continue;
        n++;
        const rId = 'rIdDemoWm';
        final dNama = 'demo_wm$n.xml';

        // --- posisi: di tengah area data (maks. ±1 halaman pertama) ---
        var maxRow = 1;
        for (final x in RegExp(r'<row\b[^>]*\sr="(\d+)"').allMatches(xml)) {
          maxRow = math.max(maxRow, int.parse(x.group(1)!));
        }
        var maxCol = 1;
        for (final x in RegExp(r'<c\b[^>]*\sr="([A-Z]+)\d+"').allMatches(xml)) {
          var v = 0;
          for (final u in x.group(1)!.codeUnits) {
            v = v * 26 + (u - 64);
          }
          maxCol = math.max(maxCol, v);
        }
        maxCol = math.max(maxCol, 5);
        maxRow = math.max(maxRow, 12);
        final lebarKol = <int, double>{};
        for (final x in RegExp(r'<col\b[^>]*>').allMatches(xml)) {
          final t = x.group(0)!;
          final mi = int.tryParse(RegExp(r'min="(\d+)"').firstMatch(t)?.group(1) ?? '');
          final ma = int.tryParse(RegExp(r'max="(\d+)"').firstMatch(t)?.group(1) ?? '');
          final w = double.tryParse(RegExp(r'width="([\d.]+)"').firstMatch(t)?.group(1) ?? '');
          if (mi == null || ma == null || w == null) continue;
          for (var k = mi; k <= ma && k <= 200; k++) {
            lebarKol[k] = w * 7 + 5;
          }
        }
        double px(int kol) => lebarKol[kol] ?? 64;
        var lebarArea = 0.0;
        for (var k = 1; k <= maxCol; k++) {
          lebarArea += px(k);
        }
        const tinggiBaris = 20.0;
        final tinggiArea = math.min(maxRow * tinggiBaris, 900.0);
        final w = math.min(820.0, math.max(300.0, lebarArea * 0.85));
        final h = w * wm.h / wm.w;
        var x0 = math.max(0.0, (lebarArea - w) / 2);
        final y0 = math.max(0.0, (tinggiArea - h) / 2);
        var col = 0;
        while (x0 >= px(col + 1) && col < 200) {
          x0 -= px(col + 1);
          col++;
        }
        final row = y0 ~/ tinggiBaris;
        final rowOff = y0 - row * tinggiBaris;
        int emu(double v) => (v * 9525).round();

        isi['xl/drawings/$dNama'] = utf8.encode(
            '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<xdr:wsDr xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing" '
            'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
            'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
            '<xdr:oneCellAnchor>'
            '<xdr:from><xdr:col>$col</xdr:col><xdr:colOff>${emu(x0)}</xdr:colOff>'
            '<xdr:row>$row</xdr:row><xdr:rowOff>${emu(rowOff)}</xdr:rowOff></xdr:from>'
            '<xdr:ext cx="${emu(w)}" cy="${emu(h)}"/>'
            '<xdr:pic><xdr:nvPicPr><xdr:cNvPr id="${1000 + n}" name="Watermark Demo"/>'
            '<xdr:cNvPicPr><a:picLocks noChangeAspect="1"/></xdr:cNvPicPr></xdr:nvPicPr>'
            '<xdr:blipFill><a:blip r:embed="rId1"/><a:stretch><a:fillRect/></a:stretch></xdr:blipFill>'
            '<xdr:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="${emu(w)}" cy="${emu(h)}"/></a:xfrm>'
            '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></xdr:spPr></xdr:pic>'
            '<xdr:clientData/></xdr:oneCellAnchor></xdr:wsDr>');
        isi['xl/drawings/_rels/$dNama.rels'] = utf8.encode(
            '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" '
            'Target="../media/demo_watermark.png"/></Relationships>');

        final relNama = 'xl/worksheets/_rels/${m.group(1)}.xml.rels';
        var rels = isi[relNama] == null
            ? '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
                '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"></Relationships>'
            : utf8.decode(isi[relNama]!);
        rels = rels.replaceFirstMapped(
            RegExp(r'<Relationships([^>]*)/>'), (x) => '<Relationships${x.group(1)}></Relationships>');
        rels = rels.replaceFirst(
            '</Relationships>',
            '<Relationship Id="$rId" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/drawing" '
                'Target="../drawings/$dNama"/></Relationships>');
        isi[relNama] = utf8.encode(rels);

        if (!xml.contains('xmlns:r=')) {
          xml = xml.replaceFirst(RegExp(r'<worksheet\b'),
              '<worksheet xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"');
        }
        const tag = '<drawing r:id="$rId"/>';
        var pos = -1;
        for (final t in ['<legacyDrawing', '<picture', '<oleObjects', '<controls',
            '<webPublishItems', '<tableParts', '<extLst', '</worksheet>']) {
          pos = xml.indexOf(t);
          if (pos >= 0) break;
        }
        if (pos < 0) continue;
        xml = xml.substring(0, pos) + tag + xml.substring(pos);
        isi[nama] = utf8.encode(xml);
        ct = ct.replaceFirst('</Types>',
            '<Override PartName="/xl/drawings/$dNama" ContentType="application/vnd.openxmlformats-officedocument.drawing+xml"/></Types>');
      }
      isi[ctNama] = utf8.encode(ct);
      final keluar = Archive();
      isi.forEach((nama, data) => keluar.addFile(ArchiveFile(nama, data.length, data)));
      final hasil = ZipEncoder().encode(keluar);
      return (hasil == null || hasil.isEmpty) ? bytes : hasil;
    } catch (_) {
      return bytes;
    }
  }
}
