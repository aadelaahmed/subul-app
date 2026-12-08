import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subul/app/appearance.dart';
import 'package:subul/app/theme.dart';
import 'package:subul/core/session.dart';
import 'package:subul/features/abwab/abwab_screen.dart';
import 'package:subul/features/account/account_screen.dart';
import 'package:subul/features/suggestions/my_suggestions_screen.dart';

import 'helpers.dart';

/// A store whose writes fail (full or locked storage).
class _BrokenStore implements TokenStore {
  @override
  Future<String?> read(String key) async => throw StateError('locked');

  @override
  Future<void> write(String key, String value) async => throw StateError('full');

  @override
  Future<void> delete(String key) async {}
}

Brightness _brightnessOf(WidgetTester tester, Type screen) => Theme.of(tester.element(find.byType(screen))).brightness;

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final (hi, lo) = la > lb ? (la, lb) : (lb, la);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('the saved choice', () {
    test('follows the phone until the user picks, and reads back what was saved', () async {
      final store = MemoryTokenStore();
      final appearance = Appearance(store: store);
      expect(appearance.mode, ThemeMode.system);

      await appearance.set(ThemeMode.dark);
      expect(await store.read(Appearance.storeKey), 'dark');

      final reopened = Appearance(store: store);
      await reopened.load();
      expect(reopened.mode, ThemeMode.dark, reason: 'the choice survives a restart');
    });

    test('an unknown or missing value means the phone\'s setting', () {
      expect(Appearance.parse(null), ThemeMode.system);
      expect(Appearance.parse('sepia'), ThemeMode.system);
      expect(Appearance.parse('light'), ThemeMode.light);
    });

    test('broken storage never stops the app: it follows the phone, and a choice holds until restart', () async {
      final appearance = Appearance(store: _BrokenStore());
      await appearance.load();
      expect(appearance.mode, ThemeMode.system);
      await appearance.set(ThemeMode.light);
      expect(appearance.mode, ThemeMode.light);
    });

    test('the home button flips what is on screen, whatever the setting was', () async {
      final appearance = Appearance(store: MemoryTokenStore());
      await appearance.toggle(Brightness.light);
      expect(appearance.mode, ThemeMode.dark);
      await appearance.toggle(Brightness.dark);
      expect(appearance.mode, ThemeMode.light);
    });

    test('labels are short enough to sit side by side on the switch', () {
      expect(Appearance.label(ThemeMode.system), 'حسب الجهاز');
      expect(Appearance.label(ThemeMode.light), 'فاتح');
      expect(Appearance.label(ThemeMode.dark), 'داكن');
    });
  });

  group('the home screen button', () {
    testWidgets('switches between dark and light, and says what it will do', (tester) async {
      final backend = FakeBackend()..on('GET /api/v1/babs', [babJson(1, 'tawba', 'باب التوبة', clips: 3)]);
      final appearance = Appearance(store: MemoryTokenStore());
      await appearance.set(ThemeMode.light);
      await tester.pumpWidget(wrap(const AbwabScreen(), backend: backend, appearance: appearance));
      await tester.pumpAndSettle();
      expect(_brightnessOf(tester, AbwabScreen), Brightness.light);

      await tester.tap(find.byTooltip('الوضع الداكن'));
      await tester.pumpAndSettle();
      expect(appearance.mode, ThemeMode.dark);
      expect(_brightnessOf(tester, AbwabScreen), Brightness.dark);
      expect(find.byTooltip('الوضع الفاتح'), findsOneWidget, reason: 'in dark, the button offers light');

      await tester.tap(find.byTooltip('الوضع الفاتح'));
      await tester.pumpAndSettle();
      expect(_brightnessOf(tester, AbwabScreen), Brightness.light);
    });

    testWidgets('from the phone\'s setting in dark, one tap gives light', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      final backend = FakeBackend()..on('GET /api/v1/babs', [babJson(1, 'tawba', 'باب التوبة')]);
      final appearance = Appearance(store: MemoryTokenStore()); // system
      await tester.pumpWidget(wrap(const AbwabScreen(), backend: backend, appearance: appearance));
      await tester.pumpAndSettle();
      expect(_brightnessOf(tester, AbwabScreen), Brightness.dark, reason: 'the phone is in dark mode');

      await tester.tap(find.byTooltip('الوضع الفاتح'));
      await tester.pumpAndSettle();
      expect(appearance.mode, ThemeMode.light);
      expect(_brightnessOf(tester, AbwabScreen), Brightness.light);
    });

    testWidgets('is not shown where there is no appearance setting', (tester) async {
      final backend = FakeBackend()..on('GET /api/v1/babs', [babJson(1, 'tawba', 'باب التوبة')]);
      await tester.pumpWidget(wrap(const AbwabScreen(), backend: backend));
      await tester.pumpAndSettle();
      expect(find.byTooltip('الوضع الداكن'), findsNothing);
    });
  });

  group('Account › المظهر', () {
    Future<void> pick(WidgetTester tester, String label) async {
      final option = find.text(label);
      await reveal(tester, option);
      await tester.tap(option);
      await tester.pumpAndSettle();
    }

    testWidgets('signed in: the three choices, the phone\'s setting first and chosen by default', (tester) async {
      final appearance = Appearance(store: MemoryTokenStore());
      await tester.pumpWidget(wrap(const Scaffold(body: AccountScreen()),
          backend: FakeBackend(), session: await signedInSession(), appearance: appearance));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('المظهر'));
      // Side by side, the phone's setting first: at the start, which is the right in Arabic.
      final x = [for (final l in ['حسب الجهاز', 'فاتح', 'داكن']) tester.getCenter(find.text(l)).dx];
      expect(x[0], greaterThan(x[1]));
      expect(x[1], greaterThan(x[2]));
      expect(tester.getSemantics(find.text('حسب الجهاز')), isSemantics(isSelected: true, isButton: true));
      expect(tester.getSemantics(find.text('داكن')), isSemantics(isSelected: false));

      await pick(tester, 'داكن');
      expect(appearance.mode, ThemeMode.dark);
      expect(_brightnessOf(tester, AccountScreen), Brightness.dark);

      await pick(tester, 'حسب الجهاز');
      expect(appearance.mode, ThemeMode.system);
      expect(_brightnessOf(tester, AccountScreen), Brightness.light, reason: 'the test phone is in light mode');
    });

    testWidgets('signed out: still there under the sign-in buttons', (tester) async {
      final appearance = Appearance(store: MemoryTokenStore());
      // In the app the tab sits in the home Scaffold (the dev sign-in field needs a Material ancestor).
      await tester.pumpWidget(wrap(const Scaffold(body: AccountScreen()), backend: FakeBackend(), appearance: appearance));
      await tester.pumpAndSettle();
      expect(find.text('سجّل الدخول لتقترح مقاطع'), findsOneWidget);
      await pick(tester, 'فاتح');
      expect(appearance.mode, ThemeMode.light);
    });

    testWidgets('not repeated where sign-in is asked for another reason', (tester) async {
      final appearance = Appearance(store: MemoryTokenStore());
      await tester.pumpWidget(
          wrap(const Scaffold(body: MySuggestionsScreen()), backend: FakeBackend(), appearance: appearance));
      await tester.pumpAndSettle();
      expect(find.text('المظهر'), findsNothing);
    });
  });

  group('the palettes', () {
    for (final (name, brightness) in [('light', Brightness.light), ('dark', Brightness.dark)]) {
      test('$name: text and buttons are readable (WCAG AA, 4.5:1)', () {
        final theme = buildTheme(brightness);
        final c = theme.extension<SubulPalette>()!;
        final pairs = <String, (Color, Color)>{
          'text on ground': (c.ink, c.ground),
          'text on cards': (c.ink, c.card),
          'secondary text on ground': (c.muted, c.ground),
          'secondary text on cards': (c.muted, c.card),
          'accent on cards': (c.primary, c.card),
          'button text': (theme.colorScheme.onPrimary, theme.colorScheme.primary),
          'delete button text': (Colors.white, c.danger),
          'pending pill': (c.pendingFg, c.pendingBg),
          'accepted pill': (c.acceptedFg, c.acceptedBg),
          'rejected pill': (c.rejectedFg, c.rejectedBg),
          'expired pill': (c.expiredFg, c.expiredBg),
          'warning on cards': (c.warning, c.card),
          'reading text on cards': (c.body, c.card),
          // The length tags (lengthColors).
          'short tag': (c.acceptedFg, c.acceptedBg),
          'medium tag': (c.pendingFg, c.pendingBg),
          'long tag': (c.ink, c.expiredBg),
          'chosen length option': (c.ink, c.chip),
          'chosen option hint': (c.body, c.chip),
          // Riwaq: the lit count line, the light/dark switch, red text (حذف الحساب), the tab bar.
          'lit line on ground': (c.primary, c.ground),
          'chosen switch option': (c.onAccent, c.accent),
          'other switch options': (c.muted, c.chip),
          'red text on ground': (c.error, c.ground),
          'red text on cards': (c.error, c.card),
          'open tab icon (in its arch)': (c.onAccent, c.accent),
          'open tab label': (c.ink, c.navBar),
          'other tabs': (c.muted, c.navBar),
          'square buttons': (c.ink, c.chip),
          'arch icon buttons': (c.ink, c.card),
          'suggestions waiting (dashboard)': (c.pendingFg, c.card),
          'play icon on the lamp': (const Color(0xFF1A1206), c.lamp),
          'snack bar text': (theme.snackBarTheme.contentTextStyle!.color!, theme.snackBarTheme.backgroundColor!),
          'snack bar action': (theme.snackBarTheme.actionTextColor!, theme.snackBarTheme.backgroundColor!),
        };
        for (final MapEntry(key: what, value: (fg, bg)) in pairs.entries) {
          expect(_contrast(fg, bg), greaterThanOrEqualTo(4.5), reason: '$name: $what');
        }
      });
    }

    test('the dark theme is dark and carries the dark palette', () {
      final theme = buildTheme(Brightness.dark);
      expect(theme.brightness, Brightness.dark);
      expect(theme.extension<SubulPalette>(), same(SubulPalette.dark));
      expect(buildTheme().extension<SubulPalette>(), same(SubulPalette.light));
    });
  });
}
