import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../db/repo.dart';
import '../services/backup_service.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import '../widgets/toast.dart';
import 'dashboard_page.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _u = TextEditingController();
  final _p = TextEditingController();
  bool _sembunyi = true;
  bool _proses = false;

  @override
  void dispose() {
    _u.dispose();
    _p.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_u.text.trim().isEmpty || _p.text.isEmpty) {
      Toast.warn(context, 'Isi username dan password');
      return;
    }
    setState(() => _proses = true);
    final s = context.read<AppState>();
    try {
      final user = await Repo.login(_u.text.trim(), _p.text);
      if (!mounted) return;
      if (user == null) {
        Toast.error(context, 'Username atau password salah');
        setState(() => _proses = false);
        return;
      }
      s.user = user;
      String? gagalBackup;
      try {
        await BackupService.backup(s); // berjalan diam-diam
      } catch (e) {
        gagalBackup = 'Backup otomatis gagal: $e';
      }
      if (!mounted) return;
      final sapa = 'Selamat datang, ${user.nama.isEmpty ? user.username : user.nama}';
      if (gagalBackup == null) {
        Toast.show(context, sapa);
      } else {
        Toast.warn(context, gagalBackup, judul: sapa);
      }
      Navigator.of(context).pushReplacement(PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 450),
        pageBuilder: (_, __, ___) => const DashboardPage(),
        transitionsBuilder: (_, a, __, child) => FadeTransition(
          opacity: a,
          child: SlideTransition(
            position: Tween<Offset>(begin: const Offset(0, 0.05), end: Offset.zero)
                .animate(a),
            child: child,
          ),
        ),
      ));
    } catch (e) {
      if (mounted) {
        Toast.error(context, '$e');
        setState(() => _proses = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final s = context.watch<AppState>();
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
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(children: [
                  // Ikon login dibuat lebih besar
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(34),
                      boxShadow: [
                        BoxShadow(
                            color: Colors.black.withAlpha(60),
                            blurRadius: 24,
                            offset: const Offset(0, 10)),
                      ],
                    ),
                    child: const AppLogo(size: 132, kotak: true),
                  ),
                  const SizedBox(height: 14),
                  const Text('IURAN RT',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 2,
                          height: 1.1)),
                  Text(s.namaRt,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          height: 1.1)),
                  const SizedBox(height: 4),
                  Text(s.kota.isNotEmpty ? s.kota : 'Kelurahan / Kota',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: Colors.white.withAlpha(s.kota.isNotEmpty ? 225 : 150),
                          fontSize: 15,
                          height: 1.2)),
                  const SizedBox(height: 22),
                  Card(
                    elevation: 8,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
                      child: Column(children: [
                        const Text('Masuk ke aplikasi',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _u,
                          textInputAction: TextInputAction.next,
                          decoration: dec('Username', icon: Icons.person_rounded),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _p,
                          obscureText: _sembunyi,
                          onSubmitted: (_) => _login(),
                          decoration: dec('Password', icon: Icons.lock_rounded).copyWith(
                            suffixIcon: IconButton(
                              onPressed: () => setState(() => _sembunyi = !_sembunyi),
                              icon: Icon(_sembunyi
                                  ? Icons.visibility_rounded
                                  : Icons.visibility_off_rounded),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: FilledButton.icon(
                            onPressed: _proses ? null : _login,
                            style: FilledButton.styleFrom(
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14))),
                            icon: _proses
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2))
                                : const Icon(Icons.login_rounded),
                            label: const Text('MASUK'),
                          ),
                        ),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text('Backup otomatis berjalan setiap login',
                      style: TextStyle(color: Colors.white.withAlpha(200), fontSize: 11)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
