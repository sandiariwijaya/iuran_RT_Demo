import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../services/backup_service.dart';
import '../services/demo_service.dart';
import '../services/file_service.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/toast.dart';
import 'komponen_page.dart';
import 'dashboard_page.dart';
import 'penyaluran_page.dart';

class PengaturanPage extends StatelessWidget {
  const PengaturanPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;
    final admin = s.isAdmin;

    Widget grup(String judul, IconData ikon, List<Widget> isi) => Container(
          margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          decoration: BoxDecoration(
            color: cs.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
              child: Row(children: [
                Icon(ikon, size: 18, color: cs.primary),
                const SizedBox(width: 6),
                Text(judul, style: TextStyle(fontWeight: FontWeight.w800, color: cs.primary)),
              ]),
            ),
            ...isi,
            const SizedBox(height: 6),
          ]),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan')),
      body: ListView(padding: const EdgeInsets.only(bottom: 30), children: [
        grup('Profil RT', Icons.apartment_rounded, [
          ListTile(
            leading: const Icon(Icons.badge_rounded),
            title: Text(s.namaRt),
            subtitle: Text([
              if (s.alamat.isNotEmpty) s.alamat,
              if (s.kota.isNotEmpty) s.kota,
              if (s.ketua.isNotEmpty) 'Ketua: ${s.ketua}',
              if (s.bendahara.isNotEmpty) 'Bendahara: ${s.bendahara}',
            ].join(' • ').ifKosong('Ketuk untuk mengisi profil RT')),
            trailing: const Icon(Icons.edit_rounded),
            onTap: admin ? () => _profil(context) : () => _bukanAdmin(context),
          ),
        ]),
        grup('Warna & Tampilan', Icons.palette_rounded, [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
            child: Wrap(spacing: 10, runSpacing: 10, children: [
              for (final w in kWarnaTema)
                GestureDetector(
                  onTap: () => s.update((x) => x.seedColor = w),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: Color(w),
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: s.seedColor == w ? cs.onSurface : Colors.transparent, width: 3),
                    ),
                    child: s.seedColor == w
                        ? const Icon(Icons.check_rounded, color: Colors.white)
                        : null,
                  ),
                ),
            ]),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.dark_mode_rounded),
            title: const Text('Mode gelap'),
            value: s.darkMode,
            onChanged: (v) => s.update((x) => x.darkMode = v),
          ),
          const ListTile(
            leading: Icon(Icons.format_size_rounded),
            title: Text('Ukuran layout (teks & kotak)'),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: SegmentedButton<double>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 0.85, label: Text('Kecil')),
                ButtonSegment(value: 1.0, label: Text('Normal')),
                ButtonSegment(value: 1.15, label: Text('Besar')),
                ButtonSegment(value: 1.3, label: Text('XL')),
              ],
              selected: {_terdekat(s.layoutScale, const [0.85, 1.0, 1.15, 1.3])},
              onSelectionChanged: (v) => s.update((x) => x.layoutScale = v.first),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.apps_rounded),
            title: const Text('Ukuran ikon menu depan'),
            subtitle: Slider(
              value: s.menuIconSize.clamp(20, 48).toDouble(),
              min: 20,
              max: 48,
              divisions: 14,
              label: s.menuIconSize.round().toString(),
              onChanged: (v) => s.update((x) => x.menuIconSize = v),
            ),
          ),
        ]),
        grup('Ikon Depan & Laporan', Icons.image_rounded, [
          ListTile(
            leading: const SizedBox(width: 40, height: 40, child: FittedBox(child: AppLogo(size: 40))),
            title: const Text('Ikon halaman depan (beranda)'),
            subtitle: const Text('Pilih ikon bawaan atau gambar sendiri'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _pilihIkonDepan(context),
          ),
          ListTile(
            leading: const LogoLaporan(size: 40),
            title: const Text('Ikon / logo laporan'),
            subtitle: Text(s.iconLaporan == -1 ? 'Gambar sendiri' : 'Logo bawaan'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _pilihIkonLaporan(context),
          ),
        ]),
        grup('Iuran', Icons.event_available_rounded, [
          ListTile(
            leading: const Icon(Icons.event_available_rounded),
            title: const Text('Iuran mulai dihitung'),
            subtitle: Text('${periodeLabel(s.mulaiIuran)} (bisa diatur per rumah di Data Warga)'),
            onTap: admin ? () => _mulai(context) : () => _bukanAdmin(context),
          ),
          ListTile(
            leading: const Icon(Icons.notifications_active_rounded),
            title: const Text('Pengingat tunggakan'),
            subtitle: Text('Muncul jika menunggak ≥ ${s.batasNunggak} bulan'),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                  onPressed: s.batasNunggak > 1 ? () => s.update((x) => x.batasNunggak--) : null,
                  icon: const Icon(Icons.remove_circle_outline_rounded)),
              IconButton(
                  onPressed: s.batasNunggak < 24 ? () => s.update((x) => x.batasNunggak++) : null,
                  icon: const Icon(Icons.add_circle_outline_rounded)),
            ]),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.account_balance_rounded),
            title: const Text('Semua iuran masuk ke Bendahara dulu'),
            subtitle: Text(s.lewatBendahara
                ? 'Aktif: bendahara menyalurkan ke seksi dengan nilai bebas (menu Penyaluran Kas)'
                : 'Mati: uang tiap rincian otomatis masuk ke seksinya'),
            value: s.lewatBendahara,
            onChanged: admin ? (v) => s.update((x) => x.lewatBendahara = v) : null,
          ),
          ListTile(
            leading: const Icon(Icons.send_rounded),
            title: const Text('Penyaluran Kas'),
            subtitle: const Text('Pilih seksi bendahara di Rincian Iuran'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PenyaluranPage())),
          ),
          ListTile(
            leading: const Icon(Icons.receipt_long_rounded),
            title: const Text('Nilai iuran (asli / kontrak)'),
            subtitle: const Text('Atur di Rincian Pembayaran Kas'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const KomponenPage())),
          ),
        ]),
        grup('Backup Otomatis', Icons.backup_rounded, [
          ListTile(
            leading: const Icon(Icons.history_rounded),
            title: const Text('Backup terakhir'),
            subtitle: Text(s.lastBackupTime == null
                ? 'Belum ada'
                : '${s.lastBackupTime}\n${s.lastBackupPath ?? ''}'),
            isThreeLine: s.lastBackupTime != null,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
            child: Text(
              'Tekan "Backup sekarang" untuk menyimpan data ke file "${BackupService.namaFile}" '
              '(nama file selalu sama, menimpa backup sebelumnya).',
              style: TextStyle(fontSize: 11.5, color: cs.outline),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Wrap(spacing: 8, runSpacing: 6, children: [
              FilledButton.tonalIcon(
                onPressed: () async {
                  try {
                    final path = await BackupService.backup(s);
                    if (context.mounted) Toast.show(context, path, judul: 'Backup tersimpan');
                  } catch (e) {
                    if (context.mounted) Toast.error(context, '$e');
                  }
                },
                icon: const Icon(Icons.save_rounded),
                label: const Text('Backup sekarang'),
              ),
              OutlinedButton.icon(
                onPressed: s.lastBackupPath == null
                    ? null
                    : () => FileService.share(s.lastBackupPath!, text: 'Backup Iuran RT'),
                icon: const Icon(Icons.share_rounded),
                label: const Text('Bagikan'),
              ),
              OutlinedButton.icon(
                onPressed: admin ? () => _restore(context) : () => _bukanAdmin(context),
                icon: const Icon(Icons.restore_rounded),
                label: const Text('Pulihkan'),
              ),
            ]),
          ),
        ]),
        grup('Mode Demo', Icons.science_rounded, [
          const ListTile(
            leading: Icon(Icons.info_outline_rounded),
            title: Text('Aplikasi Demo'),
            subtitle: Text('Tanpa aktivasi & login. Pembuat: Warung Aplikasi Madiun - 081330209797'),
          ),
          ListTile(
            leading: const Icon(Icons.restart_alt_rounded),
            title: const Text('Isi ulang data demo'),
            subtitle: const Text('Semua data diganti data contoh (60 warga, iuran 2 bulan)'),
            onTap: () => _isiUlangDemo(context),
          ),
        ]),
        const Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: Text('Iuran RT Demo v2.0.14', style: TextStyle(fontSize: 11))),
        ),
      ]),
    );
  }

  static double _terdekat(double v, List<double> opsi) {
    var best = opsi.first;
    for (final o in opsi) {
      if ((o - v).abs() < (best - v).abs()) best = o;
    }
    return best;
  }

  void _bukanAdmin(BuildContext context) =>
      Toast.warn(context, 'Hanya admin yang boleh mengubah bagian ini');

  Future<void> _profil(BuildContext context) async {
    final s = context.read<AppState>();
    final c = [
      TextEditingController(text: s.namaRt),
      TextEditingController(text: s.alamat),
      TextEditingController(text: s.kota),
      TextEditingController(text: s.ketua),
      TextEditingController(text: s.bendahara),
    ];
    const label = ['Nama RT/RW', 'Alamat', 'Kelurahan / Kota', 'Ketua RT', 'Bendahara'];
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Profil RT'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < c.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextField(controller: c[i], decoration: dec(label[i])),
              ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Simpan')),
        ],
      ),
    );
    if (ok != true) return;
    s.update((x) {
      x.namaRt = c[0].text.trim().isEmpty ? x.namaRt : c[0].text.trim();
      x.alamat = c[1].text.trim();
      x.kota = c[2].text.trim();
      x.ketua = c[3].text.trim();
      x.bendahara = c[4].text.trim();
    });
    if (context.mounted) Toast.show(context, 'Profil RT tersimpan');
  }

  Future<void> _mulai(BuildContext context) async {
    final s = context.read<AppState>();
    var per = s.mulaiIuran;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: const Text('Iuran mulai dihitung'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              width: 300,
              child: PeriodeBar(periode: per, onChanged: (v) => set(() => per = v)),
            ),
            const SizedBox(height: 8),
            const Text(
                'Bulan sebelum ini tidak dihitung tunggakan. Rumah yang punya isian "mulai iuran" sendiri tidak terpengaruh.',
                style: TextStyle(fontSize: 12)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Batal')),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Simpan')),
          ],
        ),
      ),
    );
    if (ok == true) s.update((x) => x.mulaiIuran = per);
  }

  Future<String?> _salinGambar(String nama) async {
    final r = await FilePicker.platform.pickFiles(type: FileType.image);
    final path = r?.files.single.path;
    if (path == null) return null;
    final dir = await getApplicationDocumentsDirectory();
    final ext = p.extension(path).isEmpty ? '.png' : p.extension(path);
    final tujuan = p.join(dir.path, '${nama}_${DateTime.now().millisecondsSinceEpoch}$ext');
    await File(path).copy(tujuan);
    return tujuan;
  }

  Future<void> _hapusLama(String? path) async {
    if (path == null) return;
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  Future<void> _pilihIkonDepan(BuildContext context) async {
    final s = context.read<AppState>();
    final pilih = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Ikon halaman depan', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 12),
            Wrap(spacing: 12, runSpacing: 12, alignment: WrapAlignment.center, children: [
              _opsiIkon(c, 0, Image.asset('assets/logo.png', width: 34, height: 34), s.iconDepan == 0),
              for (var i = 0; i < kIkonPilihan.length; i++)
                _opsiIkon(c, i + 1, Icon(kIkonPilihan[i], size: 30), s.iconDepan == i + 1),
              _opsiIkon(c, -1, const Icon(Icons.add_photo_alternate_rounded, size: 30), s.iconDepan == -1),
            ]),
            const SizedBox(height: 8),
            const Text('Ikon terakhir = pilih gambar dari galeri', style: TextStyle(fontSize: 11)),
          ]),
        ),
      ),
    );
    if (pilih == null) return;
    if (pilih == -1) {
      final path = await _salinGambar('logo_depan');
      if (path == null) return;
      final lama = s.logoDepanPath;
      s.update((x) {
        x.iconDepan = -1;
        x.logoDepanPath = path;
      });
      await _hapusLama(lama);
    } else {
      s.update((x) => x.iconDepan = pilih);
    }
    if (context.mounted) Toast.show(context, 'Ikon depan diperbarui');
  }

  Widget _opsiIkon(BuildContext c, int v, Widget isi, bool aktif) {
    final cs = Theme.of(c).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => Navigator.pop(c, v),
      child: Container(
        width: 60,
        height: 60,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: aktif ? cs.primaryContainer : cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: aktif ? cs.primary : Colors.transparent, width: 2),
        ),
        child: isi,
      ),
    );
  }

  Future<void> _pilihIkonLaporan(BuildContext context) async {
    final s = context.read<AppState>();
    final pilih = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: Image.asset('assets/logo.png', width: 36),
            title: const Text('Logo bawaan'),
            onTap: () => Navigator.pop(c, 0),
          ),
          ListTile(
            leading: const Icon(Icons.add_photo_alternate_rounded, size: 36),
            title: const Text('Pilih gambar dari galeri'),
            subtitle: const Text('mis. logo RT / kelurahan'),
            onTap: () => Navigator.pop(c, -1),
          ),
          const SizedBox(height: 10),
        ]),
      ),
    );
    if (pilih == null) return;
    if (pilih == -1) {
      final path = await _salinGambar('logo_laporan');
      if (path == null) return;
      final lama = s.logoLaporanPath;
      s.update((x) {
        x.iconLaporan = -1;
        x.logoLaporanPath = path;
      });
      await _hapusLama(lama);
    } else {
      s.update((x) => x.iconLaporan = 0);
    }
    if (context.mounted) Toast.show(context, 'Logo laporan diperbarui');
  }

  Future<void> _restore(BuildContext context) async {
    final s = context.read<AppState>();
    final r = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
    final bytes = r?.files.single.bytes;
    if (bytes == null || !context.mounted) return;
    if (!await konfirmasi(context, 'Pulihkan data?',
        'SEMUA data sekarang akan diganti dengan isi file backup "${r!.files.single.name}". Lanjutkan?',
        ya: 'Pulihkan', bahaya: true)) {
      return;
    }
    try {
      await BackupService.restore(bytes, s);
      if (!context.mounted) return;
      await DemoService.masukOtomatis(s);
      s.touch();
      if (!context.mounted) return;
      Toast.show(context, 'Data berhasil dipulihkan.');
      Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const DashboardPage()), (_) => false);
    } catch (e) {
      if (context.mounted) Toast.error(context, 'Gagal memulihkan: $e');
    }
  }

  Future<void> _isiUlangDemo(BuildContext context) async {
    final s = context.read<AppState>();
    if (!await konfirmasi(context, 'Isi ulang data demo?',
        'SEMUA data sekarang akan dihapus dan diganti data contoh. Lanjutkan?',
        ya: 'Isi ulang', bahaya: true)) {
      return;
    }
    try {
      await DemoService.isiDataDemo(s);
      if (!context.mounted) return;
      Toast.show(context, 'Data demo berhasil diisi ulang');
      Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const DashboardPage()), (_) => false);
    } catch (e) {
      if (context.mounted) Toast.error(context, 'Gagal mengisi data demo: $e');
    }
  }
}

extension on String {
  String ifKosong(String alt) => isEmpty ? alt : this;
}
