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

const List<int> kWarnaSeksi = [
  0xFF1565C0, 0xFF2E7D32, 0xFFEF6C00, 0xFF8E24AA, 0xFFC62828,
  0xFF00838F, 0xFF6D4C41, 0xFF3949AB, 0xFFAD1457, 0xFF558B2F,
  0xFFF9A825, 0xFF546E7A,
];

/// Seksi yang menerima uang dari rincian iuran.
class SeksiPage extends StatefulWidget {
  const SeksiPage({super.key});
  @override
  State<SeksiPage> createState() => _SeksiPageState();
}

class _SeksiPageState extends State<SeksiPage> {
  List<Seksi> _s = [];
  List<Komponen> _k = [];
  Map<int, RekapSeksi> _saldo = {};
  bool _siap = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await Repo.seksi();
    final k = await Repo.komponen();
    final r = await Rekap.perSeksi(geserPeriode(nowPeriode(), 1));
    if (mounted) {
      setState(() {
        _s = s;
        _k = k;
        _saldo = {for (final x in r) x.id: x};
        _siap = true;
      });
    }
  }

  Future<void> _form([Seksi? x]) async {
    if (!context.read<AppState>().isAdmin) {
      Toast.warn(context, 'Hanya admin yang boleh mengubah seksi');
      return;
    }
    final nama = TextEditingController(text: x?.nama ?? '');
    final pj = TextEditingController(text: x?.pj ?? '');
    final awal = TextEditingController(text: (x?.saldoAwal ?? 0) == 0 ? '' : angka(x!.saldoAwal));
    var warna = x?.warna ?? kWarnaSeksi[_s.length % kWarnaSeksi.length];
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(x == null ? 'Tambah Seksi' : 'Edit Seksi'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: nama, decoration: dec('Nama seksi', hint: 'mis. Kebersihan')),
              const SizedBox(height: 10),
              TextField(controller: pj, decoration: dec('Penanggung jawab')),
              const SizedBox(height: 10),
              TextField(
                controller: awal,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, RibuanFormatter()],
                decoration: dec('Saldo awal', prefix: 'Rp ')
                    .copyWith(helperText: 'Uang yang sudah ada sebelum memakai aplikasi'),
              ),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final w in kWarnaSeksi)
                  GestureDetector(
                    onTap: () => set(() => warna = w),
                    child: CircleAvatar(
                      radius: 15,
                      backgroundColor: Color(w),
                      child: warna == w
                          ? const Icon(Icons.check_rounded, color: Colors.white, size: 16)
                          : null,
                    ),
                  ),
              ]),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Simpan')),
          ],
        ),
      ),
    );
    if (ok != true || nama.text.trim().isEmpty) return;
    await Repo.saveSeksi(Seksi(
        id: x?.id,
        nama: nama.text.trim(),
        pj: pj.text.trim(),
        warna: warna,
        saldoAwal: parseAngka(awal.text)));
    await _load();
    if (mounted) Toast.show(context, 'Seksi tersimpan');
  }

  Future<void> _hapus(Seksi x) async {
    if (!context.read<AppState>().isAdmin) return;
    if (!await konfirmasi(context, 'Hapus seksi ${x.nama}?',
        'Rincian iuran yang memakai seksi ini akan menjadi "Tanpa seksi".',
        bahaya: true, ya: 'Hapus')) {
      return;
    }
    await Repo.deleteSeksi(x.id!);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Seksi Penerima Kas')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _form(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Seksi'),
      ),
      body: !_siap
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 90), children: [
              Text('Setiap rincian iuran dialirkan ke satu seksi. Saldo = saldo awal + iuran + pemasukan lain (termasuk terima penyaluran) − pengeluaran (termasuk penyaluran keluar).',
                  style: TextStyle(fontSize: 11.5, color: cs.outline)),
              const SizedBox(height: 8),
              for (final x in _s)
                Card(
                  elevation: 0,
                  color: Color(x.warna).withAlpha(22),
                  margin: const EdgeInsets.only(bottom: 6),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  child: ListTile(
                    onTap: () => _form(x),
                    onLongPress: () => _hapus(x),
                    leading: CircleAvatar(
                        backgroundColor: Color(x.warna),
                        child: const Icon(Icons.account_tree_rounded, color: Colors.white, size: 18)),
                    title: Text(x.nama, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text([
                      if (x.pj.isNotEmpty) 'PJ: ${x.pj}',
                      if (x.saldoAwal != 0) 'Saldo awal: ${rupiah(x.saldoAwal)}',
                      'Rincian: ${_k.where((k) => k.seksiId == x.id).map((k) => k.nama).join(', ').ifEmpty('-')}',
                    ].join('\n')),
                    isThreeLine: x.pj.isNotEmpty || x.saldoAwal != 0,
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text('Saldo', style: TextStyle(fontSize: 10.5)),
                        Text(rupiah(_saldo[x.id]?.saldoAkhir ?? 0),
                            style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: (_saldo[x.id]?.saldoAkhir ?? 0) < 0 ? Colors.red : Color(x.warna))),
                      ],
                    ),
                  ),
                ),
              Text('Tekan lama untuk menghapus.', style: TextStyle(fontSize: 11, color: cs.outline)),
            ]),
    );
  }
}

extension on String {
  String ifEmpty(String alt) => isEmpty ? alt : this;
}
