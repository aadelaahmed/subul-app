import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The colors of design 13 «الرواق» (Riwaq), chosen by Adel on 8 Dec 2026 (doc 37): a colonnade of arches, lapis and
/// turquoise on stone by day, deep lapis with lantern amber at night. The values are the design's own
/// (`design/tools/new-options/gen3.js`, `.d13`). The Siraj palette before it is on the design/siraj branch.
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
    required this.tile,
    required this.tileGround,
    required this.lamp,
    required this.star,
  });

  /// Accent for icons, links and highlighted text: lapis by day, the lamp's amber at night.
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

  final Color navBar;

  // Status pills: background, text.
  final Color pendingBg, pendingFg;
  final Color acceptedBg, acceptedFg;
  final Color rejectedBg, rejectedFg;
  final Color expiredBg, expiredFg;

  /// The main fills (buttons, the chosen chip, the open tab): lapis by day, amber at night; and the text on them.
  final Color accent, onAccent;

  /// The band of star tiles at the top of every screen: the stars, and the ground between them.
  final Color tile, tileGround;

  /// The lantern's amber: the play button and small lit marks, in both modes.
  final Color lamp;

  /// The star in each arch's crown.
  final Color star;

  /// Day: stone ground, lapis ink and buttons, turquoise tiles.
  static const light = SubulPalette(
    primary: Color(0xFF1E3F8A),
    ink: Color(0xFF14213D),
    muted: Color(0xFF525C73),
    body: Color(0xFF2B3550),
    ground: Color(0xFFF5F2EA),
    card: Color(0xFFFFFFFF),
    line: Color(0xFFDDD6C6),
    field: Color(0xFFCFC7B4),
    chip: Color(0xFFEAE5D8),
    thumb: Color(0xFF13204A),
    error: Color(0xFFA3302A),
    danger: Color(0xFFA3302A),
    warning: Color(0xFF86481A),
    navBar: Color(0xFFFFFFFF),
    pendingBg: Color(0xFFFBE9C6),
    pendingFg: Color(0xFF86481A),
    acceptedBg: Color(0xFFDFF0E4),
    acceptedFg: Color(0xFF2B6B43),
    rejectedBg: Color(0xFFF6E3E1),
    rejectedFg: Color(0xFFA3302A),
    expiredBg: Color(0xFFE8E4DA),
    expiredFg: Color(0xFF525C73),
    accent: Color(0xFF1E3F8A),
    onAccent: Color(0xFFFFFFFF),
    tile: Color(0xFF2FA4A0),
    tileGround: Color(0xFF1E3F8A),
    lamp: Color(0xFFE8A33D),
    star: Color(0xFF2F8F8B),
  );

  /// Night: deep lapis, ivory text, the lantern's amber on the buttons.
  static const dark = SubulPalette(
    primary: Color(0xFFF0B45A),
    ink: Color(0xFFF3EFE4),
    muted: Color(0xFFB4BCD4),
    body: Color(0xFFDCD7CB),
    ground: Color(0xFF0B1430),
    card: Color(0xFF13204A),
    line: Color(0xFF263A72),
    field: Color(0xFF3A4D86),
    chip: Color(0xFF1B2B5C),
    thumb: Color(0xFF0E1838),
    error: Color(0xFFF29B8F),
    danger: Color(0xFFC0473D),
    warning: Color(0xFFF5C26B),
    navBar: Color(0xFF0E1838),
    pendingBg: Color(0xFF3A2C12),
    pendingFg: Color(0xFFF5C26B),
    acceptedBg: Color(0xFF16301F),
    acceptedFg: Color(0xFF8FD6A9),
    rejectedBg: Color(0xFF3E2326),
    rejectedFg: Color(0xFFF29B8F),
    expiredBg: Color(0xFF1B2B5C),
    expiredFg: Color(0xFFB4BCD4),
    accent: Color(0xFFE8A33D),
    onAccent: Color(0xFF1A1206),
    tile: Color(0xFF2FA4A0),
    tileGround: Color(0xFF13204A),
    lamp: Color(0xFFE8A33D),
    star: Color(0xFFF0B45A),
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
      tile: l(tile, other.tile),
      tileGround: l(tileGround, other.tileGround),
      lamp: l(lamp, other.lamp),
      star: l(star, other.star),
    );
  }
}

extension SubulColorsOf on BuildContext {
  /// The palette of the theme in use (light or dark).
  SubulPalette get colors => Theme.of(this).extension<SubulPalette>() ?? SubulPalette.light;
}

/// Display face for titles and names (abwab, clips, the wordmark) and the interface face, bundled from assets/fonts
/// (both SIL Open Font License 1.1).
const kDisplayFont = 'ElMessiri';
const kUiFont = 'Tajawal';

/// The design's corner radii: cards, buttons and fields.
const kCardRadius = 20.0;
const kButtonRadius = 14.0;
const kFieldRadius = 16.0;

/// Riwaq's buttons are small arches: round at the top, gently rounded at the foot.
const kArchButton = BorderRadius.only(
  topLeft: Radius.circular(28),
  topRight: Radius.circular(28),
  bottomLeft: Radius.circular(kButtonRadius),
  bottomRight: Radius.circular(kButtonRadius),
);

ThemeData buildTheme([Brightness brightness = Brightness.light]) {
  final dark = brightness == Brightness.dark;
  final c = dark ? SubulPalette.dark : SubulPalette.light;
  final scheme = ColorScheme.fromSeed(
    seedColor: c.accent,
    brightness: brightness,
    // Main buttons: lapis with white text by day, the lantern's amber with near-black text at night.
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
  const buttonShape = RoundedRectangleBorder(borderRadius: kArchButton);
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
      // Every field is named above its box, in bold: the label always sits on the top edge, so the hint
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
    // Riwaq's chips: outlined on the card colour; the chosen one filled, with no outline.
    chipTheme: ChipThemeData(
      backgroundColor: c.card,
      selectedColor: c.accent,
      checkmarkColor: c.onAccent,
      side: WidgetStateBorderSide.resolveWith(
          (s) => s.contains(WidgetState.selected) ? BorderSide.none : BorderSide(color: c.line)),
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
      // On the navy snack bar by day the lapis would not show: the lamp's amber instead.
      actionTextColor: dark ? c.accent : c.lamp,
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
