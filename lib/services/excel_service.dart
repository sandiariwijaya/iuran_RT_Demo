import 'package:excel/excel.dart' as xl;

import '../db/repo.dart';
import '../models.dart';
import '../utils/format.dart';
import 'report_doc.dart';

class ImportHasil {
  int baru = 0;
  int diubah = 0;
  int dilewati = 0;
  final List<String> catatan = [];
}

class ExcelService {
  static const kolomTemplate = [
    'No Rumah *',
    'Blok',
    'Nama Warga 1 *',
    'Nama Warga 2',
    'Nama Warga 3',
    'Status (ASLI/KONTRAK)',
    'No HP',
    'Mulai Iuran (YYYY-MM)',
    'Keterangan',
    'Ikut Rincian Opsional (pisah koma)',
    'Bebas Iuran (isi YA)',
  ];

  static xl.CellStyle _head(String hex) => xl.CellStyle(
        bold: true,
        fontColorHex: xl.ExcelColor.fromHexString('#FFFFFFFF'),
        backgroundColorHex: xl.ExcelColor.fromHexString(hex),
      );

  static xl.CellStyle get _bold => xl.CellStyle(bold: true);

  static xl.CellValue? _cv(Object? v) {
    if (v == null) return null;
    if (v is int) return xl.IntCellValue(v);
    if (v is double) return xl.DoubleCellValue(v);
    return xl.TextCellValue(v.toString());
  }

  static void _styleRow(xl.Sheet sh, int row, int cols, xl.CellStyle st) {
    for (var c = 0; c < cols; c++) {
      sh
          .cell(xl.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: row))
          .cellStyle = st;
    }
  }

  static String _hex(int argb) =>
      '#${argb.toRadixString(16).padLeft(8, '0').toUpperCase()}';

  // ---------------------------------------------------------------- TEMPLATE
  static List<int> templateWarga(List<Rumah> data, [List<Komponen> komp = const []]) {
    final opsional = komp.where((k) => k.opsional).toList();
    String ikutTeks(Rumah r) =>
        opsional.where((k) => r.ikut?.contains(k.id) ?? false).map((k) => k.nama).join(', ');
    final ex = xl.Excel.createExcel();
    final awal = ex.getDefaultSheet() ?? 'Sheet1';
    final sh = ex['Data Warga'];
    sh.appendRow(kolomTemplate.map((e) => xl.TextCellValue(e)).toList());
    _styleRow(sh, 0, kolomTemplate.length, _head('#FF1565C0'));
    if (data.isEmpty) {
      sh.appendRow([
        xl.TextCellValue('1'), xl.TextCellValue('A'),
        xl.TextCellValue('Budi Santoso'), xl.TextCellValue('Siti Aminah'),
        null, xl.TextCellValue('ASLI'), xl.TextCellValue('081234567890'),
        xl.TextCellValue(nowPeriode()), null,
        opsional.isEmpty ? null : xl.TextCellValue(opsional.first.nama),
      ]);
      sh.appendRow([
        xl.TextCellValue('2'), xl.TextCellValue('A'),
        xl.TextCellValue('Andi Wijaya'), null, null,
        xl.TextCellValue('KONTRAK'), xl.TextCellValue('085600001111'),
        null, xl.TextCellValue('Contoh - hapus baris ini'),
      ]);
    } else {
      for (final r in data) {
        final n = r.namaIsi;
        sh.appendRow([
          xl.TextCellValue(r.noRumah),
          xl.TextCellValue(r.blok),
          xl.TextCellValue(n.isNotEmpty ? n[0] : ''),
          xl.TextCellValue(n.length > 1 ? n[1] : ''),
          xl.TextCellValue(n.length > 2 ? n[2] : ''),
          xl.TextCellValue(r.status),
          xl.TextCellValue(r.hp),
          xl.TextCellValue(r.mulai ?? ''),
          xl.TextCellValue(r.keterangan),
          xl.TextCellValue(ikutTeks(r)),
          xl.TextCellValue(r.bebas ? 'YA' : ''),
        ]);
      }
    }
    const lebar = [12.0, 8.0, 26.0, 26.0, 26.0, 22.0, 18.0, 22.0, 24.0, 32.0, 18.0];
    for (var i = 0; i < lebar.length; i++) {
      sh.setColumnWidth(i, lebar[i]);
    }

    final pt = ex['Petunjuk'];
    final petunjuk = [
      'PETUNJUK PENGISIAN DATA WARGA',
      '',
      '1. Isi data pada sheet "Data Warga" mulai baris ke-2 (baris 1 = judul kolom, jangan diubah).',
      '2. Satu baris = satu rumah. Satu rumah boleh diisi 1 sampai 3 nama warga (kolom Nama Warga 1-3).',
      '3. Kolom wajib: No Rumah dan Nama Warga 1.',
      '4. Status diisi ASLI (warga asli/tetap) atau KONTRAK. Nilai iuran mengikuti status ini.',
      '5. Mulai Iuran (opsional) format TAHUN-BULAN, contoh 2026-01. Kosong = ikut pengaturan aplikasi.',
      '6. Jika No Rumah sudah ada di aplikasi, data rumah itu akan DIPERBARUI (bukan dobel).',
      '   Satu rumah dihuni beberapa orang/KK yang bayar sendiri-sendiri: tulis No Rumah yang sama di beberapa baris '
          '(mis. F3 dua kali) -> otomatis menjadi F3-1, F3-2, masing-masing punya tagihan sendiri.',
      '7. Ikut Rincian Opsional: tulis nama rincian opsional yang diikuti, pisah koma (mis. Arisan). '
          'Kosong = tidak diubah, tanda - = tidak ikut apa pun.'
          '${opsional.isEmpty ? '' : ' Rincian opsional saat ini: ${opsional.map((k) => k.nama).join(', ')}.'}',
      '8. Bebas Iuran: isi YA untuk warga pengecualian (tidak membayar iuran wajib, tidak dihitung menunggak). Kosong = membayar.',
      '9. Simpan file sebagai .xlsx lalu upload lewat menu Data Warga > Upload Excel.',
    ];
    for (final t in petunjuk) {
      pt.appendRow([xl.TextCellValue(t)]);
    }
    pt.setColumnWidth(0, 110);
    _styleRow(pt, 0, 1, _bold);

    ex.setDefaultSheet('Data Warga');
    if (awal != 'Data Warga' && awal != 'Petunjuk') ex.delete(awal);
    return ex.encode() ?? <int>[];
  }

  // ---------------------------------------------------------------- IMPORT
  static String _str(xl.Data? c) {
    final v = c?.value;
    if (v == null) return '';
    if (v is xl.IntCellValue) return v.value.toString();
    if (v is xl.DoubleCellValue) {
      final d = v.value;
      return d == d.roundToDouble() ? d.toInt().toString() : d.toString();
    }
    if (v is xl.DateCellValue) return periodeKey(v.year, v.month);
    if (v is xl.DateTimeCellValue) return periodeKey(v.year, v.month);
    return v.toString().trim();
  }

  static Future<ImportHasil> importWarga(List<int> bytes) async {
    final hasil = ImportHasil();
    final ex = xl.Excel.decodeBytes(bytes);
    if (ex.tables.isEmpty) {
      hasil.catatan.add('File tidak berisi sheet.');
      return hasil;
    }
    final sh = ex.tables['Data Warga'] ?? ex.tables.values.first;
    final rows = sh.rows;
    var mulai = 0;
    for (var i = 0; i < rows.length && i < 10; i++) {
      final a = rows[i].isNotEmpty ? _str(rows[i][0]).toLowerCase() : '';
      if (a.contains('no rumah') || a.contains('no. rumah') || a == 'no') {
        mulai = i + 1;
        break;
      }
    }
    if (mulai == 0) mulai = 1;

    String ambil(List<xl.Data?> r, int i) => i < r.length ? _str(r[i]) : '';
    final opsional = (await Repo.komponen()).where((k) => k.opsional).toList();
    // kolom "Bebas Iuran" ada di file? (file template lama belum punya)
    final adaKolomBebas =
        rows.isNotEmpty && ambil(rows[mulai - 1], 10).toLowerCase().contains('bebas');

    // No rumah yang muncul lebih dari 1x = beberapa penghuni/KK di alamat sama
    // → otomatis diberi akhiran -1, -2, ... supaya semua data masuk & ditagih sendiri.
    final jumlahNo = <String, int>{};
    for (var i = mulai; i < rows.length; i++) {
      final no = ambil(rows[i], 0).toLowerCase();
      if (no.isNotEmpty && ambil(rows[i], 2).isNotEmpty) jumlahNo[no] = (jumlahNo[no] ?? 0) + 1;
    }
    for (final e in jumlahNo.entries) {
      if (e.value < 2) continue;
      final lama = await Repo.rumahIdByNo(e.key);
      if (lama != null && await Repo.rumahIdByNo('${e.key}-1') == null) {
        // data lama tanpa akhiran → jadi -1 supaya tidak dobel
        final semua = await Repo.rumahAll();
        final asli = semua.firstWhere((x) => x.id == lama);
        await Repo.gantiNomor(lama, '${asli.noRumah}-1');
      }
    }
    final urutNo = <String, int>{};

    for (var i = mulai; i < rows.length; i++) {
      final r = rows[i];
      var no = ambil(r, 0);
      if ((jumlahNo[no.toLowerCase()] ?? 0) > 1) {
        final k = no.toLowerCase();
        urutNo[k] = (urutNo[k] ?? 0) + 1;
        no = '$no-${urutNo[k]}';
      }
      final n1 = ambil(r, 2), n2 = ambil(r, 3), n3 = ambil(r, 4);
      if (no.isEmpty && n1.isEmpty) continue;
      if (no.isEmpty || n1.isEmpty) {
        hasil.dilewati++;
        hasil.catatan.add('Baris ${i + 1}: No Rumah / Nama Warga 1 kosong');
        continue;
      }
      var hp = ambil(r, 6).replaceAll(' ', '');
      if (RegExp(r'^8\d{7,12}$').hasMatch(hp)) hp = '0$hp';
      final mulaiStr = ambil(r, 7);
      final per = normalisasiPeriode(mulaiStr);
      if (mulaiStr.isNotEmpty && per == null) {
        hasil.catatan.add('Baris ${i + 1}: format Mulai Iuran "$mulaiStr" diabaikan');
      }
      Set<int>? ikut;
      final ikutStr = ambil(r, 9).trim();
      if (ikutStr == '-') {
        ikut = <int>{};
      } else if (ikutStr.isNotEmpty) {
        ikut = <int>{};
        for (final nm in ikutStr.split(RegExp(r'[,;]'))) {
          final q = nm.trim().toLowerCase();
          if (q.isEmpty) continue;
          final cocok = opsional.where((k) => k.nama.toLowerCase() == q);
          if (cocok.isEmpty) {
            hasil.catatan.add('Baris ${i + 1}: rincian opsional "${nm.trim()}" tidak ditemukan');
          } else {
            ikut.add(cocok.first.id!);
          }
        }
      }
      final id = await Repo.rumahIdByNo(no);
      bool bebas;
      if (adaKolomBebas) {
        bebas = const ['ya', 'y', 'yes', '1', 'bebas', 'true', 'x', 'v']
            .contains(ambil(r, 10).trim().toLowerCase());
      } else {
        bebas = id != null && (await Repo.rumahAll()).any((x) => x.id == id && x.bebas);
      }
      final rumah = Rumah(
        id: id,
        noRumah: no,
        blok: ambil(r, 1),
        status: ambil(r, 5).toUpperCase().contains('KONTRAK') ? 'KONTRAK' : 'ASLI',
        hp: hp,
        mulai: per,
        keterangan: ambil(r, 8),
        nama: [n1, n2, n3],
        ikut: ikut,
        bebas: bebas,
      );
      try {
        await Repo.saveRumah(rumah);
        if (id == null) {
          hasil.baru++;
        } else {
          hasil.diubah++;
        }
      } catch (e) {
        hasil.dilewati++;
        hasil.catatan.add('Baris ${i + 1}: $e');
      }
    }
    return hasil;
  }

  // ---------------------------------------------------------------- LAPORAN
  static List<int> fromDoc(ReportDoc doc, String namaRt, int warna) {
    final ex = xl.Excel.createExcel();
    final awal = ex.getDefaultSheet() ?? 'Sheet1';
    final dipakai = <String>{};
    String? pertama;

    for (final s in doc.sections) {
      var nama = (s.sheet ?? s.title)
          .replaceAll(RegExp(r'[\[\]\*\?/\\:]'), ' ')
          .trim();
      if (nama.length > 28) nama = nama.substring(0, 28);
      var unik = nama;
      var k = 2;
      while (dipakai.contains(unik.toLowerCase()) || unik == awal) {
        unik = '$nama $k';
        k++;
      }
      dipakai.add(unik.toLowerCase());
      pertama ??= unik;

      final sh = ex[unik];
      sh.appendRow([xl.TextCellValue(doc.title)]);
      _styleRow(sh, 0, 1, xl.CellStyle(bold: true, fontSize: 14));
      sh.appendRow([xl.TextCellValue('$namaRt - ${doc.subtitle}')]);
      sh.appendRow([xl.TextCellValue(s.title)]);
      _styleRow(sh, 2, 1, _bold);
      for (final i in s.info) {
        sh.appendRow([xl.TextCellValue(i[0]), xl.TextCellValue(i[1])]);
        if (i[1].startsWith('Rp') || i[1].startsWith('-Rp')) {
          sh
              .cell(xl.CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: sh.maxRows - 1))
              .cellStyle = xl.CellStyle(bold: true, horizontalAlign: xl.HorizontalAlign.Right);
        }
      }
      sh.appendRow([null]);
      if (s.headers.isNotEmpty) {
        sh.appendRow(s.headers.map((h) => xl.TextCellValue(h)).toList());
        _styleRow(sh, sh.maxRows - 1, s.headers.length, _head(_hex(warna)));
        for (final r in s.rows) {
          sh.appendRow(r.map(_cv).toList());
        }
        if (s.footer != null) {
          sh.appendRow(s.footer!.map(_cv).toList());
          _styleRow(sh, sh.maxRows - 1, s.headers.length,
              xl.CellStyle(
                  bold: true,
                  backgroundColorHex: xl.ExcelColor.fromHexString('#FFE0E0E0')));
        }
        for (var c = 0; c < s.headers.length; c++) {
          final w = s.money.contains(c) ? 15.0 : (c == 0 ? 18.0 : 22.0);
          sh.setColumnWidth(c, w);
        }
      }
      if (s.bars.isNotEmpty) {
        sh.appendRow([null]);
        sh.appendRow([xl.TextCellValue('Data grafik: ${s.barTitle ?? ''}')]);
        _styleRow(sh, sh.maxRows - 1, 1, _bold);
        for (final b in s.bars) {
          sh.appendRow([xl.TextCellValue(b.label), _cv(b.value.round())]);
        }
      }
    }
    if (pertama != null) {
      ex.setDefaultSheet(pertama);
      ex.delete(awal);
    }
    return ex.encode() ?? <int>[];
  }
}
