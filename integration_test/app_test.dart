// On-device tests: the real app on a real Android (or iOS) device or emulator, talking to a real backend.
//
// Unlike test/ (widgets in a simulated window), these run the real engine, plugins (secure storage,
// notifications, url_launcher), fonts and screen of the device. tool/device-matrix.ps1 runs them on an emulator
// in several shapes: small and large phones, a tablet, dark mode, and the largest text.
//
// Needs a debug build (dev sign-in on) and the backend in dev mode with the demo data, at 10.0.2.2:8080 from the
// Android emulator: `run-scenarios.bat seed -KeepRunning` in subul-backend does both.
//   flutter test integration_test -d emulator-5554
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:subul/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a visitor opens the app, a bab and a clip', (tester) async {
    await start(tester);
    await signOutIfSignedIn(tester);

    await scrollTo(tester, find.text('الصبر'));
    await tester.tap(find.text('الصبر').first);
    await settle(tester);

    final clip = find.textContaining('معنى الصبر في القرآن');
    await scrollTo(tester, clip);
    await tester.tap(clip.first);
    await settle(tester);
    await scrollTo(tester, find.textContaining('مقطع تجريبي')); // the summary
    await scrollTo(tester, find.textContaining('شاهد')); // the button that opens the video
  });

  testWidgets('a user signs in and suggests a clip; it waits for review', (tester) async {
    await start(tester);
    await signOutIfSignedIn(tester);

    await scrollTo(tester, find.text('الصلاة'));
    await tester.tap(find.text('الصلاة').first);
    await settle(tester);
    await scrollTo(tester, find.text('اقترح مقطعًا لهذا الباب'));
    await tester.tap(find.text('اقترح مقطعًا لهذا الباب'));
    await settle(tester);

    await devSignIn(tester, 'مختبر ${Random().nextInt(100000)}', admin: false);
    await waitFor(tester, find.widgetWithText(TextFormField, 'رابط الفيديو'));
    await typeInto(tester, find.widgetWithText(TextFormField, 'رابط الفيديو'), 'https://youtu.be/${videoId()}?t=75');
    await scrollTo(tester, find.text('أرسل الاقتراح'));
    await tester.tap(find.text('أرسل الاقتراح'));
    await waitFor(tester, find.text('وصل اقتراحك. يراجعه المشرف خلال أسبوع.'));
    await settle(tester);

    await backToTabs(tester); // the suggest and bab screens sit on top of the tabs
    await tester.tap(find.text('اقتراحاتي').last);
    await settle(tester);
    await waitFor(tester, find.text('قيد المراجعة'));
  });

  testWidgets('an admin sees the dashboard and previews an import', (tester) async {
    await start(tester);
    await signOutIfSignedIn(tester);

    await tester.tap(find.text('حسابي').last);
    await settle(tester);
    await devSignIn(tester, 'مشرف الاختبار', admin: true);
    await scrollTo(tester, find.text('لوحة التحكم'));
    await tester.tap(find.text('لوحة التحكم'));
    await settle(tester);
    await scrollTo(tester, find.text('الصبر')); // the dashboard list has loaded
    await scrollTo(tester, find.text('باب قيد الإعداد')); // hidden from users, listed for the admin
    // The dashboard's «استيراد» tool (a labelled button since doc 33; it was an icon with a tooltip before). It sits
    // above the abwab in the same list, so on a phone it is back up, out of the lazily built part.
    final import = find.widgetWithText(TextButton, 'استيراد');
    await scrollTo(tester, import, up: true);

    await tester.tap(import);
    await settle(tester);
    await scrollTo(tester, find.byType(TextField)); // below the instructions with large text
    await typeInto(tester, find.byType(TextField).first,
        'الباب\tالرابط\tالعنوان\tمن\nالصبر\thttps://youtu.be/${videoId()}\tمقطع من الاختبار\t1:30\n');
    await scrollTo(tester, find.text('معاينة'));
    await tester.tap(find.text('معاينة'));
    await settle(tester);
    await scrollTo(tester, find.textContaining('جاهز للاستيراد'));
  });
}

/// Starts the app the way a phone does, and waits for the first screen.
Future<void> start(WidgetTester tester) async {
  app.main();
  await settle(tester);
  await waitFor(tester, find.text('حسابي'));
  reportShape(tester);
}

/// Prints the shape the app really got: its size, light or dark, and its text size. tool/device-matrix.ps1 checks
/// it against the shape it asked the device for, because an old Android may silently ignore a setting.
void reportShape(WidgetTester tester) {
  // The screen itself, not a tab label: the navigation bar caps its own labels at 130% text.
  final context = tester.element(find.byType(Scaffold).first);
  final size = MediaQuery.sizeOf(context);
  final dark = Theme.of(context).brightness == Brightness.dark;
  // The text size as the phone sends it. (Android 14 and later then grow large text less than small text.)
  final text = tester.platformDispatcher.textScaleFactor;
  debugPrint('SUBUL-SHAPE: ${size.width.round()}x${size.height.round()} dp, ${dark ? 'dark' : 'light'}, '
      'text ${text.toStringAsFixed(1)}');
}

/// Leaves every test in the same signed-out state, whatever the last run left in secure storage.
Future<void> signOutIfSignedIn(WidgetTester tester) async {
  await tester.tap(find.text('حسابي').last);
  await settle(tester);
  // Signed out shows the Google button, signed in shows «تسجيل الخروج». On a small screen or with large text
  // either may be below the fold, so scroll until one of them appears.
  final google = find.text('المتابعة بحساب Google');
  final signOut = find.text('تسجيل الخروج');
  for (var i = 0; google.evaluate().isEmpty && signOut.evaluate().isEmpty; i++) {
    if (i >= 30) fail('The account tab shows neither the sign-in nor the sign-out button');
    await dragDown(tester);
  }
  if (signOut.evaluate().isNotEmpty) {
    await tester.ensureVisible(signOut.first);
    await settle(tester);
    await tester.tap(signOut.first);
    await settle(tester);
    await tester.tap(find.text('خروج')); // «تسجيل الخروج؟» asks first (doc 41)
    await settle(tester);
  }
  await tester.tap(find.text('الأبواب').last);
  await settle(tester);
}

/// The dev sign-in (debug builds against a dev backend only).
Future<void> devSignIn(WidgetTester tester, String name, {required bool admin}) async {
  final field = find.widgetWithText(TextField, 'الاسم');
  await scrollTo(tester, field);
  await typeInto(tester, field, name);
  final button = find.text(admin ? 'دخول كمشرف' : 'دخول تجريبي');
  await scrollTo(tester, button);
  await tester.tap(button);
  await settle(tester);
}

/// Pumps until animations stop (a spinner keeps it going while the server answers), at most 20 s.
Future<void> settle(WidgetTester tester) async {
  await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 20));
}

/// Pumps until [finder] finds something, or fails after [timeout].
Future<void> waitFor(WidgetTester tester, Finder finder, {Duration timeout = const Duration(seconds: 20)}) async {
  final end = DateTime.now().add(timeout);
  while (finder.evaluate().isEmpty) {
    if (DateTime.now().isAfter(end)) fail('Not found within $timeout: $finder');
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// Brings [finder] on screen: waits for the server and scrolls the screen's list down until it is built and
/// visible. Lazy lists build only what is near the screen, so on a small phone or with large text a far item
/// appears only after scrolling, as it does for a person. [up] scrolls back towards the top instead.
Future<void> scrollTo(WidgetTester tester, Finder finder, {bool up = false}) async {
  final end = DateTime.now().add(const Duration(seconds: 40));
  while (finder.evaluate().isEmpty) {
    if (DateTime.now().isAfter(end)) fail('Not found, even after scrolling: $finder');
    await dragDown(tester, up: up);
  }
  await tester.ensureVisible(finder.first);
  await settle(tester);
}

/// One swipe up on the screen's main list (scrolls the content down; [up]: a swipe down, back towards the top), or a
/// short wait while nothing scrolls yet.
Future<void> dragDown(WidgetTester tester, {bool up = false}) async {
  if (verticalList.evaluate().isNotEmpty) {
    await tester.drag(verticalList, Offset(0, up ? 250 : -250), warnIfMissed: false);
  }
  await settle(tester);
}

/// A fresh 11-character YouTube id, so repeated runs never collide.
String videoId() {
  const chars = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
  final r = Random();
  return List.generate(11, (_) => chars[r.nextInt(chars.length)]).join();
}

/// The first vertical list on screen (offstage screens under the current one are skipped).
final Finder verticalList = find.byWidgetPredicate(
    (w) => w is Scrollable && (w.axisDirection == AxisDirection.down || w.axisDirection == AxisDirection.up)).first;

/// Goes back until the bottom tabs show again: pushed screens (a bab, the suggest form) cover them.
Future<void> backToTabs(WidgetTester tester) async {
  for (var i = 0; i < 4 && find.text('اقتراحاتي').evaluate().isEmpty; i++) {
    // Like the phone's back gesture: pops the top screen, with or without a back arrow on it.
    await tester.state<NavigatorState>(find.byType(Navigator).first).maybePop();
    await settle(tester);
  }
}

/// Types into a field, then closes the keyboard the way a person does before tapping a button below it: on a
/// real device the keyboard shrinks the screen and can cover that button.
Future<void> typeInto(WidgetTester tester, Finder field, String text) async {
  await tester.enterText(field, text);
  await settle(tester);
  FocusManager.instance.primaryFocus?.unfocus();
  await settle(tester);
}
