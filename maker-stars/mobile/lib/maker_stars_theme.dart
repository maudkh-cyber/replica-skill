// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Shared palette: muted orchid, deep plum and soft champagne.
class MakerStarsTheme {
  static const background = Color(0xFF201B29);
  static const surface = Color(0xFF2C2535);
  static const orchid = Color(0xFFB5A2D0);
  static const gold = Color(0xFFE5C48B);

  static ThemeData get dark {
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF79668E),
      brightness: Brightness.dark,
    ).copyWith(
      primary: orchid,
      onPrimary: const Color(0xFF282034),
      secondary: gold,
      onSecondary: const Color(0xFF332615),
      surface: surface,
      onSurface: const Color(0xFFF2EDF5),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        foregroundColor: Color(0xFFF2EDF5),
        centerTitle: true,
        elevation: 0,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
    );
  }
}
