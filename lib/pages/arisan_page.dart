import 'dart:math' as math;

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
import '../widgets/denah_grid.dart';
import '../widgets/peta_status.dart';
import '../widgets/rekap_sheet.dart';
import '../widgets/tabel_tetap.dart';
import '../widgets/toast.dart';
import 'bayar_sheet.dart';
import 'komponen_page.dart';

/// Halaman Arisan: peserta (dari rincian opsional), status bayar arisan per bulan,
/// dan penanda siapa yang sudah mendapat arisan (bisa lebih dari 1 orang per bulan).
class ArisanPage extends StatefulWidget {
  const ArisanPage({super.key});
  @override
  State<ArisanPage> createState() => _ArisanPageState();
}

class _ArisanPageState extends State<ArisanPage> {
  String _periode = nowPeriode();
  List<Komponen> _opsional = [];
  int? _kid;
  DataWarga? _w;
  List<TitikPeta> _titik = [];
  List<Seksi> _seksi = [];
  Map<int, Map<String, int>> _paid = {};
  List<ArisanDapat> _dapat = [];
  int _putaran = 1;
  int _putaranMax = 1;
  String _cari = '';
  String? _filter; // dapat / belum_dapat / lunas

  static const _namaFilter = {
    'dapat': 'Sudah dapat',
    'belum_dapat': 'Belum dapat',
    'lunas': 'Lunas bayar',
  };

  bool _cocokF(Rumah r, String? f) {
    if (f == null) return true;
    final nom = _nominal(r);
    return switch (f) {
      'dapat' => _dapatByRumah.containsKey(r.id),
      'belum_dapat' => !_dapatByRumah.containsKey(r.id),
      'lunas' => nom > 0 && _bayarBulan(r, _periode) >= nom,
      _ => true,
    };
  }

  bool _cocok(Rumah r) => _cocokF(r, _filter);

  Widget _redup(bool cocok, Widget w) => cocok ? w : Opacity(opacity: 0.22, child: w);

  ReportDoc _docPeserta(String? f, {bool terkumpul = false}) {
    final k = _k;
    final list = _peserta.where((r) => _cocokF(r, f) && (!terkumpul || _bayarBulan(r, _periode) > 0)).toList();
    final sudah = _dapatByRumah;
    var no = 1, tNom = 0, tBayar = 0;
    final rows = <List<Object?>>[];
    for (final r in list) {
      final a = sudah[r.id];
      final b = _bayarBulan(r, _periode);
      tNom += _nominal(r);
      tBayar += b;
      rows.add([
        no++, r.judul, r.namaGabung, _nominal(r), b,
        a == null ? 'Belum' : 'Sudah (${periodePendek(a.periode)})',
      ]);
    }
    final judul = terkumpul ? 'Terkumpul' : (f == null ? 'Semua peserta' : _namaFilter[f]!);
    return ReportDoc('${(k?.nama ?? 'ARISAN').toUpperCase()} - ${judul.toUpperCase()}',
        'Putaran $_putaran • ${periodeLabel(_periode)}', [
      RSection(
        title: '$judul (${list.length} rumah)',
        sheet: judul,
        info: [
          ['Jumlah', '${list.length} dari ${_peserta.length} peserta'],
          ['Bayar ${periodePendek(_periode)}', rupiah(tBayar)],
          if (terkumpul) ['Target kocokan', rupiah(_pot)],
        ],
        headers: ['No', 'Rumah', 'Nama', 'Iuran', 'Bayar ${periodePendek(_periode)}', 'Dapat'],
        rows: rows,
        footer: ['', 'TOTAL', '', tNom, tBayar, ''],
        money: {3, 4},
        widths: {0: 0.5, 2: 2.4},
      ),
    ]);
  }

  void _ketukChip(String? f, {bool terkumpul = false}) {
    if (terkumpul || f == null) {
      lembarRekap(context,
          doc: _docPeserta(null, terkumpul: terkumpul),
          namaFile: terkumpul ? 'arisan_terkumpul_$_periode' : 'arisan_peserta_$_periode',
          labelFilter: _filter != null ? 'Tampilkan semua' : null,
          onFilter: _filter != null ? () => setState(() => _filter = null) : null);
      return;
    }
    final aktif = _filter == f;
    lembarRekap(context,
        doc: _docPeserta(f),
        namaFile: 'arisan_${f}_$_periode',
        labelFilter: aktif ? 'Tampilkan semua' : 'Tampilkan ${_namaFilter[f]} saja',
        onFilter: () => setState(() => _filter = aktif ? null : f));
  }
  bool _siap = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Komponen? get _k {
    for (final k in _opsional) {
      if (k.id == _kid) return k;
    }
    return null;
  }

  Future<void> _load({bool gantiPutaran = false}) async {
    final st = context.read<AppState>();
    final komp = await Repo.komponen();
    final ops = komp.where((k) => k.opsional).toList();
    var kid = _kid;
    if (!ops.any((k) => k.id == kid)) {
      kid = null;
      for (final k in ops) {
        if (k.nama.toLowerCase().contains('arisan')) {
          kid = k.id;
          break;
        }
      }
      kid ??= ops.isEmpty ? null : ops.first.id;
      gantiPutaran = true;
    }
    final w = await DataWarga.load(st.mulaiIuran);
    final denah = await Repo.peta();
    final seksi = await Repo.seksi();
    var paid = <int, Map<String, int>>{};
    var dapat = <ArisanDapat>[];
    var pMax = 1;
    var put = _putaran;
    if (kid != null) {
      paid = await Repo.paidKomponen(kid);
      pMax = await Repo.putaranTerakhir(kid);
      if (gantiPutaran || put > pMax + 1) put = pMax;
      dapat = await Repo.arisanDapat(kid, put);
    }
    if (!mounted) return;
    setState(() {
      _opsional = ops;
      _kid = kid;
      _w = w;
      _titik = denah;
      _seksi = seksi;
      _paid = paid;
      _putaranMax = pMax;
      _putaran = put;
      _dapat = dapat;
      _siap = true;
    });
  }

  // ------------------------------------------------------------ data bantu
  List<Rumah> get _peserta =>
      (_w?.rumah ?? []).where((r) => r.ikut?.contains(_kid) ?? false).toList();

  Map<int, ArisanDapat> get _dapatByRumah => {for (final a in _dapat) a.rumahId: a};

  int _nominal(Rumah r) => _k?.nominal(r.status) ?? 0;

  int get _pot => _peserta.fold<int>(0, (a, r) => a + _nominal(r));

  int _bayarBulan(Rumah r, String p) => _paid[r.id]?[p] ?? 0;

  List<ArisanDapat> get _pemenangBulanIni => _dapat.where((a) => a.periode == _periode).toList();

  String _judulRumah(int id) {
    for (final r in _w?.rumah ?? <Rumah>[]) {
      if (r.id == id) return r.judul;
    }
    return '?';
  }

  int? _seksiKasDefault() {
    final st = context.read<AppState>();
    if (st.lewatBendahara) return Hitung.idBendahara(_seksi, st.seksiBendahara);
    return _k?.seksiId;
  }

  // ------------------------------------------------------------ aksi
  Future<void> _tandai(List<Rumah> pemenang) async {
    final st = context.read<AppState>();
    final k = _k;
    if (k == null || pemenang.isEmpty) return;
    final n = math.max(1, st.arisanPenerima);
    var per = _periode;
    var tgl = DateTime.now();
    var catat = true;
    int? seksiKas = _seksiKasDefault();
    final jumlah = TextEditingController(text: angka(_pot ~/ n));
    final ket = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(c).viewInsets.bottom + 16),
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Tandai dapat ${k.nama}',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 4, children: [
                for (final r in pemenang)
                  Chip(
                    avatar: const Icon(Icons.emoji_events_rounded, size: 16, color: Colors.amber),
                    label: Text('${r.judul} • ${r.namaIsi.isEmpty ? '-' : r.namaIsi.first}'),
                  ),
              ]),
              const SizedBox(height: 8),
              const Text('Bulan dapat', style: TextStyle(fontWeight: FontWeight.w700)),
              PeriodeBar(periode: per, onChanged: (v) => set(() => per = v)),
              const SizedBox(height: 10),
              TextField(
                controller: jumlah,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, RibuanFormatter()],
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                decoration: dec('Uang diterima per orang', prefix: 'Rp ')
                    .copyWith(helperText: 'Saran: total kocokan ${rupiah(_pot)} ÷ $n penerima'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  final d = await showDatePicker(
                      context: c, initialDate: tgl, firstDate: DateTime(2015), lastDate: DateTime(2100));
                  if (d != null) set(() => tgl = d);
                },
                icon: const Icon(Icons.event_rounded),
                label: Text('Tanggal: ${tglLabel(tglIso(tgl))}'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: catat,
                onChanged: (v) => set(() => catat = v),
                title: const Text('Catat sebagai pengeluaran kas'),
                subtitle: const Text('Saldo seksi berkurang sesuai uang yang diberikan',
                    style: TextStyle(fontSize: 11)),
              ),
              if (catat)
                DropdownButtonFormField<int?>(
                  value: seksiKas,
                  isExpanded: true,
                  decoration: dec('Diambil dari kas seksi'),
                  items: [
                    const DropdownMenuItem<int?>(value: null, child: Text('(Tanpa seksi)')),
                    for (final s in _seksi) DropdownMenuItem<int?>(value: s.id, child: Text(s.nama)),
                  ],
                  onChanged: (v) => set(() => seksiKas = v),
                ),
              const SizedBox(height: 8),
              TextField(controller: ket, decoration: dec('Keterangan (opsional)')),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () => Navigator.pop(c, true),
                icon: const Icon(Icons.emoji_events_rounded),
                label: Text('TANDAI ${pemenang.length} ORANG SUDAH DAPAT'),
              ),
            ]),
          ),
        ),
      ),
    );
    if (ok != true) return;
    final nilai = parseAngka(jumlah.text);
    for (final r in pemenang) {
      await Repo.simpanDapat(
        ArisanDapat(
          komponenId: k.id!,
          rumahId: r.id!,
          putaran: _putaran,
          periode: per,
          tanggal: tglIso(tgl),
          jumlah: nilai,
          keterangan: ket.text.trim(),
        ),
        catatKas: catat,
        kasSeksi: seksiKas,
        uraian: '${k.nama} ${periodePendek(per)} - ${r.judul} ${r.namaIsi.isEmpty ? '' : r.namaIsi.first}',
      );
    }
    await _load();
    if (mounted) {
      Toast.show(context, pemenang.map((r) => r.judul).join(', '),
          judul: '${pemenang.length} pemenang ${k.nama} ${periodeLabel(per)}');
    }
  }

  Future<void> _pilihPemenang() async {
    final st = context.read<AppState>();
    final sudah = _dapatByRumah;
    final calon = _peserta.where((r) => !sudah.containsKey(r.id)).toList();
    if (calon.isEmpty) {
      Toast.info(context, 'Semua peserta sudah dapat di putaran $_putaran. Mulai putaran baru.');
      return;
    }
    final dipilih = <int>{};
    final hasil = await showModalBottomSheet<List<Rumah>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        return SizedBox(
          height: MediaQuery.of(c).size.height * 0.8,
          child: Column(children: [
            Text('Pilih pemenang ${periodeLabel(_periode)}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            Text('${calon.length} peserta belum dapat • penerima per bulan: ${st.arisanPenerima}',
                style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 6),
            FilledButton.tonalIcon(
              onPressed: () => set(() {
                final acak = [...calon]..shuffle(math.Random());
                dipilih
                  ..clear()
                  ..addAll(acak.take(st.arisanPenerima).map((r) => r.id!));
              }),
              icon: const Icon(Icons.casino_rounded),
              label: Text('Undi acak ${st.arisanPenerima} orang'),
            ),
            Expanded(
              child: ListView(children: [
                for (final r in calon)
                  CheckboxListTile(
                    value: dipilih.contains(r.id),
                    onChanged: (v) => set(() => v == true ? dipilih.add(r.id!) : dipilih.remove(r.id)),
                    title: Text('${r.judul} • ${r.namaGabung}', maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                        'Bayar ${periodePendek(_periode)}: ${_bayarBulan(r, _periode) >= _nominal(r) && _nominal(r) > 0 ? 'lunas' : rupiah(_bayarBulan(r, _periode))}'),
                  ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: SizedBox(
                width: double.infinity,
                height: 46,
                child: FilledButton(
                  onPressed: dipilih.isEmpty
                      ? null
                      : () => Navigator.pop(c, calon.where((r) => dipilih.contains(r.id)).toList()),
                  child: Text('Lanjut (${dipilih.length} dipilih)'),
                ),
              ),
            ),
          ]),
        );
      }),
    );
    if (hasil != null && hasil.isNotEmpty) await _tandai(hasil);
  }

  Future<void> _detail(Rumah r) async {
    final st = context.read<AppState>();
    final a = _dapatByRumah[r.id];
    final k = _k!;
    final aksi = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Rumah ${r.judul}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            Text(r.namaGabung),
            Text('${k.nama} ${rupiah(_nominal(r))}/bulan • bayar ${periodePendek(_periode)}: ${rupiah(_bayarBulan(r, _periode))}',
                style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 10),
            if (a != null)
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                    color: Colors.purple.shade50, borderRadius: BorderRadius.circular(12)),
                child: Row(children: [
                  const Icon(Icons.emoji_events_rounded, color: Colors.amber, size: 30),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                        'SUDAH DAPAT (putaran ${a.putaran})\n${periodeLabel(a.periode)} • ${rupiah(a.jumlah)} • ${tglLabel(a.tanggal)}'
                        '${a.keterangan.isNotEmpty ? '\n${a.keterangan}' : ''}',
                        style: TextStyle(color: Colors.purple.shade900, height: 1.1)),
                  ),
                ]),
              )
            else
              FilledButton.icon(
                onPressed: () => Navigator.pop(c, 'dapat'),
                icon: const Icon(Icons.emoji_events_rounded),
                label: const Text('Tandai sudah dapat arisan'),
              ),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: () => Navigator.pop(c, 'bayar'),
              icon: const Icon(Icons.payments_rounded),
              label: const Text('Input pembayaran'),
            ),
            if (a != null && st.isAdmin)
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: Colors.red),
                onPressed: () => Navigator.pop(c, 'batal'),
                icon: const Icon(Icons.undo_rounded),
                label: const Text('Batalkan tanda dapat'),
              ),
            if (st.isAdmin)
              TextButton.icon(
                onPressed: () => Navigator.pop(c, 'keluar'),
                icon: const Icon(Icons.person_remove_rounded),
                label: Text('Keluarkan dari peserta ${k.nama}'),
              ),
          ]),
        ),
      ),
    );
    if (!mounted || aksi == null) return;
    switch (aksi) {
      case 'dapat':
        await _tandai([r]);
        break;
      case 'bayar':
        await bukaBayar(context, r, periode: _periode);
        await _load();
        break;
      case 'batal':
        if (await konfirmasi(context, 'Batalkan?',
            'Tanda dapat ${r.judul} dihapus${a!.kasId != null ? ' beserta catatan pengeluarannya' : ''}.',
            bahaya: true, ya: 'Batalkan')) {
          await Repo.hapusDapat(a!);
          await _load();
        }
        break;
      case 'keluar':
        if (await konfirmasi(context, 'Keluarkan ${r.judul}?',
            'Rumah ini tidak lagi ditagih ${k.nama}.', bahaya: true, ya: 'Keluarkan')) {
          await Repo.setIkut(r.id!, k.id!, false);
          await _load();
        }
        break;
    }
  }

  Future<void> _tambahPeserta(Rumah r) async {
    final k = _k;
    if (k == null) return;
    if (!await konfirmasi(context, 'Tambah peserta?',
        'Rumah ${r.judul} (${r.namaGabung}) ikut ${k.nama} ${rupiah(_nominal(r))}/bulan?',
        ya: 'Ikut')) {
      return;
    }
    await Repo.setIkut(r.id!, k.id!, true);
    await _load();
    if (mounted) Toast.show(context, '${r.judul} ikut ${k.nama}');
  }

  Future<void> _putaranBaru() async {
    final belum = _peserta.where((r) => !_dapatByRumah.containsKey(r.id)).length;
    if (!await konfirmasi(
        context,
        'Mulai putaran ${_putaranMax + 1}?',
        belum > 0
            ? 'Masih ada $belum peserta yang belum dapat di putaran $_putaran. Tetap mulai putaran baru?'
            : 'Semua peserta sudah dapat. Putaran baru dimulai, semua peserta kembali "belum dapat".')) {
      return;
    }
    setState(() {
      _putaran = _putaranMax + 1;
      _putaranMax = _putaran;
      _dapat = [];
    });
  }

  Future<void> _gantiPutaran(int p) async {
    _putaran = p;
    if (_kid != null) _dapat = await Repo.arisanDapat(_kid!, p);
    if (mounted) setState(() {});
  }

  Future<void> _ekspor(String f) async {
    final k = _k;
    if (k == null) return;
    final sudah = _dapatByRumah;
    var no = 1;
    final rows = <List<Object?>>[];
    for (final r in _peserta) {
      final a = sudah[r.id];
      rows.add([
        no++,
        r.judul,
        r.namaGabung,
        _nominal(r),
        _bayarBulan(r, _periode),
        a == null ? 'Belum' : 'Sudah',
        a == null ? '' : periodeLabel(a.periode),
        a?.jumlah ?? 0,
      ]);
    }
    final jmlDapat = _peserta.where((r) => sudah.containsKey(r.id)).length;
    final doc = ReportDoc('DAFTAR ARISAN ${k.nama.toUpperCase()}', 'Putaran $_putaran • ${periodeLabel(_periode)}', [
      RSection(
        title: 'Peserta ${k.nama}',
        sheet: 'Peserta',
        info: [
          ['Jumlah peserta', '${_peserta.length} rumah'],
          ['Sudah dapat', '$jmlDapat rumah'],
          ['Belum dapat', '${_peserta.length - jmlDapat} rumah'],
          ['Total kocokan per bulan', rupiah(_pot)],
          ['Penerima per bulan', '${context.read<AppState>().arisanPenerima} orang'],
        ],
        headers: ['No', 'Rumah', 'Nama', 'Iuran', 'Bayar ${periodePendek(_periode)}', 'Dapat', 'Bulan Dapat', 'Diterima'],
        rows: rows,
        money: {3, 4, 7},
        widths: {0: 0.5, 2: 2.6, 6: 1.4},
        barTitle: 'Status dapat arisan',
        bars: [
          RBar('Sudah dapat', jmlDapat.toDouble(), 0xFF8E24AA),
          RBar('Belum dapat', (_peserta.length - jmlDapat).toDouble(), 0xFFEF6C00),
        ],
      ),
      RSection(
        title: 'Pemenang per Bulan (Putaran $_putaran)',
        sheet: 'Pemenang',
        headers: ['Bulan', 'Rumah', 'Tanggal', 'Diterima', 'Keterangan'],
        rows: [
          for (final a in _dapat)
            [periodeLabel(a.periode), _judulRumah(a.rumahId), tglLabel(a.tanggal), a.jumlah, a.keterangan]
        ],
        footer: ['TOTAL', '', '', _dapat.fold<int>(0, (s, a) => s + a.jumlah), ''],
        money: {3},
      ),
    ]);
    await eksporDoc(context, doc, 'arisan_putaran${_putaran}_$_periode', f);
  }

  // ------------------------------------------------------------ tampilan
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (_siap && _k == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Arisan')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.groups_rounded, size: 64, color: cs.outline),
              const SizedBox(height: 8),
              const Text(
                'Belum ada rincian arisan.\nBuat rincian di menu Rincian Iuran (mis. "Arisan"), '
                'nyalakan "Opsional", lalu atur pesertanya.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () async {
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => const KomponenPage()));
                  _load();
                },
                icon: const Icon(Icons.receipt_long_rounded),
                label: const Text('Buka Rincian Iuran'),
              ),
            ]),
          ),
        ),
      );
    }
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_k == null ? 'Arisan' : _k!.nama),
          actions: [
            IconButton(
                tooltip: 'Pilih pemenang',
                onPressed: _siap ? _pilihPemenang : null,
                icon: const Icon(Icons.emoji_events_rounded)),
            TombolEkspor(onPilih: _ekspor),
          ],
          bottom: TabBar(
            labelColor: cs.onPrimary,
            unselectedLabelColor: cs.onPrimary.withAlpha(170),
            indicatorColor: cs.onPrimary,
            tabs: const [
              Tab(icon: Icon(Icons.map_rounded), text: 'Denah Arisan'),
              Tab(icon: Icon(Icons.table_chart_rounded), text: 'Tabel Peserta'),
            ],
          ),
        ),
        body: Column(children: [
          PeriodeBar(periode: _periode, onChanged: (p) => setState(() => _periode = p)),
          if (_siap) _panel(cs),
          Expanded(
            child: !_siap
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

  Widget _panel(ColorScheme cs) {
    final st = context.watch<AppState>();
    final peserta = _peserta;
    final sudah = _dapatByRumah;
    final jmlDapat = peserta.where((r) => sudah.containsKey(r.id)).length;
    var lunas = 0, terkumpul = 0;
    for (final r in peserta) {
      final b = _bayarBulan(r, _periode);
      terkumpul += b;
      if (_nominal(r) > 0 && b >= _nominal(r)) lunas++;
    }
    final menang = _pemenangBulanIni;
    Widget chip(Color c, String t, String? f, {bool terkumpul = false}) {
      final aktif = f != null && _filter == f;
      return Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Material(
          color: aktif ? c : c.withAlpha(30),
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => _ketukChip(f, terkumpul: terkumpul),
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

    return Column(children: [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 2),
        child: Row(children: [
          chip(Colors.blue.shade700, 'Peserta ${peserta.length}', null),
          chip(Colors.purple.shade700, 'Sudah dapat $jmlDapat', 'dapat'),
          chip(Colors.orange.shade800, 'Belum dapat ${peserta.length - jmlDapat}', 'belum_dapat'),
          chip(Colors.green.shade700, 'Lunas ${periodePendek(_periode)}: $lunas', 'lunas'),
          chip(Colors.teal.shade700, 'Terkumpul ${rupiah(terkumpul)} / ${rupiah(_pot)}', null,
              terkumpul: true),
          if (_filter != null)
            ActionChip(
              visualDensity: VisualDensity.compact,
              avatar: const Icon(Icons.close_rounded, size: 14),
              label: const Text('Semua', style: TextStyle(fontSize: 11)),
              onPressed: () => setState(() => _filter = null),
            ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(10, 2, 6, 0),
        child: Row(children: [
          if (_opsional.length > 1)
            DropdownButton<int>(
              value: _kid,
              isDense: true,
              underline: const SizedBox(),
              items: [
                for (final k in _opsional) DropdownMenuItem(value: k.id, child: Text(k.nama)),
              ],
              onChanged: (v) {
                _kid = v;
                _load(gantiPutaran: true);
              },
            ),
          PopupMenuButton<int>(
            tooltip: 'Putaran',
            onSelected: (v) => v == -1 ? _putaranBaru() : _gantiPutaran(v),
            itemBuilder: (_) => [
              for (var p = _putaranMax; p >= 1; p--)
                PopupMenuItem(value: p, child: Text('Putaran $p${p == _putaran ? '  ✓' : ''}')),
              const PopupMenuDivider(),
              const PopupMenuItem(value: -1, child: Text('+ Mulai putaran baru')),
            ],
            child: Chip(
              visualDensity: VisualDensity.compact,
              avatar: const Icon(Icons.loop_rounded, size: 16),
              label: Text('Putaran $_putaran'),
            ),
          ),
          const Spacer(),
          const Text('Penerima/bln', style: TextStyle(fontSize: 11.5)),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: st.arisanPenerima > 1 ? () => st.update((x) => x.arisanPenerima--) : null,
            icon: const Icon(Icons.remove_circle_outline_rounded, size: 20),
          ),
          Text('${st.arisanPenerima}', style: const TextStyle(fontWeight: FontWeight.w800)),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: st.arisanPenerima < 20 ? () => st.update((x) => x.arisanPenerima++) : null,
            icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
          ),
        ]),
      ),
      Container(
        margin: const EdgeInsets.fromLTRB(10, 0, 10, 4),
        padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
        decoration: BoxDecoration(
          color: Colors.purple.shade50,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(children: [
          const Icon(Icons.emoji_events_rounded, color: Colors.amber),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              menang.isEmpty
                  ? 'Pemenang ${periodeLabel(_periode)}: belum ada (0/${st.arisanPenerima})'
                  : 'Pemenang ${periodeLabel(_periode)} (${menang.length}/${st.arisanPenerima}): '
                      '${menang.map((a) => _judulRumah(a.rumahId)).join(', ')}',
              style: TextStyle(fontSize: 12, color: Colors.purple.shade900, fontWeight: FontWeight.w600),
            ),
          ),
          TextButton(onPressed: _pilihPemenang, child: const Text('Pilih / Undi')),
        ]),
      ),
    ]);
  }

  ({Color bg, Color fg, String? bawah, Color? warnaBawah}) _gaya(Rumah r) {
    final a = _dapatByRumah[r.id];
    final nom = _nominal(r);
    final b = _bayarBulan(r, _periode);
    Color bg, fg;
    if (nom > 0 && b >= nom) {
      bg = Colors.green.shade50;
      fg = Colors.green.shade900;
    } else if (b > 0) {
      bg = Colors.amber.shade50;
      fg = Colors.brown.shade800;
    } else {
      bg = Colors.red.shade50;
      fg = Colors.red.shade900;
    }
    if (a != null) {
      final bulanIni = a.periode == _periode;
      return (
        bg: bulanIni ? Colors.purple.shade100 : bg,
        fg: bulanIni ? Colors.purple.shade900 : fg,
        bawah: 'DAPAT ${periodePendek(a.periode).toUpperCase()}',
        warnaBawah: bulanIni ? Colors.deepPurple : Colors.purple.shade400,
      );
    }
    return (bg: bg, fg: fg, bawah: 'BELUM DAPAT', warnaBawah: Colors.orange.shade700);
  }

  Widget _tabDenah() {
    final s = context.watch<AppState>();
    final w = _w!;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 2, 12, 2),
        child: Wrap(spacing: 10, children: [
          _legenda(Colors.green, 'Lunas'),
          _legenda(Colors.red, 'Belum bayar'),
          _legenda(Colors.purple, 'Sudah dapat'),
          _legenda(Colors.grey, 'Bukan peserta'),
        ]),
      ),
      Expanded(
        child: PetaStatus(
          titik: _titik,
          rumah: w.rumah,
          info: (g) {
            if (g.length > 1) {
              final k = _kotakGrup(g) as KotakRumah;
              final ikut = g.any((x) => x.ikut?.contains(_kid) ?? false);
              return InfoPin(
                warna: ikut ? (k.warnaBawah ?? k.warnaTeks) : Colors.grey,
                status: k.bawah,
                redup: !ikut,
                badge: '${g.length}',
              );
            }
            final r = g.first;
            if (!(r.ikut?.contains(_kid) ?? false)) {
              return const InfoPin(warna: Colors.grey, status: 'BUKAN PESERTA', redup: true);
            }
            final st = _gaya(r);
            return InfoPin(
              warna: st.warnaBawah ?? st.fg,
              status: st.bawah,
              redup: !_cocok(r),
              badge: _dapatByRumah.containsKey(r.id) ? '★' : null,
            );
          },
          onTap: (g) {
            if (g.length > 1) {
              pilihPenghuni(context, Alamat.judul(g), g,
                  info: (x) {
                    if (!(x.ikut?.contains(_kid) ?? false)) return 'Bukan peserta';
                    final a = _dapatByRumah[x.id];
                    return a == null ? 'Belum dapat' : 'Dapat ${periodeLabel(a.periode)}';
                  },
                  warna: (x) => (x.ikut?.contains(_kid) ?? false) ? _gaya(x).fg : Colors.grey).then((x) {
                if (x == null) return;
                if (x.ikut?.contains(_kid) ?? false) {
                  _detail(x);
                } else if (s.isAdmin) {
                  _tambahPeserta(x);
                }
              });
              return;
            }
            final r = g.first;
            if (r.ikut?.contains(_kid) ?? false) {
              _detail(r);
            } else if (s.isAdmin) {
              _tambahPeserta(r);
            } else {
              Toast.info(context, '${r.judul} bukan peserta ${_k?.nama ?? 'arisan'}');
            }
          },
        ),
      ),
    ]);
  }

  Widget _kotakGrup(List<Rumah> g) {
    final peserta = g.where((x) => x.ikut?.contains(_kid) ?? false).toList();
    if (peserta.isEmpty) {
      return KotakRumah(
        judul: Alamat.judul(g),
        nama: Alamat.nama(g),
        badge: '${g.length} KK',
        warna: Colors.grey.shade100,
        warnaTeks: Colors.grey.shade500,
      );
    }
    final sudah = _dapatByRumah;
    var dapat = 0, lunas = 0;
    final baris = <String>[];
    for (final x in g) {
      final nm = x.namaIsi.isEmpty ? x.noRumah : x.namaIsi.first;
      if (!(x.ikut?.contains(_kid) ?? false)) {
        baris.add('- $nm');
        continue;
      }
      final a = sudah[x.id];
      final nom = _nominal(x);
      final byr = nom > 0 && _bayarBulan(x, _periode) >= nom;
      if (a != null) dapat++;
      if (byr) lunas++;
      baris.add('${a != null ? '★' : (byr ? '✓' : '•')} $nm');
    }
    final semuaLunas = lunas == peserta.length;
    return KotakRumah(
      judul: Alamat.judul(g),
      nama: baris,
      badge: '${g.length} KK',
      warna: semuaLunas ? Colors.green.shade50 : (lunas > 0 ? Colors.amber.shade50 : Colors.red.shade50),
      warnaTeks: semuaLunas ? Colors.green.shade900 : (lunas > 0 ? Colors.brown.shade800 : Colors.red.shade900),
      bawah: '$dapat/${peserta.length} DAPAT',
      warnaBawah: dapat == peserta.length ? Colors.purple.shade600 : Colors.orange.shade700,
    );
  }

  Widget _legenda(Color c, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 9, height: 9, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 3),
        Text(t, style: const TextStyle(fontSize: 10.5)),
      ]);

  Widget _tabTabel() {
    final cs = Theme.of(context).colorScheme;
    final th = periodeTahun(_periode);
    final bulanAktif = periodeBulan(_periode);
    final q = _cari.toLowerCase();
    final sudah = _dapatByRumah;
    final list = _peserta
        .where((r) =>
            _cocok(r) &&
            (q.isEmpty || r.judul.toLowerCase().contains(q) || r.namaGabung.toLowerCase().contains(q)))
        .toList();

    final kolom = <KolomTabel>[
      const KolomTabel('No', 30, align: TextAlign.center),
      const KolomTabel('Rumah', 54),
      const KolomTabel('Nama Peserta', 120),
      const KolomTabel('Iuran', 62, align: TextAlign.right),
      for (var m = 1; m <= 12; m++)
        KolomTabel(bulanPendek[m - 1], 58,
            align: TextAlign.center,
            bg: m == bulanAktif ? cs.tertiary : null,
            fg: m == bulanAktif ? cs.onTertiary : null),
      KolomTabel('Total $th', 78, align: TextAlign.right),
      KolomTabel('Dapat Arisan', 104, align: TextAlign.center, bg: Colors.purple.shade700, fg: Colors.white),
    ];

    final baris = <BarisTabel>[];
    final tot = List<int>.filled(12, 0);
    var no = 1;
    for (final r in list) {
      final nom = _nominal(r);
      var total = 0;
      final selBulan = <SelTabel>[];
      for (var m = 1; m <= 12; m++) {
        final p = periodeKey(th, m);
        final v = _bayarBulan(r, p);
        total += v;
        tot[m - 1] += v;
        if (nom > 0 && v >= nom) {
          selBulan.add(SelTabel(angka(v), bg: Colors.green.shade100, fg: Colors.green.shade900, align: TextAlign.center));
        } else if (v > 0) {
          selBulan.add(SelTabel(angka(v), bg: Colors.amber.shade100, fg: Colors.brown.shade900, align: TextAlign.center));
        } else if (p.compareTo(nowPeriode()) < 0) {
          selBulan.add(SelTabel('belum', bg: Colors.red.shade50, fg: Colors.red.shade800, align: TextAlign.center));
        } else {
          selBulan.add(SelTabel('-', fg: cs.outline, align: TextAlign.center));
        }
      }
      final a = sudah[r.id];
      baris.add(BarisTabel(
        [
          SelTabel('${no++}', align: TextAlign.center),
          SelTabel(r.judul, tebal: true),
          SelTabel(r.namaIsi.join('\n')),
          SelTabel(angka(nom), align: TextAlign.right),
          ...selBulan,
          SelTabel(angka(total), tebal: true, align: TextAlign.right),
          SelTabel(a == null ? 'Belum dapat' : '★ ${periodeLabel(a.periode)}\n${rupiah(a.jumlah)}',
              bg: a == null ? Colors.orange.shade50 : Colors.purple.shade100,
              fg: a == null ? Colors.orange.shade900 : Colors.purple.shade900,
              tebal: a != null,
              align: TextAlign.center),
        ],
        bg: no.isOdd ? cs.surfaceContainerLow : cs.surface,
        onTap: () => _detail(r),
      ));
    }
    final footer = BarisTabel(
      [
        const SelTabel(''),
        const SelTabel('TOTAL', tebal: true),
        SelTabel('${list.length} peserta', tebal: true),
        const SelTabel(''),
        for (var i = 0; i < 12; i++) SelTabel(angka(tot[i]), tebal: true, align: TextAlign.center),
        SelTabel(angka(tot.fold<int>(0, (x, y) => x + y)), tebal: true, align: TextAlign.right),
        SelTabel('${list.where((r) => sudah.containsKey(r.id)).length}/${list.length} dapat',
            bg: Colors.purple.shade100, tebal: true, align: TextAlign.center),
      ],
      bg: cs.secondaryContainer,
    );

    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(10, 2, 10, 6),
        child: TextField(
          decoration: dec('Cari peserta', icon: Icons.search_rounded),
          onChanged: (v) => setState(() => _cari = v),
        ),
      ),
      Expanded(
        child: list.isEmpty
            ? const Kosong(
                ikon: Icons.groups_outlined,
                teks: 'Belum ada peserta.\nAtur peserta di Rincian Iuran atau ketuk rumah abu-abu di Denah Arisan.')
            : TabelTetap(kolom: kolom, kolomTetap: 3, baris: baris, footer: footer),
      ),
    ]);
  }
}
