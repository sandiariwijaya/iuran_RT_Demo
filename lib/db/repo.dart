import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models.dart';
import '../utils/format.dart';

String hashPwd(String s) => sha256.convert(utf8.encode('iuranrt::$s')).toString();

int _i(Object? v) => (v as num?)?.toInt() ?? 0;

class Repo {
  static Database? _db;
  static const tables = [
    'rumah', 'warga', 'denah', 'seksi', 'komponen',
    'bayar', 'bayar_detail', 'kas', 'users',
    'rumah_komponen', 'transfer', 'arisan_dapat', 'peta'
  ];

  static Future<Database> get db async {
    _db ??= await _open();
    return _db!;
  }

  static Future<Database> _open() async {
    final path = p.join(await getDatabasesPath(), 'iuran_rt.db');
    return openDatabase(
      path,
      version: 7,
      onCreate: (d, v) async {
        await _schema(d);
        await _v2(d);
        await _v3(d);
        await _v4(d);
        await _v5(d);
        await _v6(d);
        await _v7(d);
        await _seed(d);
      },
      onUpgrade: (d, lama, baru) async {
        if (lama < 2) await _v2(d);
        if (lama < 3) await _v3(d);
        if (lama < 4) await _v4(d);
        if (lama < 5) await _v5(d);
        if (lama < 6) await _v6(d);
        if (lama < 7) await _v7(d);
      },
    );
  }

  /// Versi 5: saldo awal seksi + penyaluran kas dicatat sebagai pengeluaran
  static Future<void> _v5(Database d) async {
    await d.execute('ALTER TABLE seksi ADD COLUMN saldo_awal INTEGER DEFAULT 0');
    await d.execute('ALTER TABLE transfer ADD COLUMN kas_id INTEGER');
    // penyaluran lama → buat catatan pengeluarannya
    final lama = await d.query('transfer');
    for (final t in lama) {
      final kasId = await d.insert('kas', await _kasDariTransfer(d, Transfer.fromMap(t)));
      await d.update('transfer', {'kas_id': kasId}, where: 'id=?', whereArgs: [t['id']]);
    }
  }

  /// Versi 6: penyaluran juga dicatat sebagai PENERIMAAN seksi tujuan
  static Future<void> _v6(Database d) async {
    await d.execute('ALTER TABLE transfer ADD COLUMN kas_masuk_id INTEGER');
    await _lengkapiTransfer(d);
  }

  /// Versi 7: peta lokasi (titik rumah & fasilitas dengan koordinat)
  static Future<void> _v7(DatabaseExecutor d) async {
    await d.execute('''CREATE TABLE IF NOT EXISTS peta(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      jenis TEXT NOT NULL DEFAULT 'rumah',
      rumah_id INTEGER,
      label TEXT,
      lat REAL NOT NULL,
      lng REAL NOT NULL)''');
  }

  /// Pastikan setiap penyaluran punya 2 catatan kas:
  /// KELUAR di kas asal (bendahara) dan MASUK di seksi tujuan.
  static Future<void> _lengkapiTransfer(DatabaseExecutor d) async {
    final rows = await d.query('transfer', where: 'kas_id IS NULL OR kas_masuk_id IS NULL');
    for (final r in rows) {
      final t = Transfer.fromMap(r);
      final ubah = <String, Object?>{};
      if (r['kas_id'] == null) ubah['kas_id'] = await d.insert('kas', await _kasDariTransfer(d, t));
      if (r['kas_masuk_id'] == null) {
        ubah['kas_masuk_id'] = await d.insert('kas', await _kasMasukDariTransfer(d, t));
      }
      await d.update('transfer', ubah, where: 'id=?', whereArgs: [r['id']]);
    }
  }

  static Future<Map<String, Object?>> _kasMasukDariTransfer(DatabaseExecutor d, Transfer t) async {
    final s = await d.query('seksi', columns: ['nama'], where: 'id=?', whereArgs: [t.dariSeksi]);
    final dari = s.isEmpty ? 'bendahara' : s.first['nama'];
    return {
      'tanggal': t.tanggal,
      'jenis': 'MASUK',
      'seksi_id': t.keSeksi,
      'uraian': 'Terima penyaluran dari $dari',
      'jumlah': t.jumlah,
      'keterangan': t.keterangan,
    };
  }

  static Future<Map<String, Object?>> _kasDariTransfer(DatabaseExecutor d, Transfer t) async {
    final s = await d.query('seksi', columns: ['nama'], where: 'id=?', whereArgs: [t.keSeksi]);
    final ke = s.isEmpty ? 'seksi' : s.first['nama'];
    return {
      'tanggal': t.tanggal,
      'jenis': 'KELUAR',
      'seksi_id': t.dariSeksi,
      'uraian': 'Penyaluran ke $ke',
      'jumlah': t.jumlah,
      'keterangan': t.keterangan,
    };
  }

  /// Versi 4: warga pengecualian (bebas iuran wajib)
  static Future<void> _v4(Database d) async {
    await d.execute('ALTER TABLE rumah ADD COLUMN bebas INTEGER DEFAULT 0');
  }

  /// Versi 3: arisan (siapa yang sudah mendapat, per putaran)
  static Future<void> _v3(Database d) async {
    await d.execute('''CREATE TABLE IF NOT EXISTS arisan_dapat(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      komponen_id INTEGER NOT NULL,
      rumah_id INTEGER NOT NULL,
      putaran INTEGER NOT NULL DEFAULT 1,
      periode TEXT NOT NULL,
      tanggal TEXT NOT NULL,
      jumlah INTEGER NOT NULL DEFAULT 0,
      keterangan TEXT DEFAULT '',
      kas_id INTEGER)''');
  }

  /// Versi 2: rincian opsional (ikut/tidak) + penyaluran kas bendahara.
  static Future<void> _v2(Database d) async {
    await d.execute('ALTER TABLE komponen ADD COLUMN opsional INTEGER DEFAULT 0');
    await d.execute('''CREATE TABLE IF NOT EXISTS rumah_komponen(
      rumah_id INTEGER NOT NULL,
      komponen_id INTEGER NOT NULL,
      PRIMARY KEY(rumah_id, komponen_id))''');
    await d.execute('''CREATE TABLE IF NOT EXISTS transfer(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      tanggal TEXT NOT NULL,
      dari_seksi INTEGER,
      ke_seksi INTEGER,
      jumlah INTEGER NOT NULL,
      keterangan TEXT DEFAULT '')''');
  }

  static Future<void> _schema(Database d) async {
    await d.execute('''CREATE TABLE rumah(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      no_rumah TEXT NOT NULL UNIQUE,
      blok TEXT DEFAULT '',
      status TEXT DEFAULT 'ASLI',
      hp TEXT DEFAULT '',
      keterangan TEXT DEFAULT '',
      mulai TEXT)''');
    await d.execute('''CREATE TABLE warga(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      rumah_id INTEGER NOT NULL,
      nama TEXT NOT NULL,
      urut INTEGER DEFAULT 0)''');
    await d.execute('''CREATE TABLE denah(
      baris INTEGER NOT NULL,
      kolom INTEGER NOT NULL,
      rumah_id INTEGER,
      label TEXT,
      PRIMARY KEY(baris, kolom))''');
    await d.execute('''CREATE TABLE seksi(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      nama TEXT NOT NULL,
      pj TEXT DEFAULT '',
      warna INTEGER DEFAULT 4279592384)''');
    await d.execute('''CREATE TABLE komponen(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      nama TEXT NOT NULL,
      nominal_asli INTEGER DEFAULT 0,
      nominal_kontrak INTEGER DEFAULT 0,
      seksi_id INTEGER,
      urut INTEGER DEFAULT 0)''');
    await d.execute('''CREATE TABLE bayar(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      rumah_id INTEGER NOT NULL,
      periode TEXT NOT NULL,
      tanggal TEXT NOT NULL,
      jumlah INTEGER NOT NULL,
      catatan TEXT DEFAULT '',
      petugas TEXT DEFAULT '')''');
    await d.execute('''CREATE TABLE bayar_detail(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      bayar_id INTEGER NOT NULL,
      komponen_id INTEGER,
      seksi_id INTEGER,
      jumlah INTEGER NOT NULL)''');
    await d.execute('''CREATE TABLE kas(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      tanggal TEXT NOT NULL,
      jenis TEXT NOT NULL,
      seksi_id INTEGER,
      uraian TEXT NOT NULL,
      jumlah INTEGER NOT NULL,
      keterangan TEXT DEFAULT '')''');
    await d.execute('''CREATE TABLE users(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      username TEXT NOT NULL UNIQUE,
      password TEXT NOT NULL,
      nama TEXT DEFAULT '',
      role TEXT DEFAULT 'petugas')''');
    await d.execute('CREATE INDEX ix_warga ON warga(rumah_id)');
    await d.execute('CREATE INDEX ix_bayar_r ON bayar(rumah_id)');
    await d.execute('CREATE INDEX ix_bayar_p ON bayar(periode)');
    await d.execute('CREATE INDEX ix_bd ON bayar_detail(bayar_id)');
  }

  static Future<void> _seed(Database d) async {
    final s1 = await d.insert('seksi',
        {'nama': 'Kas RT (Bendahara)', 'pj': 'Bendahara', 'warna': 0xFF1565C0});
    final s2 = await d.insert(
        'seksi', {'nama': 'Kebersihan', 'pj': '', 'warna': 0xFF2E7D32});
    final s3 = await d.insert(
        'seksi', {'nama': 'Keamanan', 'pj': '', 'warna': 0xFFEF6C00});
    final s4 =
        await d.insert('seksi', {'nama': 'Sosial', 'pj': '', 'warna': 0xFF8E24AA});
    await d.insert('komponen', {
      'nama': 'Kas RT', 'nominal_asli': 10000, 'nominal_kontrak': 15000,
      'seksi_id': s1, 'urut': 1
    });
    await d.insert('komponen', {
      'nama': 'Sampah', 'nominal_asli': 15000, 'nominal_kontrak': 15000,
      'seksi_id': s2, 'urut': 2
    });
    await d.insert('komponen', {
      'nama': 'Keamanan / Ronda', 'nominal_asli': 10000,
      'nominal_kontrak': 10000, 'seksi_id': s3, 'urut': 3
    });
    await d.insert('komponen', {
      'nama': 'Dana Sosial', 'nominal_asli': 5000, 'nominal_kontrak': 5000,
      'seksi_id': s4, 'urut': 4
    });
    await d.insert('users', {
      'username': 'admin', 'password': hashPwd('admin'),
      'nama': 'Administrator', 'role': 'admin'
    });
  }

  // ---------------- USERS ----------------
  static Future<AppUser?> login(String u, String pw) async {
    final d = await db;
    final r = await d.query('users',
        where: 'lower(username)=? AND password=?',
        whereArgs: [u.toLowerCase(), hashPwd(pw)]);
    return r.isEmpty ? null : AppUser.fromMap(r.first);
  }

  static Future<List<AppUser>> users() async {
    final d = await db;
    return (await d.query('users', orderBy: 'username'))
        .map(AppUser.fromMap)
        .toList();
  }

  static Future<void> saveUser(AppUser u, String? password) async {
    final d = await db;
    final m = <String, Object?>{
      'username': u.username,
      'nama': u.nama,
      'role': u.role,
      if (password != null && password.isNotEmpty) 'password': hashPwd(password),
    };
    if (u.id == null) {
      m['password'] ??= hashPwd('1234');
      await d.insert('users', m);
    } else {
      await d.update('users', m, where: 'id=?', whereArgs: [u.id]);
    }
  }

  static Future<void> deleteUser(int id) async {
    final d = await db;
    await d.delete('users', where: 'id=?', whereArgs: [id]);
  }

  static Future<bool> cekPassword(int id, String pw) async {
    final d = await db;
    final r = await d.query('users',
        where: 'id=? AND password=?', whereArgs: [id, hashPwd(pw)]);
    return r.isNotEmpty;
  }

  // ---------------- RUMAH & WARGA ----------------
  static Future<List<Rumah>> rumahAll() async {
    final d = await db;
    final rs = await d.query('rumah');
    final ws = await d.query('warga', orderBy: 'rumah_id, urut, id');
    final map = <int, List<String>>{};
    for (final w in ws) {
      map.putIfAbsent(w['rumah_id'] as int, () => []).add(w['nama'] as String);
    }
    final ik = await d.query('rumah_komponen');
    final ikut = <int, Set<int>>{};
    for (final x in ik) {
      ikut.putIfAbsent(x['rumah_id'] as int, () => <int>{}).add(x['komponen_id'] as int);
    }
    final list = rs
        .map((r) => Rumah.fromMap(r, map[r['id']] ?? [], ikut[r['id']] ?? <int>{}))
        .toList();
    list.sort((a, b) {
      final c = naturalCompare(a.blok, b.blok);
      return c != 0 ? c : naturalCompare(a.noRumah, b.noRumah);
    });
    return list;
  }

  static Future<int> saveRumah(Rumah r) async {
    final d = await db;
    return d.transaction((t) async {
      int id;
      if (r.id == null) {
        id = await t.insert('rumah', r.toMap());
      } else {
        id = r.id!;
        await t.update('rumah', r.toMap(), where: 'id=?', whereArgs: [id]);
      }
      await t.delete('warga', where: 'rumah_id=?', whereArgs: [id]);
      var i = 0;
      for (final n in r.namaIsi) {
        await t.insert('warga', {'rumah_id': id, 'nama': n.trim(), 'urut': i++});
      }
      if (r.ikut != null) {
        await t.delete('rumah_komponen', where: 'rumah_id=?', whereArgs: [id]);
        for (final k in r.ikut!) {
          await t.insert('rumah_komponen', {'rumah_id': id, 'komponen_id': k});
        }
      }
      return id;
    });
  }

  /// Ikut / tidak ikut rincian opsional (mis. arisan)
  static Future<void> setIkut(int rumahId, int komponenId, bool ikut) async {
    final d = await db;
    await d.delete('rumah_komponen',
        where: 'rumah_id=? AND komponen_id=?', whereArgs: [rumahId, komponenId]);
    if (ikut) {
      await d.insert('rumah_komponen', {'rumah_id': rumahId, 'komponen_id': komponenId});
    }
  }

  /// Nomor untuk penghuni/KK tambahan di alamat [dasar].
  /// Jika rumah lama masih tanpa akhiran (F3), diganti jadi F3-1 dan yang baru F3-2.
  static Future<String> nomorTambahan(String dasar) async {
    final d = await db;
    final rows = await d.query('rumah', columns: ['id', 'no_rumah']);
    var maks = 0;
    int? polos;
    for (final r in rows) {
      final no = (r['no_rumah'] ?? '').toString();
      if (nomorDasar(no).toLowerCase() != dasar.toLowerCase()) continue;
      if (no.toLowerCase() == dasar.toLowerCase()) {
        polos = r['id'] as int;
        if (maks < 1) maks = 1;
      } else {
        final n = int.tryParse(no.substring(no.lastIndexOf('-') + 1)) ?? 0;
        if (n > maks) maks = n;
      }
    }
    if (polos != null) {
      var satu = '$dasar-1';
      if (rows.any((r) => (r['no_rumah'] ?? '').toString().toLowerCase() == satu.toLowerCase())) {
        satu = '$dasar-${maks + 1}';
        maks++;
      }
      await d.update('rumah', {'no_rumah': satu}, where: 'id=?', whereArgs: [polos]);
    }
    return '$dasar-${maks + 1}';
  }

  /// Pisahkan rumah dengan beberapa nama menjadi tagihan per orang:
  /// nama ke-1 tetap di data lama (riwayat bayar tetap), nama lain jadi data baru.
  static Future<List<String>> pisahRumah(Rumah r) async {
    final nama = r.namaIsi;
    if (nama.length < 2 || r.id == null) return [];
    final hasil = <String>[];
    final dasar = r.dasar;
    final d = await db;
    final ikut = (await d.query('rumah_komponen',
            where: 'rumah_id=?', whereArgs: [r.id]))
        .map((e) => e['komponen_id'] as int)
        .toSet();
    if (r.noRumah == dasar) {
      final no1 = await nomorTambahan(dasar); // mengubah data lama jadi -1
      // nomorTambahan mengembalikan nomor berikut (-2) dan mengganti yang lama → -1
      r.noRumah = '$dasar-1';
      hasil.add(r.noRumah);
      await saveRumah(Rumah(
          noRumah: no1, blok: r.blok, status: r.status, mulai: r.mulai,
          keterangan: r.keterangan, bebas: r.bebas, nama: [nama[1]], ikut: {...ikut}));
      hasil.add(no1);
    } else {
      hasil.add(r.noRumah);
      final no = await nomorTambahan(dasar);
      await saveRumah(Rumah(
          noRumah: no, blok: r.blok, status: r.status, mulai: r.mulai,
          keterangan: r.keterangan, bebas: r.bebas, nama: [nama[1]], ikut: {...ikut}));
      hasil.add(no);
    }
    for (var i = 2; i < nama.length; i++) {
      final no = await nomorTambahan(dasar);
      await saveRumah(Rumah(
          noRumah: no, blok: r.blok, status: r.status, mulai: r.mulai,
          keterangan: r.keterangan, bebas: r.bebas, nama: [nama[i]], ikut: {...ikut}));
      hasil.add(no);
    }
    // data lama hanya menyimpan nama pertama
    await d.update('rumah', {'no_rumah': r.noRumah}, where: 'id=?', whereArgs: [r.id]);
    await d.delete('warga', where: 'rumah_id=?', whereArgs: [r.id]);
    await d.insert('warga', {'rumah_id': r.id, 'nama': nama.first, 'urut': 0});
    return hasil;
  }

  static Future<void> gantiNomor(int id, String baru) async {
    final d = await db;
    await d.update('rumah', {'no_rumah': baru}, where: 'id=?', whereArgs: [id]);
  }

  /// Hapus penempatan peta untuk beberapa rumah (dipakai saat menempatkan satu alamat).
  static Future<void> hapusDenahRumah(List<int> ids) async {
    if (ids.isEmpty) return;
    final d = await db;
    await d.delete('denah',
        where: 'rumah_id IN (${List.filled(ids.length, '?').join(',')})', whereArgs: ids);
  }

  static Future<int?> rumahIdByNo(String no) async {
    final d = await db;
    final r = await d.query('rumah',
        columns: ['id'], where: 'lower(no_rumah)=?', whereArgs: [no.toLowerCase()]);
    return r.isEmpty ? null : r.first['id'] as int;
  }

  static Future<void> deleteRumah(int id) async {
    final d = await db;
    await d.transaction((t) async {
      await t.delete('warga', where: 'rumah_id=?', whereArgs: [id]);
      await t.delete('rumah_komponen', where: 'rumah_id=?', whereArgs: [id]);
      await t.delete('denah', where: 'rumah_id=?', whereArgs: [id]);
      await t.delete('peta', where: 'rumah_id=?', whereArgs: [id]);
      await t.delete('arisan_dapat', where: 'rumah_id=?', whereArgs: [id]);
      await t.rawDelete(
          'DELETE FROM bayar_detail WHERE bayar_id IN (SELECT id FROM bayar WHERE rumah_id=?)',
          [id]);
      await t.delete('bayar', where: 'rumah_id=?', whereArgs: [id]);
      await t.delete('rumah', where: 'id=?', whereArgs: [id]);
    });
  }

  // ---------------- DENAH ----------------
  static Future<Map<String, DenahCell>> denah() async {
    final d = await db;
    final rows = await d.query('denah');
    return {
      for (final r in rows)
        '${r['baris']}_${r['kolom']}': DenahCell(r['baris'] as int,
            r['kolom'] as int, r['rumah_id'] as int?, r['label'] as String?)
    };
  }

  static Future<void> setDenah(int baris, int kolom,
      {int? rumahId, String? label}) async {
    final d = await db;
    await d.transaction((t) async {
      await t.delete('denah',
          where: 'baris=? AND kolom=?', whereArgs: [baris, kolom]);
      if (rumahId != null) {
        await t.delete('denah', where: 'rumah_id=?', whereArgs: [rumahId]);
      }
      if (rumahId != null || (label != null && label.trim().isNotEmpty)) {
        await t.insert('denah', {
          'baris': baris,
          'kolom': kolom,
          'rumah_id': rumahId,
          'label': rumahId != null ? null : label!.trim(),
        });
      }
    });
  }

  static Future<void> resetDenah() async {
    final d = await db;
    await d.delete('denah');
  }

  // ---------------- PETA LOKASI ----------------
  static Future<List<TitikPeta>> peta() async {
    final d = await db;
    return (await d.query('peta', orderBy: 'id')).map(TitikPeta.fromMap).toList();
  }

  /// Simpan titik. Untuk rumah: 1 alamat = 1 titik (posisi lama semua penghuni [hapusRumah] dihapus).
  static Future<void> simpanTitik(TitikPeta t, {List<int> hapusRumah = const []}) async {
    final d = await db;
    await d.transaction((x) async {
      if (hapusRumah.isNotEmpty) {
        await x.delete('peta',
            where: 'rumah_id IN (${List.filled(hapusRumah.length, '?').join(',')})'
                '${t.id != null ? ' AND id<>${t.id}' : ''}',
            whereArgs: hapusRumah);
      }
      if (t.id == null) {
        await x.insert('peta', t.toMap()..remove('id'));
      } else {
        await x.update('peta', t.toMap()..remove('id'), where: 'id=?', whereArgs: [t.id]);
      }
    });
  }

  static Future<void> simpanTitikBanyak(List<TitikPeta> list) async {
    final d = await db;
    await d.transaction((x) async {
      for (final t in list) {
        if (t.rumahId != null) await x.delete('peta', where: 'rumah_id=?', whereArgs: [t.rumahId]);
        await x.insert('peta', t.toMap()..remove('id'));
      }
    });
  }

  static Future<void> hapusTitik(int id) async {
    final d = await db;
    await d.delete('peta', where: 'id=?', whereArgs: [id]);
  }

  static Future<void> resetPeta() async {
    final d = await db;
    await d.delete('peta');
  }

  // ---------------- SEKSI ----------------
  static Future<List<Seksi>> seksi() async {
    final d = await db;
    return (await d.query('seksi', orderBy: 'id')).map(Seksi.fromMap).toList();
  }

  static Future<void> saveSeksi(Seksi s) async {
    final d = await db;
    if (s.id == null) {
      await d.insert('seksi', s.toMap());
    } else {
      await d.update('seksi', s.toMap(), where: 'id=?', whereArgs: [s.id]);
    }
  }

  static Future<void> deleteSeksi(int id) async {
    final d = await db;
    await d.update('komponen', {'seksi_id': null},
        where: 'seksi_id=?', whereArgs: [id]);
    await d.delete('seksi', where: 'id=?', whereArgs: [id]);
  }

  // ---------------- KOMPONEN (RINCIAN IURAN) ----------------
  static Future<List<Komponen>> komponen() async {
    final d = await db;
    return (await d.query('komponen', orderBy: 'urut, id'))
        .map(Komponen.fromMap)
        .toList();
  }

  static Future<void> saveKomponen(Komponen k) async {
    final d = await db;
    if (k.id == null) {
      await d.insert('komponen', k.toMap());
    } else {
      await d.update('komponen', k.toMap(), where: 'id=?', whereArgs: [k.id]);
    }
  }

  static Future<void> deleteKomponen(int id) async {
    final d = await db;
    await d.delete('rumah_komponen', where: 'komponen_id=?', whereArgs: [id]);
    await d.delete('komponen', where: 'id=?', whereArgs: [id]);
  }

  // ---------------- PEMBAYARAN ----------------
  /// [keSeksi] != null → mode "lewat bendahara": semua uang masuk ke seksi itu
  /// (rincian tetap dicatat), nanti disalurkan manual lewat menu Penyaluran Kas.
  static Future<void> simpanBayar(Rumah r, List<Komponen> semuaKomp, String periode,
      int jumlah, String tanggal, String catatan, String petugas,
      {int? keSeksi}) async {
    final komp = semuaKomp.where((k) => k.berlaku(r)).toList();
    final d = await db;
    await d.transaction((t) async {
      final id = await t.insert('bayar', {
        'rumah_id': r.id,
        'periode': periode,
        'tanggal': tanggal,
        'jumlah': jumlah,
        'catatan': catatan,
        'petugas': petugas,
      });
      final tarif = komp.fold<int>(0, (a, k) => a + k.nominal(r.status));
      if (tarif <= 0 || komp.isEmpty) {
        await t.insert('bayar_detail', {
          'bayar_id': id, 'komponen_id': null, 'seksi_id': keSeksi, 'jumlah': jumlah
        });
        return;
      }
      final parts = <int>[];
      var sisa = jumlah;
      var maxIdx = 0;
      for (var i = 0; i < komp.length; i++) {
        final n = komp[i].nominal(r.status);
        final a = (jumlah * n) ~/ tarif;
        parts.add(a);
        sisa -= a;
        if (n > komp[maxIdx].nominal(r.status)) maxIdx = i;
      }
      parts[maxIdx] += sisa;
      for (var i = 0; i < komp.length; i++) {
        if (parts[i] == 0) continue;
        await t.insert('bayar_detail', {
          'bayar_id': id,
          'komponen_id': komp[i].id,
          'seksi_id': keSeksi ?? komp[i].seksiId,
          'jumlah': parts[i],
        });
      }
    });
  }

  static Future<void> deleteBayar(int id) async {
    final d = await db;
    await d.transaction((t) async {
      await t.delete('bayar_detail', where: 'bayar_id=?', whereArgs: [id]);
      await t.delete('bayar', where: 'id=?', whereArgs: [id]);
    });
  }

  static Future<List<Bayar>> bayarRumah(int rumahId) async {
    final d = await db;
    return (await d.query('bayar',
            where: 'rumah_id=?',
            whereArgs: [rumahId],
            orderBy: 'tanggal DESC, id DESC',
            limit: 100))
        .map(Bayar.fromMap)
        .toList();
  }

  /// rumah_id -> periode -> total dibayar
  static Future<Map<int, Map<String, int>>> paidMap() async {
    final d = await db;
    final rows = await d.rawQuery(
        'SELECT rumah_id, periode, SUM(jumlah) j FROM bayar GROUP BY rumah_id, periode');
    final m = <int, Map<String, int>>{};
    for (final r in rows) {
      m.putIfAbsent(r['rumah_id'] as int, () => {})[r['periode'] as String] =
          _i(r['j']);
    }
    return m;
  }

  /// Uang diterima menurut TANGGAL bayar: rumah_id -> bulan terima (yyyy-MM) -> periode tagihan -> jumlah
  static Future<Map<int, Map<String, Map<String, int>>>> diterimaMap() async {
    final d = await db;
    final rows = await d.rawQuery(
        'SELECT rumah_id, substr(tanggal,1,7) t, periode, SUM(jumlah) j FROM bayar GROUP BY rumah_id, t, periode');
    final m = <int, Map<String, Map<String, int>>>{};
    for (final r in rows) {
      m
          .putIfAbsent(r['rumah_id'] as int, () => {})
          .putIfAbsent('${r['t']}', () => {})['${r['periode']}'] = _i(r['j']);
    }
    return m;
  }

  static Future<Map<String, int>> paidRumah(int rumahId) async {
    final d = await db;
    final rows = await d.rawQuery(
        'SELECT periode, SUM(jumlah) j FROM bayar WHERE rumah_id=? GROUP BY periode',
        [rumahId]);
    return {for (final r in rows) r['periode'] as String: _i(r['j'])};
  }

  /// Total iuran masuk per bulan (berdasarkan tanggal bayar) dalam 1 tahun.
  /// Bulan pertama ada pencatatan (pembayaran / kas / penyaluran), format 'yyyy-MM'.
  static Future<String?> periodePertama() async {
    final d = await db;
    final r = await d.rawQuery("SELECT MIN(p) p FROM ("
        "SELECT MIN(substr(tanggal,1,7)) p FROM bayar UNION ALL "
        "SELECT MIN(substr(tanggal,1,7)) FROM kas UNION ALL "
        "SELECT MIN(substr(tanggal,1,7)) FROM transfer)");
    final v = r.isEmpty ? null : r.first['p']?.toString();
    return (v == null || v.length < 7) ? null : v;
  }

  static Future<List<int>> iuranBulanan(int tahun) async {
    final d = await db;
    final rows = await d.rawQuery(
        "SELECT substr(tanggal,6,2) b, SUM(jumlah) j FROM bayar WHERE substr(tanggal,1,4)=? GROUP BY b",
        ['$tahun']);
    final out = List<int>.filled(12, 0);
    for (final r in rows) {
      final b = int.tryParse(r['b'].toString()) ?? 0;
      if (b >= 1 && b <= 12) out[b - 1] = _i(r['j']);
    }
    return out;
  }

  static Future<List<int>> kasBulanan(int tahun, String jenis) async {
    final d = await db;
    final rows = await d.rawQuery(
        "SELECT substr(tanggal,6,2) b, SUM(jumlah) j FROM kas WHERE jenis=? AND substr(tanggal,1,4)=? GROUP BY b",
        [jenis, '$tahun']);
    final out = List<int>.filled(12, 0);
    for (final r in rows) {
      final b = int.tryParse(r['b'].toString()) ?? 0;
      if (b >= 1 && b <= 12) out[b - 1] = _i(r['j']);
    }
    return out;
  }

  /// seksi_id(0 = tanpa seksi) -> [iuranSebelum, iuranBulanIni]
  static Future<Map<int, List<int>>> iuranPerSeksi(String periode) async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT IFNULL(d.seksi_id,0) sid,
        SUM(CASE WHEN substr(b.tanggal,1,7) < ? THEN d.jumlah ELSE 0 END) sebelum,
        SUM(CASE WHEN substr(b.tanggal,1,7) = ? THEN d.jumlah ELSE 0 END) bulan
      FROM bayar_detail d JOIN bayar b ON b.id = d.bayar_id
      GROUP BY IFNULL(d.seksi_id,0)''', [periode, periode]);
    return {
      for (final r in rows) _i(r['sid']): [_i(r['sebelum']), _i(r['bulan'])]
    };
  }

  /// key 'sid|jenis' -> [sebelum, bulanIni]
  static Future<Map<String, List<int>>> kasPerSeksi(String periode) async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT IFNULL(seksi_id,0) sid, jenis,
        SUM(CASE WHEN substr(tanggal,1,7) < ? THEN jumlah ELSE 0 END) sebelum,
        SUM(CASE WHEN substr(tanggal,1,7) = ? THEN jumlah ELSE 0 END) bulan
      FROM kas GROUP BY IFNULL(seksi_id,0), jenis''', [periode, periode]);
    return {
      for (final r in rows)
        '${_i(r['sid'])}|${r['jenis']}': [_i(r['sebelum']), _i(r['bulan'])]
    };
  }

  /// key 'sid|masuk' / 'sid|keluar' -> [sebelum, bulanIni] dari tabel transfer
  static Future<Map<String, List<int>>> transferPerSeksi(String periode) async {
    final d = await db;
    final out = <String, List<int>>{};
    for (final kol in ['ke_seksi', 'dari_seksi']) {
      final rows = await d.rawQuery('''
        SELECT IFNULL($kol,0) sid,
          SUM(CASE WHEN substr(tanggal,1,7) < ? THEN jumlah ELSE 0 END) sebelum,
          SUM(CASE WHEN substr(tanggal,1,7) = ? THEN jumlah ELSE 0 END) bulan
        FROM transfer GROUP BY IFNULL($kol,0)''', [periode, periode]);
      for (final r in rows) {
        out['${_i(r['sid'])}|${kol == 'ke_seksi' ? 'masuk' : 'keluar'}'] = [
          _i(r['sebelum']),
          _i(r['bulan'])
        ];
      }
    }
    return out;
  }

  /// Pemasukan iuran per rincian (komponen) pada bulan [periode] (tgl bayar).
  /// komponen_id (0 = tanpa rincian) -> jumlah
  static Future<Map<int, int>> iuranPerRincian(String periode) async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT IFNULL(d.komponen_id,0) kid, SUM(d.jumlah) j
      FROM bayar_detail d JOIN bayar b ON b.id = d.bayar_id
      WHERE substr(b.tanggal,1,7) = ?
      GROUP BY IFNULL(d.komponen_id,0)''', [periode]);
    return {for (final r in rows) _i(r['kid']): _i(r['j'])};
  }

  /// Rincian setiap pembayaran pada bulan [periode] (menurut tanggal bayar):
  /// komponen, rumah, jumlah, dan status kontrak rumah.
  static Future<List<({int kid, int rumahId, int jumlah, bool kontrak})>> detailBayarBulan(String periode) async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT IFNULL(d.komponen_id,0) kid, b.rumah_id rid, d.jumlah j, IFNULL(r.status,'ASLI') st
      FROM bayar_detail d JOIN bayar b ON b.id = d.bayar_id
      LEFT JOIN rumah r ON r.id = b.rumah_id
      WHERE substr(b.tanggal,1,7) = ? AND d.jumlah > 0''', [periode]);
    return [
      for (final r in rows)
        (kid: _i(r['kid']), rumahId: _i(r['rid']), jumlah: _i(r['j']), kontrak: '${r['st']}'.toUpperCase() == 'KONTRAK')
    ];
  }

  /// Jumlah rumah yang membayar tiap rincian pada bulan [periode] (menurut tanggal bayar).
  static Future<Map<int, int>> pembayarPerRincian(String periode) async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT IFNULL(d.komponen_id,0) kid, COUNT(DISTINCT b.rumah_id) n
      FROM bayar_detail d JOIN bayar b ON b.id = d.bayar_id
      WHERE substr(b.tanggal,1,7) = ? AND d.jumlah > 0
      GROUP BY IFNULL(d.komponen_id,0)''', [periode]);
    return {for (final r in rows) _i(r['kid']): _i(r['n'])};
  }

  /// Jumlah rumah yang membayar rincian milik tiap seksi (seksi pemilik rincian).
  static Future<Map<int, int>> pembayarPerSeksi(String periode) async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT k.seksi_id sid, COUNT(DISTINCT b.rumah_id) n
      FROM bayar_detail d JOIN bayar b ON b.id = d.bayar_id
      JOIN komponen k ON k.id = d.komponen_id
      WHERE substr(b.tanggal,1,7) = ? AND d.jumlah > 0 AND k.seksi_id IS NOT NULL
      GROUP BY k.seksi_id''', [periode]);
    return {for (final r in rows) _i(r['sid']): _i(r['n'])};
  }

  // ---------------- ARISAN ----------------
  /// Pembayaran khusus 1 rincian (mis. arisan): rumah_id -> periode -> jumlah
  static Future<Map<int, Map<String, int>>> paidKomponen(int komponenId) async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT b.rumah_id rid, b.periode p, SUM(d.jumlah) j
      FROM bayar_detail d JOIN bayar b ON b.id = d.bayar_id
      WHERE d.komponen_id = ?
      GROUP BY b.rumah_id, b.periode''', [komponenId]);
    final m = <int, Map<String, int>>{};
    for (final r in rows) {
      m.putIfAbsent(_i(r['rid']), () => {})[r['p'] as String] = _i(r['j']);
    }
    return m;
  }

  static Future<int> putaranTerakhir(int komponenId) async {
    final d = await db;
    final r = await d.rawQuery(
        'SELECT MAX(putaran) m FROM arisan_dapat WHERE komponen_id=?', [komponenId]);
    final v = _i(r.first['m']);
    return v < 1 ? 1 : v;
  }

  static Future<List<ArisanDapat>> arisanDapat(int komponenId, int putaran) async {
    final d = await db;
    return (await d.query('arisan_dapat',
            where: 'komponen_id=? AND putaran=?',
            whereArgs: [komponenId, putaran],
            orderBy: 'periode, id'))
        .map(ArisanDapat.fromMap)
        .toList();
  }

  /// Tandai sudah dapat. Jika [kasSeksi] diisi (catat pengeluaran), uang yang
  /// diterima pemenang dicatat sebagai pengeluaran seksi tsb.
  static Future<void> simpanDapat(ArisanDapat a,
      {bool catatKas = false, int? kasSeksi, String uraian = ''}) async {
    final d = await db;
    await d.transaction((t) async {
      int? kasId;
      if (catatKas && a.jumlah > 0) {
        kasId = await t.insert('kas', {
          'tanggal': a.tanggal,
          'jenis': 'KELUAR',
          'seksi_id': kasSeksi,
          'uraian': uraian,
          'jumlah': a.jumlah,
          'keterangan': a.keterangan,
        });
      }
      final m = a.toMap()..['kas_id'] = kasId;
      await t.insert('arisan_dapat', m);
    });
  }

  static Future<void> hapusDapat(ArisanDapat a) async {
    final d = await db;
    await d.transaction((t) async {
      if (a.kasId != null) await t.delete('kas', where: 'id=?', whereArgs: [a.kasId]);
      await t.delete('arisan_dapat', where: 'id=?', whereArgs: [a.id]);
    });
  }

  // ---------------- PENYALURAN (TRANSFER) ----------------
  static Future<List<Transfer>> transferBulan(String periode) async {
    final d = await db;
    return (await d.query('transfer',
            where: 'substr(tanggal,1,7)=?', whereArgs: [periode], orderBy: 'tanggal, id'))
        .map(Transfer.fromMap)
        .toList();
  }

  /// Penyaluran = PENGELUARAN kas asal (bendahara) "Penyaluran ke …"
  ///            + PENERIMAAN seksi tujuan "Terima penyaluran dari …".
  static Future<void> saveTransfer(Transfer t) async {
    final d = await db;
    await d.transaction((x) async {
      final keluar = await _kasDariTransfer(x, t);
      final masuk = await _kasMasukDariTransfer(x, t);
      if (t.id == null) {
        final k1 = await x.insert('kas', keluar);
        final k2 = await x.insert('kas', masuk);
        await x.insert('transfer', t.toMap()..['kas_id'] = k1..['kas_masuk_id'] = k2);
      } else {
        final r = await x.query('transfer', where: 'id=?', whereArgs: [t.id]);
        int? k1 = r.isEmpty ? null : r.first['kas_id'] as int?;
        int? k2 = r.isEmpty ? null : r.first['kas_masuk_id'] as int?;
        if (k1 != null) {
          await x.update('kas', keluar, where: 'id=?', whereArgs: [k1]);
        } else {
          k1 = await x.insert('kas', keluar);
        }
        if (k2 != null) {
          await x.update('kas', masuk, where: 'id=?', whereArgs: [k2]);
        } else {
          k2 = await x.insert('kas', masuk);
        }
        await x.update('transfer', t.toMap()..['kas_id'] = k1..['kas_masuk_id'] = k2,
            where: 'id=?', whereArgs: [t.id]);
      }
    });
  }

  static Future<void> deleteTransfer(int id) async {
    final d = await db;
    await d.transaction((x) async {
      final r = await x.query('transfer', where: 'id=?', whereArgs: [id]);
      if (r.isNotEmpty) {
        for (final k in [r.first['kas_id'], r.first['kas_masuk_id']]) {
          if (k != null) await x.delete('kas', where: 'id=?', whereArgs: [k]);
        }
      }
      await x.delete('transfer', where: 'id=?', whereArgs: [id]);
    });
  }

  // ---------------- KAS (PENGELUARAN / PEMASUKAN LAIN) ----------------
  static Future<List<Kas>> kasBulan(String periode, {String? jenis}) async {
    final d = await db;
    final where = StringBuffer('substr(tanggal,1,7)=?');
    final args = <Object?>[periode];
    if (jenis != null) {
      where.write(' AND jenis=?');
      args.add(jenis);
    }
    return (await d.query('kas',
            where: where.toString(), whereArgs: args, orderBy: 'tanggal, id'))
        .map(Kas.fromMap)
        .toList();
  }

  static Future<List<Kas>> kasTahun(int tahun, {String? jenis}) async {
    final d = await db;
    final where = StringBuffer('substr(tanggal,1,4)=?');
    final args = <Object?>['$tahun'];
    if (jenis != null) {
      where.write(' AND jenis=?');
      args.add(jenis);
    }
    return (await d.query('kas',
            where: where.toString(), whereArgs: args, orderBy: 'tanggal, id'))
        .map(Kas.fromMap)
        .toList();
  }

  static Future<void> saveKas(Kas k) async {
    final d = await db;
    if (k.id == null) {
      await d.insert('kas', k.toMap());
    } else {
      await d.update('kas', k.toMap(), where: 'id=?', whereArgs: [k.id]);
      // jika ini catatan penyaluran, samakan data penyaluran & pasangannya
      final tr = await d.query('transfer',
          where: 'kas_id=? OR kas_masuk_id=?', whereArgs: [k.id, k.id]);
      for (final r in tr) {
        final sisiKeluar = r['kas_id'] == k.id;
        await d.update(
            'transfer',
            {
              'tanggal': k.tanggal,
              'jumlah': k.jumlah,
              if (sisiKeluar) 'dari_seksi': k.seksiId else 'ke_seksi': k.seksiId,
            },
            where: 'id=?',
            whereArgs: [r['id']]);
        final pasangan = sisiKeluar ? r['kas_masuk_id'] : r['kas_id'];
        if (pasangan != null) {
          await d.update('kas', {'tanggal': k.tanggal, 'jumlah': k.jumlah},
              where: 'id=?', whereArgs: [pasangan]);
        }
      }
    }
  }

  static Future<void> deleteKas(int id) async {
    final d = await db;
    final tr = await d.query('transfer', where: 'kas_id=? OR kas_masuk_id=?', whereArgs: [id, id]);
    for (final r in tr) {
      for (final k in [r['kas_id'], r['kas_masuk_id']]) {
        if (k != null && k != id) await d.delete('kas', where: 'id=?', whereArgs: [k]);
      }
      await d.delete('transfer', where: 'id=?', whereArgs: [r['id']]);
    }
    await d.delete('kas', where: 'id=?', whereArgs: [id]);
  }

  // ---------------- BACKUP ----------------
  static Future<Map<String, Object?>> exportAll() async {
    final d = await db;
    final out = <String, Object?>{};
    for (final t in tables) {
      out[t] = await d.query(t);
    }
    return out;
  }

  static Future<void> importAll(Map<String, dynamic> data) async {
    final d = await db;
    await d.transaction((t) async {
      for (final tb in tables) {
        final rows = data[tb];
        await t.delete(tb);
        if (rows is! List) continue;
        for (final r in rows) {
          if (r is Map) {
            await t.insert(tb, Map<String, Object?>.from(r),
                conflictAlgorithm: ConflictAlgorithm.replace);
          }
        }
      }
      // Backup dari versi lama: penyaluran belum punya catatan kas keluar/masuk
      // → buatkan sekarang supaya saldo tetap benar.
      await _lengkapiTransfer(t);
      final u = await t.query('users');
      if (u.isEmpty) {
        await t.insert('users', {
          'username': 'admin', 'password': hashPwd('admin'),
          'nama': 'Administrator', 'role': 'admin'
        });
      }
    });
  }
}
