import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models.dart';
import '../services/aktivasi_service.dart';
import '../utils/format.dart';

/// Ikon pilihan untuk halaman depan (disimpan sebagai index, bukan codePoint,
/// supaya tree-shaking ikon saat build release tetap aman).
const List<IconData> kIkonPilihan = [
  Icons.home_work_rounded,
  Icons.holiday_village_rounded,
  Icons.account_balance_wallet_rounded,
  Icons.groups_rounded,
  Icons.house_rounded,
  Icons.apartment_rounded,
  Icons.volunteer_activism_rounded,
  Icons.savings_rounded,
];

const List<int> kWarnaTema = [
  0xFF1565C0, 0xFF00897B, 0xFF2E7D32, 0xFF6A1B9A, 0xFFC62828,
  0xFFEF6C00, 0xFF37474F, 0xFF0277BD, 0xFFAD1457, 0xFF5D4037,
];

class AppState extends ChangeNotifier {
  SharedPreferences? _p;

  int seedColor = 0xFF1565C0;
  bool darkMode = false;
  double layoutScale = 1.0;
  double menuIconSize = 30;
  int iconDepan = 0; // 0 = logo bawaan, 1..n = ikon pilihan, -1 = gambar sendiri
  String? logoDepanPath;
  int iconLaporan = 0; // 0 = logo bawaan, -1 = gambar sendiri
  String? logoLaporanPath;
  double denahCell = 1.0; // pengali ukuran kotak denah
  int gridCols = 6;
  int gridRows = 8;
  String namaRt = 'RT 01 / RW 01';
  String alamat = '';
  String kota = '';
  String ketua = '';
  String bendahara = '';
  String mulaiIuran = periodeKey(DateTime.now().year, 1);
  int batasNunggak = 2;
  /// false = uang iuran otomatis masuk ke seksi sesuai rincian.
  /// true  = semua uang masuk ke seksi bendahara dulu, lalu disalurkan manual.
  bool lewatBendahara = false;
  int? seksiBendahara;
  int arisanPenerima = 2; // jumlah penerima arisan setiap bulan
  // Peta lokasi (tampilan awal)
  double petaLat = -7.6298;
  double petaLng = 111.5240;
  double petaZoom = 16;
  String petaGaya = 'peta'; // peta / satelit / hibrid / polos
  bool petaLabel = false;
  // Cara penyaluran per seksi (kunci = id seksi): 'tetap' / 'rincian' / 'manual'
  Map<String, String> salurCara = {};
  Map<String, int> salurTetap = {}; // nominal tetap per bulan
  String caraSalur(int? id) => salurCara['$id'] ?? 'rincian';
  int tetapSalur(int? id) => salurTetap['$id'] ?? 0;
  String? lastBackupPath;
  String? lastBackupTime;

  AppUser? user;
  InfoLisensi? lisensi; // null = belum diaktivasi

  void setLisensi(InfoLisensi? v) {
    lisensi = v;
    notifyListeners();
  }
  int version = 0;

  bool get isAdmin => user?.role == 'admin';

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    final p = _p!;
    seedColor = p.getInt('seedColor') ?? seedColor;
    darkMode = p.getBool('darkMode') ?? darkMode;
    layoutScale = p.getDouble('layoutScale') ?? layoutScale;
    menuIconSize = p.getDouble('menuIconSize') ?? menuIconSize;
    iconDepan = p.getInt('iconDepan') ?? iconDepan;
    logoDepanPath = p.getString('logoDepanPath');
    iconLaporan = p.getInt('iconLaporan') ?? iconLaporan;
    logoLaporanPath = p.getString('logoLaporanPath');
    denahCell = p.getDouble('denahCell') ?? denahCell;
    gridCols = p.getInt('gridCols') ?? gridCols;
    gridRows = p.getInt('gridRows') ?? gridRows;
    namaRt = p.getString('namaRt') ?? namaRt;
    alamat = p.getString('alamat') ?? alamat;
    kota = p.getString('kota') ?? kota;
    ketua = p.getString('ketua') ?? ketua;
    bendahara = p.getString('bendahara') ?? bendahara;
    mulaiIuran = p.getString('mulaiIuran') ?? mulaiIuran;
    batasNunggak = p.getInt('batasNunggak') ?? batasNunggak;
    lewatBendahara = p.getBool('lewatBendahara') ?? lewatBendahara;
    seksiBendahara = p.getInt('seksiBendahara');
    arisanPenerima = p.getInt('arisanPenerima') ?? arisanPenerima;
    petaLat = p.getDouble('petaLat') ?? petaLat;
    petaLng = p.getDouble('petaLng') ?? petaLng;
    petaZoom = p.getDouble('petaZoom') ?? petaZoom;
    petaGaya = p.getString('petaGaya') ?? petaGaya;
    petaLabel = p.getBool('petaLabel') ?? petaLabel;
    salurCara = _petaStr(p.getString('salurCara'));
    salurTetap = _petaInt(p.getString('salurTetap'));
    lastBackupPath = p.getString('lastBackupPath');
    lastBackupTime = p.getString('lastBackupTime');
  }

  Future<void> _save() async {
    final p = _p ?? await SharedPreferences.getInstance();
    await p.setInt('seedColor', seedColor);
    await p.setBool('darkMode', darkMode);
    await p.setDouble('layoutScale', layoutScale);
    await p.setDouble('menuIconSize', menuIconSize);
    await p.setInt('iconDepan', iconDepan);
    await _setStr(p, 'logoDepanPath', logoDepanPath);
    await p.setInt('iconLaporan', iconLaporan);
    await _setStr(p, 'logoLaporanPath', logoLaporanPath);
    await p.setDouble('denahCell', denahCell);
    await p.setInt('gridCols', gridCols);
    await p.setInt('gridRows', gridRows);
    await p.setString('namaRt', namaRt);
    await p.setString('alamat', alamat);
    await p.setString('kota', kota);
    await p.setString('ketua', ketua);
    await p.setString('bendahara', bendahara);
    await p.setString('mulaiIuran', mulaiIuran);
    await p.setInt('batasNunggak', batasNunggak);
    await p.setBool('lewatBendahara', lewatBendahara);
    await p.setInt('arisanPenerima', arisanPenerima);
    await p.setDouble('petaLat', petaLat);
    await p.setDouble('petaLng', petaLng);
    await p.setDouble('petaZoom', petaZoom);
    await p.setString('petaGaya', petaGaya);
    await p.setBool('petaLabel', petaLabel);
    await p.setString('salurCara', jsonEncode(salurCara));
    await p.setString('salurTetap', jsonEncode(salurTetap));
    if (seksiBendahara == null) {
      await p.remove('seksiBendahara');
    } else {
      await p.setInt('seksiBendahara', seksiBendahara!);
    }
    await _setStr(p, 'lastBackupPath', lastBackupPath);
    await _setStr(p, 'lastBackupTime', lastBackupTime);
  }

  Future<void> _setStr(SharedPreferences p, String k, String? v) async {
    if (v == null) {
      await p.remove(k);
    } else {
      await p.setString(k, v);
    }
  }

  void update(void Function(AppState s) fn) {
    fn(this);
    _save();
    notifyListeners();
  }

  void touch() {
    version++;
    notifyListeners();
  }

  /// Pengaturan yang ikut disimpan di file backup (tanpa path gambar).
  Map<String, Object?> toJson() => {
        'seedColor': seedColor,
        'darkMode': darkMode,
        'layoutScale': layoutScale,
        'menuIconSize': menuIconSize,
        'denahCell': denahCell,
        'gridCols': gridCols,
        'gridRows': gridRows,
        'namaRt': namaRt,
        'alamat': alamat,
        'kota': kota,
        'ketua': ketua,
        'bendahara': bendahara,
        'mulaiIuran': mulaiIuran,
        'batasNunggak': batasNunggak,
        'lewatBendahara': lewatBendahara,
        'seksiBendahara': seksiBendahara,
        'arisanPenerima': arisanPenerima,
        'petaLat': petaLat,
        'petaLng': petaLng,
        'petaZoom': petaZoom,
        'petaGaya': petaGaya,
        'petaLabel': petaLabel,
        'salurCara': salurCara,
        'salurTetap': salurTetap,
      };

  void fromJson(Map<String, dynamic> m) {
    update((s) {
      s.seedColor = (m['seedColor'] as num?)?.toInt() ?? s.seedColor;
      s.darkMode = m['darkMode'] as bool? ?? s.darkMode;
      s.layoutScale = (m['layoutScale'] as num?)?.toDouble() ?? s.layoutScale;
      s.menuIconSize = (m['menuIconSize'] as num?)?.toDouble() ?? s.menuIconSize;
      s.denahCell = (m['denahCell'] as num?)?.toDouble() ?? s.denahCell;
      s.gridCols = (m['gridCols'] as num?)?.toInt() ?? s.gridCols;
      s.gridRows = (m['gridRows'] as num?)?.toInt() ?? s.gridRows;
      s.namaRt = m['namaRt'] as String? ?? s.namaRt;
      s.alamat = m['alamat'] as String? ?? s.alamat;
      s.kota = m['kota'] as String? ?? s.kota;
      s.ketua = m['ketua'] as String? ?? s.ketua;
      s.bendahara = m['bendahara'] as String? ?? s.bendahara;
      s.mulaiIuran = m['mulaiIuran'] as String? ?? s.mulaiIuran;
      s.batasNunggak = (m['batasNunggak'] as num?)?.toInt() ?? s.batasNunggak;
      s.lewatBendahara = m['lewatBendahara'] as bool? ?? s.lewatBendahara;
      s.seksiBendahara = (m['seksiBendahara'] as num?)?.toInt() ?? s.seksiBendahara;
      s.arisanPenerima = (m['arisanPenerima'] as num?)?.toInt() ?? s.arisanPenerima;
      s.petaLat = (m['petaLat'] as num?)?.toDouble() ?? s.petaLat;
      s.petaLng = (m['petaLng'] as num?)?.toDouble() ?? s.petaLng;
      s.petaZoom = (m['petaZoom'] as num?)?.toDouble() ?? s.petaZoom;
      s.petaGaya = m['petaGaya'] as String? ?? s.petaGaya;
      s.petaLabel = m['petaLabel'] as bool? ?? s.petaLabel;
      if (m['salurCara'] is Map) {
        s.salurCara = {for (final e in (m['salurCara'] as Map).entries) '${e.key}': '${e.value}'};
      }
      if (m['salurTetap'] is Map) {
        s.salurTetap = {
          for (final e in (m['salurTetap'] as Map).entries) '${e.key}': (e.value as num?)?.toInt() ?? 0
        };
      }
    });
  }
}


Map<String, String> _petaStr(String? js) {
  if (js == null || js.isEmpty) return {};
  try {
    final m = jsonDecode(js);
    if (m is Map) return {for (final e in m.entries) '${e.key}': '${e.value}'};
  } catch (_) {}
  return {};
}

Map<String, int> _petaInt(String? js) {
  if (js == null || js.isEmpty) return {};
  try {
    final m = jsonDecode(js);
    if (m is Map) return {for (final e in m.entries) '${e.key}': (e.value as num?)?.toInt() ?? 0};
  } catch (_) {}
  return {};
}
