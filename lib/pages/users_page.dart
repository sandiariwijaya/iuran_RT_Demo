import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../db/repo.dart';
import '../models.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import '../widgets/toast.dart';

class UsersPage extends StatefulWidget {
  const UsersPage({super.key});
  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  List<AppUser> _u = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final u = await Repo.users();
    if (mounted) setState(() => _u = u);
  }

  Future<void> _form([AppUser? u]) async {
    final user = TextEditingController(text: u?.username ?? '');
    final nama = TextEditingController(text: u?.nama ?? '');
    final pw = TextEditingController();
    var role = u?.role ?? 'petugas';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(u == null ? 'Tambah Pengguna' : 'Edit Pengguna'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: user, decoration: dec('Username')),
              const SizedBox(height: 8),
              TextField(controller: nama, decoration: dec('Nama lengkap')),
              const SizedBox(height: 8),
              TextField(
                  controller: pw,
                  obscureText: true,
                  decoration: dec(u == null ? 'Password' : 'Password baru (kosong = tetap)')),
              const SizedBox(height: 10),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'admin', label: Text('Admin'), icon: Icon(Icons.shield_rounded)),
                  ButtonSegment(value: 'petugas', label: Text('Petugas'), icon: Icon(Icons.person_rounded)),
                ],
                selected: {role},
                onSelectionChanged: (v) => set(() => role = v.first),
              ),
              const SizedBox(height: 6),
              const Text('Petugas: input pembayaran & pengeluaran. Admin: semua akses termasuk hapus & pengaturan.',
                  style: TextStyle(fontSize: 11)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Simpan')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    if (user.text.trim().isEmpty) {
      if (mounted) Toast.warn(context, 'Username wajib diisi');
      return;
    }
    if (u == null && pw.text.length < 4) {
      if (mounted) Toast.warn(context, 'Password minimal 4 karakter');
      return;
    }
    try {
      await Repo.saveUser(
          AppUser(id: u?.id, username: user.text.trim(), nama: nama.text.trim(), role: role), pw.text);
      await _load();
      if (mounted) Toast.show(context, 'Pengguna tersimpan');
    } catch (e) {
      if (mounted) Toast.error(context, 'Username sudah dipakai');
    }
  }

  Future<void> _hapus(AppUser u) async {
    final me = context.read<AppState>().user;
    if (me?.id == u.id) {
      Toast.warn(context, 'Tidak bisa menghapus akun sendiri');
      return;
    }
    if (u.role == 'admin' && _u.where((x) => x.role == 'admin').length <= 1) {
      Toast.warn(context, 'Minimal harus ada 1 admin');
      return;
    }
    if (!await konfirmasi(context, 'Hapus ${u.username}?', 'Pengguna tidak bisa login lagi.',
        ya: 'Hapus', bahaya: true)) {
      return;
    }
    await Repo.deleteUser(u.id!);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Pengguna')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _form(),
        icon: const Icon(Icons.person_add_rounded),
        label: const Text('Pengguna'),
      ),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        for (final u in _u)
          Card(
            elevation: 0,
            color: cs.surfaceContainerLow,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: ListTile(
              onTap: () => _form(u),
              leading: CircleAvatar(
                backgroundColor: u.role == 'admin' ? cs.primary : cs.secondaryContainer,
                child: Icon(u.role == 'admin' ? Icons.shield_rounded : Icons.person_rounded,
                    color: u.role == 'admin' ? cs.onPrimary : cs.onSecondaryContainer),
              ),
              title: Text(u.nama.isEmpty ? u.username : u.nama,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${u.username} • ${u.role}'),
              trailing: IconButton(
                  onPressed: () => _hapus(u),
                  icon: const Icon(Icons.delete_outline_rounded, color: Colors.red)),
            ),
          ),
      ]),
    );
  }
}
