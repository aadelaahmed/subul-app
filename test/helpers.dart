import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subul/api/admin_api.dart';
import 'package:subul/api/subul_api.dart';
import 'package:subul/app/app_scope.dart';
import 'package:subul/app/appearance.dart';
import 'package:subul/app/theme.dart';
import 'package:subul/core/api_client.dart';
import 'package:subul/core/google_auth.dart';
import 'package:subul/core/session.dart';
import 'package:subul/features/admin/pending_reviews.dart';
import 'package:subul/models/models.dart';
import 'package:subul/notifications/notifier.dart';
import 'package:subul/notifications/push.dart';
import 'package:subul/notifications/reminders.dart';

/// A fake backend: answers by "METHOD /path", records every request.
class FakeBackend {
  final Map<String, http.Response Function(http.Request)> routes = {};
  final List<http.Request> requests = [];

  /// While set and not completed, every answer waits for it: lets a test see a screen's loading state.
  /// Complete it, then pumpAndSettle (a spinner never settles on its own).
  Completer<void>? hold;

  void on(String route, Object? body, {int status = 200}) =>
      routes[route] = (_) => json(body, status);

  http.Client get client => MockClient((r) async {
        requests.add(r);
        final waiting = hold;
        if (waiting != null) await waiting.future;
        final handler = routes['${r.method} ${r.url.path}'];
        if (handler == null) return json({'status': 404, 'detail': 'not mocked: ${r.url.path}'}, 404);
        return handler(r);
      });

  /// A problem+json error answer, e.g. `backend.fail('GET /api/v1/babs', 500)`.
  void fail(String route, int status, {String detail = 'Something went wrong', Map<String, String>? errors}) =>
      on(route, {'status': status, 'detail': detail, 'errors': ?errors}, status: status);

  /// How many requests were made to "METHOD /path".
  int count(String route) => requests.where((r) => '${r.method} ${r.url.path}' == route).length;

  static http.Response json(Object? body, int status) => http.Response.bytes(
        utf8.encode(jsonEncode(body)),
        status,
        headers: {'content-type': status >= 400 ? 'application/problem+json' : 'application/json'},
      );
}

/// With [short] (and [medium]), the bab says how many clips of each length it has; without, it is an
/// older server's bab.
Map<String, dynamic> babJson(int id, String slug, String name,
        {int clips = 0, int? short, int medium = 0, String? description}) =>
    {
      'id': id, 'slug': slug, 'name': name, 'description': description, 'clipCount': clips,
      'shortCount': ?short,
      if (short != null) ...{'mediumCount': medium, 'longCount': clips - short - medium},
    };

Map<String, dynamic> clipJson(int id, {int start = 0, int? end, String? source, String? length}) => {
      'id': id,
      'title': 'مقطع $id',
      'summary': null,
      'startSec': start,
      'endSec': end,
      'openUrl': 'https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=${start}s',
      'video': {'id': id, 'platform': 'youtube', 'title': null, 'channelTitle': null, 'durationSec': null, 'thumbnailUrl': null},
      'source': source == null ? null : {'id': 1, 'name': source},
      'length': ?length,
    };

Future<Session> signedInSession({bool admin = false}) async {
  final session = Session(store: MemoryTokenStore());
  await session.signedIn(LoginResponse(
    accessToken: 'token',
    expiresAt: DateTime.now().add(const Duration(days: 14)),
    user: Me(id: 1, displayName: 'عادل', role: admin ? 'admin' : 'user'),
  ));
  return session;
}

/// Stands in for Google's account picker.
class FakeGoogle implements GoogleIdTokens {
  FakeGoogle({this.available = true, this.token = 'google-id-token', this.web = false});

  @override
  final bool available;

  /// What the picker returns; null = the user cancelled.
  final String? token;
  int signOuts = 0;

  /// Acts as the web app (N25): Google's own button, its sign-ins on [webIdTokens] ([webSignIn] sends one).
  final bool web;
  final _webTokens = StreamController<String>.broadcast();

  /// A click on Google's web button that signed in.
  void webSignIn(String idToken) => _webTokens.add(idToken);

  @override
  Future<String?> signIn() async => token;

  @override
  Future<void> signOut() async => signOuts++;

  @override
  Widget? webButton() => web ? const Text('زر Google (الويب)') : null;

  @override
  Stream<String> get webIdTokens => web ? _webTokens.stream : const Stream.empty();
}

/// Wraps [child] the way the app does: scope, theme, Arabic locale.
///
/// [textScale] simulates the phone's font-size setting (1.0 = default; 2.0 = largest common setting).
///
/// With [notifier], the app's reminders run on it (and start, reading GET /api/v1/reminders from
/// [backend]); with [badges], the admin's pending-review count is wired too.
///
/// [themeMode] picks light or dark; with [appearance], the theme follows it the way the app does
/// (and the home button and Account › المظهر appear).
Widget wrap(Widget child,
    {required FakeBackend backend,
    Session? session,
    GoogleIdTokens? google,
    double textScale = 1.0,
    Notifier? notifier,
    bool badges = false,
    ThemeMode themeMode = ThemeMode.light,
    Appearance? appearance,
    Broadcasts? broadcasts}) {
  final s = session ?? Session(store: MemoryTokenStore());
  final client = ApiClient(baseUrl: Uri.parse('http://localhost:8080'), httpClient: backend.client, token: () => s.token);
  final api = SubulApi(client);
  final admin = AdminApi(client);
  final reminders = notifier == null ? null : Reminders(api: api, notifier: notifier, store: MemoryTokenStore());
  reminders?.start();
  return AppScope(
    api: api,
    admin: admin,
    session: s,
    google: google ?? FakeGoogle(available: false),
    reminders: reminders,
    pendingReviews: badges ? PendingReviews(admin: admin, session: s) : null,
    appearance: appearance,
    broadcasts: broadcasts,
    child: ListenableBuilder(
      listenable: appearance ?? const AlwaysStoppedAnimation<double>(0),
      builder: (context, _) => MaterialApp(
      theme: buildTheme(),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: appearance?.mode ?? themeMode,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: textScale == 1.0
          ? null
          : (context, page) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
                child: page!,
              ),
      home: child,
      ),
    ),
  );
}

/// Scrolls the screen until [finder] is built and on screen. Lazy lists build only what is near the
/// screen, so first scroll until it exists; forms (FormScroll) build everything, so then bring it into
/// view, which scrollUntilVisible alone does not do for a widget that already exists.
///
/// It settles first: typing into a field (enterText) schedules "show the caret" for the next frame,
/// which would scroll the page back to that field right after we scrolled away from it.
Future<void> reveal(WidgetTester tester, Finder finder) async {
  await tester.pumpAndSettle();
  final list = find.byType(Scrollable).first;
  if (finder.evaluate().isEmpty) {
    // Not built: it may be above as well as below the screen, so search down from the top.
    final position = tester.state<ScrollableState>(list).position;
    position.jumpTo(position.minScrollExtent);
    await tester.pump();
    await tester.scrollUntilVisible(finder, 200, scrollable: list);
  }
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
}

/// Screen sizes (logical pixels) for layout checks, from the smallest phone we support to a tablet.
const viewports = <String, Size>{
  'small phone 320x568': Size(320, 568),
  'phone 360x640': Size(360, 640),
  'large phone 412x915': Size(412, 915),
  'tablet 800x1280': Size(800, 1280),
  'landscape 1024x600': Size(1024, 600),
};

/// Sets the test window to [size] logical pixels, optionally with an on-screen keyboard [keyboard]
/// logical pixels tall, and puts everything back when the test ends (so no other test inherits it).
void useViewport(WidgetTester tester, Size size, {double devicePixelRatio = 2.0, double keyboard = 0}) {
  addTearDown(tester.view.reset);
  tester.view.devicePixelRatio = devicePixelRatio;
  tester.view.physicalSize = size * devicePixelRatio;
  if (keyboard > 0) tester.view.viewInsets = FakeViewPadding(bottom: keyboard * devicePixelRatio);
}

/// A real phone or tablet (NEXT-TASKS N23): its screen in logical pixels, the parts the system keeps for
/// itself (status bar, notch or Dynamic Island, the iPhone home bar, Android's navigation bar: what
/// `SafeArea` and `MediaQuery.padding` see), its pixel ratio, and the platform it runs.
class Device {
  const Device(
    this.name,
    this.size, {
    this.top = 0,
    this.bottom = 0,
    this.left = 0,
    this.right = 0,
    this.ratio = 3,
    this.platform = TargetPlatform.android,
    this.keyboard = 0,
  });

  final String name;
  final Size size;
  final double top;
  final double bottom;
  final double left;
  final double right;
  final double ratio;
  final TargetPlatform platform;

  /// The on-screen keyboard's height in portrait (suggestions bar included); 0 where no keyboard run.
  final double keyboard;

  /// The screen minus the system's parts, and minus the keyboard when it is up (the home bar's space
  /// is under the keyboard then).
  Rect safe({double keyboard = 0}) =>
      Rect.fromLTRB(left, top, size.width - right, size.height - (keyboard > 0 ? keyboard : bottom));

  @override
  String toString() => name;
}

/// The phones and tablets every screen is checked on (N23): small and large iPhones (notch, Dynamic
/// Island, home bar), an iPhone on its side, iPads, and Android phones from a small one with buttons to
/// a foldable and a tablet. Sizes and insets as the devices report them.
const devices = <Device>[
  Device('iPhone SE', Size(375, 667), top: 20, ratio: 2, platform: TargetPlatform.iOS, keyboard: 260),
  Device('iPhone 13 mini', Size(375, 812), top: 50, bottom: 34, platform: TargetPlatform.iOS),
  Device('iPhone 15', Size(393, 852), top: 59, bottom: 34, platform: TargetPlatform.iOS, keyboard: 336),
  Device('iPhone 15 Pro Max', Size(430, 932), top: 59, bottom: 34, platform: TargetPlatform.iOS),
  Device('iPhone 15 on its side', Size(852, 393), left: 59, right: 59, bottom: 21, platform: TargetPlatform.iOS),
  Device('iPad mini', Size(744, 1133), top: 24, bottom: 20, ratio: 2, platform: TargetPlatform.iOS),
  Device('iPad Pro 11 on its side', Size(1194, 834), top: 24, bottom: 20, ratio: 2, platform: TargetPlatform.iOS),
  Device('Galaxy A05 (small, with buttons)', Size(360, 800), top: 24, bottom: 48, ratio: 2, keyboard: 280),
  Device('Galaxy A57 (Adel\'s)', Size(384, 832), top: 32, bottom: 48, ratio: 2.8125),
  Device('Pixel 8 (gestures)', Size(412, 915), top: 24, bottom: 24, ratio: 2.625),
  Device('Galaxy Z Fold, open', Size(674, 810), top: 24, bottom: 24, ratio: 2.6875),
  Device('Android tablet', Size(800, 1280), top: 24, bottom: 48, ratio: 2),
];

/// Makes the test window [device]: its size, pixel ratio and system insets, with the keyboard
/// [keyboard] logical pixels tall when it is up. Put back when the test ends. The platform comes from
/// the test's `variant` ([deviceVariant]).
void useDevice(WidgetTester tester, Device device, {double keyboard = 0}) {
  addTearDown(tester.view.reset);
  final r = device.ratio;
  tester.view.devicePixelRatio = r;
  tester.view.physicalSize = device.size * r;
  final insets = FakeViewPadding(left: device.left * r, top: device.top * r, right: device.right * r, bottom: device.bottom * r);
  tester.view.viewPadding = insets;
  // With the keyboard up the home bar sits under it, so the screen keeps no padding at the bottom.
  tester.view.padding = keyboard > 0
      ? FakeViewPadding(left: device.left * r, top: device.top * r, right: device.right * r)
      : insets;
  if (keyboard > 0) tester.view.viewInsets = FakeViewPadding(bottom: keyboard * r);
}

/// Runs a device's test as its platform (scrolling, page transitions and the theme follow it).
TargetPlatformVariant deviceVariant(Device device) => TargetPlatformVariant.only(device.platform);

/// Stands in for the phone's notifications: records what is scheduled, answers the permission dialog
/// with [allow], and lets a test "tap" a notification with [tap].
class FakeNotifier implements Notifier {
  FakeNotifier({this.allow = true, this.launch});

  bool allow;

  /// The payload of a notification that started the app.
  String? launch;

  int permissionRequests = 0;

  /// What the phone's settings say now; null: the phone cannot tell.
  bool? enabled;

  /// id -> what is scheduled under it now.
  final Map<int, ScheduledReminder> scheduled = {};
  void Function(String payload)? _onTap;

  @override
  bool get supported => true;

  @override
  Future<void> init({required void Function(String payload) onTap}) async => _onTap = onTap;

  @override
  Future<String?> launchPayload() async => launch;

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return allow;
  }

  @override
  Future<bool?> notificationsEnabled() async => enabled;

  @override
  Future<void> scheduleWeekly({
    required int id,
    required String channel,
    required String title,
    required String body,
    required int weekday,
    required int hour,
    required int minute,
    required String payload,
    DateTime? from,
  }) async =>
      scheduled[id] = ScheduledReminder(channel, title, body, weekday, hour, minute, payload, from: from);

  @override
  Future<void> scheduleOnce({
    required int id,
    required String channel,
    required String title,
    required String body,
    required DateTime at,
    required String payload,
  }) async =>
      scheduled[id] = ScheduledReminder(channel, title, body, at.weekday, at.hour, at.minute, payload, at: at);

  /// What was shown at once (a broadcast that arrived while the app was open).
  final List<ScheduledReminder> shown = [];

  @override
  Future<void> show({
    required int id,
    required String channel,
    required String title,
    required String body,
    required String payload,
  }) async =>
      shown.add(ScheduledReminder(channel, title, body, 0, 0, 0, payload));

  @override
  Future<void> cancel(Iterable<int> ids) async => ids.forEach(scheduled.remove);

  /// The user taps a notification with this payload while the app runs.
  void tap(String payload) => _onTap!(payload);

  /// What is scheduled on one channel: "daily" or "suggest".
  Iterable<ScheduledReminder> of(String channel) => scheduled.values.where((r) => r.channel == channel);
}

class ScheduledReminder {
  const ScheduledReminder(this.channel, this.title, this.body, this.weekday, this.hour, this.minute, this.payload,
      {this.at, this.from});

  final String channel;
  final String title;
  final String body;
  final int weekday;
  final int hour;
  final int minute;
  final String payload;

  /// A planned day (shown once): its date and time. Null for a weekly one.
  final DateTime? at;

  /// A weekly one that starts only after the planned days.
  final DateTime? from;
}

/// The server's GET /api/v1/reminders answer.
Map<String, dynamic> remindersJson({
  bool daily = true,
  String dailyTime = '20:00',
  List<int> dailyDays = const [1, 2, 3, 4, 5, 6, 7],
  String? babSlug = 'tazkiya',
  bool suggest = true,
  String suggestTime = '21:00',
  List<int> suggestDays = const [2, 5],
  bool byLength = true,
  List<int> mediumDays = const [2],
  List<int> longDays = const [5],
}) =>
    {
      'daily': {
        'enabled': daily, 'title': 'دقيقة لقلبك', 'body': 'مقطع اليوم من باب تزكية النفس في انتظارك',
        'time': dailyTime, 'days': dailyDays, 'babSlug': babSlug,
      },
      'suggest': {
        'enabled': suggest, 'title': 'شاركنا مقطعًا نفعك', 'body': 'شفت مقطع عجبك؟ اقترحه علشان يوصل لغيرك',
        'time': suggestTime, 'days': suggestDays, 'babSlug': null,
      },
      'dailyLengths': {
        'enabled': byLength, 'mediumDays': mediumDays, 'longDays': longDays,
        'shortBody': 'مقطع قصير لليوم من باب تزكية النفس في انتظارك',
        'mediumBody': 'منتصف الأسبوع: مقطع متوسط من باب تزكية النفس في انتظارك',
        'longBody': 'يوم الجمعة: مقطع طويل من باب تزكية النفس تختم به أسبوعك',
      },
    };

// ---------------------------------------------------------------- The review flow (doc 39)

/// A suggestion as the server sends it to the admin.
Map<String, dynamic> submissionJson(
  int id, {
  String userName = 'سارة',
  String? url = 'https://youtu.be/dQw4w9WgXcQ',
  String? audioUrl,
  int? babId = 1,
  String babName = 'باب الرجاء',
  int? startSec,
  int? endSec,
  String? length,
  String? reason = 'أعاد لي الأمل',
  String status = 'pending',
  String? reviewNote,
  int version = 1,
  String? editedAt,
}) =>
    {
      'id': id, 'userId': 2, 'userName': userName, 'url': url, 'audioUrl': audioUrl,
      'videoKey': url == null ? null : 'youtube:dQw4w9WgXcQ',
      'audioKey': audioUrl == null ? null : 'soundcloud:$audioUrl',
      'babId': babId, 'babName': babName, 'startSec': startSec, 'endSec': endSec, 'length': length,
      'reason': reason, 'status': status, 'createdAt': '2026-12-02T18:00:00Z',
      'expiresAt': DateTime.now().toUtc().add(const Duration(days: 6, hours: 1)).toIso8601String(),
      'reviewedBy': null, 'reviewedAt': null, 'reviewNote': reviewNote, 'clipId': null,
      'version': version, 'editedAt': editedAt,
    };

/// Answers the review list and one suggestion's review page: [submissions] newest first; the page of each with
/// [existingClips]; the abwab (one per suggestion's bab, so it is ticked); a link's details for «جلب بيانات الرابط».
void onReview(FakeBackend backend, List<Map<String, dynamic>> submissions,
    {List<Map<String, dynamic>> existingClips = const [], String status = 'pending'}) {
  backend.on('GET /api/v1/admin/submissions/list', [
    for (final s in submissions) {'submission': s, 'picture': null, 'sameLinkCount': 1},
  ]);
  for (final s in submissions) {
    backend.on('GET /api/v1/admin/submissions/${s['id']}',
        {'submission': s, 'picture': null, 'sameLinkCount': 1, 'existingClips': existingClips});
  }
  backend.on('GET /api/v1/admin/babs', [
    for (final s in submissions)
      if (s['babId'] != null)
        {'id': s['babId'], 'slug': 'bab${s['babId']}', 'name': s['babName'], 'description': null, 'sortOrder': 0,
          'published': true, 'clipCount': 1},
  ]);
}

/// Opens the review list and taps the suggestion with [reason] (or the first row): its review page.
Future<void> openReview(WidgetTester tester, String text) async {
  await reveal(tester, find.text(text).first);
  await tester.tap(find.text(text).first);
  await tester.pumpAndSettle();
}
