import 'dart:ui' as ui;
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:image/image.dart' as img;
import 'package:printing/printing.dart';

import '../state/app_state.dart';
import '../utils/format.dart';
import 'demo_service.dart';
import 'report_doc.dart';

class PdfService {
  static Future<Uint8List?> _logo(AppState s) async {
    try {
      if (s.iconLaporan == -1 && s.logoLaporanPath != null) {
        final f = File(s.logoLaporanPath!);
        if (await f.exists()) return await f.readAsBytes();
      }
      final b = await rootBundle.load('assets/logo.png');
      return b.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  static String _fmt(Object? v, bool money) {
    if (v == null) return '';
    if (v is int) return money ? angka(v) : v.toString();
    if (v is double) return money ? angka(v.round()) : v.toString();
    return v.toString();
  }

  static Future<Uint8List> build(ReportDoc doc, AppState s) async {
    final logoBytes = await _logo(s);
    final logo = logoBytes == null ? null : pw.MemoryImage(logoBytes);
    final warna = PdfColor.fromInt(s.seedColor);
    final format = doc.landscape ? PdfPageFormat.a4.landscape : PdfPageFormat.a4;
    final lebarIsi = format.width - 56;
    final dicetak = waktuLabel(DateTime.now());

    final pdf = pw.Document(title: doc.title, author: s.namaRt);
    pdf.addPage(pw.MultiPage(
      pageTheme: pw.PageTheme(
        pageFormat: format,
        margin: const pw.EdgeInsets.fromLTRB(28, 24, 28, 28),
        // VERSI DEMO: gambar air miring di tengah setiap halaman
        buildForeground: (ctx) => pw.FullPage(
          ignoreMargins: true,
          child: pw.Center(
            child: pw.Transform.rotate(
              angle: 0.55,
              child: pw.Opacity(
                opacity: 0.16,
                child: pw.Text(DemoService.teksWatermark,
                    style: pw.TextStyle(
                        fontSize: 26, fontWeight: pw.FontWeight.bold, color: PdfColors.grey800)),
              ),
            ),
          ),
        ),
      ),
      header: (ctx) {
        if (ctx.pageNumber != 1) return pw.SizedBox();
        return pw.Column(children: [
          pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
            if (logo != null)
              pw.Container(
                  width: 46,
                  height: 46,
                  margin: const pw.EdgeInsets.only(right: 10),
                  child: pw.Image(logo, fit: pw.BoxFit.contain)),
            pw.Expanded(
              child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(s.namaRt.toUpperCase(),
                        style: pw.TextStyle(
                            fontSize: 14, fontWeight: pw.FontWeight.bold, color: warna)),
                    if (s.alamat.isNotEmpty || s.kota.isNotEmpty)
                      pw.Text(
                          [s.alamat, s.kota].where((e) => e.isNotEmpty).join(', '),
                          style: const pw.TextStyle(fontSize: 9)),
                  ]),
            ),
          ]),
          pw.SizedBox(height: 4),
          pw.Container(height: 2, color: warna),
          pw.SizedBox(height: 8),
          pw.Center(
              child: pw.Text(doc.title,
                  style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold))),
          pw.Center(
              child: pw.Text(doc.subtitle, style: const pw.TextStyle(fontSize: 10))),
          pw.SizedBox(height: 8),
        ]);
      },
      footer: (ctx) => pw.Container(
        alignment: pw.Alignment.centerRight,
        margin: const pw.EdgeInsets.only(top: 6),
        child: pw.Text('Dicetak $dicetak  -  Hal ${ctx.pageNumber}/${ctx.pagesCount}',
            style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey600)),
      ),
      build: (ctx) {
        final out = <pw.Widget>[];
        for (final sec in doc.sections) {
          out.add(pw.Container(
            margin: pw.EdgeInsets.only(top: sec.rapat ? 5 : 8, bottom: sec.rapat ? 2 : 4),
            padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: pw.BoxDecoration(
                color: PdfColors.grey200,
                border: pw.Border(left: pw.BorderSide(color: warna, width: 3))),
            child: pw.Text(sec.title,
                style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold)),
          ));
          // angka rupiah rata kanan dalam satu kolom selebar nilai terpanjang
          final uang = sec.info.where((i) => i[1].startsWith('Rp') || i[1].startsWith('-Rp'));
          final lebarUang = uang.isEmpty
              ? 0.0
              : uang.map((i) => i[1].length).reduce((a, b) => a > b ? a : b) * 5.6 + 6;
          for (final i in sec.info) {
            final isUang = i[1].startsWith('Rp') || i[1].startsWith('-Rp');
            final gaya = pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold);
            out.add(pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.SizedBox(width: 150, child: pw.Text(i[0], style: const pw.TextStyle(fontSize: 9))),
              pw.Text(': ', style: gaya),
              isUang
                  ? pw.SizedBox(
                      width: lebarUang,
                      child: pw.Text(i[1], style: gaya, textAlign: pw.TextAlign.right))
                  : pw.Expanded(child: pw.Text(i[1], style: gaya)),
            ]));
          }
          if (sec.info.isNotEmpty) out.add(pw.SizedBox(height: 4));
          if (sec.headers.isNotEmpty) {
            final baris = <List<String>>[
              for (final r in sec.rows)
                [for (var c = 0; c < r.length; c++) _fmt(r[c], sec.money.contains(c))],
            ];
            final kaki = sec.footer == null
                ? null
                : [for (var c = 0; c < sec.footer!.length; c++) _fmt(sec.footer![c], sec.money.contains(c))];
            final kecil = sec.headers.length > 10;
            final rapat = sec.rapat || sec.duaKolom;
            pw.Widget tabel(List<List<String>> data) => pw.TableHelper.fromTextArray(
                  headers: sec.headers,
                  data: data,
                  border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.4),
                  headerStyle: pw.TextStyle(
                      fontSize: kecil ? 7 : (rapat ? 7.8 : 8.5),
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.white),
                  headerDecoration: pw.BoxDecoration(color: warna),
                  cellStyle: pw.TextStyle(fontSize: kecil ? 6.8 : (rapat ? 7.6 : 8.2)),
                  cellPadding: pw.EdgeInsets.symmetric(horizontal: rapat ? 2.5 : 3, vertical: rapat ? 1 : 2),
                  oddRowDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
                  cellAlignments: {
                    for (final c in sec.money) c: pw.Alignment.centerRight,
                  },
                  columnWidths: {
                    for (var c = 0; c < sec.headers.length; c++)
                      c: pw.FlexColumnWidth(sec.widths[c] ?? (sec.money.contains(c) ? 1.1 : 1.2)),
                  },
                );
            if (sec.duaKolom && baris.length > 1) {
              // bagi 2 kolom berdampingan; baris TOTAL di bawah kolom kanan
              final separuh = (baris.length + 1) ~/ 2;
              final kiri = baris.sublist(0, separuh);
              final kanan = [...baris.sublist(separuh), if (kaki != null) kaki];
              out.add(pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Expanded(child: tabel(kiri)),
                pw.SizedBox(width: 6),
                pw.Expanded(child: tabel(kanan)),
              ]));
            } else {
              out.add(tabel([...baris, if (kaki != null) kaki]));
            }
          }
          if (sec.bars.isNotEmpty) {
            out.add(_bars(sec, lebarIsi));
          }
        }
        if (doc.ttd) out.add(_tandaTangan(s));
        return out;
      },
    ));
    return pdf.save();
  }

  /// Ubah PDF menjadi 1 gambar JPG (semua halaman disusun ke bawah).
  static Future<Uint8List> pdfKeJpg(Uint8List pdf, {double dpi = 150, int kualitas = 90}) async {
    final halaman = <ui.Image>[];
    await for (final r in Printing.raster(pdf, dpi: dpi)) {
      halaman.add(await r.toImage());
    }
    if (halaman.isEmpty) throw Exception('PDF kosong');
    Future<Uint8List> jpg(ui.Image im) async {
      final rgba = (await im.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      final gambar = img.Image.fromBytes(
          width: im.width, height: im.height, bytes: rgba.buffer, numChannels: 4);
      // JPG tidak punya transparansi: tempel di atas latar putih
      final latar = img.Image(width: im.width, height: im.height)..clear(img.ColorRgb8(255, 255, 255));
      img.compositeImage(latar, gambar);
      return img.encodeJpg(latar, quality: kualitas);
    }

    if (halaman.length == 1) return jpg(halaman.first);
    const jarak = 12;
    final w = halaman.map((e) => e.width).reduce((a, b) => a > b ? a : b);
    final h = halaman.fold<int>(0, (a, e) => a + e.height) + jarak * (halaman.length - 1);
    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec);
    c.drawRect(ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), ui.Paint()..color = const ui.Color(0xFFE0E0E0));
    var y = 0.0;
    for (final im in halaman) {
      c.drawImage(im, ui.Offset(0, y), ui.Paint());
      y += im.height + jarak;
    }
    final gabung = await rec.endRecording().toImage(w, h);
    return jpg(gabung);
  }

  static pw.Widget _tandaTangan(AppState s) {
    final tgl = tglLabel(tglIso(DateTime.now()));
    pw.Widget kol(String atas, String jabatan, String nama) => pw.Expanded(
          child: pw.Column(children: [
            pw.Text(atas, style: const pw.TextStyle(fontSize: 9)),
            pw.Text(jabatan, style: const pw.TextStyle(fontSize: 9)),
            pw.SizedBox(height: 46),
            pw.Text(nama.isEmpty ? '(.................................)' : nama,
                style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold)),
          ]),
        );
    return pw.Padding(
      padding: const pw.EdgeInsets.only(top: 22),
      child: pw.Row(children: [
        kol('Mengetahui,', 'Ketua ${s.namaRt}', s.ketua),
        kol('${s.kota.isEmpty ? '' : '${s.kota}, '}$tgl', 'Bendahara', s.bendahara),
      ]),
    );
  }

  static pw.Widget _bars(RSection sec, double lebarIsi) {
    final max = sec.bars.fold<double>(0, (a, b) => b.value.abs() > a ? b.value.abs() : a);
    final lebarBar = lebarIsi - 200;
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 8),
      padding: const pw.EdgeInsets.all(6),
      decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey300, width: 0.5),
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4))),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text('Diagram: ${sec.barTitle ?? sec.title}',
            style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 4),
        for (final b in sec.bars)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 1.2),
            child: pw.Row(children: [
              pw.SizedBox(
                  width: 110,
                  child: pw.Text(b.label,
                      maxLines: 1, style: const pw.TextStyle(fontSize: 7.5))),
              pw.Container(
                width: max <= 0 ? 0.5 : (b.value.abs() / max * lebarBar).clamp(0.5, lebarBar).toDouble(),
                height: 8,
                color: b.value < 0 ? PdfColors.red : PdfColor.fromInt(b.color),
              ),
              pw.SizedBox(width: 4),
              pw.Text(angka(b.value.round()), style: const pw.TextStyle(fontSize: 7.5)),
            ]),
          ),
      ]),
    );
  }
}
