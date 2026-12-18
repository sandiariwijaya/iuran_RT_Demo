import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../services/aktivasi_service.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import '../widgets/toast.dart';
import 'login_page.dart';

/// Halaman pertama setelah install: memasukkan password verifikasi (tanpa internet).
class AktivasiPage extends StatefulWidget {
  const AktivasiPage({super.key});
  @override
  State<AktivasiPage> createState() => _AktivasiPageState();
}

class _AktivasiPageState extends State<AktivasiPage> {
  final _kode = TextEditingController();
  bool _proses = false;
  bool _lihat = false;
  String? _error;
  String _id = '';

  @override
  void initState() {
    super.initState();
    Aktivasi.deviceId().then((v) {
      if (mounted) setState(() => _id = v);
    });
  }

  @override
  void dispose() {
    _kode.dispose();
    super.dispose();
  }

  Future<void> _aktifkan() async {
    if (_kode.text.trim().isEmpty) {
      setState(() => _error = 'Masukkan password verifikasi');
      return;
    }
    setState(() {
      _proses = true;
      _error = null;
    });
    try {
      final info = await Aktivasi.aktifkanPassword(_kode.text);
      if (!mounted) return;
      context.read<AppState>().setLisensi(info);
      Toast.show(context, 'Aplikasi siap dipakai', judul: 'Aktivasi berhasil');
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const LoginPage()));
    } on AktivasiGagal catch (e) {
      if (mounted) setState(() => _error = e.pesan);
    } finally {
      if (mounted) setState(() => _proses = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [cs.primary, Color.lerp(cs.primary, Colors.black, 0.35)!],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(22),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(30)),
                    child: const AppLogo(size: 100, kotak: true),
                  ),
                  const SizedBox(height: 12),
                  const Text('AKTIVASI APLIKASI',
                      style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900, height: 1.1)),
                  const SizedBox(height: 4),
                  Text('Iuran RT • sekali saja, tanpa internet',
                      style: TextStyle(color: Colors.white.withAlpha(215), fontSize: 13)),
                  const SizedBox(height: 18),
                  Card(
                    elevation: 8,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        const Text('Masukkan password verifikasi dari admin',
                            style: TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _kode,
                          obscureText: !_lihat,
                          autocorrect: false,
                          enableSuggestions: false,
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                          decoration: dec('Password verifikasi', icon: Icons.lock_rounded).copyWith(
                            suffixIcon: IconButton(
                              tooltip: _lihat ? 'Sembunyikan' : 'Tampilkan',
                              icon: Icon(_lihat ? Icons.visibility_off_rounded : Icons.visibility_rounded),
                              onPressed: () => setState(() => _lihat = !_lihat),
                            ),
                          ),
                          onSubmitted: (_) => _aktifkan(),
                        ),
                        if (_error != null)
                          Container(
                            margin: const EdgeInsets.only(top: 10),
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                                color: Colors.red.shade50, borderRadius: BorderRadius.circular(10)),
                            child: Row(children: [
                              Icon(Icons.error_outline_rounded, color: Colors.red.shade700, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(_error!,
                                    style: TextStyle(color: Colors.red.shade900, fontSize: 12.5, height: 1.15)),
                              ),
                            ]),
                          ),
                        const SizedBox(height: 14),
                        SizedBox(
                          height: 48,
                          child: FilledButton.icon(
                            onPressed: _proses ? null : _aktifkan,
                            icon: _proses
                                ? const SizedBox(
                                    width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                                : const Icon(Icons.verified_user_rounded),
                            label: Text(_proses ? 'Memeriksa...' : 'AKTIFKAN'),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text('ID perangkat: $_id • aplikasi v2.0.13',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 10.5, color: cs.outline)),
                        if (kKontakAdmin.isNotEmpty)
                          Text('Belum punya password? Hubungi $kKontakAdmin',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 11.5, color: cs.outline)),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text('Setelah aktif, aplikasi dapat dipakai tanpa internet.',
                      style: TextStyle(color: Colors.white.withAlpha(200), fontSize: 11.5)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
