import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subul/app/appearance.dart';
import 'package:subul/app/home_shell.dart';
import 'package:subul/common/messages.dart';
import 'package:subul/core/session.dart';
import 'package:subul/features/suggest/suggest_screen.dart';

import 'helpers.dart';

/// Layout checks: no overflow on any supported screen size, at large text, with the keyboard up.
/// Overflow ("A RenderFlex overflowed") is reported as an exception, which takeException surfaces.
void main() {
  const longName = 'باب التوبة والرجوع إلى الله بعد الذنوب';
  const shortName = 'باب الصبر';

  FakeBackend abwab() => FakeBackend()
    ..on('GET /api/v1/babs', [
      babJson(1, 'tawba', longName,
          clips: 12, description: 'دروس قصيرة عن معنى التوبة وشروطها وكيف يبدأ الإنسان من جديد مهما طال الطريق'),
      babJson(2, 'sabr', shortName),
      babJson(3, 'shukr', 'باب الشكر', clips: 1),
    ]);

  // P2-12: home bab cards.
  for (final viewport in viewports.entries) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('home fits on ${viewport.key} at text x$scale, every bab name whole', (tester) async {
        useViewport(tester, viewport.value);
        await tester.pumpWidget(wrap(const HomeShell(), backend: abwab(), textScale: scale));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        for (final name in [longName, shortName, 'باب الشكر']) {
          final text = find.text(name);
          await reveal(tester, text); // reachable by scrolling
          expect(tester.takeException(), isNull);
          final paragraph = tester.renderObject<RenderParagraph>(text);
          expect(paragraph.didExceedMaxLines, isFalse, reason: '"$name" is cut off');
          final rect = tester.getRect(text);
          expect(rect.left >= 0 && rect.right <= viewport.value.width, isTrue, reason: '"$name" is off screen: $rect');
        }
      });
    }
  }

  // Dark mode: the header gains the sun/moon button; it must still fit beside the name at the largest text.
  for (final scale in [1.0, 2.0]) {
    testWidgets('home in dark mode with the theme button fits on the small phone at text x$scale', (tester) async {
      useViewport(tester, viewports['small phone 320x568']!);
      final appearance = Appearance(store: MemoryTokenStore());
      await appearance.set(ThemeMode.dark);
      await tester.pumpWidget(wrap(const HomeShell(), backend: abwab(), textScale: scale, appearance: appearance));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final button = find.byTooltip('الوضع الفاتح');
      expect(button, findsOneWidget);
      final rect = tester.getRect(button);
      expect(rect.left >= 0 && rect.right <= 320, isTrue, reason: 'the theme button is off screen: $rect');
    });
  }

  // P2-13: the suggest form with the keyboard open on the smallest phone.
  for (final scale in [1.3, 2.0]) {
    testWidgets('suggest form is usable on a small phone with the keyboard up at text x$scale', (tester) async {
      const screen = Size(320, 568);
      const keyboard = 300.0;
      useViewport(tester, screen, keyboard: keyboard);
      final backend = abwab()
        ..on('POST /api/v1/submissions', {
          'status': 400,
          'detail': 'reason: too short',
          'errors': {'reason': 'too short'},
        }, status: 400);
      await tester.pumpWidget(
          wrap(const SuggestScreen(initialBabId: 1), backend: backend, session: await signedInSession(), textScale: scale));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // The bab with the long name is preselected and the field stays inside the screen.
      final dropdown = find.byType(DropdownButtonFormField<int>);
      await reveal(tester, dropdown);
      expect(tester.getRect(dropdown).right, lessThanOrEqualTo(screen.width));

      // Every input can be reached and filled.
      Future<void> fill(String label, String value) async {
        final field = find.widgetWithText(TextFormField, label);
        await reveal(tester, field);
        await tester.enterText(field, value);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await fill('رابط الفيديو', 'https://youtu.be/dQw4w9WgXcQ?t=90');
      await fill('من (اختياري)', '1:30');
      await fill('إلى (اختياري)', '4:00');
      await fill('لماذا يناسب هذا الباب؟ (اختياري)', 'هذا الجزء يشرح التوبة بوضوح');
      // The send button can be brought above the keyboard and pressed.
      final send = find.text('أرسل الاقتراح');
      await reveal(tester, send);
      final rect = tester.getRect(send);
      expect(rect.bottom, lessThanOrEqualTo(screen.height - keyboard), reason: 'hidden under the keyboard: $rect');
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(backend.requests.where((r) => r.method == 'POST'), hasLength(1));

      // The server's (long, Arabic) field error shows in full under the field, without overflow.
      final error = find.text(fieldMessage('reason')!);
      await reveal(tester, error);
      expect(tester.renderObject<RenderParagraph>(error).didExceedMaxLines, isFalse);
      expect(tester.getSize(error).width, greaterThan(screen.width / 2), reason: 'error squeezed into a narrow column');
      expect(tester.takeException(), isNull);
    });
  }
}
