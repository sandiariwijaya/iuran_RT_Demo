import 'package:flutter/material.dart';

import '../services/report_doc.dart';
import '../utils/format.dart';
import 'common.dart';

/// Lembar rekap yang muncul saat card / chip diketuk.
/// Menampilkan isi [doc] dan tombol ekspor PDF / Excel.
/// [labelFilter] + [onFilter] → tombol untuk menyaring / mengurutkan data di halaman.
Future<void> lembarRekap(
  BuildContext context, {
  required ReportDoc doc,
  required String namaFile,
  String? labelFilter,
  VoidCallback? onFilter,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (c) {
      final cs = Theme.of(c).colorScheme;
      return SizedBox(
        height: MediaQuery.of(c).size.height * 0.82,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
            child: Column(children: [
              Text(doc.title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, height: 1.1)),
              Text(doc.subtitle, style: TextStyle(fontSize: 12, color: cs.outline, height: 1.1)),
            ]),
          ),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(12, 4, 12, 8), children: [
              for (final s in doc.sections) _bagian(c, s),
            ]),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(12, 8, 12, 8 + MediaQuery.of(c).padding.bottom),
            decoration: BoxDecoration(
              color: cs.surfaceContainerLow,
              boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 8, offset: Offset(0, -2))],
            ),
            child: Row(children: [
              if (onFilter != null) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(c);
                      onFilter();
                    },
                    icon: const Icon(Icons.filter_list_rounded, size: 18),
                    label: FittedBox(child: Text(labelFilter ?? 'Saring data')),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => eksporDoc(c, doc, namaFile, 'xlsx'),
                  icon: const Icon(Icons.table_chart_rounded, size: 18, color: Colors.green),
                  label: const FittedBox(child: Text('Excel')),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => eksporDoc(c, doc, namaFile, 'jpg'),
                  icon: const Icon(Icons.image_rounded, size: 18, color: Colors.indigo),
                  label: const FittedBox(child: Text('JPG')),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => eksporDoc(c, doc, namaFile, 'pdf'),
                  icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                  label: const Text('PDF'),
                ),
              ),
            ]),
          ),
        ]),
      );
    },
  );
}

Widget _bagian(BuildContext context, RSection s) {
  final cs = Theme.of(context).colorScheme;
  String f(Object? v, int c) {
    if (v == null) return '';
    if (v is num && s.money.contains(c)) return angka(v);
    return v.toString();
  }

  return Container(
    margin: const EdgeInsets.only(bottom: 8),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: cs.outlineVariant),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 2),
        child: Text(s.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, height: 1.1)),
      ),
      for (final i in s.info)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
          child: Row(children: [
            Expanded(child: Text(i[0], style: const TextStyle(fontSize: 12, height: 1.1))),
            Flexible(
              child: Text(i[1],
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, height: 1.1)),
            ),
          ]),
        ),
      if (s.headers.isNotEmpty)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.all(6),
          child: DataTable(
            // tinggi baris rapat, ikut skala huruf HP
            headingRowHeight: 11 * 1.2 * MediaQuery.textScalerOf(context).scale(1) + 10,
            dataRowMinHeight: 11 * 1.15 * MediaQuery.textScalerOf(context).scale(1) + 7,
            dataRowMaxHeight: 11 * 1.15 * MediaQuery.textScalerOf(context).scale(1) + 7,
            horizontalMargin: 6,
            columnSpacing: 12,
            headingRowColor: WidgetStatePropertyAll(cs.primary),
            headingTextStyle: TextStyle(color: cs.onPrimary, fontWeight: FontWeight.w700, fontSize: 11),
            dataTextStyle: TextStyle(fontSize: 11, color: cs.onSurface, height: 1.1),
            columns: [
              for (var c = 0; c < s.headers.length; c++)
                DataColumn(label: Text(s.headers[c]), numeric: s.money.contains(c)),
            ],
            rows: [
              for (final r in s.rows)
                DataRow(cells: [
                  for (var c = 0; c < s.headers.length; c++) DataCell(Text(c < r.length ? f(r[c], c) : '')),
                ]),
              if (s.footer != null)
                DataRow(
                  color: WidgetStatePropertyAll(cs.secondaryContainer),
                  cells: [
                    for (var c = 0; c < s.headers.length; c++)
                      DataCell(Text(c < s.footer!.length ? f(s.footer![c], c) : '',
                          style: const TextStyle(fontWeight: FontWeight.w800))),
                  ],
                ),
            ],
          ),
        ),
      if (s.headers.isNotEmpty && s.rows.isEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
          child: Text('Tidak ada data', style: TextStyle(fontSize: 12, color: cs.outline)),
        ),
    ]),
  );
}
