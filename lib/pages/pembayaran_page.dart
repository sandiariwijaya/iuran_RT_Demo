import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../db/repo.dart';
import '../models.dart';
import '../services/hitung.dart';
import '../services/report_doc.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/denah_grid.dart';
import '../widgets/peta_status.dart';
import '../widgets/rekap_sheet.dart';
import '../widgets/tabel_tetap.dart';
import 'bayar_sheet.dart';
import 'peta_page.dart';

class PembayaranPage extends StatefulWidget {
  const PembayaranPage({super.key});
  @override
  State<PembayaranPage> createState() => _PembayaranPageState();
}

class _PembayaranPageState extends State<PembayaranPage> {
  String _periode = nowPeriode();
  DataWarga? _w;
  List<TitikPeta> _titik = [];
  String _cari = '';
  String? _filter; // lunas / kurang / belum / bebas

  static const _namaFilter = {
    'lunas': 'Lunas',
    'kurang': 'Kurang bayar',
    'belum': 'Belum bayar',
    'bebas': 'Bebas iuran',
  };

  bool _cocok(Rumah r) {
    final f = _filter;
    if (f == null) return true;
    final st = _w!.statusOf(r, _periode);
    return switch (f) {
      'lunas' => st == StatusBayar.lunas,
      'kurang' => st == StatusBayar.sebagian,
      'belum' => st == StatusBayar.belum,
      'bebas' => r.bebas,
      _ => true,
    };
  }

  bool _cocokStatus(Rumah r, String f) {
    final simpan = _filter;
    _filter = f;
    final hasil = _cocok(r);
    _filter = simpan;
    return hasil;
  }

  Widget _redup(bool cocok, Widget w) => cocok ? w : Opacity(opacity: 0.22, child: w);

  /// Rekap untuk chip Lunas / Kurang / Belum / Bebas
  ReportDoc _docStatus(String f) {
    final w = _w!;
    final list = w.rumah.where((r) => _cocokStatus(r, f)).toList();
    if (f == 'belum') {
      list.sort((a, b) => w.tunggakanOf(b).nominal.compareTo(w.tunggakanOf(a).nominal));
    }
    var no = 1, tTarif = 0, tBayar = 0, tTung = 0;
    final rows = <List<Object?>>[];
    for (final r in list) {
      final t = w.tunggakanOf(r);
      final bayar = w.paidOf(r)[_periode] ?? 0;
      tTarif += w.tarifOf(r);
      tBayar += bayar;
      tTung += t.nominal;
      rows.add([no++, r.judul, r.namaGabung, r.statusLabel, w.tarifOf(r), bayar, t.jumlah, t.nominal]);
    }
    return ReportDoc('REKAP ${_namaFilter[f]!.toUpperCase()}', 'Periode ${periodeLabel(_periode)}', [
      RSection(
        title: '${_namaFilter[f]} ${periodeLabel(_periode)}',
        sheet: _namaFilter[f],
        info: [
          ['Jumlah rumah', '${list.length} rumah'],
          ['Dibayar bulan ini', rupiah(tBayar)],
          if (tTung > 0) ['Total tunggakan', rupiah(tTung)],
        ],
        headers: ['No', 'Rumah', 'Nama', 'Status', 'Iuran', 'Dibayar', 'Nunggak (bln)', 'Tunggakan'],
        rows: rows,
        footer: ['', 'TOTAL', '', '', tTarif, tBayar, '', tTung],
        money: {4, 5, 7},
        widths: {0: 0.5, 2: 2.4},
      ),
    ]);
  }

  ReportDoc _docTerkumpul() {
    final w = _w!;
    final list = w.rumah.where((r) => w.diterimaOf(r, _periode) > 0).toList();
    var no = 1, total = 0, iniBulan = 0, lalu = 0, muka = 0;
    final rows = <List<Object?>>[];
    for (final r in list) {
      final untuk = w.diterimaUntuk(r, _periode);
      final v = untuk.values.fold<int>(0, (a, b) => a + b);
      total += v;
      untuk.forEach((p, j) {
        final c = p.compareTo(_periode);
        if (c == 0) {
          iniBulan += j;
        } else if (c < 0) {
          lalu += j;
        } else {
          muka += j;
        }
      });
      rows.add([no++, r.judul, r.namaGabung, v, untuk.keys.map(periodePendek).join(', ')]);
    }
    return ReportDoc('REKAP IURAN DITERIMA', 'Diterima bulan ${periodeLabel(_periode)}', [
      RSection(
        title: 'Uang iuran diterima ${periodeLabel(_periode)} (menurut tanggal bayar)',
        sheet: 'Diterima',
        info: [
          ['Total diterima', rupiah(total)],
          ['Untuk iuran ${periodeLabel(_periode)}', rupiah(iniBulan)],
          if (lalu > 0) ['Pelunasan tunggakan bulan lalu', rupiah(lalu)],
          if (muka > 0) ['Bayar di muka (bulan berikutnya)', rupiah(muka)],
          ['Rumah yang membayar', '${list.length} rumah'],
        ],
        headers: ['No', 'Rumah', 'Nama', 'Diterima', 'Untuk bulan'],
        rows: rows,
        footer: ['', 'TOTAL', '', total, ''],
        money: {3},
        widths: {0: 0.5, 2: 2.4, 4: 1.6},
      ),
    ]);
  }

  void _ketukChip(String? f) {
    if (f == null) {
      lembarRekap(context, doc: _docTerkumpul(), namaFile: 'iuran_terkumpul_$_periode');
      return;
    }
    final aktif = _filter == f;
    lembarRekap(
      context,
      doc: _docStatus(f),
      namaFile: 'rekap_${f}_$_periode',
      labelFilter: aktif ? 'Tampilkan semua' : 'Tampilkan ${_namaFilter[f]} saja',
      onFilter: () => setState(() => _filter = aktif ? null : f),
    );
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final w = await DataWarga.load(context.read<AppState>().mulaiIuran);
    final d = await Repo.peta();
    if (mounted) {
      setState(() {
        _w = w;
        _titik = d;
      });
    }
  }

  Future<void> _bayar(Rumah r) async {
    await bukaBayar(context, r, periode: _periode);
    await _load();
  }

  Future<void> _ekspor(String f) async {
    final s = context.read<AppState>();
    final data = await LaporanData.load(_periode, s.mulaiIuran);
    if (!mounted) return;
    final doc = ReportDoc('PEMBAYARAN IURAN WARGA', 'Periode ${periodeLabel(_periode)}', [
      ReportBuilder.statusSection(data),
      ReportBuilder.tahunanSection(data),
    ], landscape: true);
    await eksporDoc(context, doc, 'pembayaran_$_periode', f);
  }

  ({Color bg, Color fg, String? bawah, Color? warnaBawah}) _gaya(Rumah r) {
    final w = _w!;
    final st = w.statusOf(r, _periode);
    final t = w.tunggakanOf(r);
    Color bg = Colors.grey.shade100;
    Color fg = Colors.grey.shade800;
    switch (st) {
      case StatusBayar.lunas:
        bg = Colors.green.shade50;
        fg = Colors.green.shade900;
        break;
      case StatusBayar.sebagian:
        bg = Colors.amber.shade50;
        fg = Colors.brown.shade800;
        break;
      case StatusBayar.belum:
        bg = Colors.red.shade50;
        fg = Colors.red.shade900;
        break;
      case StatusBayar.belumWajib:
      case StatusBayar.bebas:
        bg = Colors.grey.shade100;
        fg = Colors.grey.shade800;
        break;
    }
    String? bawah;
    Color? wb;
    if (t.jumlah > 0) {
      bawah = 'NUNGGAK ${t.jumlah} BLN';
      wb = Colors.red.shade700;
    } else if (st == StatusBayar.lunas) {
      bawah = 'LUNAS';
      wb = Colors.green.shade700;
    } else if (st == StatusBayar.sebagian) {
      bawah = 'KURANG';
      wb = Colors.amber.shade800;
    } else if (st == StatusBayar.bebas) {
      bg = Colors.teal.shade50;
      fg = Colors.teal.shade900;
      bawah = 'BEBAS IURAN';
      wb = Colors.teal.shade600;
    }
    return (bg: bg, fg: fg, bawah: bawah, warnaBawah: wb);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Pembayaran Kas Warga'),
          actions: [TombolEkspor(onPilih: _ekspor)],
          bottom: TabBar(
            labelColor: cs.onPrimary,
            unselectedLabelColor: cs.onPrimary.withAlpha(170),
            indicatorColor: cs.onPrimary,
            tabs: const [
              Tab(icon: Icon(Icons.map_rounded), text: 'Denah Warga'),
              Tab(icon: Icon(Icons.table_chart_rounded), text: 'Tabel Warga'),
            ],
          ),
        ),
        body: Column(children: [
          PeriodeBar(periode: _periode, onChanged: (p) => setState(() => _periode = p)),
          Expanded(
            child: _w == null
                ? const Center(child: CircularProgressIndicator())
                : TabBarView(
                    physics: const NeverScrollableScrollPhysics(),
                    children: [_tabDenah(), _tabTabel()],
                  ),
          ),
        ]),
      ),
    );
  }

  Widget _ringkas() {
    final w = _w!;
    var l = 0, k = 0, b = 0, uang = 0, asli = 0, kontrak = 0, uangAsli = 0, uangKontrak = 0, kali = 0;
    for (final r in w.rumah) {
      final st = w.statusOf(r, _periode);
      if (st == StatusBayar.lunas) l++;
      if (st == StatusBayar.sebagian) k++;
      if (st == StatusBayar.belum) b++;
      // uang REAL yang diterima bulan ini (menurut tanggal bayar), termasuk tunggakan bulan lain
      final bayar = w.diterimaOf(r, _periode);
      uang += bayar;
      if (bayar > 0) {
        final tarif = w.tarifOf(r);
        kali += tarif > 0 ? math.max(1, (bayar / tarif).round()) : 1;
        if (r.kontrak) {
          kontrak++;
          uangKontrak += bayar;
        } else {
          asli++;
          uangAsli += bayar;
        }
      }
    }
    final cs = Theme.of(context).colorScheme;
    Widget jenis(String t, int n, int rp, Color c) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: cs.surface.withAlpha(200), borderRadius: BorderRadius.circular(8)),
            child: Row(children: [
              Container(width: 7, height: 7, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
              const SizedBox(width: 5),
              Text('$t ', style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, height: 1.1)),
              Text('$n', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, height: 1.1)),
              const Spacer(),
              Text(rupiah(rp),
                  style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant, height: 1.1)),
            ]),
          ),
        );
    final total = Material(
      color: cs.primaryContainer.withAlpha(120),
      child: InkWell(
        onTap: () => _ketukChip(null),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 5, 8, 5),
          child: Row(children: [
            Icon(Icons.account_balance_wallet_rounded, size: 20, color: cs.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                  Text('Terkumpul ', style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, height: 1.1)),
                  Text(rupiah(uang),
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: cs.primary, height: 1.1)),
                  const Spacer(),
                  Text('${asli + kontrak} pembayar${kali > asli + kontrak ? ' • $kali× bayar' : ''}',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cs.primary, height: 1.1)),
                ]),
                const SizedBox(height: 4),
                Row(children: [
                  jenis('Asli', asli, uangAsli, Colors.indigo),
                  const SizedBox(width: 6),
                  jenis('Kontrak', kontrak, uangKontrak, Colors.deepOrange),
                ]),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: cs.outline),
          ]),
        ),
      ),
    );
    Widget chip(Color c, String t, String? f) {
      final aktif = f != null && _filter == f;
      return Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Material(
          color: aktif ? c : c.withAlpha(30),
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => _ketukChip(f),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (aktif) const Icon(Icons.filter_alt_rounded, size: 13, color: Colors.white),
                Text(t,
                    style: TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w700, color: aktif ? Colors.white : c)),
              ]),
            ),
          ),
        ),
      );
    }

    return Column(mainAxisSize: MainAxisSize.min, children: [
      total,
      SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      child: Row(children: [
        chip(Colors.green.shade700, 'Lunas $l', 'lunas'),
        chip(Colors.amber.shade800, 'Kurang $k', 'kurang'),
        chip(Colors.red.shade700, 'Belum $b', 'belum'),
        if (w.rumah.any((r) => r.bebas))
          chip(Colors.teal.shade700, 'Bebas iuran ${w.rumah.where((r) => r.bebas).length}', 'bebas'),
        if (_filter != null)
          ActionChip(
            visualDensity: VisualDensity.compact,
            avatar: const Icon(Icons.close_rounded, size: 14),
            label: const Text('Semua', style: TextStyle(fontSize: 11)),
            onPressed: () => setState(() => _filter = null),
          ),
      ]),
      ),
    ]);
  }

  Widget _tabDenah() {
    final w = _w!;
    final byId = w.byId;
    final grup = Alamat.kelompok(w.rumah);
    final diPeta = _titik
        .where((t) => t.rumahId != null && byId.containsKey(t.rumahId))
        .map((t) => byId[t.rumahId]!.kunciAlamat)
        .toSet()
        .length;
    return Column(children: [
      _ringkas(),
      if (w.rumah.isNotEmpty && diPeta < grup.length)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            Expanded(
              child: Text('${grup.length - diPeta} alamat belum ada di peta (lihat Tabel Warga).',
                  style: const TextStyle(fontSize: 11.5, color: Colors.deepOrange)),
            ),
            TextButton(
              onPressed: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => const PetaPage()));
                _load();
              },
              child: const Text('Atur peta'),
            ),
          ]),
        ),
      Expanded(
        child: PetaStatus(
          titik: _titik,
          rumah: w.rumah,
          info: (g) {
            if (g.length > 1) {
              final k = _kotakGrup(g) as KotakRumah;
              return InfoPin(
                warna: k.warnaBawah ?? k.warnaTeks,
                status: k.bawah,
                redup: !g.any(_cocok),
                badge: '${g.length}',
              );
            }
            final r = g.first;
            final st = _gaya(r);
            return InfoPin(
              warna: st.warnaBawah ?? (w.statusOf(r, _periode) == StatusBayar.belum ? Colors.red.shade600 : Colors.blueGrey),
              status: st.bawah ?? Hitung.statusLabel(w.statusOf(r, _periode)).toUpperCase(),
              redup: !_cocok(r),
            );
          },
          onTap: (g) {
            if (g.length == 1) {
              _bayar(g.first);
            } else {
              pilihPenghuni(context, Alamat.judul(g), g,
                  info: (x) {
                    final t = w.tunggakanOf(x);
                    return '${Hitung.statusLabel(w.statusOf(x, _periode))} ${periodePendek(_periode)}'
                        '${t.jumlah > 0 ? ' • nunggak ${t.jumlah} bln' : ''}';
                  },
                  warna: (x) => _gaya(x).fg).then((x) {
                if (x != null) _bayar(x);
              });
            }
          },
        ),
      ),
    ]);
  }

  /// Kotak untuk alamat dengan beberapa penghuni/KK (tagihan masing-masing)
  Widget _kotakGrup(List<Rumah> g) {
    final w = _w!;
    var lunas = 0, nunggak = 0;
    final baris = <String>[];
    for (final x in g) {
      final st = w.statusOf(x, _periode);
      final t = w.tunggakanOf(x);
      if (st == StatusBayar.lunas || st == StatusBayar.bebas) lunas++;
      if (t.jumlah > 0) nunggak++;
      final nm = x.namaIsi.isEmpty ? x.noRumah : x.namaIsi.first;
      final tanda = st == StatusBayar.bebas
          ? '○'
          : (st == StatusBayar.lunas ? '✓' : (t.jumlah > 0 ? '!' : '•'));
      baris.add('$tanda $nm${t.jumlah > 0 ? ' (${t.jumlah})' : ''}');
    }
    Color bg, fg, wb;
    String bawah;
    if (nunggak > 0) {
      bg = Colors.red.shade50;
      fg = Colors.red.shade900;
      wb = Colors.red.shade700;
      bawah = '$nunggak NUNGGAK';
    } else if (lunas == g.length) {
      bg = Colors.green.shade50;
      fg = Colors.green.shade900;
      wb = Colors.green.shade700;
      bawah = 'LUNAS SEMUA';
    } else {
      bg = Colors.amber.shade50;
      fg = Colors.brown.shade800;
      wb = Colors.amber.shade800;
      bawah = '$lunas/${g.length} LUNAS';
    }
    return KotakRumah(
      judul: Alamat.judul(g),
      nama: baris,
      badge: '${g.length} KK',
      warna: bg,
      warnaTeks: fg,
      bawah: bawah,
      warnaBawah: wb,
    );
  }

  Widget _tabTabel() {
    final w = _w!;
    final cs = Theme.of(context).colorScheme;
    final th = periodeTahun(_periode);
    final q = _cari.toLowerCase();
    final list = w.rumah
        .where((r) =>
            _cocok(r) &&
            (q.isEmpty || r.judul.toLowerCase().contains(q) || r.namaGabung.toLowerCase().contains(q)))
        .toList();
    if (_filter == 'belum') {
      list.sort((a, b) => w.tunggakanOf(b).nominal.compareTo(w.tunggakanOf(a).nominal));
    }
    final bulanAktif = periodeBulan(_periode);

    // No, Rumah, Nama = kolom tetap di kiri; sisanya bisa digeser.
    final kolom = <KolomTabel>[
      const KolomTabel('No', 30, align: TextAlign.center),
      const KolomTabel('Rumah', 54),
      const KolomTabel('Nama Warga', 120),
      const KolomTabel('St', 30, align: TextAlign.center),
      const KolomTabel('Iuran', 62, align: TextAlign.right),
      KolomTabel('Diterima\n${bulanPendek[bulanAktif - 1]}', 72,
          align: TextAlign.right, bg: Colors.indigo.shade700, fg: Colors.white),
      for (var m = 1; m <= 12; m++)
        KolomTabel(bulanPendek[m - 1], 60,
            align: TextAlign.center,
            bg: m == bulanAktif ? cs.tertiary : null,
            fg: m == bulanAktif ? cs.onTertiary : null),
      KolomTabel('Total $th', 78, align: TextAlign.right),
      KolomTabel('Tunggakan', 92, align: TextAlign.center, bg: Colors.red.shade700, fg: Colors.white),
    ];

    final baris = <BarisTabel>[];
    var no = 1;
    final totBulan = List<int>.filled(12, 0);
    var totTerima = 0;
    for (final r in list) {
      final terima = w.diterimaOf(r, _periode);
      totTerima += terima;
      final paid = w.paidOf(r);
      final t = w.tunggakanOf(r);
      final tarif = w.tarifOf(r);
      var total = 0;
      final selBulan = <SelTabel>[];
      for (var m = 1; m <= 12; m++) {
        final p = periodeKey(th, m);
        final v = paid[p] ?? 0;
        total += v;
        totBulan[m - 1] += v;
        final st = w.statusOf(r, p);
        switch (st) {
          case StatusBayar.lunas:
            selBulan.add(SelTabel(angka(v),
                bg: Colors.green.shade100, fg: Colors.green.shade900, align: TextAlign.center));
            break;
          case StatusBayar.sebagian:
            selBulan.add(SelTabel(angka(v),
                bg: Colors.amber.shade100, fg: Colors.brown.shade900, align: TextAlign.center));
            break;
          case StatusBayar.belum:
            final lewat = p.compareTo(nowPeriode()) < 0;
            selBulan.add(SelTabel(lewat ? 'nunggak' : 'belum',
                bg: lewat ? Colors.red.shade50 : null,
                fg: lewat ? Colors.red.shade800 : cs.outline,
                align: TextAlign.center));
            break;
          default:
            final bebas = st == StatusBayar.bebas;
            selBulan.add(SelTabel(bebas ? 'bebas' : '-',
                fg: bebas ? Colors.teal.shade700 : cs.outline, align: TextAlign.center));
        }
      }
      final zebra = no.isEven ? cs.surfaceContainerLow : cs.surface;
      baris.add(BarisTabel(
        [
          SelTabel('${no++}', align: TextAlign.center),
          SelTabel(r.judul, tebal: true),
          SelTabel(r.namaIsi.join('\n')),
          SelTabel(r.kontrak ? 'K' : 'A',
              fg: r.kontrak ? Colors.deepOrange : Colors.blue, tebal: true, align: TextAlign.center),
          SelTabel(angka(tarif), align: TextAlign.right),
          SelTabel(terima == 0 ? '-' : angka(terima),
              tebal: terima > 0,
              fg: terima > 0 ? Colors.indigo.shade800 : cs.outline,
              bg: terima > 0 ? Colors.indigo.shade50 : null,
              align: TextAlign.right),
          ...selBulan,
          SelTabel(angka(total), tebal: true, align: TextAlign.right),
          SelTabel(
              t.jumlah == 0
                  ? (tarif == 0 && r.bebas ? 'Bebas iuran' : 'Lancar')
                  : '${t.jumlah} bln\n${rupiah(t.nominal)}',
              bg: t.jumlah == 0 ? null : Colors.red.shade50,
              fg: t.jumlah == 0 ? Colors.green.shade800 : Colors.red.shade800,
              tebal: t.jumlah > 0,
              align: TextAlign.center),
        ],
        bg: zebra,
        onTap: () => _bayar(r),
      ));
    }
    final grand = totBulan.fold<int>(0, (a, b) => a + b);
    final footer = BarisTabel(
      [
        const SelTabel(''),
        const SelTabel('TOTAL', tebal: true),
        SelTabel('${list.length} rumah', tebal: true),
        const SelTabel(''),
        const SelTabel(''),
        SelTabel(angka(totTerima), tebal: true, align: TextAlign.right),
        for (var i = 0; i < 12; i++) SelTabel(angka(totBulan[i]), tebal: true, align: TextAlign.center),
        SelTabel(angka(grand), tebal: true, align: TextAlign.right),
        SelTabel(rupiah(list.fold<int>(0, (a, r) => a + w.tunggakanOf(r).nominal)),
            bg: Colors.red.shade100, tebal: true, align: TextAlign.center),
      ],
      bg: cs.secondaryContainer,
    );

    return Column(children: [
      _ringkas(),
      Padding(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
        child: TextField(
          decoration: dec('Cari rumah / nama warga', icon: Icons.search_rounded),
          onChanged: (v) => setState(() => _cari = v),
        ),
      ),
      Expanded(
        child: list.isEmpty
            ? const Kosong(ikon: Icons.table_chart_outlined, teks: 'Tidak ada data')
            : TabelTetap(kolom: kolom, kolomTetap: 3, baris: baris, footer: footer),
      ),
    ]);
  }
}
