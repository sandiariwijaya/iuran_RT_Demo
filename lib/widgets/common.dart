import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../services/excel_service.dart';
import '../services/file_service.dart';
import '../services/pdf_service.dart';
import '../services/report_doc.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import 'toast.dart';

InputDecoration dec(String label, {String? hint, IconData? icon, String? prefix}) =>
    InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: icon == null ? null : Icon(icon, size: 20),
      prefixText: prefix,
      isDense: true,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
    );

Future<bool> konfirmasi(BuildContext context, String judul, String pesan,
    {String ya = 'Ya', bool bahaya = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(judul),
      content: Text(pesan),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
        FilledButton(
          style: bahaya
              ? FilledButton.styleFrom(backgroundColor: Colors.red.shade700)
              : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(ya),
        ),
      ],
    ),
  );
  return r ?? false;
}

/// Logo halaman depan (login & dashboard)
class AppLogo extends StatelessWidget {
  final double size;
  final bool kotak; // true = bentuk kotak (sudut membulat), dipakai di login
  const AppLogo({super.key, this.size = 64, this.kotak = false});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;
    if (s.iconDepan == -1 &&
        s.logoDepanPath != null &&
        File(s.logoDepanPath!).existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.22),
        child: Image.file(File(s.logoDepanPath!),
            width: size, height: size, fit: BoxFit.cover),
      );
    }
    if (s.iconDepan > 0 && s.iconDepan <= kIkonPilihan.length) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: kotak ? BoxShape.rectangle : BoxShape.circle,
          borderRadius: kotak ? BorderRadius.circular(size * 0.22) : null,
          gradient: LinearGradient(
              colors: [cs.primary, cs.tertiary],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight),
        ),
        child: Icon(kIkonPilihan[s.iconDepan - 1],
            color: Colors.white, size: size * 0.56),
      );
    }
    if (kotak) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.22),
        child: Image.asset('assets/icon.png', width: size, height: size, fit: BoxFit.cover),
      );
    }
    return Image.asset('assets/logo.png', width: size, height: size);
  }
}

/// Logo yang dipakai di laporan
class LogoLaporan extends StatelessWidget {
  final double size;
  const LogoLaporan({super.key, this.size = 40});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    if (s.iconLaporan == -1 &&
        s.logoLaporanPath != null &&
        File(s.logoLaporanPath!).existsSync()) {
      return Image.file(File(s.logoLaporanPath!),
          width: size, height: size, fit: BoxFit.contain);
    }
    return Image.asset('assets/logo.png', width: size, height: size);
  }
}

class PeriodeBar extends StatelessWidget {
  final String periode;
  final ValueChanged<String> onChanged;
  final bool tahunan;
  final Widget? trailing;
  const PeriodeBar(
      {super.key,
      required this.periode,
      required this.onChanged,
      this.tahunan = false,
      this.trailing});

  Future<void> _pilih(BuildContext context) async {
    var th = periodeTahun(periode);
    final hasil = await showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          titlePadding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
          title: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            IconButton(
                onPressed: () => set(() => th--),
                icon: const Icon(Icons.chevron_left_rounded)),
            Text('$th'),
            IconButton(
                onPressed: () => set(() => th++),
                icon: const Icon(Icons.chevron_right_rounded)),
          ]),
          content: SizedBox(
            width: 300,
            child: tahunan
                ? FilledButton(
                    onPressed: () => Navigator.pop(c, periodeKey(th, 1)),
                    child: Text('Pilih tahun $th'))
                : Wrap(spacing: 6, runSpacing: 6, children: [
                    for (var m = 1; m <= 12; m++)
                      SizedBox(
                        width: 84,
                        child: periodeKey(th, m) == periode
                            ? FilledButton(
                                onPressed: () => Navigator.pop(c, periodeKey(th, m)),
                                child: Text(bulanPendek[m - 1]))
                            : OutlinedButton(
                                onPressed: () => Navigator.pop(c, periodeKey(th, m)),
                                child: Text(bulanPendek[m - 1])),
                      )
                  ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, nowPeriode()),
                child: const Text('Bulan ini')),
          ],
        ),
      ),
    );
    if (hasil != null) onChanged(hasil);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final langkah = tahunan ? 12 : 1;
    return Container(
      color: cs.surfaceContainerHighest,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Row(children: [
        IconButton(
            onPressed: () => onChanged(geserPeriode(periode, -langkah)),
            icon: const Icon(Icons.chevron_left_rounded)),
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => _pilih(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.calendar_month_rounded, size: 18, color: cs.primary),
                const SizedBox(width: 6),
                Text(
                    tahunan
                        ? 'Tahun ${periodeTahun(periode)}'
                        : periodeLabel(periode),
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
        ),
        IconButton(
            onPressed: () => onChanged(geserPeriode(periode, langkah)),
            icon: const Icon(Icons.chevron_right_rounded)),
        if (trailing != null) trailing!,
      ]),
    );
  }
}

/// Area yang bisa di-zoom (cubit) & digeser ke kanan-kiri-atas-bawah.
class ZoomArea extends StatefulWidget {
  final Widget child;
  final double minScale;
  final double maxScale;
  const ZoomArea(
      {super.key, required this.child, this.minScale = 0.3, this.maxScale = 4});
  @override
  State<ZoomArea> createState() => _ZoomAreaState();
}

class _ZoomAreaState extends State<ZoomArea> {
  final _c = TransformationController();

  void _zoom(double f) {
    final cur = _c.value.getMaxScaleOnAxis();
    final ns = (cur * f).clamp(widget.minScale, widget.maxScale).toDouble();
    final t = _c.value.getTranslation();
    final m = Matrix4.diagonal3Values(ns, ns, 1);
    m.setTranslationRaw(t.x * ns / cur, t.y * ns / cur, 0);
    _c.value = m;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      Positioned.fill(
        child: InteractiveViewer(
          transformationController: _c,
          constrained: false,
          minScale: widget.minScale,
          maxScale: widget.maxScale,
          boundaryMargin: const EdgeInsets.all(120),
          child: widget.child,
        ),
      ),
      Positioned(
        left: 8,
        bottom: 8,
        child: Material(
          elevation: 3,
          borderRadius: BorderRadius.circular(24),
          color: Theme.of(context).colorScheme.surface.withAlpha(235),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
                tooltip: 'Perkecil',
                onPressed: () => _zoom(0.8),
                icon: const Icon(Icons.zoom_out_rounded)),
            IconButton(
                tooltip: 'Reset',
                onPressed: () => _c.value = Matrix4.identity(),
                icon: const Icon(Icons.fit_screen_rounded)),
            IconButton(
                tooltip: 'Perbesar',
                onPressed: () => _zoom(1.25),
                icon: const Icon(Icons.zoom_in_rounded)),
          ]),
        ),
      ),
    ]);
  }
}

class StatCard extends StatelessWidget {
  final String judul;
  final String nilai;
  final IconData ikon;
  final Color warna;
  final VoidCallback? onTap;
  const StatCard(
      {super.key,
      required this.judul,
      required this.nilai,
      required this.ikon,
      required this.warna,
      this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: warna.withAlpha(28),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(color: warna, borderRadius: BorderRadius.circular(10)),
              child: Icon(ikon, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(judul,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, height: 1.1)),
                Text(nilai,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w800, color: warna, height: 1.1)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class Kosong extends StatelessWidget {
  final IconData ikon;
  final String teks;
  const Kosong({super.key, required this.ikon, required this.teks});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(ikon, size: 64, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 8),
            Text(teks, textAlign: TextAlign.center),
          ]),
        ),
      );
}

class Judul extends StatelessWidget {
  final String teks;
  final Widget? aksi;
  const Judul(this.teks, {super.key, this.aksi});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        child: Row(children: [
          Container(
              width: 4,
              height: 16,
              decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary,
                  borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 6),
          Expanded(
              child: Text(teks,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
          if (aksi != null) aksi!,
        ]),
      );
}

/// Tombol ekspor XLSX / PDF / JPG
class TombolEkspor extends StatelessWidget {
  final void Function(String format) onPilih;
  final bool semua;
  const TombolEkspor({super.key, required this.onPilih, this.semua = false});
  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
        tooltip: 'Ekspor',
        icon: const Icon(Icons.file_download_rounded),
        onSelected: onPilih,
        itemBuilder: (_) => [
          const PopupMenuItem(
              value: 'xlsx',
              child: ListTile(
                  leading: Icon(Icons.table_chart_rounded, color: Colors.green),
                  title: Text('Ekspor Excel (.xlsx)'))),
          const PopupMenuItem(
              value: 'pdf',
              child: ListTile(
                  leading: Icon(Icons.picture_as_pdf_rounded, color: Colors.red),
                  title: Text('Ekspor PDF'))),
          const PopupMenuItem(
              value: 'jpg',
              child: ListTile(
                  leading: Icon(Icons.image_rounded, color: Colors.indigo),
                  title: Text('Ekspor Gambar (JPG)'))),
          if (semua) ...[
            const PopupMenuDivider(),
            const PopupMenuItem(
                value: 'semua_xlsx',
                child: ListTile(
                    leading: Icon(Icons.library_books_rounded),
                    title: Text('Semua laporan (.xlsx)'))),
            const PopupMenuItem(
                value: 'semua_pdf',
                child: ListTile(
                    leading: Icon(Icons.library_books_rounded),
                    title: Text('Semua laporan (PDF)'))),
          ],
        ],
      );
}

Future<void> eksporDoc(
    BuildContext context, ReportDoc doc, String namaDasar, String format) async {
  final s = context.read<AppState>();
  final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
  final nama = '${namaDasar}_$stamp.$format';
  try {
    final List<int> bytes = switch (format) {
      'pdf' => await PdfService.build(doc, s),
      'jpg' => await PdfService.pdfKeJpg(await PdfService.build(doc, s)),
      _ => ExcelService.fromDoc(doc, s.namaRt, s.seedColor),
    };
    final f = await FileService.saveBytes(nama, bytes);
    if (!context.mounted) return;
    Toast.show(context, '$nama berhasil dibuat', judul: 'Ekspor selesai');
    await lembarFile(context, f.path, bukaOtomatis: format == 'pdf' || format == 'jpg');
  } catch (e) {
    if (context.mounted) Toast.error(context, 'Ekspor gagal: $e');
  }
}

Future<void> lembarFile(BuildContext context, String path,
    {bool bukaOtomatis = false}) async {
  Future<void> buka() async {
    final err = await FileService.open(path);
    if (err != null && context.mounted) {
      Toast.warn(context, 'Tidak ada aplikasi untuk membuka file ini. Gunakan Bagikan. ($err)');
    }
  }

  if (bukaOtomatis) await buka();
  if (!context.mounted) return;
  await showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.task_alt_rounded, color: Colors.green, size: 40),
          const SizedBox(height: 6),
          const Text('File tersimpan', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          SelectableText(path, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12)),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
                child: FilledButton.icon(
                    onPressed: buka,
                    icon: const Icon(Icons.open_in_new_rounded),
                    label: const Text('Buka'))),
            const SizedBox(width: 8),
            Expanded(
                child: OutlinedButton.icon(
                    onPressed: () => FileService.share(path),
                    icon: const Icon(Icons.share_rounded),
                    label: const Text('Bagikan'))),
          ]),
        ]),
      ),
    ),
  );
}

Color warnaStatus(String s) {
  switch (s) {
    case 'lunas':
      return const Color(0xFF2E7D32);
    case 'kurang':
      return const Color(0xFFF9A825);
    case 'belum':
      return const Color(0xFFC62828);
    default:
      return const Color(0xFF9E9E9E);
  }
}
