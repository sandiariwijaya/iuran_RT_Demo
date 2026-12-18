import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../db/repo.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import 'file_service.dart';

class BackupService {
  /// Nama file selalu sama → setiap login file lama ditimpa.
  static const namaFile = 'backup_iuran_rt.json';

  static Future<String> backup(AppState s) async {
    final data = await Repo.exportAll();
    final isi = <String, Object?>{
      'app': 'iuran_rt',
      'versi': 1,
      'waktu': DateTime.now().toIso8601String(),
      'pengaturan': s.toJson(),
      'data': data,
    };
    final bytes = utf8.encode(jsonEncode(isi));
    // salinan internal (aman walau folder Download tidak bisa ditulis)
    try {
      final d = await FileService.internalDir();
      await File(p.join(d.path, namaFile)).writeAsBytes(bytes, flush: true);
    } catch (_) {}
    final f = await FileService.saveBytes(namaFile, bytes);
    s.update((st) {
      st.lastBackupPath = f.path;
      st.lastBackupTime = waktuLabel(DateTime.now());
    });
    return f.path;
  }

  static Future<void> restore(List<int> bytes, AppState s) async {
    final j = jsonDecode(utf8.decode(bytes));
    if (j is! Map || j['app'] != 'iuran_rt' || j['data'] is! Map) {
      throw const FormatException('File bukan backup aplikasi Iuran RT');
    }
    await Repo.importAll(Map<String, dynamic>.from(j['data'] as Map));
    final peng = j['pengaturan'];
    if (peng is Map) s.fromJson(Map<String, dynamic>.from(peng));
    s.touch();
  }
}
