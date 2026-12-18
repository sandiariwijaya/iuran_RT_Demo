import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../db/repo.dart';
import '../models.dart';
import '../services/hitung.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import 'bayar_sheet.dart';

enum JenisNotif { tunggakan, saldo, peta, backup }

class Notif {
  final JenisNotif jenis;
  final String judul;
  final String isi;
  final Rumah? rumah;
  final int bobot;
  Notif(this.jenis, this.judul, this.isi, {this.rumah, this.bobot = 0});
}

Future<List<Notif>> kumpulkanNotif(AppState s, DataWarga w) async {
  final out = <Notif>[];
  final tung = w.rumah.where((r) => w.tunggakanOf(r).jumlah >= s.batasNunggak).toList()
    ..sort((a, b) => w.tunggakanOf(b).jumlah.compareTo(w.tunggakanOf(a).jumlah));
  for (final r in tung) {
    final t = w.tunggakanOf(r);
    out.add(Notif(
      JenisNotif.tunggakan,
      'Rumah ${r.judul} menunggak ${t.jumlah} bulan',
      '${r.namaGabung}\n${rupiah(t.nominal)} • ${t.bulan.map(periodePendek).join(', ')}',
      rumah: r,
      bobot: t.jumlah,
    ));
  }
  final rekap = await Rekap.perSeksi(geserPeriode(nowPeriode(), 1));
  for (final x in rekap) {
    if (x.saldoAkhir < 0) {
      out.add(Notif(JenisNotif.saldo, 'Saldo seksi ${x.nama} minus',
          'Saldo saat ini ${rupiah(x.saldoAkhir)}. Periksa pengeluaran seksi ini.'));
    }
  }
  final peta = await Repo.peta();
  final byId = w.byId;
  final ditempat = peta
      .where((t) => t.rumahId != null && byId.containsKey(t.rumahId))
      .map((t) => byId[t.rumahId]!.kunciAlamat)
      .toSet();
  final belum = Alamat.kelompok(w.rumah).keys.where((k) => !ditempat.contains(k)).length;
  if (belum > 0) {
    out.add(Notif(JenisNotif.peta, '$belum alamat rumah belum ditempatkan di peta',
        'Buka menu Peta Rumah lalu tekan "Belum ditempatkan" untuk menaruh rumah di peta.'));
  }
  if (s.lastBackupTime == null) {
    out.add(Notif(JenisNotif.backup, 'Belum ada backup', 'Buka Pengaturan lalu tekan "Backup sekarang".'));
  }
  return out;
}

class NotifikasiPage extends StatefulWidget {
  const NotifikasiPage({super.key});
  @override
  State<NotifikasiPage> createState() => _NotifikasiPageState();
}

class _NotifikasiPageState extends State<NotifikasiPage> {
  List<Notif>? _n;
  DataWarga? _w;
  bool _semua = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = context.read<AppState>();
    final w = await DataWarga.load(s.mulaiIuran);
    final n = await kumpulkanNotif(s, w);
    if (mounted) {
      setState(() {
        _w = w;
        _n = n;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final n = _n;
    final w = _w;
    final semuaNunggak = w == null
        ? <Rumah>[]
        : (w.rumah.where((r) => w.tunggakanOf(r).jumlah > 0).toList()
          ..sort((a, b) => w.tunggakanOf(b).nominal.compareTo(w.tunggakanOf(a).nominal)));
    return Scaffold(
      appBar: AppBar(title: const Text('Notifikasi & Tunggakan')),
      body: n == null || w == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(12, 10, 12, 30), children: [
                Row(children: [
                  Expanded(
                    child: StatCard(
                        judul: 'Rumah menunggak',
                        nilai: '${w.rumahNunggak} rumah',
                        ikon: Icons.house_siding_rounded,
                        warna: const Color(0xFFC62828)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: StatCard(
                        judul: 'Total tunggakan',
                        nilai: rupiah(w.totalTunggakan),
                        ikon: Icons.money_off_rounded,
                        warna: const Color(0xFFEF6C00)),
                  ),
                ]),
                const SizedBox(height: 4),
                Text(
                    'Pengingat muncul jika tunggakan ≥ ${s.batasNunggak} bulan (ubah di Pengaturan). '
                    'Bulan berjalan belum dihitung tunggakan.',
                    style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.outline)),
                Judul('Notifikasi (${n.length})'),
                if (n.isEmpty)
                  const Kosong(ikon: Icons.notifications_off_outlined, teks: 'Tidak ada notifikasi. Semua lancar 👍'),
                for (final x in n) _kartu(x),
                Judul('Semua rumah menunggak (${semuaNunggak.length})',
                    aksi: TextButton(
                        onPressed: () => setState(() => _semua = !_semua),
                        child: Text(_semua ? 'Tutup' : 'Lihat'))),
                if (_semua)
                  for (final r in semuaNunggak)
                    ListTile(
                      onTap: () async {
                        await bukaBayar(context, r);
                        _load();
                      },
                      leading: CircleAvatar(
                        backgroundColor: Colors.red.shade50,
                        child: Text('${w.tunggakanOf(r).jumlah}',
                            style: TextStyle(color: Colors.red.shade800, fontWeight: FontWeight.w800)),
                      ),
                      title: Text('${r.judul} • ${r.namaGabung}', maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text('${w.tunggakanOf(r).jumlah} bln • ${rupiah(w.tunggakanOf(r).nominal)}'),
                      trailing: const Icon(Icons.payments_rounded),
                    ),
              ]),
            ),
    );
  }

  Widget _kartu(Notif x) {
    final (warna, ikon) = switch (x.jenis) {
      JenisNotif.tunggakan => (const Color(0xFFC62828), Icons.warning_amber_rounded),
      JenisNotif.saldo => (const Color(0xFFEF6C00), Icons.account_balance_wallet_rounded),
      JenisNotif.peta => (const Color(0xFF1565C0), Icons.map_rounded),
      JenisNotif.backup => (const Color(0xFF546E7A), Icons.backup_rounded),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: warna.withAlpha(20),
        borderRadius: BorderRadius.circular(14),
      ),
      child: ListTile(
        onTap: x.rumah == null
            ? null
            : () async {
                await bukaBayar(context, x.rumah!);
                _load();
              },
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: warna, borderRadius: BorderRadius.circular(12)),
          child: Icon(ikon, color: Colors.white, size: 20),
        ),
        title: Text(x.judul, style: TextStyle(fontWeight: FontWeight.w800, color: warna)),
        subtitle: Text(x.isi),
        trailing: x.rumah == null ? null : const Icon(Icons.chevron_right_rounded),
      ),
    );
  }
}
