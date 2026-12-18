import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../db/repo.dart';
import '../models.dart';
import '../services/hitung.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/toast.dart';

/// Lembar input pembayaran untuk satu rumah. Return true jika ada perubahan.
Future<bool> bukaBayar(BuildContext context, Rumah r, {String? periode}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => BayarSheet(rumah: r, periode: periode ?? nowPeriode()),
  );
  return true;
}

/// Satu alamat dihuni beberapa orang/KK → pilih salah satu.
Future<Rumah?> pilihPenghuni(BuildContext context, String alamat, List<Rumah> grup,
    {String Function(Rumah r)? info, Color Function(Rumah r)? warna}) {
  return showModalBottomSheet<Rumah>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('Rumah $alamat • ${grup.length} penghuni',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        for (final r in grup)
          ListTile(
            leading: CircleAvatar(
              backgroundColor: (warna?.call(r) ?? Colors.blue).withAlpha(40),
              child: Icon(Icons.person_rounded, color: warna?.call(r) ?? Colors.blue),
            ),
            title: Text('${r.judul} • ${r.namaGabung}', style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: info == null ? null : Text(info(r)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.pop(c, r),
          ),
        const SizedBox(height: 8),
      ]),
    ),
  );
}

class BayarSheet extends StatefulWidget {
  final Rumah rumah;
  final String periode;
  const BayarSheet({super.key, required this.rumah, required this.periode});
  @override
  State<BayarSheet> createState() => _BayarSheetState();
}

class _BayarSheetState extends State<BayarSheet> {
  List<Komponen> _komp = [];
  Map<String, int> _paid = {};
  List<Bayar> _riwayat = [];
  final Set<String> _pilih = {};
  late int _tahun = periodeTahun(widget.periode);
  final _total = TextEditingController();
  final _catatan = TextEditingController();
  DateTime _tgl = DateTime.now();
  bool _siap = false;
  bool _simpan = false;

  int get _tarif => Hitung.tarif(widget.rumah, _komp);

  @override
  void initState() {
    super.initState();
    _load(awal: true);
  }

  @override
  void dispose() {
    _total.dispose();
    _catatan.dispose();
    super.dispose();
  }

  Future<void> _load({bool awal = false}) async {
    final k = await Repo.komponen();
    final p = await Repo.paidRumah(widget.rumah.id!);
    final h = await Repo.bayarRumah(widget.rumah.id!);
    if (!mounted) return;
    setState(() {
      _komp = k;
      _paid = p;
      _riwayat = h;
      _siap = true;
      _pilih.clear();
      if (awal && (_paid[widget.periode] ?? 0) < _tarif) _pilih.add(widget.periode);
      _hitungTotal();
    });
  }

  int _kurang(String p) => math.max(0, _tarif - (_paid[p] ?? 0));

  void _hitungTotal() {
    final t = _pilih.fold<int>(0, (a, p) => a + _kurang(p));
    _total.text = t == 0 ? '' : angka(t);
  }

  Tunggakan get _tunggakan => Hitung.tunggakan(
      widget.rumah, _tarif, _paid, context.read<AppState>().mulaiIuran);

  Future<void> _simpanBayar() async {
    if (_pilih.isEmpty) {
      Toast.warn(context, 'Pilih bulan yang dibayar');
      return;
    }
    final total = parseAngka(_total.text);
    if (total <= 0) {
      Toast.warn(context, 'Total pembayaran belum diisi');
      return;
    }
    setState(() => _simpan = true);
    final s = context.read<AppState>();
    int? keSeksi;
    if (s.lewatBendahara) {
      keSeksi = Hitung.idBendahara(await Repo.seksi(), s.seksiBendahara);
    }
    final bulan = _pilih.toList()..sort();
    var sisa = total;
    for (var i = 0; i < bulan.length && sisa > 0; i++) {
      final m = bulan[i];
      final a = i == bulan.length - 1 ? sisa : math.min(_kurang(m), sisa);
      if (a <= 0) continue;
      await Repo.simpanBayar(widget.rumah, _komp, m, a, tglIso(_tgl), _catatan.text.trim(),
          s.user?.username ?? '', keSeksi: keSeksi);
      sisa -= a;
    }
    _catatan.clear();
    await _load();
    if (!mounted) return;
    setState(() => _simpan = false);
    Toast.show(context,
        '${rupiah(total)} untuk ${bulan.map(periodePendek).join(', ')}',
        judul: 'Pembayaran rumah ${widget.rumah.judul} tersimpan');
  }

  Future<void> _hapus(Bayar b) async {
    if (!context.read<AppState>().isAdmin) {
      Toast.warn(context, 'Hanya admin yang boleh menghapus pembayaran');
      return;
    }
    if (!await konfirmasi(context, 'Hapus pembayaran?',
        '${periodeLabel(b.periode)} • ${rupiah(b.jumlah)} (${tglLabel(b.tanggal)})',
        ya: 'Hapus', bahaya: true)) {
      return;
    }
    await Repo.deleteBayar(b.id!);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.rumah;
    final cs = Theme.of(context).colorScheme;
    final s = context.watch<AppState>();
    if (!_siap) {
      return const SizedBox(height: 300, child: Center(child: CircularProgressIndicator()));
    }
    final t = _tunggakan;
    final mulai = Hitung.mulai(r, s.mulaiIuran);
    final mq = MediaQuery.of(context);
    const rapat = TextStyle(height: 1.1);
    // Urutan: data rumah → pilih bulan → total & SIMPAN → riwayat (terlihat saat di-scroll ke bawah).
    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: mq.size.height * 0.9 - mq.viewInsets.bottom),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(14, 0, 14, 12 + mq.padding.bottom),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: r.kontrak ? Colors.orange.shade100 : Colors.blue.shade100,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: FittedBox(
                      child: Padding(
                        padding: const EdgeInsets.all(3),
                        child: Text(r.judul,
                            style: TextStyle(
                                fontWeight: FontWeight.w900,
                                color: r.kontrak ? Colors.orange.shade900 : Colors.blue.shade900)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(r.namaIsi.isEmpty ? '(tanpa nama)' : r.namaIsi.join(', '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, height: 1.1)),
                      Text('${r.statusLengkap} • ${rupiah(_tarif)}/bulan',
                          style: TextStyle(color: cs.outline, fontSize: 12, height: 1.1)),
                    ]),
                  ),
                ]),
                const SizedBox(height: 6),
                if (r.bebas)
                  Container(
                    margin: const EdgeInsets.only(bottom: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    decoration: BoxDecoration(color: Colors.teal.shade50, borderRadius: BorderRadius.circular(10)),
                    child: Text(
                        'Warga pengecualian: bebas iuran wajib'
                        '${_tarif > 0 ? ' (tagihan hanya rincian opsional).' : '.'}',
                        style: TextStyle(fontSize: 11.5, color: Colors.teal.shade900, height: 1.1)),
                  ),
                if (t.jumlah > 0)
                  Container(
                    padding: const EdgeInsets.fromLTRB(8, 2, 2, 2),
                    decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(10)),
                    child: Row(children: [
                      Icon(Icons.warning_amber_rounded, color: Colors.red.shade700, size: 18),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                            'Nunggak ${t.jumlah} bln (${rupiah(t.nominal)}): ${t.bulan.map(periodePendek).join(', ')}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: Colors.red.shade800, fontSize: 11.5, height: 1.1)),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                        onPressed: () => setState(() {
                          _pilih.addAll(t.bulan);
                          _hitungTotal();
                        }),
                        child: const Text('Pilih semua'),
                      ),
                    ]),
                  ),
                Row(children: [
                  const Text('Pilih bulan', style: TextStyle(fontWeight: FontWeight.w700, height: 1.1)),
                  const Spacer(),
                  IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _tahun--),
                      icon: const Icon(Icons.chevron_left_rounded)),
                  Text('$_tahun', style: const TextStyle(fontWeight: FontWeight.w800)),
                  IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _tahun++),
                      icon: const Icon(Icons.chevron_right_rounded)),
                ]),
                GridView.count(
                  crossAxisCount: 6,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 4,
                  crossAxisSpacing: 4,
                  childAspectRatio: 1.25,
                  children: [
                    for (var m = 1; m <= 12; m++) _kotakBulan(periodeKey(_tahun, m), mulai, cs),
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(spacing: 8, children: [
                  _legenda(Colors.green, 'Lunas'),
                  _legenda(Colors.amber.shade700, 'Kurang'),
                  _legenda(Colors.red, 'Belum'),
                  _legenda(Colors.grey, 'Belum wajib'),
                ]),
                const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  flex: 5,
                  child: TextField(
                    controller: _total,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly, RibuanFormatter()],
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, height: 1.1),
                    decoration: dec(
                        _pilih.isEmpty ? 'Total pembayaran' : 'Total (${_pilih.length} bln)',
                        prefix: 'Rp '),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  flex: 3,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                    onPressed: () async {
                      final d = await showDatePicker(
                          context: context,
                          initialDate: _tgl,
                          firstDate: DateTime(2015),
                          lastDate: DateTime(2100));
                      if (d != null) setState(() => _tgl = d);
                    },
                    child: FittedBox(child: Text(tglLabel(tglIso(_tgl)))),
                  ),
                ),
              ]),
              const SizedBox(height: 6),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _catatan,
                    style: const TextStyle(fontSize: 13, height: 1.1),
                    decoration: dec('Catatan (opsional)'),
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  height: 44,
                  child: FilledButton.icon(
                    onPressed: _simpan ? null : _simpanBayar,
                    icon: const Icon(Icons.check_circle_rounded, size: 18),
                    label: const Text('SIMPAN'),
                  ),
                ),
              ]),
                const SizedBox(height: 6),
                Text('Riwayat pembayaran',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5).merge(rapat)),
                if (_riwayat.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text('Belum ada pembayaran', style: TextStyle(color: cs.outline, fontSize: 12)),
                  ),
                for (final b in _riwayat.take(24))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(children: [
                      const Icon(Icons.receipt_rounded, color: Colors.green, size: 16),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                            '${periodePendek(b.periode)} • ${rupiah(b.jumlah)} • ${tglLabel(b.tanggal)}'
                            '${b.petugas.isNotEmpty ? ' • ${b.petugas}' : ''}${b.catatan.isNotEmpty ? ' • ${b.catatan}' : ''}',
                            style: const TextStyle(fontSize: 11.5, height: 1.1)),
                      ),
                      if (s.isAdmin)
                        InkWell(
                          onTap: () => _hapus(b),
                          child: const Padding(
                            padding: EdgeInsets.all(4),
                            child: Icon(Icons.delete_outline_rounded, color: Colors.red, size: 18),
                          ),
                        ),
                    ]),
                  ),
          ]),
        ),
      ),
    );
  }

  Widget _legenda(Color c, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 3),
        Text(t, style: const TextStyle(fontSize: 10.5, height: 1.1)),
      ]);

  Widget _kotakBulan(String p, String mulai, ColorScheme cs) {
    final paid = _paid[p] ?? 0;
    final lunas = _tarif > 0 && paid >= _tarif;
    final kurang = paid > 0 && !lunas;
    final bebasBulan = _tarif == 0 && paid == 0;
    final belumWajib = (p.compareTo(mulai) < 0 && paid == 0) || bebasBulan;
    final dipilih = _pilih.contains(p);
    Color warna;
    if (lunas) {
      warna = Colors.green;
    } else if (kurang) {
      warna = Colors.amber.shade700;
    } else if (belumWajib) {
      warna = Colors.grey;
    } else {
      warna = Colors.red;
    }
    return Material(
      color: dipilih ? cs.primary : warna.withAlpha(30),
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: lunas
            ? () => Toast.info(context, '${periodeLabel(p)} sudah lunas (${rupiah(paid)})')
            : () => setState(() {
                  if (dipilih) {
                    _pilih.remove(p);
                  } else {
                    _pilih.add(p);
                  }
                  _hitungTotal();
                }),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(bulanPendek[periodeBulan(p) - 1],
              style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                  color: dipilih ? cs.onPrimary : warna,
                  height: 1.0)),
          Text(
            lunas ? '✓' : (kurang ? kompak(paid) : (belumWajib ? (bebasBulan ? 'Bebas' : '-') : 'Belum')),
            style: TextStyle(
                fontSize: 9.5, color: dipilih ? cs.onPrimary : warna, height: 1.0),
          ),
        ]),
      ),
    );
  }
}
