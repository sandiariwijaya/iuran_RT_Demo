import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'common.dart';

/// Grid kotak-kotak memenuhi layar, bisa zoom & geser.
class DenahGrid extends StatelessWidget {
  final int kolom;
  final int baris;
  final double skala;
  final Widget Function(int baris, int kolom) kotak;
  final void Function(int baris, int kolom) onTap;
  const DenahGrid({
    super.key,
    required this.kolom,
    required this.baris,
    required this.kotak,
    required this.onTap,
    this.skala = 1,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, cons) {
      final ts = MediaQuery.of(context).textScaler.scale(1);
      final minW = 86.0 * skala * ts;
      final minH = 78.0 * skala * ts;
      final w = math.max(cons.maxWidth / kolom, minW);
      final h = math.max((cons.maxHeight - 4) / baris, minH);
      return ZoomArea(
        child: SizedBox(
          width: w * kolom,
          height: h * baris,
          child: Column(children: [
            for (var r = 0; r < baris; r++)
              Row(children: [
                for (var c = 0; c < kolom; c++)
                  SizedBox(
                    width: w,
                    height: h,
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onTap(r, c),
                        child: kotak(r, c),
                      ),
                    ),
                  ),
              ]),
          ]),
        ),
      );
    });
  }
}

/// Isi kotak rumah standar
class KotakRumah extends StatelessWidget {
  final String judul;
  final List<String> nama;
  final Color warna;
  final Color warnaTeks;
  final String? badge; // A / K
  final String? bawah;
  final Color? warnaBawah;
  const KotakRumah({
    super.key,
    required this.judul,
    required this.nama,
    required this.warna,
    required this.warnaTeks,
    this.badge,
    this.bawah,
    this.warnaBawah,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(5, 4, 5, 4),
      decoration: BoxDecoration(
        color: warna,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: warnaTeks.withAlpha(90)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(judul,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontWeight: FontWeight.w900, fontSize: 12, color: warnaTeks, height: 1.1)),
          ),
          if (badge != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                  color: warnaTeks.withAlpha(40), borderRadius: BorderRadius.circular(5)),
              child: Text(badge!,
                  style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: warnaTeks)),
            ),
        ]),
        const SizedBox(height: 1),
        Expanded(
          child: Text(nama.join('\n'),
              overflow: TextOverflow.fade,
              style: TextStyle(fontSize: 9.5, height: 1.12, color: warnaTeks.withAlpha(230))),
        ),
        if (bawah != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 1),
            decoration: BoxDecoration(
                color: warnaBawah ?? Colors.red, borderRadius: BorderRadius.circular(5)),
            child: Text(bawah!,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 9, fontWeight: FontWeight.w800, color: Colors.white, height: 1.15)),
          ),
      ]),
    );
  }
}

class KotakLabel extends StatelessWidget {
  final String teks;
  const KotakLabel(this.teks, {super.key});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(teks,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cs.outline)),
    );
  }
}

class KotakKosong extends StatelessWidget {
  final bool tampilPlus;
  const KotakKosong({super.key, this.tampilPlus = true});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: tampilPlus
          ? Icon(Icons.add_rounded, color: cs.outlineVariant)
          : const SizedBox(),
    );
  }
}
