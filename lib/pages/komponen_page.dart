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
import 'seksi_page.dart';

/// Rincian pembayaran kas warga (komponen iuran) + nilai asli/kontrak + seksi penerima.
class KomponenPage extends StatefulWidget {
  const KomponenPage({super.key});
  @override
  State<KomponenPage> createState() => _KomponenPageState();
}

class _KomponenPageState extends State<KomponenPage> {
  List<Komponen> _k = [];
  List<Seksi> _s = [];
  List<Rumah> _r = [];
  bool _siap = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final k = await Repo.komponen();
    final s = await Repo.seksi();
    final r = await Repo.rumahAll();
    if (mounted) {
      setState(() {
        _k = k;
        _s = s;
        _r = r;
        _siap = true;
      });
    }
  }

  Seksi? _seksi(int? id) {
    for (final s in _s) {
      if (s.id == id) return s;
    }
    return null;
  }

  Future<void> _form([Komponen? k]) async {
    if (!context.read<AppState>().isAdmin) {
      Toast.warn(context, 'Hanya admin yang boleh mengubah rincian iuran');
      return;
    }
    final nama = TextEditingController(text: k?.nama ?? '');
    final asli = TextEditingController(text: k == null ? '' : angka(k.nominalAsli));
    final kon = TextEditingController(text: k == null ? '' : angka(k.nominalKontrak));
    int? seksiId = k?.seksiId ?? (_s.isNotEmpty ? _s.first.id : null);
    var opsional = k?.opsional ?? false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(k == null ? 'Tambah Rincian Iuran' : 'Edit Rincian Iuran'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: nama, decoration: dec('Nama rincian', hint: 'mis. Sampah, Ronda')),
              const SizedBox(height: 10),
              TextField(
                controller: asli,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, RibuanFormatter()],
                decoration: dec('Nominal warga ASLI / bulan', prefix: 'Rp '),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: kon,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, RibuanFormatter()],
                decoration: dec('Nominal warga KONTRAK / bulan', prefix: 'Rp '),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int?>(
                value: seksiId,
                isExpanded: true,
                decoration: dec('Seksi penerima uang'),
                items: [
                  const DropdownMenuItem<int?>(value: null, child: Text('(Tanpa seksi)')),
                  for (final s in _s)
                    DropdownMenuItem<int?>(
                      value: s.id,
                      child: Row(children: [
                        CircleAvatar(radius: 6, backgroundColor: Color(s.warna)),
                        const SizedBox(width: 8),
                        Expanded(child: Text(s.nama, overflow: TextOverflow.ellipsis)),
                      ]),
                    ),
                ],
                onChanged: (v) => set(() => seksiId = v),
              ),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: opsional,
                onChanged: (v) => set(() => opsional = v),
                title: const Text('Opsional (warga boleh ikut / tidak)'),
                subtitle: const Text('Contoh: arisan. Peserta diatur per rumah.', style: TextStyle(fontSize: 11)),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Simpan')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    if (nama.text.trim().isEmpty) {
      if (mounted) Toast.warn(context, 'Nama rincian wajib diisi');
      return;
    }
    await Repo.saveKomponen(Komponen(
      id: k?.id,
      nama: nama.text.trim(),
      nominalAsli: parseAngka(asli.text),
      nominalKontrak: parseAngka(kon.text),
      seksiId: seksiId,
      urut: k?.urut ?? (_k.length + 1),
      opsional: opsional,
    ));
    await _load();
    if (mounted) Toast.show(context, 'Rincian iuran tersimpan');
  }

  int _peserta(Komponen k) => _r.where((r) => r.ikut?.contains(k.id) ?? false).length;

  Future<void> _menuOpsional(Komponen k) async {
    final p = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.how_to_reg_rounded),
            title: Text('Atur peserta ${k.nama}'),
            subtitle: Text('${_peserta(k)} dari ${_r.length} rumah ikut'),
            onTap: () => Navigator.pop(c, 'peserta'),
          ),
          ListTile(
            leading: const Icon(Icons.edit_rounded),
            title: const Text('Edit rincian'),
            onTap: () => Navigator.pop(c, 'edit'),
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (p == 'edit') await _form(k);
    if (p == 'peserta') await _aturPeserta(k);
  }

  Future<void> _aturPeserta(Komponen k) async {
    var cari = '';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        final list = _r
            .where((r) =>
                cari.isEmpty ||
                r.judul.toLowerCase().contains(cari) ||
                r.namaGabung.toLowerCase().contains(cari))
            .toList();
        Future<void> ubah(Rumah r, bool v) async {
          await Repo.setIkut(r.id!, k.id!, v);
          final st = r.ikut ?? <int>{};
          if (v) {
            st.add(k.id!);
          } else {
            st.remove(k.id!);
          }
          r.ikut = st;
          set(() {});
        }

        return SizedBox(
          height: MediaQuery.of(c).size.height * 0.8,
          child: Column(children: [
            Text('Peserta ${k.nama}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            Text('${_peserta(k)} dari ${_r.length} rumah ikut', style: const TextStyle(fontSize: 12)),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: TextField(
                decoration: dec('Cari rumah / nama', icon: Icons.search_rounded),
                onChanged: (v) => set(() => cari = v.toLowerCase()),
              ),
            ),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              TextButton.icon(
                onPressed: () async {
                  for (final r in list) {
                    if (!(r.ikut?.contains(k.id) ?? false)) await ubah(r, true);
                  }
                },
                icon: const Icon(Icons.done_all_rounded),
                label: const Text('Centang semua'),
              ),
              TextButton.icon(
                onPressed: () async {
                  for (final r in list) {
                    if (r.ikut?.contains(k.id) ?? false) await ubah(r, false);
                  }
                },
                icon: const Icon(Icons.remove_done_rounded),
                label: const Text('Hapus semua'),
              ),
            ]),
            Expanded(
              child: ListView.builder(
                itemCount: list.length,
                itemBuilder: (c, i) {
                  final r = list[i];
                  return CheckboxListTile(
                    value: r.ikut?.contains(k.id) ?? false,
                    onChanged: (v) => ubah(r, v ?? false),
                    title: Text('${r.judul} • ${r.namaGabung}', maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text('${r.statusLabel} • ${rupiah(k.nominal(r.status))}/bln'),
                  );
                },
              ),
            ),
          ]),
        );
      }),
    );
    await _load();
  }

  Widget _modeDistribusi(AppState st, ColorScheme cs) {
    final idB = Hitung.idBendahara(_s, st.seksiBendahara);
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 4, 10, 8),
      decoration: BoxDecoration(
        color: st.lewatBendahara ? cs.tertiaryContainer : cs.primaryContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SwitchListTile(
          value: st.lewatBendahara,
          onChanged: st.isAdmin
              ? (v) => st.update((x) {
                    x.lewatBendahara = v;
                    x.seksiBendahara ??= idB;
                  })
              : null,
          title: const Text('Semua uang masuk ke Bendahara dulu',
              style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(
              st.lewatBendahara
                  ? 'Bendahara menyalurkan ke tiap seksi dengan nilai bebas lewat menu Penyaluran Kas.'
                  : 'Mati: uang tiap rincian otomatis masuk ke seksi masing-masing.',
              style: const TextStyle(fontSize: 11.5)),
        ),
        if (st.lewatBendahara)
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: DropdownButtonFormField<int?>(
              value: idB,
              isExpanded: true,
              decoration: dec('Seksi kas bendahara'),
              items: [
                for (final x in _s) DropdownMenuItem<int?>(value: x.id, child: Text(x.nama)),
              ],
              onChanged: st.isAdmin ? (v) => st.update((x) => x.seksiBendahara = v) : null,
            ),
          ),
      ]),
    );
  }

  Future<void> _hapus(Komponen k) async {
    if (!context.read<AppState>().isAdmin) return;
    if (!await konfirmasi(context, 'Hapus ${k.nama}?',
        'Pembayaran yang sudah tercatat tidak berubah. Iuran berikutnya tidak lagi memuat rincian ini.',
        bahaya: true, ya: 'Hapus')) {
      return;
    }
    await Repo.deleteKomponen(k.id!);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final st = context.watch<AppState>();
    final wajib = _k.where((k) => !k.opsional);
    final tAsli = wajib.fold<int>(0, (a, k) => a + k.nominalAsli);
    final tKon = wajib.fold<int>(0, (a, k) => a + k.nominalKontrak);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Rincian Pembayaran Kas'),
        actions: [
          IconButton(
            tooltip: 'Kelola seksi',
            icon: const Icon(Icons.account_tree_rounded),
            onPressed: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => const SeksiPage()));
              _load();
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _form(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Rincian'),
      ),
      body: !_siap
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 90), children: [
              Row(children: [
                Expanded(
                  child: StatCard(
                      judul: 'Wajib warga ASLI / bln',
                      nilai: rupiah(tAsli),
                      ikon: Icons.home_rounded,
                      warna: const Color(0xFF1E88E5)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: StatCard(
                      judul: 'Wajib warga KONTRAK / bln',
                      nilai: rupiah(tKon),
                      ikon: Icons.key_rounded,
                      warna: const Color(0xFFEF6C00)),
                ),
              ]),
              const SizedBox(height: 6),
              Text(
                'Iuran per rumah = rincian wajib + rincian opsional yang diikuti (sesuai status asli/kontrak).',
                style: TextStyle(fontSize: 11.5, color: cs.outline),
              ),
              const SizedBox(height: 8),
              _modeDistribusi(st, cs),
              const SizedBox(height: 8),
              if (_k.isEmpty)
                const Kosong(ikon: Icons.receipt_long_outlined, teks: 'Belum ada rincian iuran'),
              for (final k in _k)
                Card(
                  elevation: 0,
                  color: cs.surfaceContainerLow,
                  margin: const EdgeInsets.only(bottom: 6),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  child: ListTile(
                    onTap: () => k.opsional ? _menuOpsional(k) : _form(k),
                    onLongPress: () => _hapus(k),
                    leading: CircleAvatar(
                      backgroundColor: Color(_seksi(k.seksiId)?.warna ?? 0xFF9E9E9E),
                      child: const Icon(Icons.receipt_rounded, color: Colors.white, size: 18),
                    ),
                    title: Text(k.nama, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                        '→ ${_seksi(k.seksiId)?.nama ?? 'Tanpa seksi'}'
                        '${k.opsional ? '\nOPSIONAL • ${_peserta(k)} rumah ikut (ketuk untuk atur)' : ''}',
                        style: TextStyle(color: k.opsional ? Colors.teal.shade700 : null)),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('Asli ${rupiah(k.nominalAsli)}', style: const TextStyle(fontSize: 12)),
                        Text('Kontrak ${rupiah(k.nominalKontrak)}',
                            style: const TextStyle(fontSize: 12, color: Colors.deepOrange)),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 4),
              Text('Tekan lama untuk menghapus.', style: TextStyle(fontSize: 11, color: cs.outline)),
            ]),
    );
  }
}
