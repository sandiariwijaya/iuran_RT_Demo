import 'package:flutter/material.dart';

enum ToastJenis { sukses, error, info, peringatan }

/// Notifikasi modern melayang dari atas layar.
class Toast {
  static void show(BuildContext context, String pesan,
      {ToastJenis jenis = ToastJenis.sukses, String? judul}) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _ToastView(
        pesan: pesan,
        judul: judul,
        jenis: jenis,
        onSelesai: () {
          if (entry.mounted) entry.remove();
        },
      ),
    );
    overlay.insert(entry);
  }

  static void error(BuildContext c, String m) =>
      show(c, m, jenis: ToastJenis.error, judul: 'Gagal');
  static void info(BuildContext c, String m, {String? judul}) =>
      show(c, m, jenis: ToastJenis.info, judul: judul);
  static void warn(BuildContext c, String m, {String? judul}) =>
      show(c, m, jenis: ToastJenis.peringatan, judul: judul);
}

class _ToastView extends StatefulWidget {
  final String pesan;
  final String? judul;
  final ToastJenis jenis;
  final VoidCallback onSelesai;
  const _ToastView(
      {required this.pesan,
      this.judul,
      required this.jenis,
      required this.onSelesai});

  @override
  State<_ToastView> createState() => _ToastViewState();
}

class _ToastViewState extends State<_ToastView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 380));
  bool _tutup = false;

  @override
  void initState() {
    super.initState();
    _c.forward();
    final lama = widget.pesan.length > 80 ? 4200 : 3000;
    Future.delayed(Duration(milliseconds: lama), _keluar);
  }

  Future<void> _keluar() async {
    if (!mounted || _tutup) return;
    _tutup = true;
    await _c.reverse();
    widget.onSelesai();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  (Color, IconData, String) get _gaya => switch (widget.jenis) {
        ToastJenis.sukses => (const Color(0xFF2E7D32), Icons.check_circle_rounded, 'Berhasil'),
        ToastJenis.error => (const Color(0xFFC62828), Icons.error_rounded, 'Gagal'),
        ToastJenis.info => (const Color(0xFF1565C0), Icons.info_rounded, 'Info'),
        ToastJenis.peringatan => (const Color(0xFFEF6C00), Icons.notifications_active_rounded, 'Perhatian'),
      };

  @override
  Widget build(BuildContext context) {
    final (warna, ikon, judulDefault) = _gaya;
    final top = MediaQuery.of(context).padding.top + 8;
    return Positioned(
      top: top,
      left: 12,
      right: 12,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, -1.6), end: Offset.zero)
            .animate(CurvedAnimation(parent: _c, curve: Curves.easeOutBack)),
        child: FadeTransition(
          opacity: _c,
          child: Material(
            color: Colors.transparent,
            child: GestureDetector(
              onTap: _keluar,
              onVerticalDragEnd: (_) => _keluar(),
              child: Container(
                decoration: BoxDecoration(
                  color: warna,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: const [
                    BoxShadow(
                        color: Color(0x33000000),
                        blurRadius: 18,
                        offset: Offset(0, 6)),
                  ],
                ),
                child: Container(
                margin: const EdgeInsets.only(left: 5),
                padding: const EdgeInsets.fromLTRB(10, 10, 6, 10),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: const BorderRadius.horizontal(
                      left: Radius.circular(12), right: Radius.circular(16)),
                ),
                child: Row(children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                        color: warna.withAlpha(30), shape: BoxShape.circle),
                    child: Icon(ikon, color: warna, size: 22),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.judul ?? judulDefault,
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: warna,
                                fontSize: 13.5,
                                height: 1.1)),
                        const SizedBox(height: 2),
                        Text(widget.pesan,
                            style: const TextStyle(fontSize: 12.5, height: 1.15)),
                      ],
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: _keluar,
                  ),
                ]),
              ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
