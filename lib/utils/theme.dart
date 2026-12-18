import 'package:flutter/material.dart';

ThemeData buildTheme(Color seed, Brightness b) {
  final scheme = ColorScheme.fromSeed(seedColor: seed, brightness: b);
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    visualDensity: const VisualDensity(horizontal: -2, vertical: -2),
    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );
  final t = base.textTheme;
  // "rapat antar kalimat" → line-height dibuat rapat
  return base.copyWith(
    textTheme: t.copyWith(
      bodyLarge: t.bodyLarge?.copyWith(height: 1.1),
      bodyMedium: t.bodyMedium?.copyWith(height: 1.1),
      bodySmall: t.bodySmall?.copyWith(height: 1.1),
      titleLarge: t.titleLarge?.copyWith(height: 1.08, fontWeight: FontWeight.w700),
      titleMedium: t.titleMedium?.copyWith(height: 1.08, fontWeight: FontWeight.w600),
      titleSmall: t.titleSmall?.copyWith(height: 1.08, fontWeight: FontWeight.w600),
      labelLarge: t.labelLarge?.copyWith(height: 1.05),
      labelMedium: t.labelMedium?.copyWith(height: 1.05),
      labelSmall: t.labelSmall?.copyWith(height: 1.05),
    ),
    appBarTheme: AppBarTheme(
      centerTitle: false,
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    listTileTheme: const ListTileThemeData(
      dense: true,
      visualDensity: VisualDensity(horizontal: -2, vertical: -3),
      contentPadding: EdgeInsets.symmetric(horizontal: 10),
      minVerticalPadding: 2,
      horizontalTitleGap: 10,
      minLeadingWidth: 28,
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
