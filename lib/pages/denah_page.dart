import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../db/repo.dart';
import '../models.dart';
import '../services/hitung.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import '../widgets/denah_grid.dart';
import '../widgets/toast.dart';

class _Aksi {
  final int? rumahId;
  final String? label;
  final bool kosongkan;
  _Aksi({this.rumahId, this.label, this.kosongkan = false});
}

String namaKotak(int baris, int kolom) {
  var c = kolom;
  var s = '';
  do {
    s = String.fromCharCode(65 + c % 26) + s;
    c = c ~/ 26 - 1;
  } while (c >= 0);
  return '$s${baris + 1}';
}

class DenahPage extends StatefulWidget {
  const DenahPage({super.key});
  @override
  State<DenahPage> createState() => _DenahPageState();
}

class _DenahPageState extends State<DenahPage> {
  List<Rumah> _rumah = [];
  Map<String, DenahCell> _denah = {};
  bool _siap = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await Repo.rumahAll();
    final d = await Repo.denah();
    if (mounted) {
      setState(() {
        _rumah = r;
        _denah = d;
        _siap = true;
      });
    }
  }

  Future<void> aturUkuran() async {
    await aturUkuranDenah(context);
    if (mounted) setState(() {});
  }

  Future<void> _tap(int b, int k) async {
    final cell = _denah['${b}_$k'];
    final grup = Alamat.kelompok(_rumah);
    final byId = {for (final r in _rumah) r.id!: r};
    final posisi = <int, String>{};
    for (final c in _denah.values) {
      final r = byId[c.rumahId];
      if (r == null) continue;
      for (final x in grup[r.kunciAlamat] ?? [r]) {
        posisi[x.id!] = namaKotak(c.baris, c.kolom);
      }
    }
    final aksi = await showModalBottomSheet<_Aksi>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _PilihRumah(
          kotak: namaKotak(b, k),
          rumah: [for (final g in grup.values) Alamat.wakil(g)],
          posisi: posisi,
          terisi: cell != null),
    );
    if (aksi == null) return;
    if (aksi.kosongkan) {
      await Repo.setDenah(b, k);
    } else {
      final r = byId[aksi.rumahId];
      if (r != null) {
        // 1 alamat = 1 kotak: hapus posisi lama semua penghuni alamat ini
        await Repo.hapusDenahRumah([for (final x in grup[r.kunciAlamat] ?? [r]) x.id!]);
      }
      await Repo.setDenah(b, k, rumahId: aksi.rumahId, label: aksi.label);
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final byId = {for (final r in _rumah) r.id!: r};
    final grup = Alamat.kelompok(_rumah);
    final terpasang = _denah.values
        .where((c) =>
            c.rumahId != null &&
            byId.containsKey(c.rumahId) &&
            c.baris < s.gridRows &&
            c.kolom < s.gridCols)
        .map((c) => byId[c.rumahId]!.kunciAlamat)
        .toSet()
        .length;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Denah Kotak'),
        actions: [
          IconButton(
              tooltip: 'Jumlah kotak',
              onPressed: aturUkuran,
              icon: const Icon(Icons.grid_on_rounded)),
          if (s.isAdmin)
            IconButton(
              tooltip: 'Kosongkan semua',
              icon: const Icon(Icons.layers_clear_rounded),
              onPressed: () async {
                if (await konfirmasi(context, 'Kosongkan peta?',
                    'Semua penempatan rumah & label di peta dihapus (data warga tetap).',
                    bahaya: true)) {
                  await Repo.resetDenah();
                  await _load();
                }
              },
            ),
        ],
      ),
      body: !_siap
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
              Container(
                width: double.infinity,
                color: cs.surfaceContainerHighest,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Text(
                  'Kotak ${s.gridCols} × ${s.gridRows}  •  $terpasang dari ${grup.length} alamat sudah ditempatkan  •  ketuk kotak untuk mengisi',
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
              Expanded(
                child: DenahGrid(
                  kolom: s.gridCols,
                  baris: s.gridRows,
                  skala: s.denahCell,
                  onTap: _tap,
                  kotak: (b, k) {
                    final c = _denah['${b}_$k'];
                    if (c == null) return const KotakKosong();
                    if (c.rumahId != null) {
                      final r = byId[c.rumahId];
                      if (r == null) return const KotakKosong();
                      final g = grup[r.kunciAlamat] ?? [r];
                      return KotakRumah(
                        judul: Alamat.judul(g),
                        nama: Alamat.nama(g),
                        badge: g.length > 1 ? '${g.length} KK' : (r.kontrak ? 'K' : 'A'),
                        warna: r.kontrak ? Colors.orange.shade50 : Colors.blue.shade50,
                        warnaTeks: r.kontrak ? Colors.orange.shade900 : Colors.blue.shade900,
                      );
                    }
                    return KotakLabel(c.label ?? '');
                  },
                ),
              ),
            ]),
    );
  }
}

Future<void> aturUkuranDenah(BuildContext context) async {
  final s = context.read<AppState>();
  var kol = s.gridCols, bar = s.gridRows;
  var ukuran = s.denahCell;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) {
        Widget stepper(String label, int v, ValueChanged<int> f) => Row(children: [
              Expanded(child: Text(label)),
              IconButton.filledTonal(
                  onPressed: v > 1 ? () => set(() => f(v - 1)) : null,
                  icon: const Icon(Icons.remove_rounded)),
              SizedBox(
                  width: 44,
                  child: Text('$v',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
              IconButton.filledTonal(
                  onPressed: v < 60 ? () => set(() => f(v + 1)) : null,
                  icon: const Icon(Icons.add_rounded)),
            ]);
        return AlertDialog(
          title: const Text('Ukuran Peta'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            stepper('Kotak horizontal', kol, (v) => kol = v),
            const SizedBox(height: 6),
            stepper('Kotak vertikal', bar, (v) => bar = v),
            const SizedBox(height: 10),
            Row(children: [
              const Text('Ukuran kotak'),
              Expanded(
                child: Slider(
                  value: ukuran,
                  min: 0.6,
                  max: 1.8,
                  divisions: 12,
                  label: '${(ukuran * 100).round()}%',
                  onChanged: (v) => set(() => ukuran = v),
                ),
              ),
            ]),
            Text('Total ${kol * bar} kotak', style: const TextStyle(fontSize: 12)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Simpan')),
          ],
        );
      },
    ),
  );
  if (ok == true) {
    s.update((st) {
      st.gridCols = kol;
      st.gridRows = bar;
      st.denahCell = ukuran;
    });
    if (context.mounted) Toast.show(context, 'Peta diatur $kol × $bar kotak');
  }
}

class _PilihRumah extends StatefulWidget {
  final String kotak;
  final List<Rumah> rumah;
  final Map<int, String> posisi;
  final bool terisi;
  const _PilihRumah(
      {required this.kotak, required this.rumah, required this.posisi, required this.terisi});
  @override
  State<_PilihRumah> createState() => _PilihRumahState();
}

class _PilihRumahState extends State<_PilihRumah> {
  String _cari = '';
  bool _belumSaja = true;

  Future<void> _label() async {
    final c = TextEditingController();
    final hasil = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Label kotak'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: c, autofocus: true, decoration: dec('Teks label')),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 4, children: [
            for (final t in ['Jalan', 'Fasum', 'Masjid', 'Musholla', 'Pos Ronda', 'Taman', 'Lahan Kosong', 'Gang'])
              ActionChip(label: Text(t), onPressed: () => Navigator.pop(d, t)),
          ]),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Pakai')),
        ],
      ),
    );
    if (hasil != null && hasil.trim().isNotEmpty && mounted) {
      Navigator.pop(context, _Aksi(label: hasil.trim()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _cari.toLowerCase();
    final list = widget.rumah.where((r) {
      if (_belumSaja && widget.posisi.containsKey(r.id)) return false;
      if (q.isEmpty) return true;
      return r.judul.toLowerCase().contains(q) || r.namaGabung.toLowerCase().contains(q);
    }).toList();
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.78,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Column(children: [
          Text('Isi kotak ${widget.kotak}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _label,
                  icon: const Icon(Icons.label_rounded),
                  label: const Text('Label (jalan, fasum…)'),
                ),
              ),
              if (widget.terisi) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                    onPressed: () => Navigator.pop(context, _Aksi(kosongkan: true)),
                    icon: const Icon(Icons.clear_rounded),
                    label: const Text('Kosongkan'),
                  ),
                ),
              ],
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: TextField(
              decoration: dec('Cari rumah / nama', icon: Icons.search_rounded),
              onChanged: (v) => setState(() => _cari = v),
            ),
          ),
          SwitchListTile(
            value: _belumSaja,
            onChanged: (v) => setState(() => _belumSaja = v),
            title: const Text('Hanya yang belum ditempatkan'),
          ),
          Expanded(
            child: list.isEmpty
                ? const Kosong(
                    ikon: Icons.home_work_outlined,
                    teks: 'Tidak ada rumah.\nTambahkan di menu Data Warga.')
                : ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (c, i) {
                      final r = list[i];
                      final pos = widget.posisi[r.id];
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: r.kontrak ? Colors.orange.shade100 : Colors.blue.shade100,
                          child: Text(r.kontrak ? 'K' : 'A',
                              style: TextStyle(
                                  color: r.kontrak ? Colors.orange.shade900 : Colors.blue.shade900,
                                  fontWeight: FontWeight.w800)),
                        ),
                        title: Text('Rumah ${r.judul}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(r.namaGabung),
                        trailing: pos == null
                            ? const Icon(Icons.add_location_alt_rounded)
                            : Text('di $pos', style: const TextStyle(fontSize: 11)),
                        onTap: () => Navigator.pop(context, _Aksi(rumahId: r.id)),
                      );
                    },
                  ),
          ),
        ]),
      ),
    );
  }
}
