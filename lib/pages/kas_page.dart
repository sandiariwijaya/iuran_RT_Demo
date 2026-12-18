import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../db/repo.dart';
import '../models.dart';
import '../services/hitung.dart';
import '../services/report_doc.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/toast.dart';
import 'penyaluran_page.dart';

/// Pengeluaran (dan pemasukan lain) setiap bulan setiap seksi.
class KasPage extends StatefulWidget {
  const KasPage({super.key});
  @override
  State<KasPage> createState() => _KasPageState();
}

class _KasPageState extends State<KasPage> with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 3, vsync: this);
  String _periode = nowPeriode();
  List<Kas> _kas = [];
  List<Kas> _setahun = [];
  List<Seksi> _seksi = [];
  List<RekapSeksi> _rekap = [];
  int? _filterSeksi;
  bool _siap = false;

  @override
  void initState() {
    super.initState();
    _tab.addListener(() {
      if (!_tab.indexIsChanging) setState(() {});
    });
    _load();
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final k = await Repo.kasBulan(_periode);
    final y = await Repo.kasTahun(periodeTahun(_periode), jenis: 'KELUAR');
    final s = await Repo.seksi();
    final r = await Rekap.perSeksi(_periode);
    if (mounted) {
      setState(() {
        _kas = k;
        _setahun = y;
        _seksi = s;
        _rekap = r;
        _siap = true;
      });
    }
  }

  String _namaSeksi(int? id) {
    for (final s in _seksi) {
      if (s.id == id) return s.nama;
    }
    return 'Tanpa seksi';
  }

  Color _warna(int? id) {
    for (final s in _seksi) {
      if (s.id == id) return Color(s.warna);
    }
    return Colors.grey;
  }

  Future<void> _form({Kas? k, String jenis = 'KELUAR'}) async {
    final tgl0 = k == null ? DateTime.now() : (DateTime.tryParse(k.tanggal) ?? DateTime.now());
    // default tanggal: hari ini jika bulan yang dilihat = bulan ini, kalau tidak tanggal 1 bulan tsb
    var tgl = k != null
        ? tgl0
        : (_periode == nowPeriode()
            ? DateTime.now()
            : DateTime(periodeTahun(_periode), periodeBulan(_periode), 1));
    final uraian = TextEditingController(text: k?.uraian ?? '');
    final jumlah = TextEditingController(text: k == null ? '' : angka(k.jumlah));
    final ket = TextEditingController(text: k?.keterangan ?? '');
    int? seksiId = k?.seksiId ?? _filterSeksi ?? (_seksi.isNotEmpty ? _seksi.first.id : null);
    final jn = k?.jenis ?? jenis;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(c).viewInsets.bottom + 16),
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(
                  '${k == null ? 'Tambah' : 'Edit'} ${jn == 'KELUAR' ? 'Pengeluaran' : 'Pemasukan Lain'}',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  final d = await showDatePicker(
                      context: c,
                      initialDate: tgl,
                      firstDate: DateTime(2015),
                      lastDate: DateTime(2100));
                  if (d != null) set(() => tgl = d);
                },
                icon: const Icon(Icons.event_rounded),
                label: Text('Tanggal: ${tglLabel(tglIso(tgl))}'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int?>(
                value: seksiId,
                isExpanded: true,
                decoration: dec('Seksi'),
                items: [
                  const DropdownMenuItem<int?>(value: null, child: Text('(Tanpa seksi)')),
                  for (final s in _seksi)
                    DropdownMenuItem<int?>(value: s.id, child: Text(s.nama)),
                ],
                onChanged: (v) => set(() => seksiId = v),
              ),
              const SizedBox(height: 10),
              TextField(
                  controller: uraian,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: dec('Uraian', hint: jn == 'KELUAR' ? 'mis. Beli kantong sampah' : 'mis. Donasi warga')),
              const SizedBox(height: 10),
              TextField(
                controller: jumlah,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, RibuanFormatter()],
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                decoration: dec('Jumlah', prefix: 'Rp '),
              ),
              const SizedBox(height: 10),
              TextField(controller: ket, decoration: dec('Keterangan (opsional)')),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () => Navigator.pop(c, true),
                icon: const Icon(Icons.save_rounded),
                label: const Text('Simpan'),
              ),
            ]),
          ),
        ),
      ),
    );
    if (ok != true) return;
    if (uraian.text.trim().isEmpty || parseAngka(jumlah.text) <= 0) {
      if (mounted) Toast.warn(context, 'Uraian dan jumlah wajib diisi');
      return;
    }
    await Repo.saveKas(Kas(
      id: k?.id,
      tanggal: tglIso(tgl),
      jenis: jn,
      seksiId: seksiId,
      uraian: uraian.text.trim(),
      jumlah: parseAngka(jumlah.text),
      keterangan: ket.text.trim(),
    ));
    final per = tglIso(tgl).substring(0, 7);
    if (per != _periode) _periode = per;
    await _load();
    if (mounted) Toast.show(context, '${jn == 'KELUAR' ? 'Pengeluaran' : 'Pemasukan'} ${rupiah(parseAngka(jumlah.text))} tersimpan');
  }

  Future<void> _hapus(Kas k) async {
    if (!context.read<AppState>().isAdmin) {
      Toast.warn(context, 'Hanya admin yang boleh menghapus');
      return;
    }
    if (!await konfirmasi(context, 'Hapus transaksi?', '${k.uraian} • ${rupiah(k.jumlah)}',
        ya: 'Hapus', bahaya: true)) {
      return;
    }
    await Repo.deleteKas(k.id!);
    await _load();
  }

  /// Penyaluran kas langsung dari halaman Pengeluaran:
  /// tercatat sebagai pengeluaran bendahara + penerimaan seksi tujuan.
  Future<void> _salurkan() async {
    if (await bukaFormPenyaluran(context, _periode)) await _load();
  }

  Future<void> _ekspor(String f) async {
    final s = context.read<AppState>();
    final d = await LaporanData.load(_periode, s.mulaiIuran);
    if (!mounted) return;
    await eksporDoc(context, ReportBuilder.build(JenisLaporan.kas, d), 'pengeluaran_$_periode', f);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pengeluaran'),
        actions: [
          IconButton(
            tooltip: 'Penyaluran kas',
            onPressed: _salurkan,
            icon: const Icon(Icons.send_rounded),
          ),
          TombolEkspor(onPilih: _ekspor),
        ],
        bottom: TabBar(
          controller: _tab,
          labelColor: cs.onPrimary,
          unselectedLabelColor: cs.onPrimary.withAlpha(170),
          indicatorColor: cs.onPrimary,
          tabs: const [
            Tab(text: 'Pengeluaran'),
            Tab(text: 'Pemasukan Lain'),
            Tab(text: 'Rekap Tahunan'),
          ],
        ),
      ),
      floatingActionButton: _tab.index == 2
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _form(jenis: _tab.index == 0 ? 'KELUAR' : 'MASUK'),
              icon: const Icon(Icons.add_rounded),
              label: Text(_tab.index == 0 ? 'Pengeluaran' : 'Pemasukan'),
            ),
      body: Column(children: [
        PeriodeBar(
          periode: _periode,
          tahunan: _tab.index == 2,
          onChanged: (p) {
            setState(() => _periode = p);
            _load();
          },
        ),
        Expanded(
          child: !_siap
              ? const Center(child: CircularProgressIndicator())
              : TabBarView(controller: _tab, children: [
                  _daftar('KELUAR'),
                  _daftar('MASUK'),
                  _rekapTahun(),
                ]),
        ),
      ]),
    );
  }

  Widget _daftar(String jenis) {
    final cs = Theme.of(context).colorScheme;
    final semua = _kas.where((k) => k.jenis == jenis).toList();
    final list = semua.where((k) => _filterSeksi == null || k.seksiId == _filterSeksi).toList();
    final total = list.fold<int>(0, (a, k) => a + k.jumlah);
    final perSeksi = <int?, int>{};
    for (final k in semua) {
      perSeksi[k.seksiId] = (perSeksi[k.seksiId] ?? 0) + k.jumlah;
    }
    return ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 90), children: [
      SizedBox(
        height: 76,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final s in _seksi)
            _kartuSeksi(s.id, s.nama, Color(s.warna), perSeksi[s.id] ?? 0,
                jenis == 'KELUAR' ? _rekap.where((x) => x.id == s.id).map((x) => x.saldoAkhir).fold<int>(0, (a, b) => a + b) : null),
          if (perSeksi.containsKey(null)) _kartuSeksi(null, 'Tanpa seksi', Colors.grey, perSeksi[null] ?? 0, null),
        ]),
      ),
      if (jenis == 'KELUAR')
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: OutlinedButton.icon(
            onPressed: _salurkan,
            icon: const Icon(Icons.send_rounded, size: 18),
            label: const Text('Penyaluran kas ke seksi'),
          ),
        ),
      const SizedBox(height: 6),
      Row(children: [
        Expanded(
          child: Wrap(spacing: 6, children: [
            ChoiceChip(
              label: const Text('Semua seksi'),
              selected: _filterSeksi == null,
              onSelected: (_) => setState(() => _filterSeksi = null),
            ),
            if (_filterSeksi != null)
              Chip(
                label: Text(_namaSeksi(_filterSeksi)),
                onDeleted: () => setState(() => _filterSeksi = null),
              ),
          ]),
        ),
        Text('Total ${rupiah(total)}',
            style: TextStyle(
                fontWeight: FontWeight.w800,
                color: jenis == 'KELUAR' ? Colors.red.shade700 : Colors.green.shade700)),
      ]),
      const SizedBox(height: 6),
      if (list.isEmpty)
        Kosong(
            ikon: jenis == 'KELUAR' ? Icons.shopping_cart_outlined : Icons.savings_outlined,
            teks: 'Belum ada ${jenis == 'KELUAR' ? 'pengeluaran' : 'pemasukan lain'} di ${periodeLabel(_periode)}'),
      for (final k in list)
        Card(
          elevation: 0,
          color: cs.surfaceContainerLow,
          margin: const EdgeInsets.only(bottom: 6),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          child: ListTile(
            onTap: () => _form(k: k),
            onLongPress: () => _hapus(k),
            leading: CircleAvatar(
              radius: 18,
              backgroundColor: _warna(k.seksiId).withAlpha(40),
              child: Icon(jenis == 'KELUAR' ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
                  color: _warna(k.seksiId), size: 18),
            ),
            title: Text(k.uraian, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(
                '${tglLabel(k.tanggal)} • ${_namaSeksi(k.seksiId)}${k.keterangan.isNotEmpty ? '\n${k.keterangan}' : ''}'),
            trailing: Text(rupiah(k.jumlah),
                style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: jenis == 'KELUAR' ? Colors.red.shade700 : Colors.green.shade700)),
          ),
        ),
      if (list.isNotEmpty)
        Text('Ketuk untuk edit, tekan lama untuk hapus.',
            style: TextStyle(fontSize: 11, color: cs.outline)),
    ]);
  }

  Widget _kartuSeksi(int? id, String nama, Color warna, int nilai, int? saldo) {
    final aktif = _filterSeksi == id && id != null;
    return GestureDetector(
      onTap: () => setState(() => _filterSeksi = aktif ? null : id),
      child: Container(
        width: 150,
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: warna.withAlpha(aktif ? 70 : 25),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: aktif ? warna : Colors.transparent, width: 1.5),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(nama,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: warna)),
          Text(rupiah(nilai), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          if (saldo != null) Text('Saldo ${rupiah(saldo)}', style: const TextStyle(fontSize: 10.5)),
        ]),
      ),
    );
  }

  Widget _rekapTahun() {
    final cs = Theme.of(context).colorScheme;
    final ids = {for (final s in _seksi) s.id};
    final mat = <int?, List<int>>{};
    for (final k in _setahun) {
      final sid = ids.contains(k.seksiId) ? k.seksiId : null;
      final b = int.tryParse(k.tanggal.substring(5, 7)) ?? 1;
      mat.putIfAbsent(sid, () => List<int>.filled(12, 0))[b - 1] += k.jumlah;
    }
    final baris = <(String, Color, List<int>)>[
      for (final s in _seksi) (s.nama, Color(s.warna), mat[s.id] ?? List<int>.filled(12, 0)),
      if (mat.containsKey(null)) ('Tanpa seksi', Colors.grey, mat[null]!),
    ];
    final tot = List<int>.filled(12, 0);
    for (final b in baris) {
      for (var i = 0; i < 12; i++) {
        tot[i] += b.$3[i];
      }
    }
    Widget sel(String t, double w, {Color? bg, Color? fg, bool tebal = false, bool kanan = true}) => Container(
          width: w,
          height: 34,
          alignment: kanan ? Alignment.centerRight : Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 5),
          decoration: BoxDecoration(
            color: bg,
            border: Border(
                right: BorderSide(color: cs.outlineVariant, width: 0.5),
                bottom: BorderSide(color: cs.outlineVariant, width: 0.5)),
          ),
          child: Text(t,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: fg, fontWeight: tebal ? FontWeight.w800 : null)),
        );
    return ZoomArea(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text('Pengeluaran per seksi tahun ${periodeTahun(_periode)}',
              style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
        Row(children: [
          sel('Seksi', 130, bg: cs.primary, fg: cs.onPrimary, tebal: true, kanan: false),
          for (final b in bulanPendek) sel(b, 74, bg: cs.primary, fg: cs.onPrimary, tebal: true),
          sel('Total', 90, bg: cs.primary, fg: cs.onPrimary, tebal: true),
        ]),
        for (final b in baris)
          Row(children: [
            sel(b.$1, 130, fg: b.$2, tebal: true, kanan: false),
            for (final v in b.$3) sel(v == 0 ? '-' : angka(v), 74),
            sel(angka(b.$3.fold<int>(0, (a, x) => a + x)), 90, tebal: true),
          ]),
        Row(children: [
          sel('TOTAL', 130, bg: cs.secondaryContainer, tebal: true, kanan: false),
          for (final v in tot) sel(angka(v), 74, bg: cs.secondaryContainer, tebal: true),
          sel(angka(tot.fold<int>(0, (a, x) => a + x)), 90, bg: cs.secondaryContainer, tebal: true),
        ]),
        const SizedBox(height: 70),
      ]),
    );
  }
}
