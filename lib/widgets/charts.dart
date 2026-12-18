import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../services/report_doc.dart';
import '../utils/format.dart';

class KartuGrafik extends StatelessWidget {
  final String judul;
  final Widget child;
  final double tinggi;
  const KartuGrafik(
      {super.key, required this.judul, required this.child, this.tinggi = 190});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.insights_rounded, size: 18, color: cs.primary),
          const SizedBox(width: 6),
          Expanded(
              child: Text(judul,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
        ]),
        const SizedBox(height: 8),
        SizedBox(height: tinggi, child: child),
      ]),
    );
  }
}

class GrafikPie extends StatelessWidget {
  final String judul;
  final List<RBar> data;
  const GrafikPie({super.key, required this.judul, required this.data});

  @override
  Widget build(BuildContext context) {
    final isi = data.where((e) => e.value > 0).toList();
    final total = isi.fold<double>(0, (a, b) => a + b.value);
    return KartuGrafik(
      judul: judul,
      tinggi: 170,
      child: total <= 0
          ? const Center(child: Text('Belum ada data'))
          : Row(children: [
              Expanded(
                flex: 5,
                child: PieChart(PieChartData(
                  centerSpaceRadius: 30,
                  sectionsSpace: 2,
                  sections: [
                    for (final b in isi)
                      PieChartSectionData(
                        value: b.value,
                        color: Color(b.color),
                        radius: 48,
                        title: b.value / total >= 0.06
                            ? '${(b.value / total * 100).round()}%'
                            : '',
                        titleStyle: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: Colors.white),
                      )
                  ],
                )),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 5,
                child: ListView(children: [
                  for (final b in isi)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(children: [
                        Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                                color: Color(b.color),
                                borderRadius: BorderRadius.circular(3))),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text('${b.label}\n${angka(b.value.round())}',
                              style: const TextStyle(fontSize: 11, height: 1.15)),
                        ),
                      ]),
                    ),
                ]),
              ),
            ]),
    );
  }
}

class GrafikBatang extends StatelessWidget {
  final String judul;
  final List<String> label;
  final List<List<double>> seri;
  final List<Color> warna;
  final List<String> namaSeri;
  const GrafikBatang({
    super.key,
    required this.judul,
    required this.label,
    required this.seri,
    required this.warna,
    this.namaSeri = const [],
  });

  @override
  Widget build(BuildContext context) {
    var maxV = 0.0, minV = 0.0;
    for (final s in seri) {
      for (final v in s) {
        maxV = math.max(maxV, v);
        minV = math.min(minV, v);
      }
    }
    final lebar = seri.length > 1 ? 6.0 : 12.0;
    return KartuGrafik(
      judul: judul,
      tinggi: namaSeri.isEmpty ? 190 : 210,
      child: Column(children: [
        if (namaSeri.isNotEmpty)
          Wrap(spacing: 12, children: [
            for (var i = 0; i < namaSeri.length; i++)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 10, height: 10, color: warna[i]),
                const SizedBox(width: 4),
                Text(namaSeri[i], style: const TextStyle(fontSize: 11)),
              ])
          ]),
        if (namaSeri.isNotEmpty) const SizedBox(height: 6),
        Expanded(
          child: maxV == 0 && minV == 0
              ? const Center(child: Text('Belum ada data'))
              : BarChart(BarChartData(
                  alignment: BarChartAlignment.spaceAround,
                  maxY: maxV <= 0 ? 1 : maxV * 1.15,
                  minY: minV < 0 ? minV * 1.15 : 0,
                  gridData: FlGridData(show: true, drawVerticalLine: false),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 40,
                        getTitlesWidget: (v, meta) => Text(kompak(v),
                            style: const TextStyle(fontSize: 9)),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 22,
                        getTitlesWidget: (v, meta) {
                          final i = v.toInt();
                          if (i < 0 || i >= label.length) return const SizedBox();
                          final t = label[i];
                          return Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(t.length > 7 ? '${t.substring(0, 6)}.' : t,
                                style: const TextStyle(fontSize: 9)),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < label.length; i++)
                      BarChartGroupData(x: i, barsSpace: 2, barRods: [
                        for (var s = 0; s < seri.length; s++)
                          BarChartRodData(
                            toY: i < seri[s].length ? seri[s][i] : 0,
                            color: warna[s % warna.length],
                            width: lebar,
                            borderRadius:
                                const BorderRadius.vertical(top: Radius.circular(3)),
                          )
                      ])
                  ],
                )),
        ),
      ]),
    );
  }
}
