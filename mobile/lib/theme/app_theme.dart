import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Dharti Rental design tokens matching the visual reference.
class AppTheme {
  static const Color primaryGreen = Color(0xFF1F6B2E);
  static const Color primaryGreenLight = Color(0xFF2B7D3B);
  static const Color rentNowGreen = Color(0xFF52993D);
  static const Color accentAmber = Color(0xFFF59E0B);
  static const Color offerAmber = Color(0xFFFBBF24);
  static const Color dangerRed = Color(0xFFB91C1C);
  static const Color infoBlue = Color(0xFF1D4ED8);
  static const Color background = Color(0xFFF7F8F5);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color textPrimary = Color(0xFF111827);
  static const Color textSecondary = Color(0xFF4B5563);
  static const Color border = Color(0xFFE5E7EB);

  static const double radius = 12.0;

  static const List<BoxShadow> softShadow = [
    BoxShadow(color: Color(0x0D000000), blurRadius: 10, offset: Offset(0, 3)),
  ];

  static BoxDecoration cardDecoration({Color color = surface}) => BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: border, width: 1),
    boxShadow: softShadow,
  );

  static ThemeData light() {
    final interFamily = GoogleFonts.inter().fontFamily;
    final notoFamily = GoogleFonts.notoSansDevanagari().fontFamily;
    final textTheme = ThemeData.light().textTheme.apply(
      bodyColor: textPrimary,
      displayColor: textPrimary,
      fontFamily: interFamily,
      fontFamilyFallback: notoFamily != null
          ? [notoFamily]
          : const ['Noto Sans Devanagari'],
    );

    final colorScheme = ColorScheme.fromSeed(
      seedColor: primaryGreen,
      primary: primaryGreen,
      secondary: accentAmber,
      error: dangerRed,
      surface: surface,
      brightness: Brightness.light,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: background,
      fontFamily: interFamily,
      fontFamilyFallback: notoFamily != null
          ? [notoFamily]
          : const ['Noto Sans Devanagari'],
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        foregroundColor: textPrimary,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleMedium?.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: textPrimary,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: const BorderSide(color: border, width: 1),
        ),
        margin: EdgeInsets.zero,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryGreen,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(48),
          elevation: 0,
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          minimumSize: const Size.fromHeight(44),
          side: const BorderSide(color: border, width: 1.2),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: const BorderSide(color: border, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: const BorderSide(color: border, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: const BorderSide(color: primaryGreen, width: 1.8),
        ),
      ),
    );
  }
}

/// Constrains the layout to a crisp 390px mobile-first column on desktop
/// while filling the full viewport on phones.
class MobileFirstShell extends StatelessWidget {
  final Widget child;

  const MobileFirstShell({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth <= 480) return child;
        return Container(
          color: const Color(0xFFEBECE6),
          alignment: Alignment.center,
          child: Container(
            width: 390,
            margin: const EdgeInsets.symmetric(vertical: 16),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: AppTheme.background,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0xFFD1D5DB)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x22000000),
                  blurRadius: 24,
                  offset: Offset(0, 10),
                ),
              ],
            ),
            child: child,
          ),
        );
      },
    );
  }
}
