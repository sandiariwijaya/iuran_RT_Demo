import '../db/repo.dart';
import '../models.dart';
import '../utils/format.dart';

enum StatusBayar { lunas, sebagian, belum, belumWajib, bebas }

class Tunggakan {
  final List<String> bulan;
  final int nominal;
  const Tunggakan(this.bulan, this.nominal);
  int get jumlah => bulan.length;
  static const kosong = Tunggakan(<String>[], 0);
}

class Hitung {
  /// Iuran per bulan rumah [r]: rincian wajib + rincian opsional yang diikuti.
  static int tarif(Rumah r, List<Komponen> k) => k
      .where((x) => x.berlaku(r))
      .fold<int>(0, (a, x) => a + x.nominal(r.status));

  static String mulai(Rumah r, String def) =>
      (r.mulai != null && validPeriode(r.mulai!)) ? r.mulai! : def;

  static StatusBayar status(Rumah r, int tarif, Map<String, int> paid,
      String periode, String def) {
    if (tarif <= 0) return StatusBayar.bebas;
    final p = paid[periode] ?? 0;
    if (p >= tarif) return StatusBayar.lunas;
    if (p > 0) return StatusBayar.sebagian;
    if (periode.compareTo(mulai(r, def)) < 0) return StatusBayar.belumWajib;
    return StatusBayar.belum;
  }

  /// Tunggakan dihitung dari bulan mulai iuran sampai BULAN LALU.
  /// Bulan berjalan yang belum dibayar tidak dihitung tunggakan.
  static Tunggakan tunggakan(
      Rumah r, int tarif, Map<String, int> paid, String def) {
    if (tarif <= 0) return Tunggakan.kosong;
    final akhir = geserPeriode(nowPeriode(), -1);
    final awal = mulai(r, def);
    if (awal.compareTo(akhir) > 0) return Tunggakan.kosong;
    final bulan = <String>[];
    var nominal = 0;
    for (final m in periodeRange(awal, akhir)) {
      final p = paid[m] ?? 0;
      if (p < tarif) {
        bulan.add(m);
        nominal += tarif - p;
      }
    }
    return Tunggakan(bulan, nominal);
  }

  /// Seksi bendahara: yang dipilih di pengaturan, kalau tidak ada → seksi pertama.
  static int? idBendahara(List<Seksi> seksi, int? pilihan) {
    if (seksi.any((x) => x.id == pilihan)) return pilihan;
    return seksi.isEmpty ? null : seksi.first.id;
  }

  static String statusLabel(StatusBayar s) => switch (s) {
        StatusBayar.lunas => 'Lunas',
        StatusBayar.sebagian => 'Kurang',
        StatusBayar.belum => 'Belum',
        StatusBayar.belumWajib => '-',
        StatusBayar.bebas => 'Bebas',
      };
}

/// Pengelompokan rumah per alamat fisik (F3-1, F3-2 → alamat F3).
class Alamat {
  static Map<String, List<Rumah>> kelompok(List<Rumah> rumah) {
    final m = <String, List<Rumah>>{};
    for (final r in rumah) {
      m.putIfAbsent(r.kunciAlamat, () => []).add(r);
    }
    for (final g in m.values) {
      g.sort((a, b) => naturalCompare(a.noRumah, b.noRumah));
    }
    return m;
  }

  static String judul(List<Rumah> g) {
    if (g.length == 1) return g.first.judul;
    final r = g.first;
    return r.blok.isEmpty ? r.dasar : '${r.blok}-${r.dasar}';
  }

  /// Nama per penghuni (1 baris per orang/KK)
  static List<String> nama(List<Rumah> g) {
    if (g.length == 1) return g.first.namaIsi;
    return [
      for (final r in g) r.namaIsi.isEmpty ? r.noRumah : r.namaIsi.first,
    ];
  }

  /// Satu wakil per alamat, untuk dipilih di peta
  static Rumah wakil(List<Rumah> g) => g.length == 1
      ? g.first
      : Rumah(
          id: g.first.id,
          noRumah: g.first.dasar,
          blok: g.first.blok,
          status: g.first.status,
          nama: nama(g),
        );
}

/// Paket data warga + pembayaran, dipakai di denah, tabel, notifikasi, laporan.
class DataWarga {
  final List<Rumah> rumah;
  final List<Komponen> komponen;
  final Map<int, Map<String, int>> paid;
  final String mulaiDefault;
  /// uang diterima menurut tanggal bayar: rumah -> bulan terima -> periode tagihan -> jumlah
  final Map<int, Map<String, Map<String, int>>> diterima;
  final Map<int, int> tarif = {};
  final Map<int, Tunggakan> tunggakan = {};

  DataWarga(this.rumah, this.komponen, this.paid, this.mulaiDefault, {this.diterima = const {}}) {
    for (final r in rumah) {
      final t = Hitung.tarif(r, komponen);
      tarif[r.id!] = t;
      tunggakan[r.id!] =
          Hitung.tunggakan(r, t, paid[r.id!] ?? const {}, mulaiDefault);
    }
  }

  static Future<DataWarga> load(String mulaiDefault) async {
    final r = await Repo.rumahAll();
    final k = await Repo.komponen();
    final p = await Repo.paidMap();
    final t = await Repo.diterimaMap();
    return DataWarga(r, k, p, mulaiDefault, diterima: t);
  }

  Map<int, Rumah> get byId => {for (final r in rumah) r.id!: r};
  int tarifOf(Rumah r) => tarif[r.id!] ?? 0;
  Map<String, int> paidOf(Rumah r) => paid[r.id!] ?? const {};
  Tunggakan tunggakanOf(Rumah r) => tunggakan[r.id!] ?? Tunggakan.kosong;
  StatusBayar statusOf(Rumah r, String periode) =>
      Hitung.status(r, tarifOf(r), paidOf(r), periode, mulaiDefault);

  /// Uang REAL yang diterima dari rumah [r] pada bulan [bulan] (menurut tanggal bayar),
  /// termasuk pembayaran tunggakan / bulan lain.
  int diterimaOf(Rumah r, String bulan) =>
      (diterima[r.id!]?[bulan] ?? const <String, int>{}).values.fold<int>(0, (a, b) => a + b);

  /// Rincian uang diterima bulan [bulan] per periode tagihan (urut).
  Map<String, int> diterimaUntuk(Rumah r, String bulan) {
    final m = diterima[r.id!]?[bulan] ?? const <String, int>{};
    final k = m.keys.toList()..sort();
    return {for (final x in k) x: m[x]!};
  }

  int get jumlahWarga => rumah.fold<int>(0, (a, r) => a + r.namaIsi.length);
  int get totalTunggakan =>
      tunggakan.values.fold<int>(0, (a, t) => a + t.nominal);
  int get rumahNunggak => tunggakan.values.where((t) => t.jumlah > 0).length;
}

class RekapSeksi {
  final int id; // 0 = tanpa seksi
  final String nama;
  final int warna;
  int saldoAwal = 0;
  int iuran = 0;
  int masukLain = 0;
  int keluar = 0;
  int terimaSalur = 0; // info: menerima penyaluran dari bendahara (tidak menambah saldo)
  int salurKeluar = 0; // info: bagian dari [keluar] yang berupa penyaluran
  RekapSeksi(this.id, this.nama, this.warna);
  int get masuk => iuran + masukLain;
  int get saldoAkhir => saldoAwal + masuk - keluar;
  bool get kosong =>
      saldoAwal == 0 &&
      iuran == 0 &&
      masukLain == 0 &&
      keluar == 0 &&
      terimaSalur == 0 &&
      salurKeluar == 0;
}

class Rekap {
  static Future<List<RekapSeksi>> perSeksi(String periode) async {
    final seksi = await Repo.seksi();
    final map = <int, RekapSeksi>{
      for (final s in seksi) s.id!: RekapSeksi(s.id!, s.nama, s.warna)..saldoAwal = s.saldoAwal
    };
    final lain = RekapSeksi(0, 'Tanpa Seksi', 0xFF9E9E9E);
    RekapSeksi ambil(int id) => map[id] ?? lain;

    final iuran = await Repo.iuranPerSeksi(periode);
    iuran.forEach((sid, v) {
      final r = ambil(sid);
      r.saldoAwal += v[0];
      r.iuran += v[1];
    });
    final kas = await Repo.kasPerSeksi(periode);
    kas.forEach((key, v) {
      final parts = key.split('|');
      final r = ambil(int.tryParse(parts[0]) ?? 0);
      if (parts[1] == 'MASUK') {
        r.saldoAwal += v[0];
        r.masukLain += v[1];
      } else {
        r.saldoAwal -= v[0];
        r.keluar += v[1];
      }
    });
    // Penyaluran sudah tercatat sebagai PENGELUARAN kas asal (lihat Repo.saveTransfer).
    // Di sini hanya dicatat sebagai info (tidak mengubah saldo).
    final tr = await Repo.transferPerSeksi(periode);
    tr.forEach((key, v) {
      final parts = key.split('|');
      final r = map[int.tryParse(parts[0]) ?? 0];
      if (r == null) return;
      if (parts[1] == 'masuk') {
        r.terimaSalur += v[1];
      } else {
        r.salurKeluar += v[1];
      }
    });
    final list = map.values.toList();
    if (!lain.kosong) list.add(lain);
    return list;
  }
}

class LaporanData {
  final String periode;
  final List<RekapSeksi> seksi;
  final List<int> iuranTahun;
  final List<int> masukLainTahun;
  final List<int> keluarTahun;
  final DataWarga warga;
  final List<Kas> kasBulan;
  final List<Kas> keluarSetahun;
  final List<Seksi> daftarSeksi;
  final List<Transfer> transferBulan;
  final Map<int, int> perRincian; // komponen_id -> iuran masuk bulan ini
  final List<List<RekapSeksi>> rekapTahun; // [Jan..bulan terpilih] rekap per seksi
  /// Periode mulai pencatatan ('yyyy-MM'); bulan sebelumnya dikosongkan di tabel per bulan.
  final String mulaiCatat;

  LaporanData(this.periode, this.seksi, this.iuranTahun, this.masukLainTahun,
      this.keluarTahun, this.warga, this.kasBulan, this.keluarSetahun,
      this.daftarSeksi,
      {this.transferBulan = const [],
      this.perRincian = const {},
      this.rekapTahun = const [],
      this.mulaiCatat = '0000-00'});

  /// true jika bulan ke-[m] (1..12) tahun laporan sudah masuk masa pencatatan.
  bool bulanTercatat(int m) => periodeKey(tahun, m).compareTo(mulaiCatat) >= 0;

  int get totalSalur => transferBulan.fold<int>(0, (a, t) => a + t.jumlah);

  String namaRincian(int id) {
    for (final k in warga.komponen) {
      if (k.id == id) return k.nama;
    }
    return 'Tanpa rincian';
  }

  int get tahun => periodeTahun(periode);
  int get saldoAwal => seksi.fold<int>(0, (a, s) => a + s.saldoAwal);
  int get iuran => seksi.fold<int>(0, (a, s) => a + s.iuran);
  int get masukLain => seksi.fold<int>(0, (a, s) => a + s.masukLain);
  int get keluar => seksi.fold<int>(0, (a, s) => a + s.keluar);
  int get saldoAkhir => saldoAwal + iuran + masukLain - keluar;

  String namaSeksi(int? id) {
    for (final s in daftarSeksi) {
      if (s.id == id) return s.nama;
    }
    return 'Tanpa Seksi';
  }

  int warnaSeksi(int? id) {
    for (final s in daftarSeksi) {
      if (s.id == id) return s.warna;
    }
    return 0xFF9E9E9E;
  }

  static Future<LaporanData> load(String periode, String mulaiDefault) async {
    final th = periodeTahun(periode);
    // mulai pencatatan = bulan pertama ada transaksi; bila belum ada, pakai "mulai iuran".
    var mulai = await Repo.periodePertama() ?? mulaiDefault;
    if (mulai.compareTo(periode) > 0) mulai = periode; // bulan terpilih selalu tampil
    return LaporanData(
      periode,
      await Rekap.perSeksi(periode),
      await Repo.iuranBulanan(th),
      await Repo.kasBulanan(th, 'MASUK'),
      await Repo.kasBulanan(th, 'KELUAR'),
      await DataWarga.load(mulaiDefault),
      await Repo.kasBulan(periode),
      await Repo.kasTahun(th, jenis: 'KELUAR'),
      await Repo.seksi(),
      transferBulan: await Repo.transferBulan(periode),
      perRincian: await Repo.iuranPerRincian(periode),
      rekapTahun: [
        for (var m = 1; m <= periodeBulan(periode); m++) await Rekap.perSeksi(periodeKey(th, m))
      ],
      mulaiCatat: mulai,
    );
  }
}
