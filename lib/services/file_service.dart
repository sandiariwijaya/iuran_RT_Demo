import 'dart:io';

import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'demo_service.dart';

class FileService {
  /// Folder keluaran: Download/IuranRT (jika diizinkan sistem),
  /// jika tidak bisa → folder aplikasi di penyimpanan eksternal.
  static Future<Directory> outputDir() async {
    final kandidat = <Directory>[];
    if (Platform.isAndroid) {
      kandidat.add(Directory('/storage/emulated/0/Download/IuranRT'));
    }
    try {
      final ext = await getExternalStorageDirectory();
      if (ext != null) kandidat.add(Directory(p.join(ext.path, 'IuranRT')));
    } catch (_) {}
    final doc = await getApplicationDocumentsDirectory();
    kandidat.add(Directory(p.join(doc.path, 'IuranRT')));

    for (final d in kandidat) {
      try {
        if (!await d.exists()) await d.create(recursive: true);
        final t = File(p.join(d.path, '.cek_tulis'));
        await t.writeAsString('ok', flush: true);
        await t.delete();
        return d;
      } catch (_) {}
    }
    return kandidat.last;
  }

  static Future<Directory> internalDir() async {
    final doc = await getApplicationDocumentsDirectory();
    final d = Directory(p.join(doc.path, 'IuranRT'));
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  static Future<File> saveBytes(String name, List<int> bytes) async {
    // VERSI DEMO: semua file Excel yang diekspor diberi gambar air
    if (name.toLowerCase().endsWith('.xlsx')) bytes = DemoService.watermarkXlsx(bytes);
    final d = await outputDir();
    try {
      final f = File(p.join(d.path, name));
      await f.writeAsBytes(bytes, flush: true);
      return f;
    } catch (_) {
      // misal file lama milik instalasi sebelumnya tidak bisa ditimpa
      final d2 = await internalDir();
      final f2 = File(p.join(d2.path, name));
      await f2.writeAsBytes(bytes, flush: true);
      return f2;
    }
  }

  static Future<String?> open(String path) async {
    final r = await OpenFilex.open(path);
    if (r.type == ResultType.done) return null;
    return r.message;
  }

  static Future<void> share(String path, {String? text}) async {
    await Share.shareXFiles([XFile(path)], text: text);
  }
}
