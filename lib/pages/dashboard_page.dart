import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../db/repo.dart';
import '../services/hitung.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/charts.dart';
import '../services/report_doc.dart';
import '../widgets/common.dart';
import '../widgets/rekap_sheet.dart';
import '../widgets/toast.dart';
import 'arisan_page.dart';
import 'peta_page.dart';
import 'kas_page.dart';
import 'komponen_page.dart';
import 'laporan_page.dart';
import 'notifikasi_page.dart';
import 'pembayaran_page.dart';
import 'penyaluran_page.dart';
import 'pengaturan_page.dart';
import 'seksi_page.dart';
import 'warga_page.dart';

class _Menu {
  final String judul;
  final IconData ikon;
  final Color warna;
  final Widget Function() halaman;
  const _Menu(this.judul, this.ikon, this.warna, this.halaman);
}

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});
  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  DataWarga? _w;
  List<RekapSeksi> _seksi = [];
  List<int> _iuran = List.filled(12, 0);
  List<int> _keluar = List.filled(12, 0);
  int _notif = 0;
  bool _sudahPeringatan = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = context.read<AppState>();
    final th = DateTime.now().year;
    final w = await DataWarga.load(s.mulaiIuran);
    final sk = await Rekap.perSeksi(geserPeriode(nowPeriode(), 1));
    final iu = await Repo.iuranBulanan(th);
    final kl = await Repo.kasBulanan(th, 'KELUAR');
    final nt = await kumpulkanNotif(s, w);
    if (!mounted) return;
    setState(() {
      _w = w;
      _seksi = sk;
      _iuran = iu;
      _keluar = kl;
      _notif = nt.length;
    });
    if (!_sudahPeringatan) {
      _sudahPeringatan = true;
      final berat = w.rumah
          .where((r) => w.tunggakanOf(r).jumlah >= s.batasNunggak)
          .length;
      if (berat > 0) {
        Future.delayed(const Duration(milliseconds: 3400), () {
          if (mounted) {
            Toast.warn(context,
                '$berat rumah menunggak ≥ ${s.batasNunggak} bulan. Ketuk lonceng untuk melihat.',
                judul: 'Pengingat tunggakan');
          }
        });
      }
    }
  }

  /// Card "Saldo kas saat ini" → rekap ringkasan semua seksi bulan ini
  Future<void> _rekapSaldo() async {
    final s = context.read<AppState>();
    final d = await LaporanData.load(nowPeriode(), s.mulaiIuran);
    if (!mounted) return;
    await lembarRekap(context,
        doc: ReportBuilder.build(JenisLaporan.ringkasan, d),
        namaFile: 'ringkasan_seksi_${nowPeriode()}');
  }

  /// Card seksi → rekap & transaksi seksi tsb bulan ini
  Future<void> _rekapSeksi(RekapSeksi x) async {
    final s = context.read<AppState>();
    final d = await LaporanData.load(nowPeriode(), s.mulaiIuran);
    if (!mounted) return;
    final i = d.seksi.indexWhere((e) => e.id == x.id);
    final detail = ReportBuilder.seksiDetail(d);
    if (i < 0 || i >= detail.length) return;
    final r = d.seksi[i];
    final doc = ReportDoc('REKAP SEKSI ${r.nama.toUpperCase()}', 'Periode ${periodeLabel(d.periode)}', [
      RSection(
        title: 'Ringkasan ${r.nama}',
        sheet: 'Ringkasan',
        info: [
          ['Saldo awal bulan', rupiah(r.saldoAwal)],
          ['Iuran masuk', rupiah(r.iuran)],
          ['Pemasukan lain (termasuk penyaluran)', rupiah(r.masukLain)],
          ['Pengeluaran', rupiah(r.keluar)],
          ['Saldo akhir', rupiah(r.saldoAkhir)],
        ],
      ),
      detail[i],
    ], ttd: true);
    await lembarRekap(context, doc: doc, namaFile: 'rekap_seksi_${r.nama.replaceAll(' ', '_')}_${d.periode}');
  }

  Future<void> _buka(Widget w) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;
    final w = _w;
    final saldo = _seksi.fold<int>(0, (a, x) => a + x.saldoAkhir);
    var lunas = 0;
    if (w != null) {
      for (final r in w.rumah) {
        if (w.statusOf(r, nowPeriode()) == StatusBayar.lunas) lunas++;
      }
    }
    final menus = <_Menu>[
      _Menu('Data Warga', Icons.people_alt_rounded, const Color(0xFF1E88E5), () => const WargaPage()),
      _Menu('Peta Rumah', Icons.map_rounded, const Color(0xFF00897B), () => const PetaPage()),
      _Menu('Rincian Iuran', Icons.receipt_long_rounded, const Color(0xFF6D4C41), () => const KomponenPage()),
      _Menu('Seksi', Icons.account_tree_rounded, const Color(0xFF8E24AA), () => const SeksiPage()),
      _Menu('Pembayaran', Icons.payments_rounded, const Color(0xFF2E7D32), () => const PembayaranPage()),
      _Menu('Pengeluaran', Icons.shopping_cart_checkout_rounded, const Color(0xFFE53935), () => const KasPage()),
      _Menu('Penyaluran Kas', Icons.send_rounded, const Color(0xFF5E35B1), () => const PenyaluranPage()),
      _Menu('Arisan', Icons.groups_rounded, const Color(0xFFAD1457), () => const ArisanPage()),
      _Menu('Laporan', Icons.bar_chart_rounded, const Color(0xFF3949AB), () => const LaporanPage()),
      _Menu('Tunggakan', Icons.notifications_active_rounded, const Color(0xFFEF6C00), () => const NotifikasiPage()),
      _Menu('Pengaturan', Icons.settings_rounded, const Color(0xFF546E7A), () => const PengaturanPage()),
    ];

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _load,
        child: CustomScrollView(slivers: [
          SliverToBoxAdapter(
            child: Container(
              padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 10, 8, 18),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [cs.primary, Color.lerp(cs.primary, Colors.black, 0.3)!],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(26)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                    child: const AppLogo(size: 46),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s.namaRt,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800, height: 1.15)),
                      Text('Halo, ${s.user?.nama.isNotEmpty == true ? s.user!.nama : s.user?.username ?? ''}',
                          style: TextStyle(color: Colors.white.withAlpha(215), fontSize: 12.5, height: 1.15)),
                    ]),
                  ),
                  Badge(
                    isLabelVisible: _notif > 0,
                    label: Text('$_notif'),
                    child: IconButton(
                      onPressed: () => _buka(const NotifikasiPage()),
                      icon: const Icon(Icons.notifications_rounded, color: Colors.white),
                    ),
                  ),
                ]),
                const SizedBox(height: 14),
                Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: _rekapSaldo,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Saldo kas saat ini',
                        style: TextStyle(color: Colors.white.withAlpha(210), fontSize: 12)),
                    FittedBox(
                      child: Text(rupiah(saldo),
                          style: const TextStyle(
                              color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900, height: 1.15)),
                    ),
                    Text('${periodeLabel(nowPeriode())} • ketuk untuk rekap',
                        style: TextStyle(color: Colors.white.withAlpha(200), fontSize: 11.5)),
                  ]),
                  ),
                  const SizedBox(width: 10),
                  // saldo semua seksi di sebelah saldo kas
                  Expanded(
                    child: SizedBox(
                      height: 62,
                      child: _seksi.isEmpty
                          ? const SizedBox()
                          : ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: _seksi.length,
                              separatorBuilder: (_, __) => const SizedBox(width: 6),
                              itemBuilder: (c, i) {
                                final x = _seksi[i];
                                return GestureDetector(
                                  onTap: () => _rekapSeksi(x),
                                  child: Container(
                                  width: 112,
                                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withAlpha(38),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: Colors.white.withAlpha(70)),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Row(children: [
                                        Container(
                                            width: 8,
                                            height: 8,
                                            decoration: BoxDecoration(
                                                color: Color(x.warna), shape: BoxShape.circle)),
                                        const SizedBox(width: 4),
                                        Expanded(
                                          child: Text(x.nama,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                  color: Colors.white.withAlpha(225),
                                                  fontSize: 10.5,
                                                  height: 1.1)),
                                        ),
                                      ]),
                                      const SizedBox(height: 2),
                                      FittedBox(
                                        child: Text(rupiah(x.saldoAkhir),
                                            style: TextStyle(
                                                color: x.saldoAkhir < 0 ? Colors.red.shade100 : Colors.white,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 13.5,
                                                height: 1.1)),
                                      ),
                                    ],
                                  ),
                                ),
                                );
                              },
                            ),
                    ),
                  ),
                ]),
              ]),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            sliver: SliverGrid.count(
              crossAxisCount: 2,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 2.6,
              children: [
                StatCard(
                    judul: 'Rumah / Warga',
                    nilai: w == null ? '-' : '${w.rumah.length} / ${w.jumlahWarga}',
                    ikon: Icons.home_rounded,
                    warna: const Color(0xFF1E88E5),
                    onTap: () => _buka(const WargaPage())),
                StatCard(
                    judul: 'Lunas bulan ini',
                    nilai: w == null ? '-' : '$lunas rumah',
                    ikon: Icons.verified_rounded,
                    warna: const Color(0xFF2E7D32),
                    onTap: () => _buka(const PembayaranPage())),
                StatCard(
                    judul: 'Rumah menunggak',
                    nilai: w == null ? '-' : '${w.rumahNunggak} rumah',
                    ikon: Icons.warning_amber_rounded,
                    warna: const Color(0xFFC62828),
                    onTap: () => _buka(const NotifikasiPage())),
                StatCard(
                    judul: 'Total tunggakan',
                    nilai: w == null ? '-' : rupiah(w.totalTunggakan),
                    ikon: Icons.money_off_rounded,
                    warna: const Color(0xFFEF6C00),
                    onTap: () => _buka(const NotifikasiPage())),
              ],
            ),
          ),
          const SliverToBoxAdapter(child: Judul('Menu')),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 110 + s.menuIconSize,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 0.95,
              ),
              delegate: SliverChildBuilderDelegate(
                childCount: menus.length,
                (c, i) {
                  final m = menus[i];
                  return Material(
                    color: cs.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(18),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => _buka(m.halaman()),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Container(
                          padding: EdgeInsets.all(s.menuIconSize * 0.36),
                          decoration: BoxDecoration(
                            color: m.warna.withAlpha(30),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Icon(m.ikon, color: m.warna, size: s.menuIconSize),
                        ),
                        const SizedBox(height: 6),
                        Text(m.judul,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, height: 1.1)),
                      ]),
                    ),
                  );
                },
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 6)),
          SliverToBoxAdapter(
            child: GrafikBatang(
              judul: 'Iuran masuk vs pengeluaran ${DateTime.now().year}',
              label: bulanPendek,
              seri: [
                _iuran.map((e) => e.toDouble()).toList(),
                _keluar.map((e) => e.toDouble()).toList(),
              ],
              warna: const [Color(0xFF43A047), Color(0xFFE53935)],
              namaSeri: const ['Iuran', 'Pengeluaran'],
            ),
          ),
          SliverToBoxAdapter(
            child: Column(children: [
              const Judul('Saldo per seksi'),
              for (final x in _seksi)
                ListTile(
                  onTap: () => _rekapSeksi(x),
                  leading: CircleAvatar(
                      radius: 14,
                      backgroundColor: Color(x.warna),
                      child: const Icon(Icons.account_tree_rounded, size: 14, color: Colors.white)),
                  title: Text(x.nama),
                  trailing: Text(rupiah(x.saldoAkhir),
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: x.saldoAkhir < 0 ? Colors.red : null)),
                ),
              const SizedBox(height: 24),
            ]),
          ),
        ]),
      ),
    );
  }
}
