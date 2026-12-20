import 'package:material_ui/material_ui.dart';

/// Galette's own colors, the same as on the web.
abstract final class GaletteColors {
  static const yellow = Color(0xFFFFB619);
  static const ink = Color(0xFF242424);
  static const dueOk = Color(0xFFE1FDE1);
  static const onDueOk = Color(0xFF065A1A);
  static const dueLate = Color(0xFFFFE9E9);
  static const onDueLate = Color(0xFFA01C1C);
}

ThemeData galetteTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final text = dark ? const Color(0xFFF1F2F3) : GaletteColors.ink;
  final surface = dark ? const Color(0xFF151617) : const Color(0xFFF3F4F5);
  final raised = dark ? const Color(0xFF232527) : Colors.white;
  final colors =
      ColorScheme.fromSeed(
        seedColor: const Color(0xFF007BAA),
        brightness: brightness,
      ).copyWith(
        // yellow is unreadable as a text color: links are blue, as on the web
        primary: dark ? const Color(0xFF8CCBE6) : const Color(0xFF005F85),
        surface: surface,
        onSurface: text,
        onSurfaceVariant: dark
            ? const Color(0xFFB4BABE)
            : const Color(0xFF5B6368),
        outline: const Color(0xFF80888D),
        outlineVariant: dark
            ? const Color(0xFF383B3E)
            : const Color(0xFFE6E8E9),
        errorContainer: dark ? null : GaletteColors.dueLate,
        onErrorContainer: dark ? null : GaletteColors.onDueLate,
      );
  const buttonText = TextStyle(
    fontFamily: 'PT Sans',
    fontSize: 18,
    fontWeight: FontWeight.bold,
  );
  final fieldShape = BorderRadius.circular(12);

  return ThemeData(
    colorScheme: colors,
    fontFamily: 'PT Sans',
    appBarTheme: AppBarThemeData(
      backgroundColor: surface,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontFamily: 'PT Sans',
        fontSize: 24,
        fontWeight: FontWeight.bold,
        color: text,
      ),
    ),
    cardTheme: CardThemeData(
      color: raised,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: raised,
      border: OutlineInputBorder(borderRadius: fieldShape),
      enabledBorder: OutlineInputBorder(
        borderRadius: fieldShape,
        borderSide: BorderSide(color: colors.outline),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: GaletteColors.yellow,
        foregroundColor: GaletteColors.ink,
        minimumSize: const Size(64, 56),
        shape: RoundedRectangleBorder(borderRadius: fieldShape),
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(64, 48),
        textStyle: const TextStyle(fontFamily: 'PT Sans', fontSize: 16),
      ),
    ),
  );
}
