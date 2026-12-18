import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/hitung.dart';
import '../services/report_doc.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';

class LaporanPage extends StatefulWidget {
  const LaporanPage({super.key});
  @override
  State<LaporanPage> createState() => _LaporanPageState();
}

class _LaporanPageState extends State<LaporanPage> {
  String _periode = nowPeriode();
  JenisLaporan _jenis = JenisLaporan.rekap;
  LaporanData? _d;
  bool _muat = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _muat = true);
    final d = await LaporanData.load(_periode, context.read<AppState>().mulaiIuran);
    if (mounted) {
      setState(() {
        _d = d;
        _muat = false;
      });
    }
  }

  Future<void> _pdfRingkasan() async {
    final d = _d;
    if (d == null) return;
    await eksporDoc(context, ReportBuilder.build(JenisLaporan.ringkasan, d),
        'ringkasan_seksi_$_periode', 'pdf');
  }

  Future<void> _ekspor(String f) async {
    final d = _d;
    if (d == null) return;
    if (f.startsWith('semua_')) {
      await eksporDoc(context, ReportBuilder.semua(d), 'laporan_lengkap_$_periode', f.substring(6));
    } else {
      final nama = kNamaLaporan[_jenis]!.toLowerCase().replaceAll(' ', '_');
      await eksporDoc(context, ReportBuilder.build(_jenis, d), 'laporan_${nama}_$_periode', f);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final s = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Laporan'),
        actions: [
          IconButton(
            tooltip: 'PDF ringkasan per seksi',
            onPressed: _pdfRingkasan,
            icon: const Icon(Icons.summarize_rounded),
          ),
          TombolEkspor(onPilih: _ekspor, semua: true),
        ],
      ),
      body: Column(children: [
        PeriodeBar(
          periode: _periode,
          tahunan: _jenis == JenisLaporan.tahunan,
          onChanged: (p) {
            _periode = p;
            _load();
          },
        ),
        SizedBox(
          height: 46,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            children: [
              for (final j in JenisLaporan.values)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(kNamaLaporan[j]!),
                    selected: _jenis == j,
                    onSelected: (_) => setState(() => _jenis = j),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: _muat || _d == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 30),
                    children: [
                      Container(
                        margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: cs.primaryContainer,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(children: [
                          const LogoLaporan(size: 40),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(s.namaRt,
                                  style: TextStyle(
                                      fontWeight: FontWeight.w800, color: cs.onPrimaryContainer)),
                              Text(
                                  '${kNamaLaporan[_jenis]} • ${_jenis == JenisLaporan.tahunan ? 'Tahun ${periodeTahun(_periode)}' : periodeLabel(_periode)}',
                                  style: TextStyle(fontSize: 12, color: cs.onPrimaryContainer)),
                            ]),
                          ),
                        ]),
                      ),
                      ..._isi(_d!),
                    ],
                  ),
                ),
        ),
      ]),
    );
  }

  List<Widget> _isi(LaporanData d) {
    final doc = ReportBuilder.build(_jenis, d);
    final w = <Widget>[];
    switch (_jenis) {
      case JenisLaporan.ringkasan:
        w.add(Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
          child: FilledButton.icon(
            onPressed: _pdfRingkasan,
            icon: const Icon(Icons.picture_as_pdf_rounded),
            label: const Text('PDF Ringkasan per Seksi (siap cetak + tanda tangan)'),
          ),
        ));
        w.add(GrafikBatang(
          judul: 'Pemasukan vs pengeluaran per seksi',
          label: [for (final s in d.seksi) s.nama],
          seri: [
            [for (final s in d.seksi) s.masuk.toDouble()],
            [for (final s in d.seksi) s.keluar.toDouble()],
          ],
          warna: const [Color(0xFF43A047), Color(0xFFE53935)],
          namaSeri: const ['Pemasukan', 'Pengeluaran'],
        ));
        break;
      case JenisLaporan.rekap:
        w.add(_kpi(d));
        w.add(GrafikPie(
            judul: 'Pemasukan per seksi ${periodeLabel(d.periode)}',
            data: [for (final s in d.seksi) RBar(s.nama, s.masuk.toDouble(), s.warna)]));
        break;
      case JenisLaporan.seksi:
        w.add(GrafikBatang(
          judul: 'Masuk vs keluar per seksi',
          label: [for (final s in d.seksi) s.nama],
          seri: [
            [for (final s in d.seksi) s.masuk.toDouble()],
            [for (final s in d.seksi) s.keluar.toDouble()],
          ],
          warna: const [Color(0xFF43A047), Color(0xFFE53935)],
          namaSeri: const ['Masuk', 'Keluar'],
        ));
        break;
      case JenisLaporan.status:
        break;
      case JenisLaporan.tunggakan:
        final bars = doc.sections.first.bars;
        w.add(GrafikBatang(
          judul: 'Tunggakan terbesar',
          label: [for (final b in bars) b.label],
          seri: [
            [for (final b in bars) b.value]
          ],
          warna: const [Color(0xFFC62828)],
        ));
        break;
      case JenisLaporan.kas:
        w.add(GrafikPie(judul: 'Pengeluaran per seksi', data: doc.sections.first.bars));
        w.add(GrafikBatang(
          judul: 'Pengeluaran per bulan ${d.tahun}',
          label: bulanPendek,
          seri: [d.keluarTahun.map((e) => e.toDouble()).toList()],
          warna: const [Color(0xFFE53935)],
        ));
        break;
      case JenisLaporan.tahunan:
        w.add(GrafikBatang(
          judul: 'Iuran masuk per bulan ${d.tahun}',
          label: bulanPendek,
          seri: [
            [
              for (var m = 1; m <= 12; m++)
                d.warga.rumah
                    .fold<int>(0, (a, r) => a + (d.warga.paidOf(r)[periodeKey(d.tahun, m)] ?? 0))
                    .toDouble()
            ]
          ],
          warna: const [Color(0xFF1E88E5)],
        ));
        w.add(GrafikBatang(
          judul: 'Arus kas tahun ${d.tahun}',
          label: bulanPendek,
          seri: [
            [for (var i = 0; i < 12; i++) (d.iuranTahun[i] + d.masukLainTahun[i]).toDouble()],
            d.keluarTahun.map((e) => e.toDouble()).toList(),
          ],
          warna: const [Color(0xFF43A047), Color(0xFFE53935)],
          namaSeri: const ['Pemasukan', 'Pengeluaran'],
        ));
        break;
      case JenisLaporan.warga:
        final asli = d.warga.rumah.where((r) => !r.kontrak).length;
        w.add(GrafikPie(judul: 'Komposisi warga', data: [
          RBar('Warga asli', asli.toDouble(), 0xFF1E88E5),
          RBar('Kontrak', (d.warga.rumah.length - asli).toDouble(), 0xFFEF6C00),
        ]));
        break;
    }
    for (final sec in doc.sections) {
      w.add(_tabel(sec));
    }
    return w;
  }

  Widget _kpi(LaporanData d) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
        child: GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 2.6,
          children: [
            StatCard(judul: 'Saldo awal', nilai: rupiah(d.saldoAwal), ikon: Icons.account_balance_wallet_rounded, warna: const Color(0xFF546E7A)),
            StatCard(judul: 'Iuran masuk', nilai: rupiah(d.iuran), ikon: Icons.south_west_rounded, warna: const Color(0xFF2E7D32)),
            StatCard(judul: 'Pemasukan lain', nilai: rupiah(d.masukLain), ikon: Icons.savings_rounded, warna: const Color(0xFF00897B)),
            StatCard(judul: 'Pengeluaran', nilai: rupiah(d.keluar), ikon: Icons.north_east_rounded, warna: const Color(0xFFC62828)),
            StatCard(judul: 'Saldo akhir', nilai: rupiah(d.saldoAkhir), ikon: Icons.account_balance_rounded, warna: const Color(0xFF1565C0)),
            StatCard(judul: 'Total tunggakan', nilai: rupiah(d.warga.totalTunggakan), ikon: Icons.money_off_rounded, warna: const Color(0xFFEF6C00)),
          ],
        ),
      );

  static const _angka = TextStyle(fontFeatures: [FontFeature.tabularFigures()]);

  Widget _tabel(RSection sec) {
    final cs = Theme.of(context).colorScheme;
    String f(Object? v, int c) {
      if (v == null) return '';
      if (v is num && sec.money.contains(c)) return angka(v);
      return v.toString();
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
          child: Text(sec.title, style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
        for (final i in sec.info)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                  flex: 5,
                  child: Text(i[0], style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, height: 1.2))),
              Expanded(
                flex: 6,
                child: Text(i[1],
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                        fontFeatures: [FontFeature.tabularFigures()])),
              ),
            ]),
          ),
        if (sec.info.isNotEmpty) const SizedBox(height: 4),
        if (sec.headers.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(8),
            child: DataTable(
              // tinggi baris rapat, ikut skala huruf HP
              headingRowHeight: 11.5 * 1.2 * MediaQuery.textScalerOf(context).scale(1) + 10,
              dataRowMinHeight: 11.5 * 1.15 * MediaQuery.textScalerOf(context).scale(1) + 7,
              dataRowMaxHeight: 11.5 * 1.15 * MediaQuery.textScalerOf(context).scale(1) + 7,
              horizontalMargin: 8,
              columnSpacing: 12,
              headingRowColor: WidgetStatePropertyAll(cs.primary),
              headingTextStyle: TextStyle(color: cs.onPrimary, fontWeight: FontWeight.w700, fontSize: 11.5),
              dataTextStyle: TextStyle(fontSize: 11.5, color: cs.onSurface, height: 1.15),
              columns: [
                for (var c = 0; c < sec.headers.length; c++)
                  DataColumn(label: Text(sec.headers[c]), numeric: sec.money.contains(c)),
              ],
              rows: [
                for (final r in sec.rows)
                  DataRow(cells: [
                    for (var c = 0; c < sec.headers.length; c++)
                      DataCell(Text(c < r.length ? f(r[c], c) : '',
                          style: sec.money.contains(c) ? _angka : null)),
                  ]),
                if (sec.footer != null)
                  DataRow(
                    color: WidgetStatePropertyAll(cs.secondaryContainer),
                    cells: [
                      for (var c = 0; c < sec.headers.length; c++)
                        DataCell(Text(c < sec.footer!.length ? f(sec.footer![c], c) : '',
                            style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontFeatures: [FontFeature.tabularFigures()]))),
                    ],
                  ),
              ],
            ),
          ),
      ]),
    );
  }
}
