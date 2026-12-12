import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subul/features/account/account_screen.dart';
import 'package:subul/features/admin/admin_bab_screen.dart';
import 'package:subul/features/admin/clip_editor_screen.dart';
import 'package:subul/features/admin/broadcast_screen.dart';
import 'package:subul/features/admin/dashboard_screen.dart';
import 'package:subul/features/admin/import/import_screen.dart';
import 'package:subul/features/admin/review_item_screen.dart';
import 'package:subul/features/admin/review_screen.dart';
import 'package:subul/features/admin/sources_screen.dart';
import 'package:subul/features/bab/bab_screen.dart';
import 'package:subul/features/clip/clip_screen.dart';
import 'package:subul/features/suggestions/my_suggestions_screen.dart';
import 'package:subul/features/abwab/abwab_screen.dart';
import 'package:subul/models/models.dart';
import 'package:subul/notifications/reminders_screen.dart';

import 'helpers.dart';

/// Task 5: every user and admin screen and dialog (home and the suggest form are in layout_test.dart)
/// on each supported screen size, at three font sizes, and with the keyboard up wherever there is
/// text to type. Each run fails on any overflow and checks that every primary action can be
/// scrolled to, sits inside the visible screen (above the keyboard) and is not covered.

// ---------- Realistic, long Arabic data ----------

const _longBab = 'باب التوبة والرجوع إلى الله بعد الذنوب';
const _longText = 'دروس قصيرة عن معنى التوبة وشروطها وكيف يبدأ الإنسان من جديد مهما طال الطريق وتعددت العثرات';
const _longTitle = 'حين يطول البلاء ويضيق الصدر: كيف تصبر وتحتسب وتبقى على الطريق';
const _longSource = 'بودكاست وعي مع الشيخ والضيوف في حلقات أسبوعية طويلة';

Map<String, dynamic> _clip(int id, {String platform = 'youtube', int start = 2465, int? end = 2895}) => {
      'id': id,
      'title': '$_longTitle ($id)',
      'summary': _longText,
      'startSec': start,
      'endSec': end,
      'openUrl': platform == 'youtube'
          ? 'https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=${start}s'
          : 'https://facebook.com/watch?v=$id',
      'opensAtStart': platform == 'youtube',
      'video': {
        'id': id, 'platform': platform, 'title': 'الحلقة $id: $_longTitle', 'channelTitle': null,
        'durationSec': 3600, 'thumbnailUrl': null,
      },
      'source': {'id': 1, 'name': _longSource},
    };

Map<String, dynamic> _adminBab(int id, String name, {bool published = true, int clips = 3, String? description}) =>
    {'id': id, 'slug': 'bab-$id', 'name': name, 'description': description, 'sortOrder': id, 'published': published,
      'clipCount': clips};

final _adminBabs = [
  _adminBab(1, _longBab, description: _longText),
  _adminBab(2, 'باب الصبر', published: false, clips: 0),
  _adminBab(3, 'باب الشكر والرضا بما قسم الله', clips: 12),
];

List<Map<String, dynamic>> _babItems() => [
      for (final id in [10, 11, 12]) {'clip': _clip(id), 'sortKey': id * 1000, 'published': id != 11},
    ];

final _sources = [
  {'id': 1, 'name': _longSource, 'url': 'https://www.youtube.com/@waey-podcast-official-channel', 'imageUrl': null,
    'description': _longText},
  {'id': 2, 'name': 'دروس المسجد', 'url': null, 'imageUrl': null, 'description': null},
];

Map<String, dynamic> _submission(int id, {String status = 'pending'}) => {
      'id': id, 'userId': 2, 'userName': 'عبد الرحمن بن محمد العتيبي', 'url': 'https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=2465s',
      'videoKey': 'youtube:dQw4w9WgXcQ', 'babId': 1, 'babName': _longBab, 'startSec': 2465, 'endSec': 2895,
      'reason': 'هذا الجزء أعاد لي الأمل بعد فترة صعبة، ويشرح بوضوح كيف يرجع الإنسان إلى ربه مهما ابتعد. $_longText',
      'status': status, 'createdAt': '2026-12-02T18:00:00Z', 'expiresAt': '2026-12-09T18:00:00Z',
      'reviewNote': status == 'rejected' ? 'المقطع مكرر مع مقطع موجود في الباب نفسه، شكرًا لاقتراحك.' : null,
      'clipId': null,
    };

final _reviewQueue = [
  {
    'videoKey': 'youtube:dQw4w9WgXcQ', 'count': 2, 'earliestExpiresAt': '2026-12-09T18:00:00Z',
    'existingClips': [
      // Long abwab names and «مخفي» at large text (doc 41: the rows compared before deciding).
    {'videoKey': 'youtube:dQw4w9WgXcQ', 'clipId': 10, 'title': _longTitle, 'startSec': 2040, 'endSec': 2460,
      'published': false, 'babs': ['الرجاء وحسن الظن بالله', 'التوكل واليقين', 'الاستقامة والثبات'], 'durationSec': 3900},
    ],
    'items': [_submission(7), _submission(8)],
  },
];

/// The review list (doc 39): one row each, newest first, with the picture and how many share the link.
final _reviewRows = [
  {'submission': _submission(8), 'picture': null, 'sameLinkCount': 2},
  {'submission': _submission(7), 'picture': null, 'sameLinkCount': 2},
];

/// One suggestion opened for review.
final _reviewItem = {
  'submission': _submission(7),
  'picture': null,
  'sameLinkCount': 2,
  'existingClips': [
    // Long abwab names and «مخفي» at large text (doc 41: the rows compared before deciding).
    {'videoKey': 'youtube:dQw4w9WgXcQ', 'clipId': 10, 'title': _longTitle, 'startSec': 2040, 'endSec': 2460,
      'published': false, 'babs': ['الرجاء وحسن الظن بالله', 'التوكل واليقين', 'الاستقامة والثبات'], 'durationSec': 3900},
  ],
};

const _importPaste = 'الباب\tالرابط\tالعنوان\tالمصدر\n'
    '$_longBab\thttps://youtu.be/dQw4w9WgXcQ?t=75\t$_longTitle\t$_longSource\n'
    'باب الصبر\thttps://youtu.be/abcdefghijk\tثانية\t\n'
    'باب غير موجود في القائمة\thttps://youtu.be/c\tثالثة\t\n';

// ---------- The cases ----------

void _noop() {}

class _Case {
  const _Case(
    this.name, {
    required this.build,
    this.routes = const {},
    this.signedIn = false,
    this.admin = false,
    this.open,
    this.actions = const [],
    this.fields = const {},
    this.reminders = false,
    this.phoneAllows = true,
  });

  final String name;
  final Widget Function() build;

  /// "METHOD /path" -> JSON answer.
  final Map<String, Object?> routes;
  final bool signedIn;
  final bool admin;

  /// Brings the screen into the state under test, e.g. opens a dialog.
  final Future<void> Function(WidgetTester tester)? open;

  /// Texts or tooltips of the primary actions; each must be reachable and fully visible.
  final List<String> actions;

  /// Field label -> text to type. Cases with fields also run with the keyboard up.
  final Map<String, String> fields;

  /// With [reminders]: whether the phone allows notifications when first asked.
  final bool phoneAllows;

  /// Runs with the phone reminders on (a fake notifier), like the real app.
  final bool reminders;
}

/// A button's text or an icon button's tooltip.
Finder _action(String label) => find.byWidgetPredicate(
    (w) => (w is Text && w.data == label) || (w is Tooltip && w.message == label),
    description: '"$label"');

/// Brings the first (or last) widget [finder] matches into view: walks each vertical list from its
/// top until the widget is built (lists build lazily; a wide screen has two side by side), then lets
/// ensureVisible scroll every list around it. Returns that one widget's finder.
Future<Finder> _reach(WidgetTester tester, Finder finder, {bool first = false}) async {
  for (var i = 0; finder.evaluate().isEmpty && i < find.byType(Scrollable).evaluate().length; i++) {
    final position = tester.state<ScrollableState>(find.byType(Scrollable).at(i)).position;
    if (position.axis != Axis.vertical) continue;
    position.jumpTo(position.minScrollExtent);
    await tester.pump();
    while (finder.evaluate().isEmpty && position.pixels < position.maxScrollExtent) {
      position.jumpTo((position.pixels + 200).clamp(position.minScrollExtent, position.maxScrollExtent));
      await tester.pump();
    }
  }
  expect(finder, findsWidgets, reason: 'never shown, even after scrolling to the end');
  final one = first ? finder.first : finder.last;
  await tester.ensureVisible(one);
  await tester.pumpAndSettle();
  return one;
}

/// `ensureVisible` puts a widget at the very top of its list, which on a real phone is under the status
/// bar or the notch: a person scrolls only as far as needed. So scroll the list it is in until the
/// widget is inside [safe], as far as the list allows. If even the list's start or end leaves it under
/// a bar (no room kept for the bar), the check after this fails, as it should.
Future<void> _intoSafeArea(WidgetTester tester, Finder widget, Rect safe) async {
  for (final element in find.ancestor(of: widget, matching: find.byType(Scrollable)).evaluate()) {
    final scrollable = element.widget as Scrollable;
    if (scrollable.axis != Axis.vertical) continue;
    final position = (element as StatefulElement).state is ScrollableState
        ? (element.state as ScrollableState).position
        : null;
    if (position == null) continue;
    final rect = tester.getRect(widget);
    // In a reversed list, more scroll moves the content down instead of up.
    final sign = scrollable.axisDirection == AxisDirection.up ? -1.0 : 1.0;
    double? by;
    if (rect.top < safe.top) by = rect.top - safe.top - 8;
    if (rect.bottom > safe.bottom && rect.height <= safe.height) by = rect.bottom - safe.bottom + 8;
    if (by == null) return;
    position.jumpTo((position.pixels + sign * by).clamp(position.minScrollExtent, position.maxScrollExtent));
    await tester.pumpAndSettle();
    return;
  }
}

Future<void> _tapAction(WidgetTester tester, String label, {bool first = false}) async {
  final one = await _reach(tester, _action(label), first: first);
  await tester.tap(one);
  await tester.pumpAndSettle();
}

/// Fails on any error since the last check (an overflow is one).
void _expectNoError(WidgetTester tester, String when) {
  final error = tester.takeException();
  expect(error, isNull, reason: when);
}

final _cases = <_Case>[
  // End users
  _Case(
    'bab clips',
    // Short and long clips: the filter chips show too.
    build: () => BabScreen(bab: Bab.fromJson(babJson(1, 'tawba', _longBab, clips: 3, short: 1, description: _longText))),
    routes: {
      'GET /api/v1/babs/tawba/clips': {
        'bab': babJson(1, 'tawba', _longBab, clips: 3, short: 1, description: _longText),
        'items': [_clip(1), _clip(2), _clip(3)],
        'nextCursor': null,
      },
    },
    actions: ['اقترح مقطعًا لهذا الباب', 'قصيرة 1'],
  ),
  _Case(
    'clip detail (a site that opens at the start)',
    build: () => ClipScreen(
      bab: Bab.fromJson(babJson(1, 'tawba', _longBab, clips: 2)),
      clips: [Clip.fromJson(_clip(1, platform: 'facebook')), Clip.fromJson(_clip(2))],
      index: 0,
    ),
    actions: ['شاهد الفيديو', 'اقترح مقطعًا', 'المقطع التالي'],
  ),
  _Case(
    'clip detail (admin, a clip they hid)',
    build: () => ClipScreen(
      bab: Bab.fromJson(babJson(1, 'tawba', _longBab, clips: 2)),
      clips: [Clip.fromJson(_clip(1)), Clip.fromJson(_clip(2))],
      index: 0,
      hidden: {1},
    ),
    signedIn: true,
    admin: true,
    actions: ['إظهار المقطع للمستخدمين', 'إظهاره للمستخدمين', 'اقترح مقطعًا', 'المقطع التالي'],
  ),
  _Case(
    'sign-in',
    build: () => const Scaffold(body: AccountScreen()),
    actions: ['المتابعة بحساب Google', 'المتابعة بحساب Apple', 'دخول تجريبي', 'دخول كمشرف'],
    fields: {'الاسم': 'عبد الرحمن بن محمد'},
  ),
  _Case(
    'account (admin)',
    build: () => const Scaffold(body: AccountScreen()),
    signedIn: true,
    admin: true,
    actions: ['لوحة التحكم', 'مراجعة الاقتراحات', 'تسجيل الخروج', 'حذف الحساب'],
  ),
  _Case(
    'delete-account dialog',
    build: () => const Scaffold(body: AccountScreen()),
    signedIn: true,
    open: (tester) => _tapAction(tester, 'حذف الحساب'),
    actions: ['احذف حسابي', 'إلغاء'],
  ),
  _Case(
    'my suggestions',
    build: () => const Scaffold(body: MySuggestionsScreen()),
    signedIn: true,
    routes: {
      'GET /api/v1/me/submissions': {
        'items': [_submission(1), _submission(2, status: 'rejected'), _submission(3, status: 'accepted')],
        'nextCursor': null,
      },
    },
  ),

  _Case(
    'home with the reminder card (the phone refused at first open)',
    build: () => const AbwabScreen(onAccount: _noop),
    reminders: true,
    phoneAllows: false,
    routes: {
      'GET /api/v1/reminders': remindersJson(),
      'GET /api/v1/babs': [babJson(1, 'tawba', _longBab, clips: 3, description: _longText)],
    },
    actions: ['التذكيرات', 'نعم، ذكّرني', 'ليس الآن', _longBab],
  ),
  _Case(
    'reminders screen (both on)',
    build: () => const RemindersScreen(),
    reminders: true,
    routes: {'GET /api/v1/reminders': remindersJson()},
    actions: ['مقطع اليوم', 'كل يوم · 8:00 م', 'اقتراح مقطع', 'الثلاثاء والجمعة · 9:00 م'],
  ),

  // Admin
  _Case(
    'admin dashboard',
    build: () => const AdminDashboardScreen(),
    signedIn: true,
    admin: true,
    routes: {'GET /api/v1/admin/babs': _adminBabs, 'GET /api/v1/admin/submissions': _reviewQueue},
    actions: ['استيراد', 'المصادر', 'تحديث', 'باب جديد', 'اقتراحات تنتظر المراجعة', _longBab],
  ),
  _Case(
    'admin dashboard: a bab opened (side panel when wide, own screen on phones)',
    build: () => const AdminDashboardScreen(),
    signedIn: true,
    admin: true,
    routes: {
      'GET /api/v1/admin/babs': _adminBabs,
      'GET /api/v1/admin/submissions': _reviewQueue,
      'GET /api/v1/admin/babs/1/clips': _babItems(),
    },
    open: (tester) => _tapAction(tester, _longBab, first: true),
    actions: ['أضف مقطعًا', 'تعديل الباب', '$_longTitle (12)'],
  ),
  _Case(
    'new bab dialog',
    build: () => const AdminDashboardScreen(),
    signedIn: true,
    admin: true,
    routes: {'GET /api/v1/admin/babs': _adminBabs, 'GET /api/v1/admin/submissions': []},
    open: (tester) => _tapAction(tester, 'باب جديد'),
    actions: ['حفظ', 'إلغاء'],
    fields: {
      'الاسم': _longBab,
      'المعرّف في الروابط': 'tawba-wa-rujoo',
      'وصف قصير (اختياري)': _longText,
      'الترتيب في الصفحة الرئيسية': '12',
    },
  ),
  _Case(
    'admin bab (clips to reorder)',
    build: () => AdminBabScreen(bab: AdminBab.fromJson(_adminBab(1, _longBab, description: _longText))),
    signedIn: true,
    admin: true,
    routes: {'GET /api/v1/admin/babs/1/clips': _babItems()},
    actions: ['أضف مقطعًا', 'تعديل الباب', '$_longTitle (12)'],
  ),
  _Case(
    'admin bab (empty, can be deleted)',
    build: () => AdminBabScreen(bab: AdminBab.fromJson(_adminBab(2, _longBab, published: false, clips: 0))),
    signedIn: true,
    admin: true,
    routes: {'GET /api/v1/admin/babs/2/clips': []},
    actions: ['أضف مقطعًا', 'تعديل الباب', 'حذف هذا الباب'],
  ),
  _Case(
    'clip editor (new clip)',
    build: () => const ClipEditorScreen(babId: 1),
    signedIn: true,
    admin: true,
    routes: {'GET /api/v1/admin/babs': _adminBabs, 'GET /api/v1/sources': _sources},
    actions: ['جلب', 'أضف المقطع'],
    fields: {
      'رابط الفيديو': 'https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=2465s',
      'عنوان المقطع': _longTitle,
      'ملخص قصير (اختياري)': _longText,
      'من': '41:05',
      'إلى (اختياري)': '48:15',
    },
  ),
  _Case(
    'clip editor (existing clip)',
    build: () => const ClipEditorScreen(clipId: 9),
    signedIn: true,
    admin: true,
    routes: {
      'GET /api/v1/admin/babs': _adminBabs,
      'GET /api/v1/admin/clips/9': {'clip': _clip(9), 'published': true, 'babIds': [1, 3]},
    },
    actions: ['حذف المقطع', 'حفظ'],
    fields: {'عنوان المقطع': _longTitle, 'ملخص قصير (اختياري)': _longText, 'من': '41:05', 'إلى (اختياري)': '48:15'},
  ),
  _Case(
    'review queue',
    build: () => const ReviewScreen(),
    signedIn: true,
    admin: true,
    routes: {'GET /api/v1/admin/submissions/list': _reviewRows},
    actions: ['قيد المراجعة', 'انتهت'],
  ),
  _Case(
    'review form',
    build: () => const ReviewItemScreen(submissionId: 7),
    signedIn: true,
    admin: true,
    routes: {'GET /api/v1/admin/submissions/7': _reviewItem, 'GET /api/v1/admin/babs': _adminBabs},
    actions: ['1. أضِفه إلى: $_longTitle', 'أضِفه إلى مقطع آخر…', 'افتح الرابط', 'جلب بيانات الرابط', 'قبول', 'رفض'],
    fields: {'عنوان المقطع': _longTitle, 'من': '41:05'},
  ),
  _Case(
    'reject dialog',
    build: () => const ReviewItemScreen(submissionId: 7),
    signedIn: true,
    admin: true,
    routes: {'GET /api/v1/admin/submissions/7': _reviewItem, 'GET /api/v1/admin/babs': _adminBabs},
    open: (tester) => _tapAction(tester, 'رفض', first: true),
    actions: ['إلغاء'],
    fields: {'ملاحظة للمستخدم (اختيارية)': 'المقطع مكرر مع مقطع موجود في الباب نفسه، شكرًا لاقتراحك. $_longText'},
  ),
  _Case(
    'broadcast (N18)',
    build: () => const BroadcastScreen(),
    signedIn: true,
    admin: true,
    routes: {
      'GET /api/v1/admin/broadcasts': [
        {
          'id': 3, 'title': 'مقطع مهم عن التوبة في ليلة الجمعة', 'body': 'شاهدوه الليلة، ففيه كلام يمسّ القلب عن الرجوع إلى الله.',
          'clipId': 11, 'clipTitle': 'إزاي تسيبها على ربنا وتطمن', 'sentAt': '2026-12-10T10:00:00Z', 'pushed': false,
          'pushError': 'Push is not set up on this server (app.push)',
        },
      ],
    },
    actions: ['يفتح مقطعًا (اختياري)', 'أرسل للجميع'],
  ),
  _Case(
    'sources',
    build: () => const SourcesScreen(),
    signedIn: true,
    admin: true,
    routes: {'GET /api/v1/sources': _sources},
    actions: ['مصدر جديد', 'حذف $_longSource', 'حذف دروس المسجد'],
  ),
  _Case(
    'source dialog',
    build: () => const SourcesScreen(),
    signedIn: true,
    admin: true,
    routes: {'GET /api/v1/sources': _sources},
    open: (tester) => _tapAction(tester, 'مصدر جديد', first: true),
    actions: ['حفظ', 'إلغاء'],
    fields: {
      'الاسم': _longSource,
      'رابط القناة أو البرنامج (اختياري)': 'https://www.youtube.com/@waey-podcast-official-channel',
      'رابط الشعار (اختياري)': 'https://example.com/logo.png',
      'وصف قصير (اختياري)': _longText,
    },
  ),
  _Case(
    'import: paste',
    build: () => const ImportScreen(),
    signedIn: true,
    admin: true,
    actions: ['معاينة', 'ضع مثالًا'],
    fields: {'الصفوف': _importPaste},
  ),
  _Case(
    'import: preview',
    build: () => const ImportScreen(),
    signedIn: true,
    admin: true,
    routes: {'GET /api/v1/admin/babs': _adminBabs, 'GET /api/v1/sources': _sources},
    open: (tester) async {
      final field = await _reach(tester, find.byType(TextField));
      await tester.enterText(field, _importPaste);
      await tester.pumpAndSettle(); // let the field finish scrolling its caret into view first
      await _tapAction(tester, 'معاينة');
      expect(find.text('انشر المقاطع مباشرة'), findsOneWidget, reason: 'the preview did not open');
    },
    actions: ['انشر المقاطع مباشرة', 'فيديو طويل', 'عدّل الصفوف'],
  ),
];

// ---------- The runs ----------

const _scales = [1.0, 1.3, 2.0];

/// Screen sizes and keyboard heights for the typing runs.
const _keyboards = <String, (Size, double)>{
  'small phone 320x568': (Size(320, 568), 300),
  'phone 360x640': (Size(360, 640), 300),
  'landscape 1024x600': (Size(1024, 600), 250),
};

Future<void> _check(WidgetTester tester, _Case c, Size screen, double scale,
    {double keyboard = 0, ThemeMode themeMode = ThemeMode.light, Device? device}) async {
  if (device != null) {
    useDevice(tester, device, keyboard: keyboard);
  } else {
    useViewport(tester, screen, keyboard: keyboard);
  }
  final backend = FakeBackend();
  c.routes.forEach(backend.on);
  final session = c.signedIn ? await signedInSession(admin: c.admin) : null;
  await tester.pumpWidget(wrap(c.build(),
      backend: backend,
      session: session,
      textScale: scale,
      notifier: c.reminders ? FakeNotifier(allow: c.phoneAllows) : null,
      themeMode: themeMode));
  await tester.pumpAndSettle();
  _expectNoError(tester, 'on first layout');
  if (themeMode == ThemeMode.dark) {
    expect(Theme.of(tester.element(find.byType(Navigator).first)).brightness, Brightness.dark);
  }
  if (c.open != null) {
    await c.open!(tester);
    _expectNoError(tester, 'after opening');
  }

  for (final MapEntry(key: label, value: text) in c.fields.entries) {
    final field = await _reach(tester, find.widgetWithText(TextField, label));
    await tester.enterText(field, text);
    await tester.pumpAndSettle();
    _expectNoError(tester, 'typing into "$label"');
  }

  // On a real device: only the part the notch, the bars and the home bar leave clear.
  final visible = device?.safe(keyboard: keyboard) ?? Rect.fromLTWH(0, 0, screen.width, screen.height - keyboard);
  for (final label in c.actions) {
    final action = await _reach(tester, _action(label));
    if (device != null) await _intoSafeArea(tester, action, visible);
    _expectNoError(tester, 'scrolling to "$label"');
    final rect = tester.getRect(action);
    // The room it can be shown in: the list around it (e.g. a dialog's body), within the screen.
    var room = visible;
    for (final element in find.ancestor(of: action, matching: find.byType(Scrollable)).evaluate()) {
      if ((element.widget as Scrollable).axis != Axis.vertical) continue;
      room = tester.getRect(find.byElementPredicate((e) => identical(e, element))).intersect(visible);
      break;
    }
    // Whole on screen; a text taller than its list (a long label at large text) at least starts in view.
    final fits = rect.height <= room.height + 1.5
        ? rect.top >= visible.top - 1.5 && rect.bottom <= visible.bottom + 1.5
        : rect.top >= room.top - 1.5 && rect.top < visible.bottom;
    expect(fits && rect.left >= visible.left - 1.5 && rect.right <= visible.right + 1.5, isTrue,
        reason: '"$label" at $rect is not inside the visible screen $visible');
    // A tap on its visible part (inside its list, e.g. not behind a dialog's buttons) reaches it.
    final shown = rect.intersect(room);
    final hits = tester.hitTestOnBinding(shown.center).path.map((entry) => entry.target);
    expect(hits, contains(tester.renderObject(action)), reason: '"$label" is covered by something else');
  }
}

void main() {
  for (final c in _cases) {
    group(c.name, () {
      for (final MapEntry(key: name, value: size) in viewports.entries) {
        for (final scale in _scales) {
          testWidgets('fits on $name at text x$scale', (tester) => _check(tester, c, size, scale));
        }
      }
      // Dark mode: same layout, other colors; one run per screen catches a dark-only failure.
      testWidgets('fits in dark mode on phone 360x640 at text x1.3',
          (tester) => _check(tester, c, viewports['phone 360x640']!, 1.3, themeMode: ThemeMode.dark));
      if (c.fields.isNotEmpty) {
        for (final MapEntry(key: name, value: (size, keyboard)) in _keyboards.entries) {
          for (final scale in _scales) {
            testWidgets('with the keyboard up on $name at text x$scale',
                (tester) => _check(tester, c, size, scale, keyboard: keyboard));
          }
        }
      }
      // Real phones and tablets, Android and iOS (N23): their notch, bars and home bar, as that platform.
      for (final device in devices) {
        for (final scale in _deviceScales) {
          testWidgets('fits on $device at text x$scale',
              (tester) => _check(tester, c, device.size, scale, device: device),
              variant: deviceVariant(device));
        }
        if (c.fields.isNotEmpty && device.keyboard > 0) {
          testWidgets('with the keyboard up on $device',
              (tester) => _check(tester, c, device.size, 1.0, device: device, keyboard: device.keyboard),
              variant: deviceVariant(device));
        }
      }
    });
  }
}

/// The text sizes for the device runs: the usual one and a step larger (x2.0 runs on the sizes above).
const _deviceScales = [1.0, 1.3];
