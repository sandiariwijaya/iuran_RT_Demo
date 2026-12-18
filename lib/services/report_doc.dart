import '../utils/format.dart';
import 'hitung.dart';

class RBar {
  final String label;
  final double value;
  final int color;
  const RBar(this.label, this.value, this.color);
}

class RSection {
  final String title;
  final String? sheet;
  final List<List<String>> info;
  final List<String> headers;
  final List<List<Object?>> rows;
  final List<Object?>? footer;
  final Set<int> money;
  final Map<int, double> widths;
  final List<RBar> bars;
  final String? barTitle;
  final bool duaKolom; // PDF: baris tabel dibagi 2 kolom berdampingan (hemat halaman)
  final bool rapat; // PDF: baris tabel lebih rapat
  RSection({
    required this.title,
    this.sheet,
    this.info = const [],
    this.headers = const [],
    this.rows = const [],
    this.footer,
    this.money = const {},
    this.widths = const {},
    this.bars = const [],
    this.barTitle,
    this.duaKolom = false,
    this.rapat = false,
  });
}

class ReportDoc {
  final String title;
  final String subtitle;
  final List<RSection> sections;
  final bool landscape;
  final bool ttd; // tambahkan kolom tanda tangan Ketua RT & Bendahara (PDF)
  ReportDoc(this.title, this.subtitle, this.sections,
      {this.landscape = false, this.ttd = false});
}

enum JenisLaporan { ringkasan, rekap, seksi, status, tunggakan, kas, tahunan, warga }

const Map<JenisLaporan, String> kNamaLaporan = {
  JenisLaporan.ringkasan: 'Ringkasan Seksi',
  JenisLaporan.rekap: 'Rekap Bulanan',
  JenisLaporan.seksi: 'Per Seksi',
  JenisLaporan.status: 'Status Iuran',
  JenisLaporan.tunggakan: 'Tunggakan',
  JenisLaporan.kas: 'Pengeluaran',
  JenisLaporan.tahunan: 'Rekap Tahunan',
  JenisLaporan.warga: 'Data Warga',
};

class ReportBuilder {
  static ReportDoc build(JenisLaporan j, LaporanData d) {
    final per = periodeLabel(d.periode);
    return switch (j) {
      JenisLaporan.ringkasan => ReportDoc('RINGKASAN KAS PER SEKSI', 'Periode $per',
          [ringkasanSection(d), ringkasanTahunSection(d)],
          ttd: true),
      JenisLaporan.rekap => ReportDoc('LAPORAN KAS BULANAN', 'Periode $per',
          [rekapSection(d), rincianSection(d)]),
      JenisLaporan.seksi => ReportDoc('LAPORAN KAS PER SEKSI', 'Periode $per',
          [...seksiDetail(d), rekapSeksiSection(d)]),
      JenisLaporan.status =>
        ReportDoc('STATUS IURAN WARGA', 'Periode $per', [statusSection(d)]),
      JenisLaporan.tunggakan => ReportDoc('DAFTAR TUNGGAKAN IURAN',
          'Sampai ${periodeLabel(geserPeriode(nowPeriode(), -1))}',
          [tunggakanSection(d)]),
      JenisLaporan.kas => ReportDoc('LAPORAN PENGELUARAN', 'Periode $per',
          [kasSection(d), keluarTahunSection(d)],
          landscape: true),
      JenisLaporan.tahunan => ReportDoc('REKAP IURAN TAHUNAN', 'Tahun ${d.tahun}',
          [tahunanSection(d), bulananSection(d)],
          landscape: true),
      JenisLaporan.warga => ReportDoc('DATA WARGA',
          '${d.warga.rumah.length} rumah, ${d.warga.jumlahWarga} warga',
          [wargaSection(d)],
          landscape: true),
    };
  }

  static ReportDoc semua(LaporanData d) => ReportDoc(
      'LAPORAN LENGKAP KAS RT',
      'Periode ${periodeLabel(d.periode)}',
      [
        rekapSection(d),
        rincianSection(d),
        bulananSection(d),
        ...seksiDetail(d),
        rekapSeksiSection(d),
        penyaluranSection(d),
        statusSection(d),
        tunggakanSection(d),
        kasSection(d),
      ]);

  static RSection rekapSection(LaporanData d) {
    var lunas = 0;
    for (final r in d.warga.rumah) {
      if (d.warga.statusOf(r, d.periode) == StatusBayar.lunas) lunas++;
    }
    return RSection(
      title: 'Ringkasan ${periodeLabel(d.periode)}',
      sheet: 'Ringkasan',
      info: [
        ['Saldo awal bulan', rupiah(d.saldoAwal)],
        ['Pemasukan iuran', rupiah(d.iuran)],
        ['Pemasukan lain', rupiah(d.masukLain)],
        ['Pengeluaran', rupiah(d.keluar)],
        ['Saldo akhir bulan', rupiah(d.saldoAkhir)],
        ['Rumah lunas bulan ini', '$lunas dari ${d.warga.rumah.length} rumah'],
      ],
      headers: ['Seksi', 'Saldo Awal', 'Iuran', 'Masuk Lain', 'Keluar', 'Saldo Akhir'],
      rows: [
        for (final s in d.seksi)
          [s.nama, s.saldoAwal, s.iuran, s.masukLain, s.keluar, s.saldoAkhir]
      ],
      footer: ['TOTAL', d.saldoAwal, d.iuran, d.masukLain, d.keluar, d.saldoAkhir],
      money: {1, 2, 3, 4, 5},
      widths: {0: 2.4},
      barTitle: 'Pemasukan per seksi',
      bars: [
        for (final s in d.seksi)
          if (s.masuk != 0) RBar(s.nama, s.masuk.toDouble(), s.warna)
      ],
    );
  }

  static RSection bulananSection(LaporanData d) {
    final rows = <List<Object?>>[];
    var ti = 0, tm = 0, tk = 0;
    for (var i = 0; i < 12; i++) {
      final a = d.iuranTahun[i], b = d.masukLainTahun[i], c = d.keluarTahun[i];
      ti += a;
      tm += b;
      tk += c;
      if (!d.bulanTercatat(i + 1) && a == 0 && b == 0 && c == 0) {
        rows.add([namaBulan[i], '', '', '', '']);
        continue;
      }
      rows.add([namaBulan[i], a, b, c, a + b - c]);
    }
    return RSection(
      title: 'Arus Kas Tahun ${d.tahun}',
      sheet: 'Arus Kas ${d.tahun}',
      headers: ['Bulan', 'Iuran', 'Masuk Lain', 'Pengeluaran', 'Selisih'],
      rows: rows,
      footer: ['TOTAL', ti, tm, tk, ti + tm - tk],
      money: {1, 2, 3, 4},
      barTitle: 'Iuran masuk per bulan',
      bars: [
        for (var i = 0; i < 12; i++)
          RBar(bulanPendek[i], d.iuranTahun[i].toDouble(), 0xFF1E88E5)
      ],
    );
  }

  static RSection seksiSection(LaporanData d) => RSection(
        title: 'Saldo per Seksi ${periodeLabel(d.periode)}',
        sheet: 'Per Seksi',
        headers: ['Seksi', 'Saldo Awal', 'Masuk', 'Keluar', 'Saldo Akhir', 'Terima Salur*', 'Disalurkan*'],
        rows: [
          for (final s in d.seksi)
            [s.nama, s.saldoAwal, s.masuk, s.keluar, s.saldoAkhir, s.terimaSalur, s.salurKeluar]
        ],
        footer: [
          'TOTAL', d.saldoAwal, d.iuran + d.masukLain, d.keluar, d.saldoAkhir,
          d.seksi.fold<int>(0, (a, s) => a + s.terimaSalur),
          d.seksi.fold<int>(0, (a, s) => a + s.salurKeluar)
        ],
        info: [
          ['*Terima Salur', 'sudah termasuk kolom Masuk'],
          ['*Disalurkan', 'sudah termasuk kolom Keluar'],
        ],
        money: {1, 2, 3, 4, 5, 6},
        widths: {0: 2.4},
        barTitle: 'Saldo akhir per seksi',
        bars: [
          for (final s in d.seksi)
            RBar(s.nama, s.saldoAkhir.toDouble(), s.warna)
        ],
      );

  static List<RSection> seksiDetail(LaporanData d) {
    final out = <RSection>[];
    for (final s in d.seksi) {
      final trx = d.kasBulan.where((k) => (k.seksiId ?? 0) == s.id ||
          (s.id == 0 && !d.daftarSeksi.any((x) => x.id == k.seksiId)));
      final rows = <List<Object?>>[
        if (s.iuran != 0) ['-', 'Iuran warga bulan ini', s.iuran, 0],
        for (final k in trx)
          [
            tglLabel(k.tanggal),
            k.uraian,
            k.jenis == 'MASUK' ? k.jumlah : 0,
            k.jenis == 'KELUAR' ? k.jumlah : 0
          ],
      ];
      out.add(RSection(
        title: 'Seksi ${s.nama}   |   Saldo awal ${rupiah(s.saldoAwal)}   |   Saldo akhir ${rupiah(s.saldoAkhir)}',
        sheet: 'Seksi ${s.nama}',
        headers: ['Tanggal', 'Uraian', 'Masuk', 'Keluar'],
        rows: rows.isEmpty ? [['-', 'Tidak ada transaksi', 0, 0]] : rows,
        footer: ['TOTAL', '', s.masuk, s.keluar],
        money: {2, 3},
        widths: {0: 1.1, 1: 3.4},
        rapat: true,
      ));
    }
    return out;
  }

  /// Rekap total semua seksi (bagian bawah laporan per seksi).
  static RSection rekapSeksiSection(LaporanData d) => RSection(
        title: 'Rekap Total per Seksi ${periodeLabel(d.periode)}',
        sheet: 'Rekap Seksi',
        headers: ['Seksi', 'Saldo Awal', 'Masuk', 'Keluar', 'Saldo Akhir'],
        rows: [
          for (final s in d.seksi) [s.nama, s.saldoAwal, s.masuk, s.keluar, s.saldoAkhir]
        ],
        footer: ['TOTAL', d.saldoAwal, d.iuran + d.masukLain, d.keluar, d.saldoAkhir],
        money: {1, 2, 3, 4},
        widths: {0: 2.4},
        rapat: true,
      );

  /// Ringkasan 1 bulan: saldo awal, pemasukan, pengeluaran, saldo akhir tiap seksi.
  static RSection ringkasanSection(LaporanData d) => RSection(
        title: 'Rekap Ringkasan ${periodeLabel(d.periode)}',
        sheet: 'Ringkasan Seksi',
        info: [
          ['Total saldo awal', rupiah(d.saldoAwal)],
          ['Total pemasukan', rupiah(d.iuran + d.masukLain)],
          ['Total pengeluaran', rupiah(d.keluar)],
          ['Total saldo akhir', rupiah(d.saldoAkhir)],
        ],
        headers: ['Seksi', 'Saldo Awal', 'Pemasukan', 'Pengeluaran', 'Saldo Akhir'],
        rows: [
          for (final s in d.seksi) [s.nama, s.saldoAwal, s.masuk, s.keluar, s.saldoAkhir]
        ],
        footer: ['TOTAL', d.saldoAwal, d.iuran + d.masukLain, d.keluar, d.saldoAkhir],
        money: {1, 2, 3, 4},
        widths: {0: 2.4},
        barTitle: 'Saldo akhir per seksi',
        bars: [for (final s in d.seksi) RBar(s.nama, s.saldoAkhir.toDouble(), s.warna)],
      );

  /// Saldo akhir tiap seksi per bulan, Januari s.d. bulan terpilih.
  static RSection ringkasanTahunSection(LaporanData d) {
    final nama = [for (final s in d.seksi) s.nama];
    final rows = <List<Object?>>[];
    for (var i = 0; i < d.rekapTahun.length; i++) {
      final bulan = d.rekapTahun[i];
      final nilai = <int>[
        for (final s in d.seksi)
          bulan.where((x) => x.id == s.id).fold<int>(0, (a, x) => a + x.saldoAkhir)
      ];
      if (!d.bulanTercatat(i + 1)) {
        rows.add([namaBulan[i], for (var k = 0; k <= nilai.length; k++) '']);
        continue;
      }
      rows.add([namaBulan[i], ...nilai, nilai.fold<int>(0, (a, b) => a + b)]);
    }
    return RSection(
      title: 'Saldo Akhir per Bulan ${d.tahun}',
      sheet: 'Saldo per Bulan',
      headers: ['Bulan', ...nama, 'Total'],
      rows: rows,
      money: {for (var i = 1; i <= nama.length + 1; i++) i},
      widths: {0: 1.3},
    );
  }

  static RSection rincianSection(LaporanData d) {
    final rows = <List<Object?>>[];
    var total = 0;
    final ids = <int>{...d.perRincian.keys, ...d.warga.komponen.map((k) => k.id!)};
    for (final id in ids) {
      final v = d.perRincian[id] ?? 0;
      total += v;
      String tujuan = '-';
      String jenis = '-';
      for (final k in d.warga.komponen) {
        if (k.id == id) {
          tujuan = d.namaSeksi(k.seksiId);
          jenis = k.opsional ? 'Opsional' : 'Wajib';
        }
      }
      final peserta = d.warga.komponen.any((k) => k.id == id && k.opsional)
          ? d.warga.rumah.where((r) => r.ikut?.contains(id) ?? false).length
          : null;
      rows.add([d.namaRincian(id), jenis, peserta == null ? 'semua' : '$peserta rumah', tujuan, v]);
    }
    return RSection(
      title: 'Pemasukan per Rincian ${periodeLabel(d.periode)}',
      sheet: 'Per Rincian',
      headers: ['Rincian', 'Jenis', 'Peserta', 'Seksi (sesuai rincian)', 'Jumlah'],
      rows: rows,
      footer: ['TOTAL', '', '', '', total],
      money: {4},
      widths: {0: 2, 3: 2},
      barTitle: 'Pemasukan per rincian',
      bars: [
        for (final r in rows)
          if ((r[4] as int) > 0) RBar(r[0] as String, (r[4] as int).toDouble(), 0xFF00897B)
      ],
    );
  }

  static RSection penyaluranSection(LaporanData d) => RSection(
        title: 'Penyaluran Kas ${periodeLabel(d.periode)}',
        sheet: 'Penyaluran',
        info: [
          ['Total disalurkan', rupiah(d.totalSalur)],
        ],
        headers: ['Tanggal', 'Dari', 'Ke Seksi', 'Jumlah', 'Keterangan'],
        rows: [
          for (final t in d.transferBulan)
            [tglLabel(t.tanggal), d.namaSeksi(t.dariSeksi), d.namaSeksi(t.keSeksi), t.jumlah, t.keterangan]
        ],
        footer: ['TOTAL', '', '', d.totalSalur, ''],
        money: {3},
        widths: {1: 1.8, 2: 1.8, 4: 2.2},
      );

  static RSection statusSection(LaporanData d) {
    final w = d.warga;
    var l = 0, k = 0, b = 0, total = 0, nunggak = 0;
    final rows = <List<Object?>>[];
    var no = 1;
    for (final r in w.rumah) {
      final st = w.statusOf(r, d.periode);
      if (st == StatusBayar.lunas) l++;
      if (st == StatusBayar.sebagian) k++;
      if (st == StatusBayar.belum) b++;
      final bayar = w.diterimaOf(r, d.periode); // uang real diterima bulan ini
      final tg = w.tunggakanOf(r).jumlah;
      total += bayar;
      nunggak += tg;
      rows.add([
        no++,
        r.judul,
        r.namaGabung,
        r.kontrak ? 'K' : 'A',
        bayar,
        tg == 0 ? '' : tg,
      ]);
    }
    return RSection(
      title: 'Status Iuran ${periodeLabel(d.periode)}   |   Lunas $l   |   Kurang $k   |   Belum $b',
      sheet: 'Status Iuran',
      info: [
        ['Keterangan', 'St: A = asli, K = kontrak. Diterima = uang masuk bulan ini (termasuk tunggakan). Ngk = nunggak (bulan)'],
      ],
      headers: ['No', 'Rumah', 'Nama Warga', 'St', 'Diterima', 'Ngk'],
      rows: rows,
      footer: ['', 'TOTAL', 'Total diterima ${periodeLabel(d.periode)}', '', total, nunggak == 0 ? '' : nunggak],
      money: {4},
      widths: {0: 0.45, 1: 0.75, 2: 2.6, 3: 0.35, 4: 1.0, 5: 0.45},
      duaKolom: true,
    );
  }

  static RSection tunggakanSection(LaporanData d) {
    final w = d.warga;
    final list = w.rumah.where((r) => w.tunggakanOf(r).jumlah > 0).toList()
      ..sort((a, b) => w.tunggakanOf(b).nominal.compareTo(w.tunggakanOf(a).nominal));
    var no = 1;
    var total = 0;
    final rows = <List<Object?>>[];
    for (final r in list) {
      final t = w.tunggakanOf(r);
      total += t.nominal;
      rows.add([
        no++,
        r.judul,
        r.namaGabung,
        r.statusLabel,
        t.bulan.map(periodePendek).join(', '),
        t.jumlah,
        t.nominal,
      ]);
    }
    return RSection(
      title: 'Tunggakan Iuran',
      sheet: 'Tunggakan',
      info: [
        ['Rumah menunggak', '${list.length} rumah'],
        ['Total tunggakan', rupiah(total)],
      ],
      headers: ['No', 'Rumah', 'Nama Warga', 'Status', 'Bulan', 'Jml Bln', 'Nominal'],
      rows: rows,
      footer: ['', 'TOTAL', '', '', '', '', total],
      money: {6},
      widths: {0: 0.5, 2: 2.5, 4: 3},
      barTitle: '10 tunggakan terbesar',
      bars: [
        for (final r in list.take(10))
          RBar(r.judul, w.tunggakanOf(r).nominal.toDouble(), 0xFFC62828)
      ],
    );
  }

  static RSection kasSection(LaporanData d) {
    final rows = <List<Object?>>[];
    var tm = 0, tk = 0;
    final perSeksi = <int, int>{};
    for (final k in d.kasBulan) {
      if (k.jenis == 'MASUK') {
        tm += k.jumlah;
      } else {
        tk += k.jumlah;
        perSeksi[k.seksiId ?? 0] = (perSeksi[k.seksiId ?? 0] ?? 0) + k.jumlah;
      }
      rows.add([
        tglLabel(k.tanggal),
        d.namaSeksi(k.seksiId),
        k.uraian,
        k.jenis == 'MASUK' ? 'Masuk' : 'Keluar',
        k.jumlah,
        k.keterangan,
      ]);
    }
    return RSection(
      title: 'Transaksi Kas ${periodeLabel(d.periode)}',
      sheet: 'Pengeluaran',
      info: [
        ['Total pengeluaran', rupiah(tk)],
        ['Total pemasukan lain', rupiah(tm)],
      ],
      headers: ['Tanggal', 'Seksi', 'Uraian', 'Jenis', 'Jumlah', 'Keterangan'],
      rows: rows,
      money: {4},
      widths: {2: 3, 5: 2},
      barTitle: 'Pengeluaran per seksi',
      bars: [
        for (final e in perSeksi.entries)
          RBar(d.namaSeksi(e.key), e.value.toDouble(), d.warnaSeksi(e.key))
      ],
    );
  }

  static RSection keluarTahunSection(LaporanData d) {
    final ids = <int>{for (final s in d.daftarSeksi) s.id!};
    final mat = <int, List<int>>{};
    for (final k in d.keluarSetahun) {
      final sid = ids.contains(k.seksiId) ? k.seksiId! : 0;
      final b = int.tryParse(k.tanggal.substring(5, 7)) ?? 1;
      mat.putIfAbsent(sid, () => List<int>.filled(12, 0))[b - 1] += k.jumlah;
    }
    final rows = <List<Object?>>[];
    final tot = List<int>.filled(12, 0);
    for (final s in [...d.daftarSeksi.map((e) => e.id!), if (mat.containsKey(0)) 0]) {
      final v = mat[s] ?? List<int>.filled(12, 0);
      for (var i = 0; i < 12; i++) {
        tot[i] += v[i];
      }
      rows.add([d.namaSeksi(s == 0 ? null : s), ...v, v.fold<int>(0, (a, b) => a + b)]);
    }
    return RSection(
      title: 'Pengeluaran per Seksi Tahun ${d.tahun}',
      sheet: 'Keluar ${d.tahun}',
      headers: ['Seksi', ...bulanPendek, 'Total'],
      rows: rows,
      footer: ['TOTAL', ...tot, tot.fold<int>(0, (a, b) => a + b)],
      money: {for (var i = 1; i <= 13; i++) i},
      widths: {0: 2.2, 13: 1.4},
    );
  }

  static RSection tahunanSection(LaporanData d) {
    final w = d.warga;
    final rows = <List<Object?>>[];
    final tot = List<int>.filled(12, 0);
    var no = 1;
    for (final r in w.rumah) {
      final paid = w.paidOf(r);
      final v = [
        for (var m = 1; m <= 12; m++) paid[periodeKey(d.tahun, m)] ?? 0
      ];
      for (var i = 0; i < 12; i++) {
        tot[i] += v[i];
      }
      rows.add([
        no++,
        r.judul,
        r.namaGabung,
        r.kontrak ? 'K' : 'A',
        for (var i = 0; i < 12; i++) (d.bulanTercatat(i + 1) || v[i] != 0) ? v[i] : '',
        v.fold<int>(0, (a, b) => a + b),
        w.tunggakanOf(r).nominal,
      ]);
    }
    return RSection(
      title: 'Pembayaran Iuran per Rumah Tahun ${d.tahun}',
      sheet: 'Tahunan ${d.tahun}',
      info: [
        ['St', 'A = warga asli, K = kontrak'],
        ['Angka', 'jumlah dibayar per bulan'],
      ],
      headers: ['No', 'Rumah', 'Nama', 'St', ...bulanPendek, 'Total', 'Tunggakan'],
      rows: rows,
      footer: [
        '', 'TOTAL', '', '',
        for (var i = 0; i < 12; i++) (d.bulanTercatat(i + 1) || tot[i] != 0) ? tot[i] : '',
        tot.fold<int>(0, (a, b) => a + b), w.totalTunggakan
      ],
      money: {for (var i = 4; i <= 17; i++) i},
      widths: {0: 0.5, 1: 0.9, 2: 2.6, 3: 0.4, 16: 1.2, 17: 1.2},
    );
  }

  static RSection wargaSection(LaporanData d) {
    final w = d.warga;
    var no = 1;
    return RSection(
      title: 'Data Warga',
      sheet: 'Data Warga',
      headers: ['No', 'No Rumah', 'Blok', 'Nama 1', 'Nama 2', 'Nama 3', 'Status', 'No HP', 'Mulai', 'Iuran/bln'],
      rows: [
        for (final r in w.rumah)
          [
            no++,
            r.noRumah,
            r.blok,
            r.namaIsi.isNotEmpty ? r.namaIsi[0] : '',
            r.namaIsi.length > 1 ? r.namaIsi[1] : '',
            r.namaIsi.length > 2 ? r.namaIsi[2] : '',
            r.statusLengkap,
            r.hp,
            Hitung.mulai(r, w.mulaiDefault),
            w.tarifOf(r),
          ]
      ],
      money: {9},
      widths: {0: 0.5, 3: 2, 4: 2, 5: 2},
    );
  }
}
