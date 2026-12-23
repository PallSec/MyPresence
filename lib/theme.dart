import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Tema gelap ala Discord dengan lapisan "Liquid Glass": latar dasar
/// sangat gelap, gradasi ungu/biru/pink bergerak, dan permukaan kaca
/// semi-transparan. Font Inter (gratis) sebagai sans humanis modern;
/// gagal unduh -> fallback ke font sistem.
class DiscordTheme {
  static const blurple = Color(0xFF5865F2);
  static const blurpleHover = Color(0xFF4752C4);
  static const background = Color(0xFF313338);
  static const backgroundDeep = Color(0xFF1E1F22);
  static const surface = Color(0xFF2B2D31);
  static const surfaceHover = Color(0xFF35373C);
  static const textPrimary = Color(0xFFDBDEE1);
  static const textMuted = Color(0xFFB5BAC1);
  static const green = Color(0xFF23A559);
  static const red = Color(0xFFED4245);
  static const yellow = Color(0xFFFEE75C);

  // --- Token kaca ---
  static const glassBase = Color(0xFF0B0B12);
  static const glassFill = Color(0xFFFFFFFF); // dipakai dengan alpha
  static const glassBorder = Color(0xFFFFFFFF);
  static const glassPurple = Color(0xFF7C3AED);
  static const glassBlue = Color(0xFF2563EB);
  static const glassPink = Color(0xFFEC4899);
  static const primaryGradient = <Color>[
    Color(0xFF7C6CFF),
    Color(0xFF4F46E5),
    Color(0xFF2563EB),
  ];

  static ThemeData get dark {
    final scheme = ColorScheme.fromSeed(
      seedColor: blurple,
      brightness: Brightness.dark,
    ).copyWith(
      primary: blurple,
      onPrimary: Colors.white,
      surface: surface,
      onSurface: textPrimary,
      surfaceContainer: background,
      surfaceContainerHighest: surfaceHover,
      error: red,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: glassBase,
      fontFamily: GoogleFonts.inter().fontFamily,
      fontFamilyFallback: const ['Roboto', 'sans-serif'],
      cardColor: surface,
      dialogBackgroundColor: surface,
      dividerColor: Colors.white.withValues(alpha: 0.08),
      appBarTheme: const AppBarTheme(
        backgroundColor: backgroundDeep,
        foregroundColor: textPrimary,
        elevation: 0,
        centerTitle: false,
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: backgroundDeep,
        indicatorColor: surfaceHover,
        labelTextStyle: WidgetStatePropertyAll(
          TextStyle(color: textPrimary, fontSize: 12),
        ),
        iconTheme: WidgetStatePropertyAll(IconThemeData(color: textPrimary)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          backgroundColor: const WidgetStatePropertyAll(blurple),
          foregroundColor: const WidgetStatePropertyAll(Colors.white),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          foregroundColor: const WidgetStatePropertyAll(textPrimary),
          side: const WidgetStatePropertyAll(
            BorderSide(color: Colors.white24),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: backgroundDeep,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: blurple, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? blurple : Colors.white24,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceHover,
        selectedColor: blurple,
        side: BorderSide.none,
        labelStyle: const TextStyle(color: textPrimary),
      ),
    );
  }
}
