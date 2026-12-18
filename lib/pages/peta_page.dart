import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart' hide Path;
import 'package:provider/provider.dart';

import '../db/repo.dart';
import '../models.dart';
import '../services/file_service.dart';
import '../services/hitung.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import '../widgets/toast.dart';

/// Jenis titik di peta.
class JenisTitik {
  final String kode;
  final String nama;
  final IconData ikon;
  final Color warna;
  const JenisTitik(this.kode, this.nama, this.ikon, this.warna);
}

const kJenisTitik = <JenisTitik>[
  JenisTitik('rumah', 'Rumah', Icons.home_rounded, Color(0xFF2E7D32)),
  JenisTitik('masjid', 'Masjid', Icons.mosque_rounded, Color(0xFF00695C)),
  JenisTitik('mushola', 'Mushola', Icons.nightlight_round, Color(0xFF00897B)),
  JenisTitik('gereja', 'Gereja', Icons.church_rounded, Color(0xFF5C6BC0)),
  JenisTitik('sekolah', 'Sekolah', Icons.school_rounded, Color(0xFF1E88E5)),
  JenisTitik('balai', 'Kantor/Balai', Icons.account_balance_rounded, Color(0xFF7E57C2)),
  JenisTitik('pos', 'Pos Ronda', Icons.local_police_rounded, Color(0xFFEF6C00)),
  JenisTitik('fasum', 'Fasum', Icons.place_rounded, Color(0xFFD81B60)),
];

JenisTitik jenisDari(String kode) =>
    kJenisTitik.firstWhere((j) => j.kode == kode, orElse: () => kJenisTitik.last);

const kWarnaBebas = Color(0xFF78909C);

class GayaPeta {
  final String kode, nama;
  const GayaPeta(this.kode, this.nama);
}

const kGayaPeta = [GayaPeta('peta', 'Peta'), GayaPeta('satelit', 'Satelit'), GayaPeta('hibrid', 'Hibrid'), GayaPeta('polos', 'Polos')];

const _uaPaket = 'id.iuranrt.iuran_rt';

List<Widget> lapisanDasarPeta(String gaya) {
  switch (gaya) {
    case 'satelit':
      return [
        TileLayer(
          urlTemplate:
              'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
          userAgentPackageName: _uaPaket,
          maxNativeZoom: 19,
          maxZoom: 21,
        ),
      ];
    case 'hibrid':
      return [
        TileLayer(
          urlTemplate:
              'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
          userAgentPackageName: _uaPaket,
          maxNativeZoom: 19,
          maxZoom: 21,
        ),
        TileLayer(
          urlTemplate:
              'https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Transportation/MapServer/tile/{z}/{y}/{x}',
          userAgentPackageName: _uaPaket,
          maxNativeZoom: 19,
          maxZoom: 21,
        ),
        TileLayer(
          urlTemplate:
              'https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Boundaries_and_Places/MapServer/tile/{z}/{y}/{x}',
          userAgentPackageName: _uaPaket,
          maxNativeZoom: 19,
          maxZoom: 21,
        ),
      ];
    case 'polos':
      return [
        TileLayer(
          urlTemplate:
              'https://server.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Light_Gray_Base/MapServer/tile/{z}/{y}/{x}',
          userAgentPackageName: _uaPaket,
          maxNativeZoom: 16,
          maxZoom: 21,
        ),
      ];
    default:
      return [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: _uaPaket,
          maxNativeZoom: 19,
          maxZoom: 21,
        ),
      ];
  }
}

/// Kamera yang memuat semua titik di peta (null bila belum ada titik).
CameraFit? fitSemuaTitik(List<TitikPeta> titik) {
  if (titik.isEmpty) return null;
  final p = [for (final t in titik) LatLng(t.lat, t.lng)];
  if (p.length == 1) {
    // satu titik: beri jarak kecil agar zoom tidak berlebihan
    final x = p.first;
    p
      ..add(LatLng(x.latitude + 0.0004, x.longitude + 0.0004))
      ..add(LatLng(x.latitude - 0.0004, x.longitude - 0.0004));
  }
  return CameraFit.coordinates(coordinates: p, padding: const EdgeInsets.fromLTRB(70, 110, 70, 80), maxZoom: 19);
}

class PetaPage extends StatefulWidget {
  const PetaPage({super.key});
  @override
  State<PetaPage> createState() => _PetaPageState();
}

class _PetaPageState extends State<PetaPage> {
  final _ctrl = MapController();
  List<Rumah> _rumah = [];
  List<TitikPeta> _titik = [];
  bool _siap = false;

  /// Mode alat: 'pilih' atau kode jenis yang akan ditempatkan.
  String _alat = 'pilih';
  int? _rumahDitempatkan; // rumah yang akan ditempatkan (alat rumah)
  TitikPeta? _dipindah; // titik yang sedang dipindah
  int? _terpilih; // id titik terpilih
  final Set<String> _sembunyi = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await Repo.rumahAll();
    final t = await Repo.peta();
    if (mounted) {
      setState(() {
        _rumah = r;
        _titik = t;
        _siap = true;
      });
    }
  }

  Map<int, Rumah> get _byId => {for (final r in _rumah) r.id!: r};

  /// kunci alamat yang sudah punya titik
  Set<String> _alamatTerpasang() {
    final byId = _byId;
    return {
      for (final t in _titik)
        if (t.rumahId != null && byId[t.rumahId] != null) byId[t.rumahId]!.kunciAlamat
    };
  }

  List<Rumah> _belumDitempatkan() {
    final grup = Alamat.kelompok(_rumah);
    final pasang = _alamatTerpasang();
    final out = [
      for (final e in grup.entries)
        if (!pasang.contains(e.key)) Alamat.wakil(e.value)
    ];
    out.sort((a, b) => a.judul.compareTo(b.judul));
    return out;
  }

  void _batalMode() => setState(() {
        _alat = 'pilih';
        _rumahDitempatkan = null;
        _dipindah = null;
      });

  // ---------------- interaksi peta ----------------
  Future<void> _ketukPeta(LatLng p) async {
    if (_dipindah != null) {
      final t = _dipindah!;
      t.lat = p.latitude;
      t.lng = p.longitude;
      await Repo.simpanTitik(t);
      _batalMode();
      await _load();
      if (mounted) Toast.show(context, 'Titik dipindahkan');
      return;
    }
    if (_alat == 'pilih') {
      setState(() => _terpilih = null);
      return;
    }
    if (_alat == 'rumah') {
      var rid = _rumahDitempatkan;
      if (rid == null) {
        final r = await _pilihRumah();
        if (r == null) return;
        rid = r.id;
      }
      final byId = _byId;
      final r = byId[rid];
      if (r == null) return;
      final g = Alamat.kelompok(_rumah)[r.kunciAlamat] ?? [r];
      await Repo.simpanTitik(TitikPeta(jenis: 'rumah', rumahId: rid, lat: p.latitude, lng: p.longitude),
          hapusRumah: [for (final x in g) x.id!]);
      setState(() => _rumahDitempatkan = null);
      await _load();
      if (mounted) Toast.show(context, '${Alamat.judul(g)} ditempatkan di peta');
      return;
    }
    // fasilitas
    final j = jenisDari(_alat);
    final nama = await _isiNama(j.nama, j.nama);
    if (nama == null) return;
    await Repo.simpanTitik(TitikPeta(jenis: j.kode, label: nama, lat: p.latitude, lng: p.longitude));
    await _load();
    if (mounted) Toast.show(context, '$nama ditambahkan');
  }

  Future<String?> _isiNama(String judul, String awal) async {
    final c = TextEditingController(text: awal);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Nama $judul'),
        content: TextField(controller: c, autofocus: true, decoration: dec('Nama / keterangan')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Simpan')),
        ],
      ),
    );
    if (ok != true) return null;
    return c.text.trim().isEmpty ? awal : c.text.trim();
  }

  Future<Rumah?> _pilihRumah() => showModalBottomSheet<Rumah>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => _DaftarRumah(
          judul: 'Pilih rumah untuk titik ini',
          rumah: _belumDitempatkan(),
          grup: Alamat.kelompok(_rumah),
        ),
      );

  Future<void> _ketukTitik(TitikPeta t) async {
    if (_dipindah != null || _alat != 'pilih') {
      // saat mode tempatkan, ketuk titik = abaikan
      return;
    }
    setState(() => _terpilih = t.id);
    final s = context.read<AppState>();
    final byId = _byId;
    final j = jenisDari(t.jenis);
    final r = t.rumahId == null ? null : byId[t.rumahId];
    final g = r == null ? <Rumah>[] : (Alamat.kelompok(_rumah)[r.kunciAlamat] ?? [r]);
    final aksi = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              PinPeta(warna: r?.bebas == true ? kWarnaBebas : j.warna, ikon: j.ikon, ukuran: 34),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(r != null ? Alamat.judul(g) : (t.label ?? j.nama),
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, height: 1.1)),
                  Text(
                      r != null
                          ? '${Alamat.nama(g).join(', ')}${g.length > 1 ? ' • ${g.length} KK' : ''}'
                          : j.nama,
                      style: const TextStyle(fontSize: 12.5)),
                  if (r != null)
                    Text(r.statusLengkap, style: TextStyle(fontSize: 11.5, color: Theme.of(c).colorScheme.outline)),
                ]),
              ),
            ]),
            const SizedBox(height: 4),
            Text('${t.lat.toStringAsFixed(6)}, ${t.lng.toStringAsFixed(6)}',
                style: TextStyle(fontSize: 11, color: Theme.of(c).colorScheme.outline)),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 6, children: [
              FilledButton.tonalIcon(
                  onPressed: () => Navigator.pop(c, 'pindah'),
                  icon: const Icon(Icons.open_with_rounded, size: 18),
                  label: const Text('Pindahkan')),
              if (r == null)
                FilledButton.tonalIcon(
                    onPressed: () => Navigator.pop(c, 'nama'),
                    icon: const Icon(Icons.edit_rounded, size: 18),
                    label: const Text('Ubah nama')),
              if (s.isAdmin)
                OutlinedButton.icon(
                    onPressed: () => Navigator.pop(c, 'hapus'),
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: const Text('Hapus dari peta')),
            ]),
          ]),
        ),
      ),
    );
    if (!mounted) return;
    setState(() => _terpilih = null);
    switch (aksi) {
      case 'pindah':
        setState(() => _dipindah = t);
        break;
      case 'nama':
        final n = await _isiNama(j.nama, t.label ?? j.nama);
        if (n != null) {
          t.label = n;
          await Repo.simpanTitik(t);
          await _load();
        }
        break;
      case 'hapus':
        if (await konfirmasi(context, 'Hapus titik?', 'Titik dihapus dari peta (data warga tetap).',
            bahaya: true)) {
          await Repo.hapusTitik(t.id!);
          await _load();
        }
        break;
    }
  }

  // ---------------- cari ----------------
  Future<void> _cari() async {
    final hasil = await showModalBottomSheet<_HasilCari>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CariSheet(rumah: _rumah, titik: _titik, grup: Alamat.kelompok(_rumah)),
    );
    if (hasil == null || !mounted) return;
    if (hasil.titik != null) {
      _ctrl.move(LatLng(hasil.titik!.lat, hasil.titik!.lng), math.max(_ctrl.camera.zoom, 18.0));
      setState(() => _terpilih = hasil.titik!.id);
    } else if (hasil.lokasi != null) {
      _ctrl.move(hasil.lokasi!, 17);
    } else if (hasil.rumah != null) {
      setState(() {
        _alat = 'rumah';
        _rumahDitempatkan = hasil.rumah!.id;
      });
    }
  }

  // ---------------- menu ----------------
  Future<void> _simpanTampilan() async {
    final c = _ctrl.camera;
    context.read<AppState>().update((s) {
      s.petaLat = c.center.latitude;
      s.petaLng = c.center.longitude;
      s.petaZoom = c.zoom;
    });
    Toast.show(context, 'Peta akan selalu dibuka di posisi ini', judul: 'Tampilan awal disimpan');
  }

  Future<void> _imporDenah() async {
    final s = context.read<AppState>();
    final denah = await Repo.denah();
    final byId = _byId;
    final sel = denah.values.where((c) {
      if (c.rumahId != null) return byId.containsKey(c.rumahId);
      final l = (c.label ?? '').trim().toLowerCase();
      return l.isNotEmpty && l != 'jalan' && !l.startsWith('lahan');
    }).toList();
    if (!mounted) return;
    if (sel.isEmpty) {
      Toast.warn(context, 'Tidak ada data denah lama.');
      return;
    }
    final rumahN = sel.where((c) => c.rumahId != null).length;
    final ok = await konfirmasi(
      context,
      'Susun dari denah lama?',
      '$rumahN rumah dan ${sel.length - rumahN} fasilitas disusun sesuai denah lama, '
          'berpusat di TENGAH layar peta saat ini (jarak antar rumah ≈ 15 m).\n\n'
          'Sebelumnya geser & zoom peta sampai tengah layar berada di tengah lingkungan RT. '
          'Setelah itu titik bisa dirapikan satu per satu dengan "Pindahkan".'
          '${_titik.isNotEmpty ? '\n\nTitik yang sudah ada di peta akan diganti.' : ''}',
      ya: 'Masukkan',
    );
    if (!ok) return;
    final pusat = _ctrl.camera.center;
    const meter = 15.0;
    final dLat = meter / 111320.0;
    final dLng = meter / (111320.0 * math.cos(pusat.latitude * math.pi / 180));
    final rc = (s.gridRows - 1) / 2, kc = (s.gridCols - 1) / 2;
    String jenisLabel(String l) {
      final x = l.toLowerCase();
      if (x.contains('ronda') || x.contains('pos')) return 'pos';
      if (x.contains('masjid')) return 'masjid';
      if (x.contains('mushol') || x.contains('musal') || x.contains('langgar')) return 'mushola';
      if (x.contains('gereja')) return 'gereja';
      if (x.contains('sekolah') || x.contains('tk ') || x.contains('paud')) return 'sekolah';
      if (x.contains('balai') || x.contains('kantor')) return 'balai';
      return 'fasum';
    }

    final baru = [
      for (final c in sel)
        TitikPeta(
          jenis: c.rumahId != null ? 'rumah' : jenisLabel(c.label!),
          rumahId: c.rumahId,
          label: c.rumahId != null ? null : c.label,
          lat: pusat.latitude - (c.baris - rc) * dLat,
          lng: pusat.longitude + (c.kolom - kc) * dLng,
        )
    ];
    await Repo.resetPeta();
    await Repo.simpanTitikBanyak(baru);
    await _load();
    _ctrl.move(pusat, 18.5);
    if (mounted) Toast.show(context, '${baru.length} titik disusun dari denah lama');
  }

  Future<void> _eksporGeoJson() async {
    final byId = _byId;
    final grup = Alamat.kelompok(_rumah);
    final fitur = [
      for (final t in _titik)
        {
          'type': 'Feature',
          'geometry': {
            'type': 'Point',
            'coordinates': [t.lng, t.lat]
          },
          'properties': () {
            final r = t.rumahId == null ? null : byId[t.rumahId];
            final g = r == null ? null : (grup[r.kunciAlamat] ?? [r]);
            return {
              'jenis': t.jenis,
              'nama': g != null ? Alamat.judul(g) : (t.label ?? ''),
              if (g != null) 'warga': Alamat.nama(g).join(', '),
              if (r != null) 'status': r.statusLengkap,
            };
          }(),
        }
    ];
    final isi = const JsonEncoder.withIndent(' ').convert({'type': 'FeatureCollection', 'features': fitur});
    try {
      final f = await FileService.saveBytes('peta_rumah_warga.geojson', utf8.encode(isi));
      if (!mounted) return;
      Toast.show(context, f.path, judul: 'GeoJSON tersimpan');
      await FileService.share(f.path);
    } catch (e) {
      if (mounted) Toast.error(context, '$e');
    }
  }

  Future<void> _lapisan() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        final s = c.watch<AppState>();
        int jml(String k) => _titik.where((t) => t.jenis == k).length;
        return SafeArea(
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(8, 0, 8, 12), children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(12, 0, 12, 4),
              child: Text('Lapisan', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            for (final j in kJenisTitik)
              if (jml(j.kode) > 0 || j.kode == 'rumah')
                CheckboxListTile(
                  dense: true,
                  value: !_sembunyi.contains(j.kode),
                  onChanged: (v) {
                    setState(() => v == true ? _sembunyi.remove(j.kode) : _sembunyi.add(j.kode));
                    set(() {});
                  },
                  secondary: PinPeta(warna: j.warna, ikon: j.ikon, ukuran: 26),
                  title: Text(j.nama),
                  subtitle: Text('${jml(j.kode)} titik', style: const TextStyle(fontSize: 11)),
                ),
            SwitchListTile(
              dense: true,
              value: s.petaLabel,
              onChanged: (v) => s.update((x) => x.petaLabel = v),
              title: const Text('Tampilkan label rumah'),
            ),
          ]),
        );
      }),
    );
  }

  Future<void> _daftarBelum() async {
    final r = await showModalBottomSheet<Rumah>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _DaftarRumah(
        judul: 'Rumah belum ditempatkan',
        rumah: _belumDitempatkan(),
        grup: Alamat.kelompok(_rumah),
        keterangan: 'Pilih rumah, lalu ketuk lokasinya di peta.',
      ),
    );
    if (r == null) return;
    setState(() {
      _alat = 'rumah';
      _rumahDitempatkan = r.id;
    });
  }

  // ---------------- tampilan ----------------
  List<Marker> _marker(AppState s) {
    final byId = _byId;
    final grup = Alamat.kelompok(_rumah);
    final out = <Marker>[];
    for (final t in _titik) {
      if (_sembunyi.contains(t.jenis)) continue;
      final j = jenisDari(t.jenis);
      final r = t.rumahId == null ? null : byId[t.rumahId];
      if (t.jenis == 'rumah' && r == null) continue;
      final g = r == null ? null : (grup[r.kunciAlamat] ?? [r]);
      final pilih = _terpilih == t.id || identical(_dipindah, t);
      final label = g != null ? Alamat.judul(g) : (t.label ?? '');
      final tampilLabel = s.petaLabel || pilih || (g == null && label.isNotEmpty);
      final semuaBebas = g != null && g.every((x) => x.bebas);
      out.add(Marker(
        point: LatLng(t.lat, t.lng),
        width: 112,
        height: 74,
        alignment: Alignment.topCenter,
        rotate: true,
        child: GestureDetector(
          onTap: () => _ketukTitik(t),
          child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
            if (tampilLabel)
              Container(
                margin: const EdgeInsets.only(bottom: 1),
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: Colors.white.withAlpha(235),
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 3)],
                ),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF14231F), height: 1.15)),
                  if (g != null && Alamat.nama(g).isNotEmpty)
                    Text(
                        Alamat.nama(g).length > 1
                            ? '${Alamat.nama(g).first} +${Alamat.nama(g).length - 1}'
                            : Alamat.nama(g).first,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 8.5, fontWeight: FontWeight.w600, color: Color(0xFF37474F), height: 1.15)),
                ]),
              ),
            Stack(clipBehavior: Clip.none, children: [
              PinPeta(
                warna: semuaBebas ? kWarnaBebas : j.warna,
                ikon: j.ikon,
                ukuran: pilih ? 38 : 32,
                sorot: pilih,
              ),
              if (g != null && g.length > 1)
                Positioned(
                  right: -6,
                  top: -4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    decoration: BoxDecoration(
                        color: const Color(0xFFEF6C00), borderRadius: BorderRadius.circular(8)),
                    child: Text('${g.length}',
                        style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800)),
                  ),
                ),
            ]),
          ]),
        ),
      ));
    }
    return out;
  }

  String? _petunjuk() {
    if (_dipindah != null) return 'Ketuk lokasi baru untuk titik ini';
    if (_alat == 'pilih') return null;
    if (_alat == 'rumah') {
      final r = _rumahDitempatkan == null ? null : _byId[_rumahDitempatkan];
      return r == null ? 'Ketuk peta, lalu pilih rumahnya' : 'Ketuk lokasi rumah ${r.judul} di peta';
    }
    return 'Ketuk peta untuk menambah ${jenisDari(_alat).nama}';
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;
    final grup = Alamat.kelompok(_rumah);
    final pasang = _alamatTerpasang();
    final byId = _byId;
    final kkTerpasang = _rumah.where((r) => pasang.contains(r.kunciAlamat)).toList();
    final wargaN = kkTerpasang.fold<int>(0, (a, r) => a + r.namaIsi.length);
    final belum = grup.length - pasang.length;
    final petunjuk = _petunjuk();

    Widget statKartu(String angka, String ket) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
                color: cs.primaryContainer.withAlpha(110), borderRadius: BorderRadius.circular(12)),
            child: Column(children: [
              Text(angka,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: cs.primary, height: 1.1)),
              Text(ket, style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant, height: 1.2)),
            ]),
          ),
        );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Denah Rumah Warga'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) {
              switch (v) {
                case 'impor':
                  _imporDenah();
                  break;
                case 'geojson':
                  _eksporGeoJson();
                  break;
                case 'awal':
                  _simpanTampilan();
                  break;
                case 'reset':
                  konfirmasi(context, 'Hapus semua titik?', 'Semua titik di peta dihapus (data warga tetap).',
                          bahaya: true)
                      .then((ok) async {
                    if (ok) {
                      await Repo.resetPeta();
                      await _load();
                    }
                  });
                  break;
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                  value: 'impor',
                  child: ListTile(
                      dense: true,
                      leading: Icon(Icons.grid_on_rounded),
                      title: Text('Susun dari denah lama'))),
              const PopupMenuItem(
                  value: 'awal',
                  child: ListTile(
                      dense: true,
                      leading: Icon(Icons.push_pin_outlined),
                      title: Text('Simpan tampilan awal'))),
              const PopupMenuItem(
                  value: 'geojson',
                  child: ListTile(
                      dense: true, leading: Icon(Icons.data_object_rounded), title: Text('Ekspor GeoJSON'))),
              if (s.isAdmin)
                const PopupMenuItem(
                    value: 'reset',
                    child: ListTile(
                        dense: true,
                        leading: Icon(Icons.layers_clear_rounded),
                        title: Text('Hapus semua titik'))),
            ],
          ),
        ],
      ),
      body: !_siap
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
                child: Row(children: [
                  statKartu('${pasang.length}/${grup.length}', 'Rumah di peta'),
                  const SizedBox(width: 6),
                  statKartu('${kkTerpasang.length}', 'KK terhubung'),
                  const SizedBox(width: 6),
                  statKartu('$wargaN', 'Warga'),
                ]),
              ),
              Expanded(
                child: Stack(children: [
                  FlutterMap(
                    mapController: _ctrl,
                    options: MapOptions(
                      initialCenter: LatLng(s.petaLat, s.petaLng),
                      initialZoom: s.petaZoom,
                      initialCameraFit: fitSemuaTitik(_titik),
                      minZoom: 3,
                      maxZoom: 21,
                      interactionOptions:
                          const InteractionOptions(flags: InteractiveFlag.all),
                      onTap: (_, p) => _ketukPeta(p),
                    ),
                    children: [
                      ...lapisanDasarPeta(s.petaGaya),
                      MarkerLayer(markers: _marker(s)),
                    ],
                  ),
                  // cari + gaya peta
                  Positioned(
                    left: 64,
                    right: 8,
                    top: 8,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Material(
                        elevation: 3,
                        borderRadius: BorderRadius.circular(14),
                        color: cs.surface,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: _cari,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            child: Row(children: [
                              Icon(Icons.search_rounded, size: 20, color: cs.outline),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text('Cari rumah, nama, atau lokasi…',
                                    style: TextStyle(color: cs.outline, fontSize: 13.5)),
                              ),
                            ]),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Material(
                          elevation: 3,
                          borderRadius: BorderRadius.circular(12),
                          color: cs.surface,
                          child: Padding(
                            padding: const EdgeInsets.all(3),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              for (final g in kGayaPeta)
                                GestureDetector(
                                  onTap: () => s.update((x) => x.petaGaya = g.kode),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: s.petaGaya == g.kode ? cs.primary : Colors.transparent,
                                      borderRadius: BorderRadius.circular(9),
                                    ),
                                    child: Text(g.nama,
                                        style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: s.petaGaya == g.kode ? cs.onPrimary : cs.onSurface)),
                                  ),
                                ),
                            ]),
                          ),
                        ),
                      ),
                    ]),
                  ),
                  // bilah alat kiri
                  Positioned(
                    left: 8,
                    top: 8,
                    bottom: 70,
                    child: Material(
                      elevation: 3,
                      borderRadius: BorderRadius.circular(14),
                      color: cs.surface,
                      child: SizedBox(
                        width: 50,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Column(children: [
                            _Alat(
                              ikon: Icons.near_me_rounded,
                              nama: 'Pilih',
                              warna: const Color(0xFF263238),
                              aktif: _alat == 'pilih' && _dipindah == null,
                              onTap: _batalMode,
                            ),
                            const Divider(height: 10, indent: 8, endIndent: 8),
                            for (final j in kJenisTitik)
                              _Alat(
                                ikon: j.ikon,
                                nama: j.nama.split('/').first,
                                warna: j.warna,
                                aktif: _alat == j.kode,
                                onTap: () => setState(() {
                                  _dipindah = null;
                                  _rumahDitempatkan = null;
                                  _alat = j.kode;
                                }),
                              ),
                          ]),
                        ),
                      ),
                    ),
                  ),
                  // zoom & lapisan
                  Positioned(
                    right: 8,
                    bottom: 70,
                    child: Column(children: [
                      TombolBulatPeta(
                          ikon: Icons.explore_rounded, tip: 'Arahkan ke utara', onTap: () => _ctrl.rotate(0)),
                      const SizedBox(height: 6),
                      TombolBulatPeta(ikon: Icons.layers_rounded, tip: 'Lapisan', onTap: _lapisan),
                      const SizedBox(height: 8),
                      TombolBulatPeta(
                          ikon: Icons.add_rounded,
                          tip: 'Perbesar',
                          onTap: () => _ctrl.move(_ctrl.camera.center, math.min(_ctrl.camera.zoom + 1, 21.0))),
                      const SizedBox(height: 6),
                      TombolBulatPeta(
                          ikon: Icons.remove_rounded,
                          tip: 'Perkecil',
                          onTap: () => _ctrl.move(_ctrl.camera.center, math.max(_ctrl.camera.zoom - 1, 3.0))),
                      const SizedBox(height: 6),
                      TombolBulatPeta(
                          ikon: Icons.center_focus_strong_rounded,
                          tip: 'Tampilkan semua titik',
                          onTap: () {
                            final f = fitSemuaTitik(_titik);
                            f == null ? _ctrl.move(LatLng(s.petaLat, s.petaLng), s.petaZoom) : _ctrl.fitCamera(f);
                          }),
                    ]),
                  ),
                  // petunjuk mode
                  if (petunjuk != null)
                    Positioned(
                      left: 66,
                      right: 60,
                      bottom: 70,
                      child: Material(
                        color: const Color(0xFF14231F),
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                          child: Row(children: [
                            const Icon(Icons.touch_app_rounded, color: Colors.white, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                                child: Text(petunjuk,
                                    style: const TextStyle(color: Colors.white, fontSize: 12.5, height: 1.2))),
                            TextButton(onPressed: _batalMode, child: const Text('Batal')),
                          ]),
                        ),
                      ),
                    ),
                  // atribusi
                  Positioned(
                    right: 4,
                    bottom: 2,
                    child: Text(
                      s.petaGaya == 'satelit' || s.petaGaya == 'hibrid'
                          ? '© Esri, Maxar, Earthstar Geographics'
                          : s.petaGaya == 'polos'
                              ? '© Esri'
                              : '© OpenStreetMap contributors',
                      style: const TextStyle(fontSize: 9, color: Color(0xFF37474F), backgroundColor: Color(0xAAFFFFFF)),
                    ),
                  ),
                  // rumah belum ditempatkan
                  Positioned(
                    left: 8,
                    bottom: 14,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: belum > 0 ? const Color(0xFFFFF4D6) : cs.surface,
                        foregroundColor: belum > 0 ? const Color(0xFF7A4A00) : cs.onSurface,
                        elevation: 3,
                        shadowColor: Colors.black38,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      ),
                      onPressed: _daftarBelum,
                      icon: Icon(belum > 0 ? Icons.add_home_rounded : Icons.check_circle_rounded, size: 18),
                      label: Text(belum > 0 ? 'Belum ditempatkan: $belum' : 'Semua rumah sudah di peta',
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  if (_titik.isEmpty && byId.isNotEmpty && petunjuk == null)
                    Positioned(
                      left: 66,
                      right: 60,
                      top: 104,
                      child: Material(
                        elevation: 3,
                        color: cs.surface,
                        borderRadius: BorderRadius.circular(14),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const Text('Peta masih kosong',
                                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                            const SizedBox(height: 2),
                            const Text(
                                '1) Cari lokasi RT (mis. "Telaga Mas Madiun") atau geser peta.\n'
                                '2) Tekan "Susun dari denah lama" agar semua rumah langsung tersusun, '
                                'atau tempatkan satu per satu.',
                                style: TextStyle(fontSize: 12, height: 1.3)),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(
                                onPressed: _imporDenah,
                                icon: const Icon(Icons.grid_on_rounded, size: 18),
                                label: const Text('Susun dari denah lama'),
                              ),
                            ),
                          ]),
                        ),
                      ),
                    ),
                ]),
              ),
            ]),
    );
  }
}

// ======================= widget kecil =======================

class PinPeta extends StatelessWidget {
  final Color warna;
  final IconData ikon;
  final double ukuran;
  final bool sorot;
  const PinPeta({required this.warna, required this.ikon, this.ukuran = 32, this.sorot = false});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: ukuran,
      height: ukuran * 1.25,
      child: CustomPaint(
        painter: _PinPainter(warna, sorot),
        child: Align(
          alignment: const Alignment(0, -0.42),
          child: Icon(ikon, color: Colors.white, size: ukuran * 0.5),
        ),
      ),
    );
  }
}

class _PinPainter extends CustomPainter {
  final Color warna;
  final bool sorot;
  _PinPainter(this.warna, this.sorot);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final r = w / 2;
    final path = Path()
      ..moveTo(w / 2, h)
      ..quadraticBezierTo(w * 0.18, h * 0.62, 0.6, r)
      ..arcTo(Rect.fromCircle(center: Offset(r, r), radius: r - 0.6), math.pi, math.pi, false)
      ..quadraticBezierTo(w * 0.82, h * 0.62, w / 2, h)
      ..close();
    canvas.drawShadow(path, Colors.black, 2.5, false);
    canvas.drawPath(path, Paint()..color = warna);
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = sorot ? 3 : 2
          ..color = sorot ? const Color(0xFFFFD54F) : Colors.white);
  }

  @override
  bool shouldRepaint(covariant _PinPainter o) => o.warna != warna || o.sorot != sorot;
}

class _Alat extends StatelessWidget {
  final IconData ikon;
  final String nama;
  final Color warna;
  final bool aktif;
  final VoidCallback onTap;
  const _Alat({required this.ikon, required this.nama, required this.warna, required this.aktif, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: nama,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 46,
          margin: const EdgeInsets.symmetric(vertical: 2),
          padding: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(
            color: aktif ? cs.primaryContainer : null,
            borderRadius: BorderRadius.circular(10),
            border: aktif ? Border.all(color: cs.primary, width: 1.5) : null,
          ),
          child: Column(children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(color: warna, borderRadius: BorderRadius.circular(9)),
              child: Icon(ikon, color: Colors.white, size: 18),
            ),
            const SizedBox(height: 2),
            Text(nama,
                maxLines: 1,
                overflow: TextOverflow.clip,
                style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w600, height: 1.1)),
          ]),
        ),
      ),
    );
  }
}

class TombolBulatPeta extends StatelessWidget {
  final IconData ikon;
  final String tip;
  final VoidCallback onTap;
  const TombolBulatPeta({required this.ikon, required this.tip, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      elevation: 3,
      color: cs.surface,
      shape: const CircleBorder(),
      child: IconButton(tooltip: tip, onPressed: onTap, icon: Icon(ikon, size: 22)),
    );
  }
}

class _DaftarRumah extends StatefulWidget {
  final String judul;
  final String? keterangan;
  final List<Rumah> rumah;
  final Map<String, List<Rumah>> grup;
  const _DaftarRumah({required this.judul, required this.rumah, required this.grup, this.keterangan});
  @override
  State<_DaftarRumah> createState() => _DaftarRumahState();
}

class _DaftarRumahState extends State<_DaftarRumah> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final list = widget.rumah.where((r) {
      if (q.isEmpty) return true;
      final g = widget.grup[r.kunciAlamat] ?? [r];
      return Alamat.judul(g).toLowerCase().contains(q) ||
          Alamat.nama(g).any((n) => n.toLowerCase().contains(q));
    }).toList();
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.75,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${widget.judul} (${widget.rumah.length})',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            if (widget.keterangan != null) Text(widget.keterangan!, style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 6),
            TextField(
              decoration: dec('Saring…', icon: Icons.search_rounded),
              onChanged: (v) => setState(() => _q = v),
            ),
          ]),
        ),
        Expanded(
          child: list.isEmpty
              ? const Center(child: Text('Semua rumah sudah ditempatkan.'))
              : ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final r = list[i];
                    final g = widget.grup[r.kunciAlamat] ?? [r];
                    return ListTile(
                      dense: true,
                      leading: PinPeta(
                          warna: g.every((x) => x.bebas) ? kWarnaBebas : kJenisTitik.first.warna,
                          ikon: Icons.home_rounded,
                          ukuran: 26),
                      title: Text(Alamat.judul(g), style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(Alamat.nama(g).join(', '), maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: g.length > 1 ? Text('${g.length} KK') : null,
                      onTap: () => Navigator.pop(context, r),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}

class _HasilCari {
  final TitikPeta? titik;
  final Rumah? rumah;
  final LatLng? lokasi;
  _HasilCari({this.titik, this.rumah, this.lokasi});
}

class _CariSheet extends StatefulWidget {
  final List<Rumah> rumah;
  final List<TitikPeta> titik;
  final Map<String, List<Rumah>> grup;
  const _CariSheet({required this.rumah, required this.titik, required this.grup});
  @override
  State<_CariSheet> createState() => _CariSheetState();
}

class _CariSheetState extends State<_CariSheet> {
  String _q = '';
  bool _memuat = false;
  String? _galat;
  List<({String nama, LatLng p})> _lokasi = [];

  Future<void> _cariLokasi() async {
    final q = _q.trim();
    if (q.length < 3) return;
    setState(() {
      _memuat = true;
      _galat = null;
      _lokasi = [];
    });
    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/search',
          {'q': q, 'format': 'json', 'limit': '6', 'countrycodes': 'id', 'accept-language': 'id'});
      final res = await http
          .get(uri, headers: {'User-Agent': 'IuranRT/1.9 (aplikasi kas RT)'})
          .timeout(const Duration(seconds: 15));
      final j = jsonDecode(res.body);
      final out = <({String nama, LatLng p})>[];
      if (j is List) {
        for (final e in j) {
          final lat = double.tryParse('${e['lat']}');
          final lon = double.tryParse('${e['lon']}');
          if (lat != null && lon != null) out.add((nama: '${e['display_name']}', p: LatLng(lat, lon)));
        }
      }
      setState(() {
        _lokasi = out;
        if (out.isEmpty) _galat = 'Lokasi tidak ditemukan.';
      });
    } catch (e) {
      setState(() => _galat = 'Gagal mencari lokasi (butuh internet).');
    } finally {
      if (mounted) setState(() => _memuat = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase().trim();
    final byId = {for (final r in widget.rumah) r.id!: r};
    final titikAlamat = <String, TitikPeta>{};
    for (final t in widget.titik) {
      final r = t.rumahId == null ? null : byId[t.rumahId];
      if (r != null) titikAlamat[r.kunciAlamat] = t;
    }
    final rumahCocok = q.isEmpty
        ? <List<Rumah>>[]
        : widget.grup.values
            .where((g) =>
                Alamat.judul(g).toLowerCase().contains(q) ||
                Alamat.nama(g).any((n) => n.toLowerCase().contains(q)))
            .take(30)
            .toList();
    final fasilitas = q.isEmpty
        ? <TitikPeta>[]
        : widget.titik.where((t) => t.rumahId == null && (t.label ?? '').toLowerCase().contains(q)).toList();
    final cs = Theme.of(context).colorScheme;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.8,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: TextField(
              autofocus: true,
              textInputAction: TextInputAction.search,
              decoration: dec('Cari no rumah, nama warga, atau lokasi', icon: Icons.search_rounded),
              onChanged: (v) => setState(() {
                _q = v;
                _lokasi = [];
                _galat = null;
              }),
              onSubmitted: (_) {
                if (rumahCocok.isEmpty && fasilitas.isEmpty) _cariLokasi();
              },
            ),
          ),
          Expanded(
            child: ListView(children: [
              for (final g in rumahCocok)
                ListTile(
                  dense: true,
                  leading: Icon(Icons.home_rounded,
                      color: titikAlamat.containsKey(g.first.kunciAlamat) ? const Color(0xFF2E7D32) : cs.outline),
                  title: Text(Alamat.judul(g), style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(Alamat.nama(g).join(', '), maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: Text(titikAlamat.containsKey(g.first.kunciAlamat) ? 'Lihat' : 'Tempatkan',
                      style: TextStyle(color: cs.primary, fontWeight: FontWeight.w700, fontSize: 12)),
                  onTap: () {
                    final t = titikAlamat[g.first.kunciAlamat];
                    Navigator.pop(context, t != null ? _HasilCari(titik: t) : _HasilCari(rumah: Alamat.wakil(g)));
                  },
                ),
              for (final t in fasilitas)
                ListTile(
                  dense: true,
                  leading: Icon(jenisDari(t.jenis).ikon, color: jenisDari(t.jenis).warna),
                  title: Text(t.label ?? ''),
                  subtitle: Text(jenisDari(t.jenis).nama),
                  onTap: () => Navigator.pop(context, _HasilCari(titik: t)),
                ),
              if (q.length >= 3)
                ListTile(
                  dense: true,
                  leading: _memuat
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(Icons.travel_explore_rounded, color: cs.primary),
                  title: Text('Cari lokasi "$_q" di peta'),
                  subtitle: const Text('Kampung, perumahan, jalan, kelurahan'),
                  onTap: _memuat ? null : _cariLokasi,
                ),
              if (_galat != null)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(_galat!, style: TextStyle(color: cs.error)),
                ),
              for (final l in _lokasi)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.place_rounded),
                  title: Text(l.nama, maxLines: 2, overflow: TextOverflow.ellipsis),
                  onTap: () => Navigator.pop(context, _HasilCari(lokasi: l.p)),
                ),
              if (q.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('Ketik no rumah (mis. B12), nama warga, atau nama lokasi (mis. Telaga Mas Madiun).',
                      style: TextStyle(color: cs.outline, fontSize: 12.5)),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}
