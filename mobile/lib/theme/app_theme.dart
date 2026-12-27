import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Dharti Agri Rentals design tokens: earthy green palette, warm off-white
/// background, strong outdoor contrast, and a 4/8 dp spacing scale.
class AppTheme {
  // Brand & semantic colors
  static const Color primaryGreen = Color(0xFF1F6B2E);
  static const Color primaryGreenDark = Color(0xFF164E21);
  static const Color primaryGreenLight = Color(0xFF2B7D3B);
  static const Color primaryGreenSoft = Color(0xFFE8F3EA);
  static const Color rentNowGreen = Color(0xFF1F6B2E);
  static const Color accentAmber = Color(0xFFD97706);
  static const Color accentAmberSoft = Color(0xFFFFF8E8);
  static const Color offerAmber = Color(0xFFF59E0B);
  static const Color dangerRed = Color(0xFFB91C1C);
  static const Color dangerRedSoft = Color(0xFFFEF2F2);
  static const Color infoBlue = Color(0xFF1D4ED8);
  static const Color infoBlueSoft = Color(0xFFEFF6FF);

  // Warm earthy neutrals
  static const Color background = Color(0xFFF6F5F0);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFEFEDE6);
  static const Color textPrimary = Color(0xFF141813);
  static const Color textSecondary = Color(0xFF4B524A);
  static const Color border = Color(0xFFDFDDD4);

  // 4/8 dp spacing scale
  static const double space4 = 4.0;
  static const double space8 = 8.0;
  static const double space12 = 12.0;
  static const double space16 = 16.0;
  static const double space20 = 20.0;
  static const double space24 = 24.0;
  static const double space32 = 32.0;
  static const double gutter = 16.0;
  static const double fabClearance = 92.0;

  // Radii & component sizes
  static const double radiusSm = 10.0;
  static const double radius = 14.0;
  static const double radiusLg = 20.0;
  static const double radiusPill = 999.0;
  static const double buttonHeight = 50.0;
  static const double buttonHeightCompact = 44.0;

  static const EdgeInsets screenPadding = EdgeInsets.all(gutter);
  static const EdgeInsets cardPadding = EdgeInsets.all(space16);

  static const List<BoxShadow> softShadow = [
    BoxShadow(color: Color(0x0F141813), blurRadius: 12, offset: Offset(0, 4)),
  ];

  static BoxDecoration cardDecoration({
    Color color = surface,
    Color borderColor = border,
    double borderWidth = 1.0,
    double radius = AppTheme.radius,
  }) => BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: borderColor, width: borderWidth),
    boxShadow: softShadow,
  );

  static ThemeData light() {
    final interFamily = GoogleFonts.inter().fontFamily;
    final notoFamily = GoogleFonts.notoSansDevanagari().fontFamily;
    final fallback = notoFamily != null
        ? [notoFamily]
        : const ['Noto Sans Devanagari'];

    final baseText = ThemeData.light().textTheme.apply(
      bodyColor: textPrimary,
      displayColor: textPrimary,
      fontFamily: interFamily,
      fontFamilyFallback: fallback,
    );

    // Slightly taller line-heights prevent Devanagari matra clipping.
    final textTheme = baseText.copyWith(
      headlineSmall: baseText.headlineSmall?.copyWith(
        fontWeight: FontWeight.w800,
        height: 1.28,
        letterSpacing: -0.3,
      ),
      titleLarge: baseText.titleLarge?.copyWith(
        fontWeight: FontWeight.w800,
        height: 1.3,
      ),
      titleMedium: baseText.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
        height: 1.32,
      ),
      bodyLarge: baseText.bodyLarge?.copyWith(height: 1.38),
      bodyMedium: baseText.bodyMedium?.copyWith(height: 1.38),
      bodySmall: baseText.bodySmall?.copyWith(height: 1.35),
      labelLarge: baseText.labelLarge?.copyWith(
        fontWeight: FontWeight.w700,
        height: 1.25,
      ),
    );

    final colorScheme = ColorScheme.fromSeed(
      seedColor: primaryGreen,
      primary: primaryGreen,
      onPrimary: Colors.white,
      secondary: accentAmber,
      error: dangerRed,
      surface: surface,
      onSurface: textPrimary,
      brightness: Brightness.light,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: background,
      fontFamily: interFamily,
      fontFamilyFallback: fallback,
      textTheme: textTheme,
      dividerTheme: const DividerThemeData(
        color: border,
        thickness: 1,
        space: 24,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: primaryGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 4,
        titleTextStyle: textTheme.titleMedium?.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: Colors.white,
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
          disabledBackgroundColor: const Color(0xFFC8CFC9),
          disabledForegroundColor: const Color(0xFF5A625B),
          minimumSize: const Size.fromHeight(buttonHeight),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          elevation: 0,
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            height: 1.25,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primaryGreen,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, buttonHeightCompact),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            height: 1.25,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusSm),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          backgroundColor: surface,
          minimumSize: const Size.fromHeight(buttonHeightCompact),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          side: const BorderSide(color: border, width: 1.2),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            height: 1.25,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusSm),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primaryGreen,
          minimumSize: const Size(44, 40),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSm),
          borderSide: const BorderSide(color: border, width: 1.1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSm),
          borderSide: const BorderSide(color: border, width: 1.1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSm),
          borderSide: const BorderSide(color: primaryGreen, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSm),
          borderSide: const BorderSide(color: dangerRed, width: 1.2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSm),
          borderSide: const BorderSide(color: dangerRed, width: 1.8),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: primaryGreenSoft,
        elevation: 0,
        height: 68,
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final active = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? primaryGreen : textSecondary,
            height: 1.2,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final active = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 22,
            color: active ? primaryGreen : textSecondary,
          );
        }),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(radiusLg)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusSm),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.white
              : textSecondary,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? primaryGreen
              : surfaceMuted,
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
