import 'package:material_ui/material_ui.dart';

/// Material 3 desktop theme definitions for InkDesk.
///
/// UI chrome adapts cleanly between Light and Dark modes while keeping document
/// page surfaces isolated so user ink and PDF colors remain faithful.
abstract final class InkDeskTheme {
  static const Color _accentSeed = Color(0xFF2563EB);

  /// Light workspace theme.
  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: _accentSeed,
      surface: const Color(0xFFF8FAFC),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: scheme,
      scaffoldBackgroundColor: const Color(0xFFF1F5F9),
      dividerColor: const Color(0xFFE2E8F0),
      cardTheme: CardThemeData(
        elevation: 0,
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 400),
        decoration: BoxDecoration(
          color: const Color(0xFF0F172A),
          borderRadius: BorderRadius.circular(6),
        ),
        textStyle: const TextStyle(color: Colors.white, fontSize: 12),
      ),
    );
  }

  /// Dark workspace theme.
  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: _accentSeed,
      brightness: Brightness.dark,
      surface: const Color(0xFF181C24),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: const Color(0xFF11141B),
      dividerColor: const Color(0xFF2A3140),
      cardTheme: CardThemeData(
        elevation: 0,
        color: const Color(0xFF1C212B),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: Color(0xFF2A3140)),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 400),
        decoration: BoxDecoration(
          color: const Color(0xFFE2E8F0),
          borderRadius: BorderRadius.circular(6),
        ),
        textStyle: const TextStyle(color: Color(0xFF0F172A), fontSize: 12),
      ),
    );
  }
}
