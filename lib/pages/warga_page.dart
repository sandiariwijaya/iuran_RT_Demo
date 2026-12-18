import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../db/repo.dart';
import '../models.dart';
import '../services/excel_service.dart';
import '../services/file_service.dart';
import '../services/hitung.dart';
import '../services/report_doc.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/toast.dart';

class WargaPage extends StatefulWidget {
  const WargaPage({super.key});
  @override
  State<WargaPage> createState() => _WargaPageState();
}

class _WargaPageState extends State<WargaPage> {
  DataWarga? _w;
  String _cari = '';
  String _filter = 'SEMUA';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final w = await DataWarga.load(context.read<AppState>().mulaiIuran);
    if (mounted) setState(() => _w = w);
  }

  Future<void> _template() async {
    try {
      final bytes = ExcelService.templateWarga(_w?.rumah ?? [], await Repo.komponen());
      final f = await FileService.saveBytes('form_data_warga.xlsx', bytes);
      if (!mounted) return;
      Toast.show(context, 'Form Excel siap diisi, lalu upload kembali.',
          judul: 'Form diunduh');
      await lembarFile(context, f.path);
    } catch (e) {
      if (mounted) Toast.error(context, '$e');
    }
  }

  Future<void> _upload() async {
    try {
      final r = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
        withData: true,
      );
      if (r == null || r.files.isEmpty) return;
      final bytes = r.files.first.bytes;
      if (bytes == null) {
        if (mounted) Toast.error(context, 'File tidak bisa dibaca');
        return;
      }
      final h = await ExcelService.importWarga(bytes);
      await _load();
      if (!mounted) return;
      context.read<AppState>().touch();
      await showDialog(
        context: context,
        builder: (c) => AlertDialog(
          icon: const Icon(Icons.task_alt_rounded, color: Colors.green, size: 40),
          title: const Text('Upload selesai'),
          content: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('Rumah baru : ${h.baru}'),
              Text('Diperbarui : ${h.diubah}'),
              Text('Dilewati   : ${h.dilewati}'),
              if (h.catatan.isNotEmpty) ...[
                const SizedBox(height: 8),
                const Text('Catatan:', style: TextStyle(fontWeight: FontWeight.bold)),
                for (final c in h.catatan.take(30))
                  Text('• $c', style: const TextStyle(fontSize: 12)),
              ],
            ]),
          ),
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
        ),
      );
    } catch (e) {
      if (mounted) Toast.error(context, 'Upload gagal: $e');
    }
  }

  Future<void> _ekspor(String f) async {
    final s = context.read<AppState>();
    final w = _w;
    if (w == null) return;
    final d = ReportDoc('DATA WARGA', '${w.rumah.length} rumah, ${w.jumlahWarga} warga',
        [ReportBuilder.wargaSection(_dummyLaporan(w, s))],
        landscape: true);
    await eksporDoc(context, d, 'data_warga', f);
  }

  LaporanData _dummyLaporan(DataWarga w, AppState s) =>
      LaporanData(nowPeriode(), const [], List.filled(12, 0), List.filled(12, 0),
          List.filled(12, 0), w, const [], const [], const []);

  Future<void> _form([Rumah? r]) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => FormRumah(rumah: r),
    );
    if (ok == true) {
      await _load();
      if (mounted) Toast.show(context, 'Data rumah tersimpan');
    }
  }

  Future<void> _hapus(Rumah r) async {
    if (!context.read<AppState>().isAdmin) {
      Toast.warn(context, 'Hanya admin yang boleh menghapus');
      return;
    }
    final ok = await konfirmasi(context, 'Hapus rumah ${r.judul}?',
        'Data warga, posisi di peta dan SEMUA riwayat pembayaran rumah ini ikut terhapus.',
        ya: 'Hapus', bahaya: true);
    if (!ok) return;
    await Repo.deleteRumah(r.id!);
    await _load();
    if (mounted) Toast.show(context, 'Rumah ${r.judul} dihapus');
  }

  @override
  Widget build(BuildContext context) {
    final w = _w;
    final cs = Theme.of(context).colorScheme;
    final list = (w?.rumah ?? []).where((r) {
      if (_filter == 'BEBAS') {
        if (!r.bebas) return false;
      } else if (_filter != 'SEMUA' && r.status != _filter) {
        return false;
      }
      if (_cari.isEmpty) return true;
      final q = _cari.toLowerCase();
      return r.judul.toLowerCase().contains(q) ||
          r.namaGabung.toLowerCase().contains(q) ||
          r.hp.contains(q);
    }).toList();
    final asli = w?.rumah.where((r) => !r.kontrak).length ?? 0;
    final kontrak = w?.rumah.where((r) => r.kontrak).length ?? 0;
    final bebas = w?.rumah.where((r) => r.bebas).length ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Data Warga'),
        actions: [
          IconButton(
              tooltip: 'Download form Excel',
              onPressed: _template,
              icon: const Icon(Icons.download_for_offline_rounded)),
          IconButton(
              tooltip: 'Upload Excel',
              onPressed: _upload,
              icon: const Icon(Icons.upload_file_rounded)),
          TombolEkspor(onPilih: _ekspor),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _form(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Tambah'),
      ),
      body: w == null
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
              Container(
                margin: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: cs.primaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(children: [
                  Icon(Icons.info_outline_rounded, color: cs.onPrimaryContainer),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Isi data massal: ketuk ⬇ untuk download form Excel, isi, lalu ketuk ⬆ untuk upload. '
                      '1 rumah bisa 1–3 nama warga.',
                      style: TextStyle(fontSize: 12, color: cs.onPrimaryContainer),
                    ),
                  ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                child: TextField(
                  decoration: dec('Cari no rumah / nama / HP', icon: Icons.search_rounded),
                  onChanged: (v) => setState(() => _cari = v),
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(children: [
                  for (final f in [
                    ('SEMUA', 'Semua (${w.rumah.length})'),
                    ('ASLI', 'Asli ($asli)'),
                    ('KONTRAK', 'Kontrak ($kontrak)'),
                    ('BEBAS', 'Bebas iuran ($bebas)'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(f.$2),
                        selected: _filter == f.$1,
                        onSelected: (_) => setState(() => _filter = f.$1),
                      ),
                    ),
                  Text('  ${w.jumlahWarga} warga', style: TextStyle(color: cs.outline, fontSize: 12)),
                ]),
              ),
              Expanded(
                child: list.isEmpty
                    ? const Kosong(
                        ikon: Icons.people_outline_rounded,
                        teks: 'Belum ada data warga.\nTambah manual atau upload dari Excel.')
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 90),
                        itemCount: list.length,
                        itemBuilder: (c, i) {
                          final r = list[i];
                          final t = w.tunggakanOf(r);
                          return Card(
                            margin: const EdgeInsets.only(bottom: 6),
                            elevation: 0,
                            color: cs.surfaceContainerLow,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            child: ListTile(
                              onTap: () => _form(r),
                              onLongPress: () => _hapus(r),
                              leading: Container(
                                width: 46,
                                height: 46,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: r.kontrak ? Colors.orange.shade100 : Colors.blue.shade100,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(r.judul,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12,
                                        color: r.kontrak ? Colors.orange.shade900 : Colors.blue.shade900)),
                              ),
                              title: Text(r.namaIsi.isEmpty ? '(tanpa nama)' : r.namaIsi.join('\n'),
                                  style: const TextStyle(fontWeight: FontWeight.w600, height: 1.1)),
                              subtitle: Text(
                                  '${r.statusLengkap} • ${rupiah(w.tarifOf(r))}/bln${r.hp.isNotEmpty ? ' • ${r.hp}' : ''}'),
                              trailing: r.bebas && t.jumlah == 0
                                  ? Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                      decoration: BoxDecoration(
                                          color: Colors.teal.shade50,
                                          borderRadius: BorderRadius.circular(8)),
                                      child: Text('Bebas\niuran',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.teal.shade800)),
                                    )
                                  : t.jumlah > 0
                                  ? Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                      decoration: BoxDecoration(
                                          color: Colors.red.shade50,
                                          borderRadius: BorderRadius.circular(8)),
                                      child: Text('Nunggak\n${t.jumlah} bln',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.red.shade800)),
                                    )
                                  : const Icon(Icons.chevron_right_rounded),
                            ),
                          );
                        },
                      ),
              ),
            ]),
    );
  }
}

class FormRumah extends StatefulWidget {
  final Rumah? rumah;
  const FormRumah({super.key, this.rumah});
  @override
  State<FormRumah> createState() => _FormRumahState();
}

class _FormRumahState extends State<FormRumah> {
  late final _no = TextEditingController(text: widget.rumah?.noRumah ?? '');
  late final _blok = TextEditingController(text: widget.rumah?.blok ?? '');
  late final _hp = TextEditingController(text: widget.rumah?.hp ?? '');
  late final _ket = TextEditingController(text: widget.rumah?.keterangan ?? '');
  late final _mulai = TextEditingController(text: widget.rumah?.mulai ?? '');
  late final List<TextEditingController> _nama = List.generate(3, (i) {
    final n = widget.rumah?.namaIsi ?? [];
    return TextEditingController(text: i < n.length ? n[i] : '');
  });
  late String _status = widget.rumah?.status ?? 'ASLI';
  late bool _bebas = widget.rumah?.bebas ?? false;
  late final Set<int> _ikut = {...?widget.rumah?.ikut};
  List<Komponen> _opsional = [];

  @override
  void initState() {
    super.initState();
    Repo.komponen().then((k) {
      if (mounted) setState(() => _opsional = k.where((x) => x.opsional).toList());
    });
  }

  @override
  void dispose() {
    for (final c in [_no, _blok, _hp, _ket, _mulai, ..._nama]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pisah() async {
    final r = widget.rumah;
    if (r == null) return;
    final ok = await konfirmasi(
        context,
        'Pisah tagihan per orang?',
        'Rumah ${r.judul} berisi ${r.namaIsi.length} nama:\n${r.namaIsi.join(', ')}\n\n'
            'Setiap nama akan menjadi data sendiri dengan alamat ${r.dasar}-1, ${r.dasar}-2, dst. '
            'Pembayaran, tunggakan, arisan & laporan dihitung per orang. '
            'Riwayat bayar lama tetap milik ${r.namaIsi.first}. Di peta tetap 1 kotak.',
        ya: 'Pisahkan');
    if (!ok) return;
    final hasil = await Repo.pisahRumah(r);
    if (mounted) {
      Toast.show(context, hasil.join(', '), judul: 'Rumah dipisah jadi ${hasil.length} tagihan');
      Navigator.pop(context, true);
    }
  }

  Future<void> _simpan() async {
    var no = _no.text.trim();
    if (no.isEmpty) {
      Toast.warn(context, 'No rumah wajib diisi');
      return;
    }
    if (_nama[0].text.trim().isEmpty) {
      Toast.warn(context, 'Nama warga 1 wajib diisi');
      return;
    }
    String? mulai;
    if (_mulai.text.trim().isNotEmpty) {
      mulai = normalisasiPeriode(_mulai.text);
      if (mulai == null) {
        Toast.warn(context, 'Format mulai iuran: TAHUN-BULAN, mis. 2026-01');
        return;
      }
    }
    final ada = await Repo.rumahIdByNo(no);
    if (ada != null && ada != widget.rumah?.id) {
      if (!mounted) return;
      final dasar = nomorDasar(no);
      final tambah = await konfirmasi(
          context,
          'Alamat $no sudah ada',
          'Tambahkan sebagai penghuni / KK lain di rumah yang sama?\n'
              'Alamat diberi tambahan otomatis (mis. $dasar-2) dan tagihannya terpisah.',
          ya: 'Tambahkan');
      if (!tambah) return;
      no = await Repo.nomorTambahan(dasar);
    }
    await Repo.saveRumah(Rumah(
      id: widget.rumah?.id,
      noRumah: no,
      blok: _blok.text.trim(),
      status: _status,
      hp: _hp.text.trim(),
      keterangan: _ket.text.trim(),
      mulai: mulai,
      nama: _nama.map((e) => e.text.trim()).toList(),
      ikut: _ikut,
      bebas: _bebas,
    ));
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
          left: 16, right: 16, bottom: MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.rumah == null ? 'Tambah Rumah' : 'Edit Rumah ${widget.rumah!.judul}',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(flex: 3, child: TextField(controller: _no, decoration: dec('No Rumah *', icon: Icons.tag_rounded))),
            const SizedBox(width: 8),
            Expanded(flex: 2, child: TextField(controller: _blok, decoration: dec('Blok'))),
          ]),
          const SizedBox(height: 10),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'ASLI', label: Text('Warga Asli'), icon: Icon(Icons.home_rounded)),
              ButtonSegment(value: 'KONTRAK', label: Text('Kontrak'), icon: Icon(Icons.key_rounded)),
            ],
            selected: {_status},
            onSelectionChanged: (v) => setState(() => _status = v.first),
          ),
          const SizedBox(height: 4),
          Container(
            decoration: BoxDecoration(
              color: _bebas ? Colors.teal.shade50 : null,
              borderRadius: BorderRadius.circular(12),
            ),
            child: SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              secondary: Icon(Icons.volunteer_activism_rounded,
                  color: _bebas ? Colors.teal.shade700 : null),
              title: const Text('Warga pengecualian (bebas iuran)'),
              subtitle: const Text(
                  'Tidak ditagih iuran wajib & tidak dihitung menunggak. Rincian opsional (mis. arisan) tetap bisa diikuti.',
                  style: TextStyle(fontSize: 11)),
              value: _bebas,
              onChanged: (v) => setState(() => _bebas = v),
            ),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < 3; i++) ...[
            TextField(
              controller: _nama[i],
              textCapitalization: TextCapitalization.words,
              decoration: dec('Nama Warga ${i + 1}${i == 0 ? ' *' : ''}', icon: Icons.person_rounded),
            ),
            const SizedBox(height: 8),
          ],
          TextField(
              controller: _hp,
              keyboardType: TextInputType.phone,
              decoration: dec('No HP', icon: Icons.phone_rounded)),
          const SizedBox(height: 8),
          TextField(
              controller: _mulai,
              decoration: dec('Mulai iuran (opsional)',
                  hint: 'contoh 2026-01, kosong = ikut pengaturan', icon: Icons.event_rounded)),
          const SizedBox(height: 8),
          TextField(controller: _ket, decoration: dec('Keterangan', icon: Icons.notes_rounded)),
          if (_opsional.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Text('Ikut rincian opsional', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Wrap(spacing: 6, runSpacing: 4, children: [
              for (final k in _opsional)
                FilterChip(
                  label: Text('${k.nama} (${angka(k.nominal(_status))})'),
                  selected: _ikut.contains(k.id),
                  onSelected: (v) => setState(() => v ? _ikut.add(k.id!) : _ikut.remove(k.id)),
                ),
            ]),
          ],
          if ((widget.rumah?.namaIsi.length ?? 0) > 1) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _pisah,
              icon: const Icon(Icons.call_split_rounded),
              label: const Text('Pisah jadi tagihan per orang (alamat -1, -2, ...)'),
            ),
          ],
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _simpan,
            icon: const Icon(Icons.save_rounded),
            label: const Text('Simpan'),
          ),
        ]),
      ),
    );
  }
}
