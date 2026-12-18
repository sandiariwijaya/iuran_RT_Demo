import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'pages/dashboard_page.dart';
import 'services/demo_service.dart';
import 'state/app_state.dart';
import 'utils/theme.dart';
import 'widgets/pita_demo.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID', null);
  final state = AppState();
  await state.load();
  // VERSI DEMO: tanpa aktivasi & login → langsung masuk sebagai admin,
  // data contoh diisi otomatis saat pertama kali dibuka.
  try {
    await DemoService.siapkan(state);
  } catch (_) {}
  await DemoService.masukOtomatis(state);
  runApp(ChangeNotifierProvider<AppState>.value(value: state, child: const IuranApp()));
}

class IuranApp extends StatelessWidget {
  const IuranApp({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final seed = Color(s.seedColor);
    return MaterialApp(
      title: 'Iuran RT Demo',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(seed, Brightness.light),
      darkTheme: buildTheme(seed, Brightness.dark),
      themeMode: s.darkMode ? ThemeMode.dark : ThemeMode.light,
      locale: const Locale('id', 'ID'),
      supportedLocales: const [Locale('id', 'ID'), Locale('en', 'US')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        // Pita demo di paling bawah semua halaman
        return PitaDemo(
          child: Builder(
            builder: (c) => MediaQuery(
              data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(s.layoutScale)),
              child: child ?? const SizedBox(),
            ),
          ),
        );
      },
      home: const DashboardPage(),
    );
  }
}
