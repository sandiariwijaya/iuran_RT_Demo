final RegExp _reSuffix = RegExp(r'^(.+)-(\d+)$');

/// "F3-2" -> "F3" ; "F3" -> "F3". Akhiran -angka dipakai untuk penghuni/KK
/// tambahan di alamat rumah yang sama.
String nomorDasar(String no) {
  final m = _reSuffix.firstMatch(no.trim());
  return m == null ? no.trim() : m.group(1)!;
}

class Rumah {
  final int? id;
  String noRumah;
  String blok;
  String status; // ASLI / KONTRAK
  String hp;
  String keterangan;
  String? mulai; // YYYY-MM, null = ikut pengaturan
  List<String> nama;
  /// id rincian OPSIONAL yang diikuti rumah ini (mis. arisan).
  /// null = tidak diubah saat disimpan (dipakai saat import Excel tanpa kolom ini).
  Set<int>? ikut;
  /// Pengecualian: tidak membayar iuran wajib (rincian opsional seperti arisan tetap bisa diikuti)
  bool bebas;

  Rumah({
    this.id,
    required this.noRumah,
    this.blok = '',
    this.status = 'ASLI',
    this.hp = '',
    this.keterangan = '',
    this.mulai,
    List<String>? nama,
    this.ikut,
    this.bebas = false,
  }) : nama = nama ?? <String>[];

  bool get kontrak => status == 'KONTRAK';
  /// Nomor rumah tanpa akhiran penghuni (F3-2 -> F3)
  String get dasar => nomorDasar(noRumah);
  /// Kunci alamat fisik: rumah dengan kunci sama = satu kotak di peta.
  String get kunciAlamat => '${blok.trim().toLowerCase()}|${dasar.toLowerCase()}';
  String get statusLabel => kontrak ? 'Kontrak' : 'Asli';
  String get statusLengkap => bebas ? '$statusLabel (Bebas iuran)' : statusLabel;
  List<String> get namaIsi => nama.where((e) => e.trim().isNotEmpty).toList();
  String get namaGabung => namaIsi.join(', ');
  String get judul => blok.isEmpty ? noRumah : '$blok-$noRumah';

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'no_rumah': noRumah,
        'blok': blok,
        'status': status,
        'hp': hp,
        'keterangan': keterangan,
        'mulai': (mulai == null || mulai!.isEmpty) ? null : mulai,
        'bebas': bebas ? 1 : 0,
      };

  factory Rumah.fromMap(Map<String, Object?> m, [List<String>? nama, Set<int>? ikut]) => Rumah(
        id: m['id'] as int?,
        noRumah: (m['no_rumah'] ?? '').toString(),
        blok: (m['blok'] ?? '').toString(),
        status: (m['status'] ?? 'ASLI').toString(),
        hp: (m['hp'] ?? '').toString(),
        keterangan: (m['keterangan'] ?? '').toString(),
        mulai: m['mulai'] as String?,
        bebas: ((m['bebas'] as int?) ?? 0) == 1,
        nama: nama,
        ikut: ikut,
      );
}

class Seksi {
  final int? id;
  String nama;
  String pj;
  int warna;
  int saldoAwal; // saldo seksi sebelum memakai aplikasi
  Seksi({this.id, required this.nama, this.pj = '', this.warna = 0xFF1565C0, this.saldoAwal = 0});

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'nama': nama,
        'pj': pj,
        'warna': warna,
        'saldo_awal': saldoAwal,
      };
  factory Seksi.fromMap(Map<String, Object?> m) => Seksi(
        id: m['id'] as int?,
        nama: (m['nama'] ?? '').toString(),
        pj: (m['pj'] ?? '').toString(),
        warna: (m['warna'] as int?) ?? 0xFF1565C0,
        saldoAwal: (m['saldo_awal'] as int?) ?? 0,
      );
}

class Komponen {
  final int? id;
  String nama;
  int nominalAsli;
  int nominalKontrak;
  int? seksiId;
  int urut;
  bool opsional; // true = warga boleh ikut / tidak (mis. arisan)
  Komponen({
    this.id,
    required this.nama,
    this.nominalAsli = 0,
    this.nominalKontrak = 0,
    this.seksiId,
    this.urut = 0,
    this.opsional = false,
  });

  int nominal(String status) =>
      status == 'KONTRAK' ? nominalKontrak : nominalAsli;

  /// Rincian ini ditagihkan ke rumah [r]?
  bool berlaku(Rumah r) => opsional ? (r.ikut?.contains(id) ?? false) : !r.bebas;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'nama': nama,
        'nominal_asli': nominalAsli,
        'nominal_kontrak': nominalKontrak,
        'seksi_id': seksiId,
        'urut': urut,
        'opsional': opsional ? 1 : 0,
      };
  factory Komponen.fromMap(Map<String, Object?> m) => Komponen(
        id: m['id'] as int?,
        nama: (m['nama'] ?? '').toString(),
        nominalAsli: (m['nominal_asli'] as int?) ?? 0,
        nominalKontrak: (m['nominal_kontrak'] as int?) ?? 0,
        seksiId: m['seksi_id'] as int?,
        urut: (m['urut'] as int?) ?? 0,
        opsional: ((m['opsional'] as int?) ?? 0) == 1,
      );
}

/// Catatan warga yang sudah mendapat arisan.
class ArisanDapat {
  final int? id;
  final int komponenId;
  final int rumahId;
  final int putaran;
  final String periode; // bulan dapat (YYYY-MM)
  final String tanggal;
  final int jumlah;
  final String keterangan;
  final int? kasId;
  ArisanDapat({
    this.id,
    required this.komponenId,
    required this.rumahId,
    this.putaran = 1,
    required this.periode,
    required this.tanggal,
    this.jumlah = 0,
    this.keterangan = '',
    this.kasId,
  });
  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'komponen_id': komponenId,
        'rumah_id': rumahId,
        'putaran': putaran,
        'periode': periode,
        'tanggal': tanggal,
        'jumlah': jumlah,
        'keterangan': keterangan,
        'kas_id': kasId,
      };
  factory ArisanDapat.fromMap(Map<String, Object?> m) => ArisanDapat(
        id: m['id'] as int?,
        komponenId: (m['komponen_id'] as int?) ?? 0,
        rumahId: (m['rumah_id'] as int?) ?? 0,
        putaran: (m['putaran'] as int?) ?? 1,
        periode: (m['periode'] ?? '').toString(),
        tanggal: (m['tanggal'] ?? '').toString(),
        jumlah: (m['jumlah'] as int?) ?? 0,
        keterangan: (m['keterangan'] ?? '').toString(),
        kasId: m['kas_id'] as int?,
      );
}

/// Penyaluran uang dari bendahara (atau seksi lain) ke seksi, nilai bebas.
class Transfer {
  final int? id;
  String tanggal;
  int? dariSeksi;
  int? keSeksi;
  int jumlah;
  String keterangan;
  Transfer({
    this.id,
    required this.tanggal,
    this.dariSeksi,
    this.keSeksi,
    required this.jumlah,
    this.keterangan = '',
  });
  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'tanggal': tanggal,
        'dari_seksi': dariSeksi,
        'ke_seksi': keSeksi,
        'jumlah': jumlah,
        'keterangan': keterangan,
      };
  factory Transfer.fromMap(Map<String, Object?> m) => Transfer(
        id: m['id'] as int?,
        tanggal: (m['tanggal'] ?? '').toString(),
        dariSeksi: m['dari_seksi'] as int?,
        keSeksi: m['ke_seksi'] as int?,
        jumlah: (m['jumlah'] as int?) ?? 0,
        keterangan: (m['keterangan'] ?? '').toString(),
      );
}

class Bayar {
  final int? id;
  int rumahId;
  String periode;
  String tanggal;
  int jumlah;
  String catatan;
  String petugas;
  Bayar({
    this.id,
    required this.rumahId,
    required this.periode,
    required this.tanggal,
    required this.jumlah,
    this.catatan = '',
    this.petugas = '',
  });
  factory Bayar.fromMap(Map<String, Object?> m) => Bayar(
        id: m['id'] as int?,
        rumahId: (m['rumah_id'] as int?) ?? 0,
        periode: (m['periode'] ?? '').toString(),
        tanggal: (m['tanggal'] ?? '').toString(),
        jumlah: (m['jumlah'] as int?) ?? 0,
        catatan: (m['catatan'] ?? '').toString(),
        petugas: (m['petugas'] ?? '').toString(),
      );
}

class Kas {
  final int? id;
  String tanggal;
  String jenis; // KELUAR / MASUK
  int? seksiId;
  String uraian;
  int jumlah;
  String keterangan;
  Kas({
    this.id,
    required this.tanggal,
    this.jenis = 'KELUAR',
    this.seksiId,
    required this.uraian,
    required this.jumlah,
    this.keterangan = '',
  });
  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'tanggal': tanggal,
        'jenis': jenis,
        'seksi_id': seksiId,
        'uraian': uraian,
        'jumlah': jumlah,
        'keterangan': keterangan,
      };
  factory Kas.fromMap(Map<String, Object?> m) => Kas(
        id: m['id'] as int?,
        tanggal: (m['tanggal'] ?? '').toString(),
        jenis: (m['jenis'] ?? 'KELUAR').toString(),
        seksiId: m['seksi_id'] as int?,
        uraian: (m['uraian'] ?? '').toString(),
        jumlah: (m['jumlah'] as int?) ?? 0,
        keterangan: (m['keterangan'] ?? '').toString(),
      );
}

class DenahCell {
  final int baris;
  final int kolom;
  final int? rumahId;
  final String? label;
  DenahCell(this.baris, this.kolom, this.rumahId, this.label);
}

class AppUser {
  final int? id;
  String username;
  String nama;
  String role; // admin / petugas
  AppUser(
      {this.id, required this.username, this.nama = '', this.role = 'petugas'});
  factory AppUser.fromMap(Map<String, Object?> m) => AppUser(
        id: m['id'] as int?,
        username: (m['username'] ?? '').toString(),
        nama: (m['nama'] ?? '').toString(),
        role: (m['role'] ?? 'petugas').toString(),
      );
}


/// Titik di peta lokasi: rumah (rumahId) atau fasilitas (masjid, balai, dll).
class TitikPeta {
  final int? id;
  String jenis;
  int? rumahId;
  String? label;
  double lat;
  double lng;

  TitikPeta({this.id, this.jenis = 'rumah', this.rumahId, this.label, required this.lat, required this.lng});

  factory TitikPeta.fromMap(Map<String, Object?> m) => TitikPeta(
        id: m['id'] as int?,
        jenis: (m['jenis'] as String?) ?? 'rumah',
        rumahId: m['rumah_id'] as int?,
        label: m['label'] as String?,
        lat: (m['lat'] as num).toDouble(),
        lng: (m['lng'] as num).toDouble(),
      );

  Map<String, Object?> toMap() =>
      {'id': id, 'jenis': jenis, 'rumah_id': rumahId, 'label': label, 'lat': lat, 'lng': lng};
}
