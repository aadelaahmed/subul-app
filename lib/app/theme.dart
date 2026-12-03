import 'package:material_ui/material_ui.dart';

/// The colors of the design (canvas "Subul — App Screens").
class SubulColors {
  static const primary = Color(0xFF2E6B5E); // deep teal
  static const ink = Color(0xFF1F2A27);
  static const muted = Color(0xFF5E6864);
  static const ground = Color(0xFFF7F4EC); // warm ivory
  static const card = Color(0xFFFFFFFF);
  static const line = Color(0xFFE6E0D2);
  static const field = Color(0xFFCFC7B5);
  static const chip = Color(0xFFECE6D8);
  static const thumb = Color(0xFFD9E4E0);
  static const error = Color(0xFFB3261E);

  // Status chips: background, text.
  static const pendingBg = Color(0xFFF1E8D6), pendingFg = Color(0xFF6B4E1E);
  static const acceptedBg = Color(0xFFE4EEEA), acceptedFg = Color(0xFF24574C);
  static const rejectedBg = Color(0xFFF6E3E1), rejectedFg = Color(0xFF8C2A22);
  static const expiredBg = Color(0xFFECEAE5), expiredFg = Color(0xFF4F5653);
}

/// Display face for names (abwab, the wordmark) and the interface face, bundled from assets/fonts
/// (both SIL Open Font License 1.1).
const kDisplayFont = 'Amiri';
const kUiFont = 'IBMPlexSansArabic';

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: SubulColors.primary,
    primary: SubulColors.primary,
    surface: SubulColors.ground,
    error: SubulColors.error,
  );
  final base = ThemeData(colorScheme: scheme, useMaterial3: true, fontFamily: kUiFont);
  return base.copyWith(
    scaffoldBackgroundColor: SubulColors.ground,
    appBarTheme: const AppBarTheme(
      backgroundColor: SubulColors.ground,
      foregroundColor: SubulColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    // Cards clip their ink ripple. (Set here because the app's model class `Clip` hides Flutter's
    // `Clip` enum in files that import the models.)
    cardTheme: const CardThemeData(
      clipBehavior: Clip.antiAlias,
      color: SubulColors.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(18)),
        side: BorderSide(color: SubulColors.line),
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: SubulColors.card,
      contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      // Arabic hints and errors are long, and at the largest font size on a small phone they need many
      // lines: wrap them instead of cutting them (the default is a single line).
      helperMaxLines: 10,
      errorMaxLines: 10,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(12)),
        borderSide: BorderSide(color: SubulColors.field),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(12)),
        borderSide: BorderSide(color: SubulColors.field),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, fontFamily: kUiFont),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        shape: const StadiumBorder(),
        foregroundColor: SubulColors.ink,
        side: const BorderSide(color: SubulColors.field),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, fontFamily: kUiFont),
      ),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: Color(0xFFFFFDF8),
      indicatorColor: SubulColors.acceptedBg,
    ),
  );
}
