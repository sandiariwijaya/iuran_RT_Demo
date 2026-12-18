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

/// Bendahara menyalurkan uang ke seksi-seksi dengan nilai bebas (custom).
class PenyaluranPage extends StatefulWidget {
  const PenyaluranPage({super.key});
  @override
  State<PenyaluranPage> createState() => _PenyaluranPageState();
}

class _Panduan {
  final Seksi seksi;
  final String cara; // tetap / rincian / manual
  final int sesuaiRincian; // target bulan ini sesuai cara penyaluran
  final int disalurkan; // sudah disalurkan ke seksi ini bulan ini
  final int pembayar; // jumlah rumah yang bayar rincian seksi ini
  final int kaliBayar; // jumlah kali bayar (bayar dobel / 2 bulan = 2)
  final String rincianInfo; // mis. "Jimpitan Rp225.000 (36 org, 44× bayar)"
  _Panduan(this.seksi, this.cara, this.sesuaiRincian, this.disalurkan,
      {this.pembayar = 0, this.kaliBayar = 0, this.rincianInfo = ''});

  /// mis. "36 orang bayar" atau "36 orang (44× bayar)"
  String get teksPembayar => '$pembayar orang${kaliBayar > pembayar ? ' ($kaliBayar× bayar)' : ''} bayar';

  /// Keterangan otomatis untuk penyaluran
  String get keteranganOtomatis => switch (cara) {
        'tetap' => 'Nominal tetap',
        'manual' => '',
        _ => 'Sesuai rincian • $teksPembayar',
      };
  bool get manual => cara == 'manual';
  int get selisih => manual ? 0 : sesuaiRincian - disalurkan;
  String get namaCara => switch (cara) {
        'tetap' => 'Nominal tetap',
        'manual' => 'Manual',
        _ => 'Rincian × pembayar',
      };
}

const _namaCara = {
  'tetap': 'Nominal tetap tiap bulan',
  'rincian': 'Sesuai rincian iuran × jumlah warga yang bayar',
  'manual': 'Isi angka manual',
};

class _PenyaluranPageState extends State<PenyaluranPage> {
  String _periode = nowPeriode();
  List<Seksi> _seksi = [];
  List<Transfer> _tr = [];
  List<_Panduan> _panduan = [];
  RekapSeksi? _kasBendahara;
  int? _idB;
  bool _siap = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final st = context.read<AppState>();
    final seksi = await Repo.seksi();
    final idB = Hitung.idBendahara(seksi, st.seksiBendahara);
    final tr = await Repo.transferBulan(_periode);
    final panduan = await _hitungPanduan(_periode, seksi, idB, tr, st);
    final rekap = await Rekap.perSeksi(_periode);
    RekapSeksi? kb;
    for (final r in rekap) {
      if (r.id == idB) kb = r;
    }
    if (!mounted) return;
    setState(() {
      _seksi = seksi;
      _idB = idB;
      _tr = tr;
      _panduan = panduan;
      _kasBendahara = kb;
      _siap = true;
    });
  }

  String _nama(int? id) {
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

  DateTime _tglDefault() => _periode == nowPeriode()
      ? DateTime.now()
      : DateTime(periodeTahun(_periode), periodeBulan(_periode) + 1, 0); // akhir bulan

  Future<void> _form({Transfer? t, int? ke, int? jumlahSaran}) async {
    final hasil = await _formPenyaluran(context,
        seksi: _seksi,
        idB: _idB,
        panduan: _panduan,
        tglDefault: _tglDefault(),
        t: t,
        ke: ke,
        jumlahSaran: jumlahSaran);
    if (hasil == null) return;
    final per = hasil.tanggal.substring(0, 7);
    if (per != _periode) _periode = per;
    await _load();
  }

  Future<void> _salurSemua() async {
    final daftar = _panduan.where((p) => p.selisih > 0).toList();
    if (daftar.isEmpty) {
      Toast.info(context, 'Tidak ada yang perlu disalurkan (seksi manual dilewati)');
      return;
    }
    final total = daftar.fold<int>(0, (a, p) => a + p.selisih);
    if (!await konfirmasi(
        context,
        'Salurkan sesuai cara tiap seksi?',
        '${daftar.map((p) => '${p.seksi.nama}: ${rupiah(p.selisih)}').join('\n')}\n\nTotal ${rupiah(total)}. '
            'Nilai bisa diedit lagi setelahnya.')) {
      return;
    }
    final tgl = tglIso(_tglDefault());
    for (final p in daftar) {
      await Repo.saveTransfer(Transfer(
        tanggal: tgl,
        dariSeksi: _idB,
        keSeksi: p.seksi.id,
        jumlah: p.selisih,
        keterangan: '${p.keteranganOtomatis} • ${periodeLabel(_periode)}',
      ));
    }
    await _load();
    if (mounted) Toast.show(context, '${rupiah(total)} disalurkan ke ${daftar.length} seksi');
  }

  Future<void> _aturCara() async {
    final st = context.read<AppState>();
    if (!st.isAdmin) {
      Toast.warn(context, 'Hanya admin yang boleh mengatur cara penyaluran');
      return;
    }
    final daftar = _seksi.where((x) => x.id != _idB).toList();
    final cara = {for (final x in daftar) x.id!: st.caraSalur(x.id)};
    final ctrl = {
      for (final x in daftar)
        x.id!: TextEditingController(text: st.tetapSalur(x.id) > 0 ? angka(st.tetapSalur(x.id)) : '')
    };
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(c).viewInsets.bottom),
          child: SizedBox(
            height: MediaQuery.of(c).size.height * 0.8,
            child: Column(children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Text('Cara penyaluran per seksi',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
              Expanded(
                child: ListView(padding: const EdgeInsets.fromLTRB(12, 0, 12, 8), children: [
                  for (final x in daftar)
                    Card(
                      elevation: 0,
                      color: Color(x.warna).withAlpha(22),
                      margin: const EdgeInsets.only(bottom: 6),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(x.nama, style: const TextStyle(fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          SegmentedButton<String>(
                            showSelectedIcon: false,
                            style: const ButtonStyle(visualDensity: VisualDensity.compact),
                            segments: const [
                              ButtonSegment(value: 'tetap', label: Text('Tetap', style: TextStyle(fontSize: 12))),
                              ButtonSegment(value: 'rincian', label: Text('Rincian', style: TextStyle(fontSize: 12))),
                              ButtonSegment(value: 'manual', label: Text('Manual', style: TextStyle(fontSize: 12))),
                            ],
                            selected: {cara[x.id]!},
                            onSelectionChanged: (v) => set(() => cara[x.id!] = v.first),
                          ),
                          const SizedBox(height: 3),
                          Text(_namaCara[cara[x.id]] ?? '', style: const TextStyle(fontSize: 11.5)),
                          if (cara[x.id] == 'tetap')
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: TextField(
                                controller: ctrl[x.id],
                                keyboardType: TextInputType.number,
                                inputFormatters: [FilteringTextInputFormatter.digitsOnly, RibuanFormatter()],
                                decoration: dec('Nominal per bulan', prefix: 'Rp '),
                              ),
                            ),
                        ]),
                      ),
                    ),
                ]),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                    onPressed: () => Navigator.pop(c, true),
                    child: const Text('SIMPAN'),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    st.update((s) {
      for (final x in daftar) {
        s.salurCara['${x.id}'] = cara[x.id]!;
        s.salurTetap['${x.id}'] = parseAngka(ctrl[x.id]!.text);
      }
    });
    await _load();
    if (mounted) Toast.show(context, 'Cara penyaluran disimpan');
  }

  Future<void> _hapus(Transfer t) async {
    if (!context.read<AppState>().isAdmin) {
      Toast.warn(context, 'Hanya admin yang boleh menghapus');
      return;
    }
    if (!await konfirmasi(context, 'Hapus penyaluran?', '${_nama(t.keSeksi)} • ${rupiah(t.jumlah)}',
        ya: 'Hapus', bahaya: true)) {
      return;
    }
    await Repo.deleteTransfer(t.id!);
    await _load();
  }

  Future<void> _ekspor(String f) async {
    final s = context.read<AppState>();
    final d = await LaporanData.load(_periode, s.mulaiIuran);
    if (!mounted) return;
    final doc = ReportDoc('PENYALURAN KAS BENDAHARA', 'Periode ${periodeLabel(_periode)}', [
      ReportBuilder.penyaluranSection(d),
      ReportBuilder.seksiSection(d),
    ]);
    await eksporDoc(context, doc, 'penyaluran_$_periode', f);
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;
    final kb = _kasBendahara;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Penyaluran Kas'),
        actions: [TombolEkspor(onPilih: _ekspor)],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _form(),
        icon: const Icon(Icons.send_rounded),
        label: const Text('Salurkan'),
      ),
      body: Column(children: [
        PeriodeBar(
          periode: _periode,
          onChanged: (p) {
            _periode = p;
            _load();
          },
        ),
        Expanded(
          child: !_siap
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.fromLTRB(12, 10, 12, 90), children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [cs.primary, cs.tertiary]),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Kas ${_nama(_idB)}',
                            style: TextStyle(color: cs.onPrimary, fontWeight: FontWeight.w700)),
                        Text(rupiah(kb?.saldoAkhir ?? 0),
                            style: TextStyle(
                                color: cs.onPrimary, fontSize: 24, fontWeight: FontWeight.w900, height: 1.1)),
                        Text(
                          'Saldo akhir ${periodeLabel(_periode)} • iuran masuk ${rupiah(kb?.iuran ?? 0)} • '
                          'disalurkan ${rupiah(kb?.salurKeluar ?? 0)}',
                          style: TextStyle(color: cs.onPrimary.withAlpha(220), fontSize: 11.5),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      st.lewatBendahara
                          ? 'Mode bendahara AKTIF: semua iuran masuk ke kas ${_nama(_idB)}. Penyaluran dicatat sebagai PENGELUARAN bendahara dan PENERIMAAN seksi tujuan.'
                          : 'Mode otomatis: iuran langsung masuk ke seksi sesuai rincian. Penyaluran dicatat sebagai PENGELUARAN kas asal dan PENERIMAAN seksi tujuan. '
                              'Ubah mode di Rincian Iuran / Pengaturan.',
                      style: TextStyle(fontSize: 11.5, color: cs.outline),
                    ),
                    Judul('Panduan penyaluran',
                        aksi: Row(mainAxisSize: MainAxisSize.min, children: [
                          TextButton.icon(
                              onPressed: _aturCara,
                              icon: const Icon(Icons.tune_rounded, size: 18),
                              label: const Text('Atur cara')),
                          if (st.lewatBendahara)
                            TextButton.icon(
                                onPressed: _salurSemua,
                                icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                                label: const Text('Salurkan')),
                        ])),
                    for (final p in _panduan)
                      Card(
                        elevation: 0,
                        color: Color(p.seksi.warna).withAlpha(22),
                        margin: const EdgeInsets.only(bottom: 6),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        child: ListTile(
                          onTap: () => _form(ke: p.seksi.id, jumlahSaran: p.selisih),
                          leading: CircleAvatar(
                              backgroundColor: Color(p.seksi.warna),
                              child: const Icon(Icons.account_tree_rounded, color: Colors.white, size: 18)),
                          title: Text(p.seksi.nama, style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text(p.manual
                              ? 'Manual • disalurkan ${rupiah(p.disalurkan)}'
                              : '${p.namaCara} ${rupiah(p.sesuaiRincian)}'
                                  '${p.cara == 'rincian' ? ' • ${p.teksPembayar}' : ''}'
                                  ' • disalurkan ${rupiah(p.disalurkan)}'),
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(p.manual ? 'Manual' : (p.selisih > 0 ? 'Belum' : (p.selisih < 0 ? 'Lebih' : 'Pas')),
                                  style: const TextStyle(fontSize: 10.5)),
                              Text(p.manual ? rupiah(p.disalurkan) : rupiah(p.selisih.abs()),
                                  style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: p.selisih > 0
                                          ? Colors.orange.shade800
                                          : (p.selisih < 0 ? Colors.blue.shade700 : Colors.green.shade700))),
                            ],
                          ),
                        ),
                      ),
                    Judul('Riwayat penyaluran ${periodeLabel(_periode)}'),
                    if (_tr.isEmpty)
                      const Kosong(ikon: Icons.send_outlined, teks: 'Belum ada penyaluran bulan ini'),
                    for (final t in _tr)
                      ListTile(
                        onTap: () => _form(t: t),
                        onLongPress: () => _hapus(t),
                        leading: CircleAvatar(
                          backgroundColor: _warna(t.keSeksi).withAlpha(40),
                          child: Icon(Icons.call_made_rounded, color: _warna(t.keSeksi), size: 18),
                        ),
                        title: Text('${_nama(t.dariSeksi)} → ${_nama(t.keSeksi)}',
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(
                            '${tglLabel(t.tanggal)}${t.keterangan.isNotEmpty ? ' • ${t.keterangan}' : ''}'),
                        trailing: Text(rupiah(t.jumlah), style: const TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    if (_tr.isNotEmpty)
                      Text('Ketuk untuk edit, tekan lama untuk hapus.',
                          style: TextStyle(fontSize: 11, color: cs.outline)),
                  ]),
                ),
        ),
      ]),
    );
  }
}

/// Seksi tujuan sebuah rincian. Bila rincian diarahkan ke kas bendahara (mode bendahara),
/// dicocokkan dengan nama seksi, mis. "Jimpitan" → "Keamanan / Jimpitan", "Dana Sosial" → "Sosial".
int? seksiTujuanRincian(Komponen k, List<Seksi> seksi, int? idB) {
  if (k.seksiId != null && k.seksiId != idB) return k.seksiId;
  String norm(String x) => x.toLowerCase().replaceAll(RegExp(r'[^a-z0-9 ]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  final kn = norm(k.nama);
  if (kn.isEmpty) return k.seksiId;
  final kata = kn.split(' ').where((w) => w.length >= 4).toSet();
  int? hasil;
  for (final x in seksi) {
    if (x.id == idB) continue;
    final sn = norm(x.nama);
    if (sn.isEmpty) continue;
    if (sn == kn) return x.id;
    if (sn.contains(kn) || kn.contains(sn)) {
      hasil ??= x.id;
      continue;
    }
    if (hasil == null && sn.split(' ').any((w) => w.length >= 4 && kata.contains(w))) hasil = x.id;
  }
  return hasil ?? k.seksiId;
}

Future<List<_Panduan>> _hitungPanduan(
    String periode, List<Seksi> seksi, int? idB, List<Transfer> tr, AppState st) async {
  final komp = await Repo.komponen();
  final detail = await Repo.detailBayarBulan(periode);
  final kById = {for (final k in komp) k.id!: k};
  final tujuan = {for (final k in komp) k.id!: seksiTujuanRincian(k, seksi, idB)};

  final target = <int, int>{}; // seksi -> rupiah
  final orangSeksi = <int, Set<int>>{}; // seksi -> rumah yang bayar
  final kaliSeksi = <int, double>{}; // seksi -> jumlah kali bayar (bayar dobel = 2)
  final uangK = <int, int>{}; // rincian -> rupiah
  final orangK = <int, Set<int>>{};
  final kaliK = <int, double>{};
  for (final d in detail) {
    final k = kById[d.kid];
    if (k == null) continue;
    final sid = tujuan[d.kid];
    final nominal = d.kontrak ? k.nominalKontrak : k.nominalAsli;
    final kali = nominal > 0 ? d.jumlah / nominal : 1.0;
    uangK[d.kid] = (uangK[d.kid] ?? 0) + d.jumlah;
    orangK.putIfAbsent(d.kid, () => {}).add(d.rumahId);
    kaliK[d.kid] = (kaliK[d.kid] ?? 0) + kali;
    if (sid == null) continue;
    target[sid] = (target[sid] ?? 0) + d.jumlah;
    orangSeksi.putIfAbsent(sid, () => {}).add(d.rumahId);
    // per seksi: kali bayar dihitung dari rincian terbesar agar tidak dobel antar rincian
    kaliSeksi[sid] = kaliSeksi[sid] ?? 0;
  }
  // kali bayar per seksi = nilai terbesar di antara rincian milik seksi tsb
  for (final k in komp) {
    final sid = tujuan[k.id];
    if (sid == null) continue;
    final v = kaliK[k.id] ?? 0;
    if (v > (kaliSeksi[sid] ?? 0)) kaliSeksi[sid] = v;
  }
  final info = <int, List<String>>{};
  for (final k in komp) {
    final sid = tujuan[k.id];
    final n = orangK[k.id]?.length ?? 0;
    if (sid == null || n == 0) continue;
    final kali = (kaliK[k.id] ?? 0).round();
    info.putIfAbsent(sid, () => []).add(
        '${k.nama} ${rupiah(uangK[k.id] ?? 0)} ($n org${kali > n ? ', $kali× bayar' : ''})');
  }
  final sudah = <int, int>{};
  for (final t in tr) {
    if (t.keSeksi != null) sudah[t.keSeksi!] = (sudah[t.keSeksi!] ?? 0) + t.jumlah;
  }
  return [
    for (final x in seksi)
      if (x.id != idB)
        _Panduan(
          x,
          st.caraSalur(x.id),
          switch (st.caraSalur(x.id)) {
            'tetap' => st.tetapSalur(x.id),
            'manual' => 0,
            _ => target[x.id] ?? 0,
          },
          sudah[x.id] ?? 0,
          pembayar: orangSeksi[x.id]?.length ?? 0,
          kaliBayar: (kaliSeksi[x.id] ?? 0).round(),
          rincianInfo: (info[x.id] ?? const []).join(', '),
        )
  ];
}

/// Buka form penyaluran dari halaman lain (mis. Pengeluaran). true jika tersimpan.
Future<bool> bukaFormPenyaluran(BuildContext context, String periode) async {
  final st = context.read<AppState>();
  final seksi = await Repo.seksi();
  final idB = Hitung.idBendahara(seksi, st.seksiBendahara);
  final tr = await Repo.transferBulan(periode);
  final panduan = await _hitungPanduan(periode, seksi, idB, tr, st);
  if (!context.mounted) return false;
  final tgl = periode == nowPeriode()
      ? DateTime.now()
      : DateTime(periodeTahun(periode), periodeBulan(periode) + 1, 0);
  final hasil = await _formPenyaluran(context,
      seksi: seksi, idB: idB, panduan: panduan, tglDefault: tgl);
  return hasil != null;
}

/// Form penyaluran (dipakai di halaman Penyaluran Kas & Pengeluaran).
/// Mengembalikan data yang disimpan, atau null bila batal.
Future<Transfer?> _formPenyaluran(
  BuildContext context, {
  required List<Seksi> seksi,
  required int? idB,
  required List<_Panduan> panduan,
  required DateTime tglDefault,
  Transfer? t,
  int? ke,
  int? jumlahSaran,
}) async {
    var tgl = t == null ? tglDefault : (DateTime.tryParse(t.tanggal) ?? DateTime.now());
    int? dari = t?.dariSeksi ?? idB;
    int? keS = t?.keSeksi ?? ke;
    final jumlah = TextEditingController(
        text: t != null ? angka(t.jumlah) : (jumlahSaran != null && jumlahSaran > 0 ? angka(jumlahSaran) : ''));
    final ket = TextEditingController(text: t?.keterangan ?? '');
    // isi otomatis jumlah & keterangan sesuai cara penyaluran seksi tujuan
    void isiOtomatis() {
      if (t != null) return;
      for (final x in panduan) {
        if (x.seksi.id == keS) {
          jumlah.text = x.selisih > 0 ? angka(x.selisih) : '';
          ket.text = x.keteranganOtomatis;
          return;
        }
      }
      jumlah.text = '';
      ket.text = '';
    }

    if (t == null && keS != null) isiOtomatis();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) {
          _Panduan? p;
          for (final x in panduan) {
            if (x.seksi.id == keS) p = x;
          }
          return Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(c).viewInsets.bottom + 16),
            child: SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(t == null ? 'Salurkan Kas ke Seksi' : 'Edit Penyaluran',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    final d = await showDatePicker(
                        context: c, initialDate: tgl, firstDate: DateTime(2015), lastDate: DateTime(2100));
                    if (d != null) set(() => tgl = d);
                  },
                  icon: const Icon(Icons.event_rounded),
                  label: Text('Tanggal: ${tglLabel(tglIso(tgl))}'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int?>(
                  value: dari,
                  isExpanded: true,
                  decoration: dec('Dari (kas)', icon: Icons.account_balance_wallet_rounded),
                  items: [for (final s in seksi) DropdownMenuItem<int?>(value: s.id, child: Text(s.nama))],
                  onChanged: (v) => set(() => dari = v),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int?>(
                  value: keS,
                  isExpanded: true,
                  decoration: dec('Ke seksi', icon: Icons.account_tree_rounded),
                  items: [for (final s in seksi) DropdownMenuItem<int?>(value: s.id, child: Text(s.nama))],
                  onChanged: (v) => set(() {
                    keS = v;
                    isiOtomatis();
                  }),
                ),
                if (p != null && (p.sesuaiRincian > 0 || p.manual))
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(children: [
                      Expanded(
                        child: Text(
                          p.manual
                              ? 'Cara manual: isi jumlah sendiri • sudah disalurkan ${rupiah(p.disalurkan)}'
                              : '${p.cara == 'tetap' ? 'Nominal tetap' : 'Sesuai rincian (${p.teksPembayar})'}: '
                                  '${rupiah(p.sesuaiRincian)} • sudah disalurkan ${rupiah(p.disalurkan)}'
                                  '${p.cara == 'rincian' && p.rincianInfo.isNotEmpty ? '\n${p.rincianInfo}' : ''}',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                      ),
                      if (p.selisih > 0)
                        TextButton(
                          onPressed: () => set(() => jumlah.text = angka(p!.selisih)),
                          child: Text('Pakai ${angka(p.selisih)}'),
                        ),
                    ]),
                  ),
                const SizedBox(height: 10),
                TextField(
                  controller: jumlah,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, RibuanFormatter()],
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  decoration: dec('Jumlah disalurkan (bebas)', prefix: 'Rp '),
                ),
                const SizedBox(height: 10),
                TextField(controller: ket, decoration: dec('Keterangan (opsional)')),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: () => Navigator.pop(c, true),
                  icon: const Icon(Icons.send_rounded),
                  label: const Text('Simpan'),
                ),
              ]),
            ),
          );
        },
      ),
    );
    if (ok != true || !context.mounted) return null;
    final n = parseAngka(jumlah.text);
    if (keS == null || n <= 0) {
      Toast.warn(context, 'Pilih seksi tujuan dan isi jumlah');
      return null;
    }
    if (keS == dari) {
      Toast.warn(context, 'Seksi asal dan tujuan tidak boleh sama');
      return null;
    }
    final hasil = Transfer(
      id: t?.id,
      tanggal: tglIso(tgl),
      dariSeksi: dari,
      keSeksi: keS,
      jumlah: n,
      keterangan: ket.text.trim(),
    );
    await Repo.saveTransfer(hasil);
    if (context.mounted) {
      final nm = seksi.where((x) => x.id == keS).map((x) => x.nama).join();
      Toast.show(context, '${rupiah(n)} disalurkan ke $nm',
          judul: 'Penyaluran tersimpan (pengeluaran bendahara + penerimaan seksi)');
    }
    return hasil;
}

