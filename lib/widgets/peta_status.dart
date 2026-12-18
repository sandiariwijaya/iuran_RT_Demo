import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:provider/provider.dart';

import '../models.dart';
import '../pages/peta_page.dart';
import '../services/hitung.dart';
import '../state/app_state.dart';

/// Tampilan satu titik rumah pada peta status (pembayaran / arisan).
class InfoPin {
  final Color warna;
  final String? status; // mis. LUNAS / NUNGGAK 2 BLN
  final bool redup;
  final String? badge; // mis. jumlah KK / ★
  const InfoPin({required this.warna, this.status, this.redup = false, this.badge});
}

/// Peta lokasi rumah dengan warna pin sesuai status. Dipakai halaman Pembayaran & Arisan.
class PetaStatus extends StatefulWidget {
  final List<TitikPeta> titik;
  final List<Rumah> rumah;
  final InfoPin Function(List<Rumah> g) info;
  final void Function(List<Rumah> g) onTap;
  const PetaStatus({super.key, required this.titik, required this.rumah, required this.info, required this.onTap});

  @override
  State<PetaStatus> createState() => _PetaStatusState();
}

class _PetaStatusState extends State<PetaStatus> {
  final _ctrl = MapController();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;
    final byId = {for (final r in widget.rumah) r.id!: r};
    final grup = Alamat.kelompok(widget.rumah);
    final sudah = <String>{};
    final markers = <Marker>[];
    for (final t in widget.titik) {
      if (t.rumahId == null) {
        final j = jenisDari(t.jenis);
        markers.add(Marker(
          point: LatLng(t.lat, t.lng),
          width: 90,
          height: 52,
          alignment: Alignment.topCenter,
        rotate: true,
          child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
            if (s.petaLabel && (t.label ?? '').isNotEmpty) _Label(t.label!, null),
            PinPeta(warna: j.warna, ikon: j.ikon, ukuran: 24),
          ]),
        ));
        continue;
      }
      final r = byId[t.rumahId];
      if (r == null) continue;
      final g = grup[r.kunciAlamat] ?? [r];
      if (!sudah.add(r.kunciAlamat)) continue;
      final inf = widget.info(g);
      markers.add(Marker(
        point: LatLng(t.lat, t.lng),
        width: 112,
        height: s.petaLabel ? 88 : 46,
        alignment: Alignment.topCenter,
        rotate: true,
        child: Opacity(
          opacity: inf.redup ? 0.25 : 1,
          child: GestureDetector(
            onTap: () => widget.onTap(g),
            child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
              if (s.petaLabel) _Label(Alamat.judul(g), inf.status, warna: inf.warna, nama: namaPendek(g)),
              Stack(clipBehavior: Clip.none, children: [
                PinPeta(warna: inf.warna, ikon: Icons.home_rounded, ukuran: 30),
                if (inf.badge != null)
                  Positioned(
                    right: -7,
                    top: -4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        color: const Color(0xFF263238),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(inf.badge!,
                          style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800)),
                    ),
                  ),
              ]),
            ]),
          ),
        ),
      ));
    }

    return Stack(children: [
      FlutterMap(
        mapController: _ctrl,
        options: MapOptions(
          initialCenter: LatLng(s.petaLat, s.petaLng),
          initialZoom: s.petaZoom,
          initialCameraFit: fitSemuaTitik(widget.titik),
          minZoom: 3,
          maxZoom: 21,
          interactionOptions: const InteractionOptions(flags: InteractiveFlag.all),
        ),
        children: [
          ...lapisanDasarPeta(s.petaGaya),
          MarkerLayer(markers: markers),
        ],
      ),
      Positioned(
        left: 8,
        top: 8,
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
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: s.petaGaya == g.kode ? cs.primary : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(g.nama,
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: s.petaGaya == g.kode ? cs.onPrimary : cs.onSurface)),
                  ),
                ),
            ]),
          ),
        ),
      ),
      Positioned(
        right: 8,
        bottom: 16,
        child: Column(children: [
          TombolBulatPeta(ikon: Icons.explore_rounded, tip: 'Arahkan ke utara', onTap: () => _ctrl.rotate(0)),
          const SizedBox(height: 6),
          TombolBulatPeta(
            ikon: s.petaLabel ? Icons.label_rounded : Icons.label_outline_rounded,
            tip: s.petaLabel ? 'Sembunyikan label' : 'Tampilkan label',
            onTap: () => s.update((x) => x.petaLabel = !x.petaLabel),
          ),
          const SizedBox(height: 6),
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
              tip: 'Tampilkan semua rumah',
              onTap: () {
                final f = fitSemuaTitik(widget.titik);
                f == null ? _ctrl.move(LatLng(s.petaLat, s.petaLng), s.petaZoom) : _ctrl.fitCamera(f);
              }),
        ]),
      ),
      Positioned(
        left: 4,
        bottom: 2,
        child: Text(
          s.petaGaya == 'satelit' || s.petaGaya == 'hibrid'
              ? '© Esri, Maxar'
              : s.petaGaya == 'polos'
                  ? '© Esri'
                  : '© OpenStreetMap contributors',
          style: const TextStyle(fontSize: 9, color: Color(0xFF37474F), backgroundColor: Color(0xAAFFFFFF)),
        ),
      ),
    ]);
  }
}

/// Nama warga singkat untuk label pin, mis. "Budiono" atau "Susanto +1".
String namaPendek(List<Rumah> g) {
  final n = Alamat.nama(g);
  if (n.isEmpty) return '';
  return n.length > 1 ? '${n.first} +${n.length - 1}' : n.first;
}

class _Label extends StatelessWidget {
  final String judul;
  final String? status;
  final Color? warna;
  final String? nama;
  const _Label(this.judul, this.status, {this.warna, this.nama});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 1),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(240),
        borderRadius: BorderRadius.circular(6),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 3)],
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(judul,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF14231F), height: 1.15)),
        if (nama != null && nama!.isNotEmpty)
          Text(nama!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w600, color: Color(0xFF37474F), height: 1.15)),
        if (status != null)
          Text(status!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 8, fontWeight: FontWeight.w800, color: warna, height: 1.15)),
      ]),
    );
  }
}
