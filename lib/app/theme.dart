import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The colors of the design (canvas "Subul — App Screens", Option A), in a light and a dark version.
///
/// Screens read them with `context.colors` so they follow the theme the user picked
/// (Account › المظهر, or the sun/moon button on the home screen).
@immutable
class SubulPalette extends ThemeExtension<SubulPalette> {
  const SubulPalette({
    required this.primary,
    required this.ink,
    required this.muted,
    required this.body,
    required this.ground,
    required this.card,
    required this.line,
    required this.field,
    required this.chip,
    required this.thumb,
    required this.error,
    required this.danger,
    required this.warning,
    required this.hero,
    required this.heroText,
    required this.heroMuted,
    required this.navBar,
    required this.pendingBg,
    required this.pendingFg,
    required this.acceptedBg,
    required this.acceptedFg,
    required this.rejectedBg,
    required this.rejectedFg,
    required this.expiredBg,
    required this.expiredFg,
  });

  /// Accent for icons, links and highlighted text (buttons use the color scheme's primary).
  final Color primary;
  final Color ink;
  final Color muted;

  /// Longer reading text (a clip's summary, a suggestion's reason).
  final Color body;
  final Color ground;
  final Color card;
  final Color line;
  final Color field;
  final Color chip;
  final Color thumb;
  final Color error;

  /// Background of destructive buttons (delete); white text on it.
  final Color danger;

  /// Text that warns without being an error (a suggestion that is about to expire).
  final Color warning;

  /// The bab page header block and the text on it.
  final Color hero, heroText, heroMuted;
  final Color navBar;

  // Status pills: background, text.
  final Color pendingBg, pendingFg;
  final Color acceptedBg, acceptedFg;
  final Color rejectedBg, rejectedFg;
  final Color expiredBg, expiredFg;

  /// Today's design: warm ivory and deep teal.
  static const light = SubulPalette(
    primary: Color(0xFF2E6B5E),
    ink: Color(0xFF1F2A27),
    muted: Color(0xFF5E6864),
    body: Color(0xFF36423E),
    ground: Color(0xFFF7F4EC),
    card: Color(0xFFFFFFFF),
    line: Color(0xFFE6E0D2),
    field: Color(0xFFCFC7B5),
    chip: Color(0xFFECE6D8),
    thumb: Color(0xFFD9E4E0),
    error: Color(0xFFB3261E),
    danger: Color(0xFF8C2A22),
    warning: Color(0xFF8C5A12),
    hero: Color(0xFF2E6B5E),
    heroText: Color(0xFFFFFFFF),
    heroMuted: Color(0xFFCFE3DD),
    navBar: Color(0xFFFFFDF8),
    pendingBg: Color(0xFFF1E8D6),
    pendingFg: Color(0xFF6B4E1E),
    acceptedBg: Color(0xFFE4EEEA),
    acceptedFg: Color(0xFF24574C),
    rejectedBg: Color(0xFFF6E3E1),
    rejectedFg: Color(0xFF8C2A22),
    expiredBg: Color(0xFFECEAE5),
    expiredFg: Color(0xFF4F5653),
  );

  /// The same design at night: green-charcoal ground, and a lighter teal so accents stay readable.
  static const dark = SubulPalette(
    primary: Color(0xFF8FD0BD),
    ink: Color(0xFFE6E2D8),
    muted: Color(0xFFA7B1AC),
    body: Color(0xFFD3D0C7),
    ground: Color(0xFF121815),
    card: Color(0xFF1A221F),
    line: Color(0xFF2B3632),
    field: Color(0xFF44524C),
    chip: Color(0xFF222D29),
    thumb: Color(0xFF22322D),
    error: Color(0xFFF2A49B),
    danger: Color(0xFFC0473D),
    warning: Color(0xFFE6C27A),
    hero: Color(0xFF1D3F37),
    heroText: Color(0xFFEAF2EF),
    heroMuted: Color(0xFFB9D3CB),
    navBar: Color(0xFF161D1A),
    pendingBg: Color(0xFF3A3020),
    pendingFg: Color(0xFFE6C27A),
    acceptedBg: Color(0xFF1C3A33),
    acceptedFg: Color(0xFF8FD0BD),
    rejectedBg: Color(0xFF3E2326),
    rejectedFg: Color(0xFFF2A49B),
    expiredBg: Color(0xFF2A302D),
    expiredFg: Color(0xFFA7B1AC),
  );

  @override
  SubulPalette copyWith() => this; // the palettes are fixed; nothing overrides single colors

  @override
  SubulPalette lerp(SubulPalette? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return SubulPalette(
      primary: l(primary, other.primary),
      ink: l(ink, other.ink),
      muted: l(muted, other.muted),
      body: l(body, other.body),
      ground: l(ground, other.ground),
      card: l(card, other.card),
      line: l(line, other.line),
      field: l(field, other.field),
      chip: l(chip, other.chip),
      thumb: l(thumb, other.thumb),
      error: l(error, other.error),
      danger: l(danger, other.danger),
      warning: l(warning, other.warning),
      hero: l(hero, other.hero),
      heroText: l(heroText, other.heroText),
      heroMuted: l(heroMuted, other.heroMuted),
      navBar: l(navBar, other.navBar),
      pendingBg: l(pendingBg, other.pendingBg),
      pendingFg: l(pendingFg, other.pendingFg),
      acceptedBg: l(acceptedBg, other.acceptedBg),
      acceptedFg: l(acceptedFg, other.acceptedFg),
      rejectedBg: l(rejectedBg, other.rejectedBg),
      rejectedFg: l(rejectedFg, other.rejectedFg),
      expiredBg: l(expiredBg, other.expiredBg),
      expiredFg: l(expiredFg, other.expiredFg),
    );
  }
}

extension SubulColorsOf on BuildContext {
  /// The palette of the theme in use (light or dark).
  SubulPalette get colors => Theme.of(this).extension<SubulPalette>() ?? SubulPalette.light;
}

/// Display face for names (abwab, the wordmark) and the interface face, bundled from assets/fonts
/// (both SIL Open Font License 1.1).
const kDisplayFont = 'Amiri';
const kUiFont = 'IBMPlexSansArabic';

ThemeData buildTheme([Brightness brightness = Brightness.light]) {
  final dark = brightness == Brightness.dark;
  final c = dark ? SubulPalette.dark : SubulPalette.light;
  final scheme = ColorScheme.fromSeed(
    seedColor: SubulPalette.light.primary,
    brightness: brightness,
    // Buttons: deep teal with white text by day; a lighter teal with dark text at night.
    primary: dark ? const Color(0xFF7CC4B0) : c.primary,
    onPrimary: dark ? const Color(0xFF0E1F1A) : Colors.white,
    surface: c.ground,
    onSurface: c.ink,
    onSurfaceVariant: c.muted,
    error: c.error,
    outline: c.field,
    outlineVariant: c.line,
  );
  final base = ThemeData(colorScheme: scheme, useMaterial3: true, fontFamily: kUiFont);
  return base.copyWith(
    extensions: [c],
    scaffoldBackgroundColor: c.ground,
    appBarTheme: AppBarTheme(
      backgroundColor: c.ground,
      foregroundColor: c.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      systemOverlayStyle: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
    ),
    // Cards clip their ink ripple. (Set here because the app's model class `Clip` hides Flutter's
    // `Clip` enum in files that import the models.)
    cardTheme: CardThemeData(
      clipBehavior: Clip.antiAlias,
      color: c.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(18)),
        side: BorderSide(color: c.line),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.card,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      // Arabic hints and errors are long, and at the largest font size on a small phone they need many
      // lines: wrap them instead of cutting them (the default is a single line).
      helperMaxLines: 10,
      errorMaxLines: 10,
      border: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        borderSide: BorderSide(color: c.field),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        borderSide: BorderSide(color: c.field),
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
        foregroundColor: c.ink,
        side: BorderSide(color: c.field),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, fontFamily: kUiFont),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.navBar,
      indicatorColor: c.acceptedBg,
    ),
  );
}
