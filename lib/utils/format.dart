import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

final NumberFormat _rp =
    NumberFormat.currency(locale: 'id_ID', symbol: 'Rp', decimalDigits: 0);
final NumberFormat _ang = NumberFormat.decimalPattern('id_ID');

String rupiah(num v) => _rp.format(v);
String angka(num v) => _ang.format(v);

/// Format ringkas untuk sumbu grafik: 1,2jt / 350rb
String kompak(num v) {
  final a = v.abs();
  if (a >= 1000000) {
    final s = (v / 1000000).toStringAsFixed(a >= 10000000 ? 0 : 1);
    return '${s.replaceAll('.', ',')}jt';
  }
  if (a >= 1000) return '${(v / 1000).round()}rb';
  return v.round().toString();
}

int parseAngka(String s) =>
    int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

const List<String> namaBulan = [
  'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
  'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'
];
const List<String> bulanPendek = [
  'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
  'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'
];

String periodeKey(int y, int m) => '$y-${m.toString().padLeft(2, '0')}';
int periodeTahun(String p) => int.parse(p.substring(0, 4));
int periodeBulan(String p) => int.parse(p.substring(5, 7));
String periodeLabel(String p) =>
    '${namaBulan[periodeBulan(p) - 1]} ${periodeTahun(p)}';
String periodePendek(String p) =>
    '${bulanPendek[periodeBulan(p) - 1]} ${p.substring(2, 4)}';

String nowPeriode() {
  final n = DateTime.now();
  return periodeKey(n.year, n.month);
}

String geserPeriode(String p, int delta) {
  var y = periodeTahun(p);
  var m = periodeBulan(p) + delta;
  while (m > 12) {
    m -= 12;
    y++;
  }
  while (m < 1) {
    m += 12;
    y--;
  }
  return periodeKey(y, m);
}

List<String> periodeRange(String a, String b) {
  final r = <String>[];
  var c = a;
  var guard = 0;
  while (c.compareTo(b) <= 0 && guard < 1200) {
    r.add(c);
    c = geserPeriode(c, 1);
    guard++;
  }
  return r;
}

bool validPeriode(String s) =>
    RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(s.trim());

String? normalisasiPeriode(String s) {
  s = s.trim();
  if (s.isEmpty) return null;
  if (validPeriode(s)) return s;
  final a = RegExp(r'^(\d{4})[/\-. ](\d{1,2})').firstMatch(s);
  if (a != null) {
    final m = int.parse(a.group(2)!);
    if (m >= 1 && m <= 12) return periodeKey(int.parse(a.group(1)!), m);
  }
  final b = RegExp(r'^(\d{1,2})[/\-. ](\d{4})$').firstMatch(s);
  if (b != null) {
    final m = int.parse(b.group(1)!);
    if (m >= 1 && m <= 12) return periodeKey(int.parse(b.group(2)!), m);
  }
  return null;
}

String tglIso(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
String tglLabel(String iso) {
  final d = DateTime.tryParse(iso);
  return d == null ? iso : DateFormat('dd MMM yyyy', 'id_ID').format(d);
}

String waktuLabel(DateTime d) =>
    DateFormat('dd MMM yyyy HH:mm', 'id_ID').format(d);

int naturalCompare(String a, String b) {
  final re = RegExp(r'(\d+|\D+)');
  final ma = re.allMatches(a.toLowerCase()).map((m) => m.group(0)!).toList();
  final mb = re.allMatches(b.toLowerCase()).map((m) => m.group(0)!).toList();
  for (var i = 0; i < ma.length && i < mb.length; i++) {
    final x = ma[i], y = mb[i];
    final nx = int.tryParse(x), ny = int.tryParse(y);
    final c = (nx != null && ny != null) ? nx.compareTo(ny) : x.compareTo(y);
    if (c != 0) return c;
  }
  return ma.length.compareTo(mb.length);
}

class RibuanFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return const TextEditingValue(text: '');
    final n = int.tryParse(digits.length > 15 ? digits.substring(0, 15) : digits) ?? 0;
    final t = angka(n);
    return TextEditingValue(
        text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}
