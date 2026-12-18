import 'dart:math' as math;

import 'package:flutter/material.dart';

class KolomTabel {
  final String judul;
  final double lebar;
  final Color? bg;
  final Color? fg;
  final TextAlign align;
  const KolomTabel(this.judul, this.lebar, {this.bg, this.fg, this.align = TextAlign.left});
}

class SelTabel {
  final String teks;
  final Color? bg;
  final Color? fg;
  final bool tebal;
  final TextAlign align;
  const SelTabel(this.teks, {this.bg, this.fg, this.tebal = false, this.align = TextAlign.left});
}

class BarisTabel {
  final List<SelTabel> sel;
  final VoidCallback? onTap;
  final Color? bg; // warna dasar baris (zebra)
  const BarisTabel(this.sel, {this.onTap, this.bg});

  int get jumlahBaris =>
      sel.fold<int>(1, (a, s) => math.max(a, '\n'.allMatches(s.teks).length + 1));
}

/// Tabel dengan judul kolom & kolom kiri TETAP (tidak ikut bergeser).
/// Isi bisa di-scroll atas-bawah & kanan-kiri, dan di-zoom (cubit 2 jari / tombol).
class TabelTetap extends StatefulWidget {
  final List<KolomTabel> kolom;
  final int kolomTetap;
  final List<BarisTabel> baris;
  final BarisTabel? footer;
  final Color? headerBg;
  final Color? headerFg;
  const TabelTetap({
    super.key,
    required this.kolom,
    required this.baris,
    this.kolomTetap = 2,
    this.footer,
    this.headerBg,
    this.headerFg,
  });

  @override
  State<TabelTetap> createState() => _TabelTetapState();
}

class _TabelTetapState extends State<TabelTetap> {
  final _vKiri = ScrollController();
  final _vKanan = ScrollController();
  final _hHead = ScrollController();
  final _hBody = ScrollController();
  final _hFoot = ScrollController();
  bool _sinkron = false;

  double _z = 1.0;
  final Map<int, Offset> _jari = {};
  double? _jarakAwal;
  double _zAwal = 1.0;
  bool _duaJari = false;

  @override
  void initState() {
    super.initState();
    _vKanan.addListener(() => _ikut(_vKanan, [_vKiri]));
    _vKiri.addListener(() => _ikut(_vKiri, [_vKanan]));
    _hBody.addListener(() => _ikut(_hBody, [_hHead, _hFoot]));
    _hHead.addListener(() => _ikut(_hHead, [_hBody, _hFoot]));
  }

  void _ikut(ScrollController sumber, List<ScrollController> tujuan) {
    if (_sinkron || !sumber.hasClients) return;
    _sinkron = true;
    for (final t in tujuan) {
      if (!t.hasClients) continue;
      final o = sumber.offset.clamp(0.0, t.position.maxScrollExtent).toDouble();
      if ((t.offset - o).abs() > 0.5) t.jumpTo(o);
    }
    _sinkron = false;
  }

  @override
  void dispose() {
    for (final c in [_vKiri, _vKanan, _hHead, _hBody, _hFoot]) {
      c.dispose();
    }
    super.dispose();
  }

  // ---------------- zoom cubit 2 jari ----------------
  double _jarak() {
    final p = _jari.values.toList();
    return (p[0] - p[1]).distance;
  }

  void _down(PointerDownEvent e) {
    _jari[e.pointer] = e.position;
    if (_jari.length == 2) {
      _jarakAwal = _jarak();
      _zAwal = _z;
      setState(() => _duaJari = true);
    }
  }

  void _move(PointerMoveEvent e) {
    if (!_jari.containsKey(e.pointer)) return;
    _jari[e.pointer] = e.position;
    final awal = _jarakAwal;
    if (_jari.length >= 2 && awal != null && awal > 0) {
      final z = (_zAwal * _jarak() / awal).clamp(0.5, 2.5).toDouble();
      if ((z - _z).abs() > 0.01) setState(() => _z = z);
    }
  }

  void _up(PointerEvent e) {
    _jari.remove(e.pointer);
    if (_jari.length < 2) {
      _jarakAwal = null;
      if (_duaJari) setState(() => _duaJari = false);
    }
  }

  void _zoom(double f) => setState(() => _z = (_z * f).clamp(0.5, 2.5).toDouble());

  // ---------------- tampilan ----------------
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ts = MediaQuery.of(context).textScaler.scale(1.0);
    final z = _z;
    final fisika = _duaJari
        ? const NeverScrollableScrollPhysics()
        : const ClampingScrollPhysics();
    final tetap = widget.kolomTetap.clamp(0, widget.kolom.length);
    final kiri = widget.kolom.sublist(0, tetap);
    final kanan = widget.kolom.sublist(tetap);
    final lebarKiri = kiri.fold<double>(0, (a, k) => a + k.lebar) * z;
    final lebarKanan = kanan.fold<double>(0, (a, k) => a + k.lebar) * z;
    final hBaris = 13.0 * z * ts;
    double tinggi(BarisTabel b) => math.max(24 * z * ts, b.jumlahBaris * hBaris + 5 * z);
    final tinggiHeader = math.max(28 * z * ts, 2 * hBaris + 4 * z);

    Widget sel(String teks, double lebar, double h,
        {Color? bg, Color? fg, bool tebal = false, TextAlign align = TextAlign.left, int maxBaris = 4}) {
      return Container(
        width: lebar * z,
        height: h,
        alignment: align == TextAlign.right
            ? Alignment.centerRight
            : (align == TextAlign.center ? Alignment.center : Alignment.centerLeft),
        padding: EdgeInsets.symmetric(horizontal: 4 * z),
        decoration: BoxDecoration(
          color: bg,
          border: Border(
            right: BorderSide(color: cs.outlineVariant, width: 0.5),
            bottom: BorderSide(color: cs.outlineVariant, width: 0.5),
          ),
        ),
        child: Text(
          teks,
          maxLines: maxBaris,
          overflow: TextOverflow.ellipsis,
          textAlign: align,
          style: TextStyle(
            fontSize: 11 * z,
            height: 1.1,
            color: fg,
            fontWeight: tebal ? FontWeight.w800 : null,
          ),
        ),
      );
    }

    Widget header(List<KolomTabel> ks) => Row(children: [
          for (final k in ks)
            sel(k.judul, k.lebar, tinggiHeader,
                bg: k.bg ?? widget.headerBg ?? cs.primary,
                fg: k.fg ?? widget.headerFg ?? cs.onPrimary,
                tebal: true,
                align: k.align,
                maxBaris: 2),
        ]);

    Widget baris(BarisTabel b, int dari, List<KolomTabel> ks) {
      final h = tinggi(b);
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: b.onTap,
        child: Row(children: [
          for (var i = 0; i < ks.length; i++)
            () {
              final s = (dari + i) < b.sel.length ? b.sel[dari + i] : const SelTabel('');
              return sel(s.teks, ks[i].lebar, h,
                  bg: s.bg ?? b.bg, fg: s.fg, tebal: s.tebal, align: s.align);
            }(),
        ]),
      );
    }

    final n = widget.baris.length;
    const ruangBawah = 64.0; // supaya baris terakhir tidak tertutup tombol zoom
    final f = widget.footer;

    return Stack(children: [
      Positioned.fill(
        child: Listener(
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: Column(children: [
            // judul kolom (tetap di atas)
            Row(children: [
              header(kiri),
              Expanded(
                child: SingleChildScrollView(
                  controller: _hHead,
                  scrollDirection: Axis.horizontal,
                  physics: fisika,
                  child: header(kanan),
                ),
              ),
            ]),
            // isi
            Expanded(
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(
                  width: lebarKiri,
                  child: ListView.builder(
                    controller: _vKiri,
                    physics: fisika,
                    padding: EdgeInsets.zero,
                    itemCount: n + 1,
                    itemBuilder: (c, i) => i == n
                        ? const SizedBox(height: ruangBawah)
                        : baris(widget.baris[i], 0, kiri),
                  ),
                ),
                Expanded(
                  child: Scrollbar(
                    controller: _hBody,
                    child: SingleChildScrollView(
                      controller: _hBody,
                      scrollDirection: Axis.horizontal,
                      physics: fisika,
                      child: SizedBox(
                        width: lebarKanan,
                        child: Scrollbar(
                          controller: _vKanan,
                          child: ListView.builder(
                            controller: _vKanan,
                            physics: fisika,
                            padding: EdgeInsets.zero,
                            itemCount: n + 1,
                            itemBuilder: (c, i) => i == n
                                ? const SizedBox(height: ruangBawah)
                                : baris(widget.baris[i], tetap, kanan),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
            // total (tetap di bawah)
            if (f != null)
              Row(children: [
                baris(f, 0, kiri),
                Expanded(
                  child: SingleChildScrollView(
                    controller: _hFoot,
                    scrollDirection: Axis.horizontal,
                    physics: const NeverScrollableScrollPhysics(),
                    child: baris(f, tetap, kanan),
                  ),
                ),
              ]),
          ]),
        ),
      ),
      Positioned(
        left: 8,
        bottom: (f == null ? 0 : tinggi(f)) + 8,
        child: Material(
          elevation: 3,
          borderRadius: BorderRadius.circular(24),
          color: cs.surface.withAlpha(235),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
                tooltip: 'Perkecil',
                visualDensity: VisualDensity.compact,
                onPressed: () => _zoom(0.85),
                icon: const Icon(Icons.zoom_out_rounded)),
            InkWell(
              onTap: () => setState(() => _z = 1.0),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Text('${(_z * 100).round()}%',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
              ),
            ),
            IconButton(
                tooltip: 'Perbesar',
                visualDensity: VisualDensity.compact,
                onPressed: () => _zoom(1.18),
                icon: const Icon(Icons.zoom_in_rounded)),
          ]),
        ),
      ),
    ]);
  }
}
