import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The colors of design 9 «السراج» (Siraj), chosen by Adel on 8 Dec 2026 (doc 33): night navy and amber lamplight,
/// and an ivory day version. The values are the design's own (`design/tools/new-options/gen2.js`, `.d9`).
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
    required this.accent,
    required this.onAccent,
    required this.halo,
  });

  /// Accent for icons, links and highlighted text: dark amber by day, the lamp's amber at night.
  final Color primary;
  final Color ink;
  final Color muted;

  /// Longer reading text (a clip's summary, a suggestion's reason).
  final Color body;
  final Color ground;
  final Color card;
  final Color line;

  /// The border of fields and outlined buttons.
  final Color field;

  /// The second surface: chips, icon tiles, the segmented choice.
  final Color chip;

  /// Behind pictures: Subul's own picture is drawn on it.
  final Color thumb;
  final Color error;

  /// Background of destructive buttons (delete); white text on it.
  final Color danger;

  /// Text that warns without being an error (a suggestion that is about to expire).
  final Color warning;

  /// The bab page header block (navy in both modes, like the clip's picture) and the text on it.
  final Color hero, heroText, heroMuted;
  final Color navBar;

  // Status pills: background, text.
  final Color pendingBg, pendingFg;
  final Color acceptedBg, acceptedFg;
  final Color rejectedBg, rejectedFg;
  final Color expiredBg, expiredFg;

  /// The lamp: amber fills (main buttons, the chosen chip, the play button) and the text on them.
  final Color accent, onAccent;

  /// The soft amber light at the top of screens and around lit things.
  final Color halo;

  /// Day: ivory paper, navy ink, amber light.
  static const light = SubulPalette(
    primary: Color(0xFF8A5300),
    ink: Color(0xFF162033),
    muted: Color(0xFF566275),
    body: Color(0xFF2C3648),
    ground: Color(0xFFFBF7EF),
    card: Color(0xFFFFFFFF),
    line: Color(0xFFE7DDCB),
    field: Color(0xFFD6CCB8),
    chip: Color(0xFFF2EBDD),
    thumb: Color(0xFF0B1220),
    error: Color(0xFFA8322A),
    danger: Color(0xFFA8322A),
    warning: Color(0xFF8A5300),
    hero: Color(0xFF131C2E),
    heroText: Color(0xFFF4EFE6),
    heroMuted: Color(0xFFA9B3C6),
    navBar: Color(0xFFFFFFFF),
    pendingBg: Color(0xFFFBE9C6),
    pendingFg: Color(0xFF8A5300),
    acceptedBg: Color(0xFFDFF0E4),
    acceptedFg: Color(0xFF2B6B43),
    rejectedBg: Color(0xFFF6E3E1),
    rejectedFg: Color(0xFFA8322A),
    expiredBg: Color(0xFFECE6DA),
    expiredFg: Color(0xFF566275),
    accent: Color(0xFFF5B841),
    onAccent: Color(0xFF1A1206),
    halo: Color(0x4DF5B841),
  );

  /// Night: navy, ivory text, the same amber.
  static const dark = SubulPalette(
    primary: Color(0xFFF5B841),
    ink: Color(0xFFF4EFE6),
    muted: Color(0xFFA9B3C6),
    body: Color(0xFFDDD6CA),
    ground: Color(0xFF0B1220),
    card: Color(0xFF131C2E),
    line: Color(0xFF26334D),
    field: Color(0xFF33425F),
    chip: Color(0xFF1C2740),
    thumb: Color(0xFF070C16),
    error: Color(0xFFF29B8F),
    danger: Color(0xFFC0473D),
    warning: Color(0xFFF5C26B),
    hero: Color(0xFF1C2740),
    heroText: Color(0xFFF4EFE6),
    heroMuted: Color(0xFFA9B3C6),
    navBar: Color(0xFF0E1626),
    pendingBg: Color(0xFF3A2C12),
    pendingFg: Color(0xFFF5C26B),
    acceptedBg: Color(0xFF16301F),
    acceptedFg: Color(0xFF8FD6A9),
    rejectedBg: Color(0xFF3E2326),
    rejectedFg: Color(0xFFF29B8F),
    expiredBg: Color(0xFF1C2740),
    expiredFg: Color(0xFFA9B3C6),
    accent: Color(0xFFF5B841),
    onAccent: Color(0xFF1A1206),
    halo: Color(0x33F5B841),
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
      accent: l(accent, other.accent),
      onAccent: l(onAccent, other.onAccent),
      halo: l(halo, other.halo),
    );
  }
}

extension SubulColorsOf on BuildContext {
  /// The palette of the theme in use (light or dark).
  SubulPalette get colors => Theme.of(this).extension<SubulPalette>() ?? SubulPalette.light;
}

/// Display face for titles and names (abwab, clips, the wordmark) and the interface face, bundled from assets/fonts
/// (both SIL Open Font License 1.1).
const kDisplayFont = 'NotoKufiArabic';
const kUiFont = 'Tajawal';

/// The design's corner radii: cards, buttons and fields.
const kCardRadius = 22.0;
const kButtonRadius = 18.0;
const kFieldRadius = 16.0;

ThemeData buildTheme([Brightness brightness = Brightness.light]) {
  final dark = brightness == Brightness.dark;
  final c = dark ? SubulPalette.dark : SubulPalette.light;
  final scheme = ColorScheme.fromSeed(
    seedColor: c.accent,
    brightness: brightness,
    // Main buttons are the lamp: amber with near-black text, by day and at night.
    primary: c.accent,
    onPrimary: c.onAccent,
    secondary: c.primary,
    surface: c.ground,
    onSurface: c.ink,
    onSurfaceVariant: c.muted,
    surfaceContainerHighest: c.chip,
    error: c.error,
    outline: c.field,
    outlineVariant: c.line,
  );
  final base = ThemeData(colorScheme: scheme, useMaterial3: true, fontFamily: kUiFont);
  final buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(kButtonRadius));
  final fieldBorder = OutlineInputBorder(
    borderRadius: const BorderRadius.all(Radius.circular(kFieldRadius)),
    borderSide: BorderSide(color: c.field, width: 1.5),
  );
  return base.copyWith(
    extensions: [c],
    scaffoldBackgroundColor: c.ground,
    appBarTheme: AppBarTheme(
      backgroundColor: c.ground,
      foregroundColor: c.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontFamily: kDisplayFont, fontSize: 20, fontWeight: FontWeight.w800, color: c.ink),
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
        borderRadius: const BorderRadius.all(Radius.circular(kCardRadius)),
        side: BorderSide(color: c.line),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? c.card : Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      // Arabic hints and errors are long, and at the largest font size on a small phone they need many
      // lines: wrap them instead of cutting them (the default is a single line).
      helperMaxLines: 10,
      errorMaxLines: 10,
      border: fieldBorder,
      enabledBorder: fieldBorder,
      focusedBorder: fieldBorder.copyWith(borderSide: BorderSide(color: c.primary, width: 2)),
      // Siraj names every field above its box, in bold: the label always sits on the top edge, so the hint
      // (an example of what to write) shows from the start.
      floatingLabelBehavior: FloatingLabelBehavior.always,
      labelStyle: TextStyle(color: c.ink, fontWeight: FontWeight.w700),
      floatingLabelStyle: TextStyle(color: c.ink, fontWeight: FontWeight.w700),
      hintStyle: TextStyle(color: c.muted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        shape: buttonShape,
        backgroundColor: c.accent,
        foregroundColor: c.onAccent,
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, fontFamily: kUiFont),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: buttonShape,
        foregroundColor: c.ink,
        side: BorderSide(color: c.field, width: 1.5),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, fontFamily: kUiFont),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.primary,
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontFamily: kUiFont),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: c.chip,
      selectedColor: c.accent,
      checkmarkColor: c.onAccent,
      side: BorderSide.none,
      shape: const StadiumBorder(),
      labelStyle: TextStyle(color: c.ink, fontWeight: FontWeight.w500, fontFamily: kUiFont),
      secondaryLabelStyle: TextStyle(color: c.onAccent, fontWeight: FontWeight.w800, fontFamily: kUiFont),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.onAccent : c.muted),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.accent : c.chip),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.accent : c.field),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kCardRadius)),
      titleTextStyle: TextStyle(fontFamily: kDisplayFont, fontSize: 19, fontWeight: FontWeight.w800, color: c.ink),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? c.chip : c.ink,
      contentTextStyle: TextStyle(color: dark ? c.ink : c.ground, fontFamily: kUiFont, fontSize: 15),
      actionTextColor: c.accent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    dividerTheme: DividerThemeData(color: c.line),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.primary),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.navBar,
      indicatorColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontFamily: kUiFont,
            fontSize: 13,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w500,
            color: s.contains(WidgetState.selected) ? c.primary : c.muted,
          )),
      iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(color: s.contains(WidgetState.selected) ? c.primary : c.muted)),
    ),
  );
}
