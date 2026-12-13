import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subul/features/account/account_screen.dart';
import 'package:subul/features/admin/dashboard_screen.dart';

import 'helpers.dart';

/// The web version of the app (NEXT-TASKS N25): Google's own sign-in button, and the admin's screens on a wide window.
void main() {
  group('signing in on the web', () {
    FakeBackend backend() => FakeBackend()
      ..on('POST /api/v1/auth/google', {
        'accessToken': 'ours',
        'expiresAt': DateTime.now().toUtc().add(const Duration(days: 14)).toIso8601String(),
        'user': {'id': 3, 'displayName': 'Adel Ahmed', 'email': 'adel@example.com', 'role': 'admin'},
      });

    testWidgets('Google\'s button replaces ours, and Apple\'s is not offered', (tester) async {
      await tester.pumpWidget(
          wrap(const Scaffold(body: AccountScreen()), backend: backend(), google: FakeGoogle(web: true)));
      await tester.pumpAndSettle();
      expect(find.text('زر Google (الويب)'), findsOneWidget);
      expect(find.text('المتابعة بحساب Google'), findsNothing);
      expect(find.text('المتابعة بحساب Apple'), findsNothing);
    });

    testWidgets('a sign-in on Google\'s button goes to our server like the phone\'s', (tester) async {
      final b = backend();
      final google = FakeGoogle(web: true);
      await tester.pumpWidget(wrap(const Scaffold(body: AccountScreen()), backend: b, google: google));
      await tester.pumpAndSettle();

      google.webSignIn('from-google-web');
      await tester.pumpAndSettle();
      final post = b.requests.singleWhere((r) => r.url.path == '/api/v1/auth/google');
      expect(jsonDecode(post.body), {'idToken': 'from-google-web'});
      expect(find.text('Adel Ahmed'), findsOneWidget); // signed in: the profile replaced the sign-in view
      expect(find.text('لوحة التحكم'), findsOneWidget);
    });

    testWidgets('on a phone the usual buttons stay', (tester) async {
      await tester.pumpWidget(wrap(const Scaffold(body: AccountScreen()), backend: backend(), google: FakeGoogle()));
      await tester.pumpAndSettle();
      expect(find.text('المتابعة بحساب Google'), findsOneWidget);
      expect(find.text('المتابعة بحساب Apple'), findsOneWidget);
    });
  });

  group('the dashboard\'s tools', () {
    // Found on the web (N25): in the list column beside an open bab, four tools sharing ~340 px broke every label
    // letter by letter. Each must keep its label on one line, wrapping to a second row of tools instead.
    for (final (name, size) in [
      ('a web window 1280x800', const Size(1280, 800)),
      ('landscape 1024x600', const Size(1024, 600)),
      ('a phone 360x640', const Size(360, 640)),
      ('the smallest phone 320x568', const Size(320, 568)),
    ]) {
      testWidgets('each label on one line on $name', (tester) async {
        useViewport(tester, size);
        final b = FakeBackend()
          ..on('GET /api/v1/admin/babs', [
            {'id': 1, 'slug': 'sabr', 'name': 'الصبر', 'description': null, 'sortOrder': 1, 'published': true, 'clipCount': 2},
          ])
          ..on('GET /api/v1/admin/submissions/count', {'pending': 0});
        await tester.pumpWidget(wrap(const AdminDashboardScreen(), backend: b, session: await signedInSession(admin: true)));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        for (final label in ['استيراد', 'المصادر', 'تنبيه للجميع', 'تحديث']) {
          final text = find.text(label);
          expect(text, findsOneWidget, reason: label);
          final style = tester.widget<Text>(text).style;
          final line = (style?.fontSize ?? 15) * 2; // generous: one line of this text is well under two font sizes
          expect(tester.getSize(text).height, lessThan(line), reason: '"$label" broke onto more lines on $name');
        }
      });
    }
  });
}
