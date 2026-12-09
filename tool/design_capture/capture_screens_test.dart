// Screenshots of every screen, for design reviews: the real widgets, real fonts and realistic Arabic data,
// at phone size and at a wide (web/desktop) size. Not part of the test suite (it lives in tool/).
//
//   tool\design_capture\capture.bat   (or: flutter test tool/design_capture --dart-define=DEV_LOGIN=false)
//
// PNGs go to SUBUL_CAPTURE_DIR (default: design-capture/ in the app folder), named
// <nn>-<screen>-<phone|web>[-dark].png. capture.bat takes both themes.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:subul/app/home_shell.dart';
import 'package:subul/core/session.dart';
import 'package:subul/features/admin/admin_bab_screen.dart';
import 'package:subul/features/admin/admin_search_screen.dart';
import 'package:subul/features/admin/broadcast_screen.dart';
import 'package:subul/features/admin/clip_editor_screen.dart';
import 'package:subul/features/admin/dashboard_screen.dart';
import 'package:subul/features/admin/import/import_screen.dart';
import 'package:subul/features/admin/review_screen.dart';
import 'package:subul/features/admin/sources_screen.dart';
import 'package:subul/features/bab/bab_screen.dart';
import 'package:subul/features/clip/clip_screen.dart';
import 'package:subul/features/suggest/suggest_screen.dart';
import 'package:subul/models/models.dart';
import 'package:subul/notifications/reminders_screen.dart';

import '../../test/helpers.dart';

final _out = Platform.environment['SUBUL_CAPTURE_DIR'] ?? 'design-capture';

/// SUBUL_CAPTURE_THEME=dark draws every screen in the dark theme (file names end in -dark).
final _dark = Platform.environment['SUBUL_CAPTURE_THEME'] == 'dark';
final _frame = GlobalKey();

const _sizes = <String, (Size, double)>{
  'phone': (Size(390, 844), 2.0),
  'web': (Size(1280, 800), 1.25),
};

// ---------- Realistic data ----------

const _abwab = [
  (1, 'tazkiya', 'تزكية النفس', 'لمن يريد أن يُصلح قلبه ويهذّب نفسه', 8),
  (2, 'tawba', 'التوبة', 'للي وقع في ذنب وعايز يرجع لربنا', 12),
  (3, 'sabr', 'الصبر', 'للي عنده ابتلاء أو ضغط ومش قادر يستحمل', 6),
  (4, 'tawakkul', 'التوكل واليقين', 'للي قلقان على رزقه أو مستقبله', 9),
  (5, 'rajaa', 'الرجاء وحسن الظن بالله', 'للي يائس أو حاسس إن ربنا مش هيسامحه', 4),
  (6, 'khushu', 'الخشوع في الصلاة', 'للي بيصلي ومش حاسس بصلاته', 7),
  (7, 'birr', 'بر الوالدين', 'للي عنده مشاكل مع أهله', 5),
  (8, 'istiqama', 'الاستقامة والثبات', 'للي بيبدأ كويس وبعدين بيفتر', 3),
];

List<Map<String, dynamic>> get _babsJson =>
    [for (final b in _abwab) babJson(b.$1, b.$2, b.$3, clips: b.$5, description: b.$4)];

Map<String, dynamic> _clip(int id, String title, String summary,
        {int start = 2040, int? end = 2460, String platform = 'youtube', String source = 'بودكاست وعي'}) =>
    {
      'id': id,
      'title': title,
      'summary': summary,
      'startSec': start,
      'endSec': end,
      'openUrl': platform == 'youtube'
          ? 'https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=${start}s'
          : 'https://www.facebook.com/watch/?v=10155$id',
      'opensAtStart': platform == 'youtube',
      'video': {
        'id': id, 'platform': platform, 'title': 'الحلقة $id من $source', 'channelTitle': source,
        'durationSec': 3900, 'thumbnailUrl': null,
      },
      'source': {'id': 1, 'name': source},
      'length': (end ?? 3900) - start < 480 ? 'short' : 'medium',
      'links': [
        {
          'kind': 'video', 'site': platform,
          'url': platform == 'youtube' ? 'https://www.youtube.com/watch?v=dQw4w9WgXcQ' : 'https://www.facebook.com/watch/?v=10155$id',
          'openUrl': platform == 'youtube'
              ? 'https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=${start}s'
              : 'https://www.facebook.com/watch/?v=10155$id',
          'opensAtStart': platform == 'youtube',
        },
        // The first clip can also be heard on SoundCloud (doc 31).
        if (id == 11)
          {
            'kind': 'audio', 'site': 'soundcloud', 'url': 'https://soundcloud.com/waey/episode-11',
            'openUrl': 'https://soundcloud.com/waey/episode-11#t=34:00', 'opensAtStart': true,
          },
      ],
    };

final _clips = [
  _clip(11, 'إزاي تسيبها على ربنا', 'الفرق بين التوكل والتواكل، ومتى تبذل السبب ثم ترتاح'),
  _clip(12, 'القلب السليم', 'ما معنى سلامة القلب، وكيف نطهّره من الحسد والغل', start: 610, end: 1185),
  _clip(13, 'محاسبة النفس قبل النوم', 'دقائق كل ليلة تراجع فيها يومك بهدوء', start: 95, end: 520,
      platform: 'facebook', source: 'دروس المسجد'),
  _clip(14, 'لماذا نفتر بعد البداية القوية؟', 'أسباب الفتور وطرق العودة بخطوات صغيرة', start: 1500, end: 2010),
  _playlistClip,
];

/// A whole playlist (N17): no times, «قائمة تشغيل» instead of its length.
const _playlistUrl = 'https://www.youtube.com/playlist?list=PLwaey-tazkiya';
final _playlistClip = {
  ..._clip(15, 'سلسلة تزكية النفس كاملة', 'كل حلقات السلسلة بالترتيب'),
  'startSec': 0,
  'endSec': null,
  'length': 'long',
  'openUrl': _playlistUrl,
  'video': {'id': 15, 'platform': 'other', 'title': 'تزكية النفس', 'channelTitle': 'بودكاست وعي', 'durationSec': null,
    'thumbnailUrl': null},
  'links': [
    {'kind': 'video', 'site': 'youtube', 'url': _playlistUrl, 'openUrl': _playlistUrl, 'opensAtStart': true},
  ],
};

Map<String, dynamic> _bab(int i) => _babsJson[i];

Map<String, dynamic> _adminBab(int id, String name, {bool published = true, int clips = 3, String? description}) => {
      'id': id, 'slug': _abwab[id - 1].$2, 'name': name, 'description': description, 'sortOrder': id,
      'published': published, 'clipCount': clips,
    };

final _adminBabs = [
  for (final b in _abwab) _adminBab(b.$1, b.$3, published: b.$1 != 8, clips: b.$5, description: b.$4),
];

String _iso(Duration fromNow) => DateTime.now().toUtc().add(fromNow).toIso8601String();

Map<String, dynamic> _submission(int id, String user, String reason,
        {String status = 'pending', int babId = 1, String? note, int? clipId, int version = 1, String? editedAt,
        int start = 2040, int end = 2460}) =>
    {
      'id': id, 'userId': id + 20, 'userName': user,
      'url': 'https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=2040s', 'videoKey': 'youtube:dQw4w9WgXcQ',
      'babId': babId, 'babName': _abwab[babId - 1].$3, 'startSec': start, 'endSec': end, 'length': 'short', 'reason': reason,
      'status': status, 'createdAt': _iso(const Duration(days: -2)), 'expiresAt': _iso(const Duration(days: 5)),
      'reviewNote': note, 'clipId': clipId, 'audioUrl': null, 'version': version, 'editedAt': editedAt,
    };

final _queue = [
  {
    'videoKey': 'youtube:dQw4w9WgXcQ', 'count': 2, 'earliestExpiresAt': _iso(const Duration(days: 5)),
    'existingClips': [
      {'videoKey': 'youtube:dQw4w9WgXcQ', 'clipId': 11, 'title': 'إزاي تسيبها على ربنا'},
    ],
    'items': [
      _submission(7, 'عبد الرحمن محمد', 'الجزء ده رجّع لي الطمأنينة وأنا قلقان على شغلي، بيشرح التوكل ببساطة.', babId: 4),
      _submission(8, 'سارة أحمد', 'مناسب جدًا لباب التوكل، خصوصًا الدقائق الأخيرة.', babId: 4),
    ],
  },
];

/// The review list (doc 39): one row per suggestion, newest first; one link sent three times, one edited by its sender.
final _reviewItems = [
  _submission(9, 'مريم علي', 'سمعته وأنا في ضيق، فهدّأ قلبي. مناسب لمن ضاقت به الدنيا.', babId: 5,
      editedAt: _iso(const Duration(hours: -3)), version: 2),
  _submission(8, 'سارة أحمد', 'مناسب جدًا لباب التوكل، خصوصًا الدقائق الأخيرة.', babId: 4),
  _submission(7, 'عبد الرحمن محمد', 'الجزء ده رجّع لي الطمأنينة وأنا قلقان على شغلي، بيشرح التوكل ببساطة.', babId: 4),
];

Map<String, Object?> get _reviewRoutes => {
      'GET /api/v1/admin/submissions/list': [
        for (final s in _reviewItems)
          {'submission': s, 'picture': null, 'sameLinkCount': s['id'] == 9 ? 1 : 3},
      ],
      for (final s in _reviewItems)
        'GET /api/v1/admin/submissions/${s['id']}': {
          'submission': s, 'picture': null, 'sameLinkCount': s['id'] == 9 ? 1 : 3,
          'existingClips': s['id'] == 9
              ? const []
              : [
                  // Two clips from this video, for other minutes and abwab (doc 41: compared before deciding).
                  {'videoKey': 'youtube:dQw4w9WgXcQ', 'clipId': 11, 'title': 'إزاي تسيبها على ربنا', 'startSec': 2040,
                    'endSec': 2460, 'published': true, 'babs': ['التوكل واليقين', 'الصبر'], 'durationSec': 3900},
                  {'videoKey': 'youtube:dQw4w9WgXcQ', 'clipId': 14, 'title': 'الرزق بيد الله', 'startSec': 900,
                    'endSec': 1320, 'published': false, 'babs': ['التوكل واليقين'], 'durationSec': 3900},
                ],
        },
      'GET /api/v1/admin/babs': _adminBabs,
    };

/// Opens the review page of suggestion 7 from the list.
Future<void> _openReviewItem(WidgetTester t) => _tap(t, find.textContaining('رجّع لي الطمأنينة'));

final _mySubmissions = [
  _submission(1, 'عادل', 'بيشرح إزاي ترجع لربنا بعد ذنب كبير بأسلوب هادي ومطمئن.', babId: 2),
  _submission(2, 'عادل', 'كلام عن الصبر على المرض نفعني جدًا.', babId: 3, status: 'accepted', clipId: 12,
      note: 'جزاك الله خيرًا، أضفناه للباب.'),
  _submission(3, 'عادل', 'مقطع عن بر الوالدين.', babId: 7, status: 'rejected',
      note: 'المقطع مكرر مع مقطع موجود في الباب نفسه، شكرًا لاقتراحك.'),
];

final _sources = [
  {'id': 1, 'name': 'بودكاست وعي', 'url': 'https://www.youtube.com/@waey', 'imageUrl': null,
    'description': 'حلقات أسبوعية عن القلب والسلوك'},
  {'id': 2, 'name': 'دروس المسجد', 'url': null, 'imageUrl': null, 'description': null},
];

final _adminBabClips = [
  for (final c in _clips) {'clip': c, 'sortKey': (c['id'] as int) * 1000, 'published': c['id'] != 14},
];

const _importPaste = 'الباب\tالرابط\tالعنوان\tالمصدر\n'
    'تزكية النفس\thttps://youtu.be/dQw4w9WgXcQ?t=75\tالقلب السليم\tبودكاست وعي\n'
    'الصبر\thttps://youtu.be/abcdefghijk\tالصبر عند الصدمة الأولى\t\n'
    'باب غير موجود\thttps://youtu.be/c\tمقطع ثالث\t\n';

// ---------- The screens ----------

class _Shot {
  const _Shot(this.name, this.build, {this.routes = const {}, this.session, this.reminders = false, this.refused = false, this.badges = false,
      this.setup, this.then});

  final String name;
  final Widget Function() build;
  final Map<String, Object?> routes;
  final Future<Session> Function()? session;
  final bool reminders;
  final bool badges;

  /// The phone refused notifications at first start, so home shows the reminder card.
  final bool refused;

  /// Anything the routes cannot say, e.g. a request that fails as if offline.
  final void Function(FakeBackend backend)? setup;
  final Future<void> Function(WidgetTester tester)? then;
}

/// The fake backend of the shot being taken, for shots that change an answer midway.
late FakeBackend _backend;

Future<Session> _user() => signedInSession();
Future<Session> _admin() => signedInSession(admin: true);

/// Taps [f], scrolling to it only when it is off screen: ensureVisible would scroll even a visible button to the top,
/// and the picture would keep that scroll (home after «ليس الآن» showed the end of the list).
Future<void> _tap(WidgetTester tester, Finder f) async {
  if (f.first.hitTestable().evaluate().isEmpty) {
    await tester.ensureVisible(f.first);
    await tester.pumpAndSettle();
  }
  await tester.tap(f.first);
  await tester.pumpAndSettle();
}

/// Taps a button by its text, or by its tooltip when only its icon shows (narrow screens).
Future<void> _tapLabel(WidgetTester tester, String label) =>
    _tap(tester, find.text(label).evaluate().isNotEmpty ? find.text(label) : find.byTooltip(label));

final _shots = <_Shot>[
  _Shot('01-home-first-visit', () => const HomeShell(), reminders: true, refused: true,
      routes: {'GET /api/v1/babs': _babsJson, 'GET /api/v1/reminders': remindersJson()}),
  _Shot('02-home', () => const HomeShell(), reminders: true, refused: true,
      routes: {'GET /api/v1/babs': _babsJson, 'GET /api/v1/reminders': remindersJson()},
      then: (t) => _tap(t, find.text('ليس الآن'))),
  _Shot('03-bab', () => BabScreen(bab: Bab.fromJson(_bab(0))), routes: {
    'GET /api/v1/babs/tazkiya/clips': {'bab': _bab(0), 'items': _clips, 'nextCursor': null},
  }),
  _Shot('04-clip', () => ClipScreen(bab: Bab.fromJson(_bab(0)), clips: _clips.map(Clip.fromJson).toList(), index: 0)),
  _Shot('05-clip-site-without-start-time',
      () => ClipScreen(bab: Bab.fromJson(_bab(0)), clips: _clips.map(Clip.fromJson).toList(), index: 2)),
  _Shot('06-suggest', () => const SuggestScreen(initialBabId: 1), session: _user,
      routes: {'GET /api/v1/babs': _babsJson}),
  _Shot('07-my-suggestions', () => const HomeShell(), session: _user, routes: {
    'GET /api/v1/babs': _babsJson,
    'GET /api/v1/me/submissions': {'items': _mySubmissions, 'nextCursor': null},
  }, then: (t) => _tap(t, find.text('اقتراحاتي'))),
  _Shot('08-sign-in', () => const HomeShell(), routes: {'GET /api/v1/babs': _babsJson},
      then: (t) => _tap(t, find.text('حسابي'))),
  _Shot('09-account', () => const HomeShell(), session: _user, reminders: true, refused: true,
      routes: {'GET /api/v1/babs': _babsJson, 'GET /api/v1/reminders': remindersJson()}, then: (t) async {
    await _tap(t, find.text('ليس الآن'));
    await _tap(t, find.text('حسابي'));
  }),
  _Shot('10-reminders', () => const RemindersScreen(), reminders: true,
      routes: {'GET /api/v1/reminders': remindersJson()}, then: (t) async {
    await _tap(t, find.text('مقطع اليوم'));
    await _tap(t, find.text('اقتراح مقطع'));
  }),
  _Shot('11-delete-account-dialog', () => const HomeShell(), session: _user,
      routes: {'GET /api/v1/babs': _babsJson}, then: (t) async {
    await _tap(t, find.text('حسابي'));
    await _tap(t, find.text('حذف الحساب'));
  }),
  // Admin
  _Shot('12-admin-account-with-badge', () => const HomeShell(), session: _admin, badges: true, routes: {
    'GET /api/v1/babs': _babsJson,
    'GET /api/v1/admin/submissions/count': {'pending': 3},
  }, then: (t) => _tap(t, find.text('حسابي'))),
  _Shot('13-admin-dashboard', () => const AdminDashboardScreen(), session: _admin, routes: {
    'GET /api/v1/admin/babs': _adminBabs,
    'GET /api/v1/admin/submissions': _queue,
    'GET /api/v1/admin/babs/1/clips': _adminBabClips,
  }),
  _Shot('14-admin-bab', () => AdminBabScreen(bab: AdminBab.fromJson(_adminBabs.first)), session: _admin,
      routes: {'GET /api/v1/admin/babs/1/clips': _adminBabClips}),
  _Shot('15-admin-clip-editor', () => const ClipEditorScreen(clipId: 11), session: _admin, routes: {
    'GET /api/v1/admin/babs': _adminBabs,
    'GET /api/v1/sources': _sources,
    'GET /api/v1/admin/clips/11': {'clip': _clips.first, 'published': true, 'babIds': [1, 4]},
  }),
  _Shot('16-admin-review', () => const ReviewScreen(), session: _admin, routes: _reviewRoutes),
  // A suggestion opens on its own page; the decision is taken there (doc 39).
  _Shot('17-admin-review-page', () => const ReviewScreen(), session: _admin, routes: _reviewRoutes,
      then: _openReviewItem),
  _Shot('18-admin-sources', () => const SourcesScreen(), session: _admin, routes: {'GET /api/v1/sources': _sources}),
  _Shot('19-admin-import-preview', () => const ImportScreen(), session: _admin,
      routes: {'GET /api/v1/admin/babs': _adminBabs, 'GET /api/v1/sources': _sources}, then: (t) async {
    await t.enterText(find.byType(TextField).first, _importPaste);
    await t.pumpAndSettle();
    await _tap(t, find.text('معاينة'));
  }),
  // Dialogs and forms not reached above (doc 33 follow-up)
  _Shot('20-admin-new-bab-dialog', () => const AdminDashboardScreen(), session: _admin, routes: {
    'GET /api/v1/admin/babs': _adminBabs,
    'GET /api/v1/admin/submissions': _queue,
    'GET /api/v1/admin/babs/1/clips': _adminBabClips,
  }, then: (t) => _tap(t, find.text('باب جديد'))),
  _Shot('21-admin-new-clip', () => const ClipEditorScreen(babId: 1), session: _admin,
      routes: {'GET /api/v1/admin/babs': _adminBabs, 'GET /api/v1/sources': _sources}),
  _Shot('22-admin-delete-clip-dialog', () => const ClipEditorScreen(clipId: 11), session: _admin, routes: {
    'GET /api/v1/admin/babs': _adminBabs,
    'GET /api/v1/sources': _sources,
    'GET /api/v1/admin/clips/11': {'clip': _clips.first, 'published': true, 'babIds': [1, 4]},
  }, then: (t) => _tap(t, find.byTooltip('حذف المقطع'))),
  _Shot('23-admin-reject-dialog', () => const ReviewScreen(), session: _admin, routes: _reviewRoutes,
      then: (t) async {
    await _openReviewItem(t);
    await reveal(t, find.widgetWithText(OutlinedButton, 'رفض'));
    await _tap(t, find.widgetWithText(OutlinedButton, 'رفض'));
  }),
  _Shot('24-admin-new-source-dialog', () => const SourcesScreen(), session: _admin,
      routes: {'GET /api/v1/sources': _sources}, then: (t) => _tapLabel(t, 'مصدر جديد')),
  _Shot('25-admin-import', () => const ImportScreen(), session: _admin,
      routes: {'GET /api/v1/admin/babs': _adminBabs, 'GET /api/v1/sources': _sources}),
  // Empty and error states
  _Shot('26-home-empty', () => const HomeShell(), routes: {'GET /api/v1/babs': const []}),
  _Shot('27-home-offline', () => const HomeShell(),
      setup: (b) => b.routes['GET /api/v1/babs'] = (_) => throw http.ClientException('Connection refused')),
  _Shot('28-bab-empty', () => BabScreen(bab: Bab.fromJson(_newBab)), routes: {
    'GET /api/v1/babs/ikhlas/clips': {'bab': _newBab, 'items': const [], 'nextCursor': null},
  }),
  _Shot('29-my-suggestions-empty', () => const HomeShell(), session: _user, routes: {
    'GET /api/v1/babs': _babsJson,
    'GET /api/v1/me/submissions': {'items': const [], 'nextCursor': null},
  }, then: (t) => _tap(t, find.text('اقتراحاتي'))),
  // The admin's search (NEXT-TASKS N8): a bab and clips found, a hidden one marked.
  _Shot('30-admin-search', () => const AdminSearchScreen(), session: _admin, routes: {
    'GET /api/v1/admin/search': {
      'query': 'الصبر',
      'abwab': [_adminBab(3, 'الصبر', clips: 6, description: _abwab[2].$4)],
      'abwabTotal': 1,
      'clips': [
        {'clip': {..._clips[1], 'title': 'الصبر عند الصدمة الأولى'}, 'published': true,
          'babs': [{'id': 3, 'name': 'الصبر', 'published': true}, {'id': 1, 'name': 'تزكية النفس', 'published': true}]},
        {'clip': {..._clips[3], 'title': 'الصبر الجميل'}, 'published': false,
          'babs': [{'id': 3, 'name': 'الصبر', 'published': true}]},
      ],
      'clipsTotal': 2,
    },
  }, then: (t) async {
    await t.enterText(find.byType(TextField), 'الصبر');
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
  }),
  // Doc 39 (N14): the sender changed the suggestion while the admin had it open; choosing several to delete.
  _Shot('31-admin-review-page-changed', () => const ReviewScreen(), session: _admin, routes: _reviewRoutes,
      then: (t) async {
    await _openReviewItem(t);
    final edited = _submission(7, 'عبد الرحمن محمد', 'التوكل مع الأخذ بالأسباب، والدقائق الأخيرة عن الرزق.', babId: 4,
        version: 2, editedAt: _iso(Duration.zero), end: 2700);
    _backend
      ..on('GET /api/v1/admin/submissions/7', {'submission': edited, 'picture': null, 'sameLinkCount': 3,
        'existingClips': const []})
      ..fail('POST /api/v1/admin/submissions/7/reject', 409,
          detail: 'The suggestion changed since you opened it.', errors: {'version': 'changed'});
    await reveal(t, find.widgetWithText(OutlinedButton, 'رفض'));
    await _tap(t, find.widgetWithText(OutlinedButton, 'رفض'));
    await _tap(t, find.widgetWithText(FilledButton, 'رفض').last);
    ScaffoldMessenger.of(t.element(find.byType(Scaffold).last)).removeCurrentSnackBar();
    await t.pumpAndSettle();
    await t.drag(find.byType(Scrollable).first, const Offset(0, 2000)); // back to the top: the changes card
    await t.pumpAndSettle();
  }),
  _Shot('32-admin-dashboard-choosing', () => const AdminDashboardScreen(), session: _admin, routes: {
    'GET /api/v1/admin/babs': _adminBabs,
    'GET /api/v1/admin/submissions': _queue,
  }, then: (t) async {
    await _tap(t, find.textContaining('تحديد للحذف'));
    await _tap(t, find.text('التوبة'));
    await _tap(t, find.text('الصبر'));
  }),
  _Shot('33-admin-delete-babs-dialog', () => const AdminDashboardScreen(), session: _admin, routes: {
    'GET /api/v1/admin/babs': _adminBabs,
    'GET /api/v1/admin/submissions': _queue,
    'POST /api/v1/admin/babs/delete': {'babs': 2, 'clips': 3},
  }, then: (t) async {
    await _tap(t, find.textContaining('تحديد للحذف'));
    await _tap(t, find.text('التوبة'));
    await _tap(t, find.text('الصبر'));
    await _tap(t, find.text('حذف المحدّد'));
  }),
  _Shot('34-admin-bab-choosing', () => AdminBabScreen(bab: AdminBab.fromJson(_adminBabs.first)), session: _admin,
      routes: {'GET /api/v1/admin/babs/1/clips': _adminBabClips}, then: (t) async {
    await _tap(t, find.textContaining('تحديد للحذف'));
    await _tap(t, find.text('القلب السليم'));
  }),
  _Shot('35-edit-suggestion', () => const HomeShell(), session: _user, routes: {
    'GET /api/v1/babs': _babsJson,
    'GET /api/v1/me/submissions': {'items': _mySubmissions, 'nextCursor': null},
  }, then: (t) async {
    await _tap(t, find.text('اقتراحاتي'));
    await _tap(t, find.text('عدّل الاقتراح'));
  }),
  _Shot('36-clip-playlist',
      () => ClipScreen(bab: Bab.fromJson(_bab(0)), clips: _clips.map(Clip.fromJson).toList(), index: 4)),
  // N18: the newest broadcast on the home screen, and the admin's send screen.
  _Shot('37-home-announcement', () => const HomeShell(), routes: {
    'GET /api/v1/babs': _babsJson,
    'GET /api/v1/announcement': _announcement,
  }),
  _Shot('38-admin-broadcast', () => const BroadcastScreen(), session: _admin, routes: {
    'GET /api/v1/admin/broadcasts': _broadcastsSent,
  }, then: (t) async {
    await t.enterText(find.widgetWithText(TextFormField, 'العنوان'), 'مقطع مهم الليلة');
    await t.enterText(find.widgetWithText(TextFormField, 'الرسالة'), 'شاهدوا «إزاي تسيبها على ربنا»: عن التوكل والراحة بعد بذل السبب.');
    await t.pumpAndSettle();
  }),
];

/// The newest broadcast of the week, on the home screen (N18).
final _announcement = {
  'id': 4, 'title': 'مقطع مهم الليلة', 'body': 'شاهدوا «إزاي تسيبها على ربنا»: عن التوكل والراحة بعد بذل السبب.',
  'clipId': 11, 'sentAt': '2026-12-10T18:00:00Z',
};

/// What the admin sent before: one reached the phones, one did not (no Firebase key on that server).
final _broadcastsSent = [
  {
    'id': 3, 'title': 'سلسلة تزكية النفس كاملة', 'body': 'كل حلقات السلسلة بالترتيب، في قائمة واحدة.', 'clipId': 15,
    'clipTitle': 'سلسلة تزكية النفس كاملة', 'sentAt': '2026-12-08T19:00:00Z', 'pushed': true, 'pushError': null,
  },
  {
    'id': 2, 'title': 'رمضان قريب', 'body': 'جهّز قلبك: مقاطع قصيرة كل يوم في باب تزكية النفس.', 'clipId': null,
    'clipTitle': null, 'sentAt': '2026-12-05T19:00:00Z', 'pushed': false,
    'pushError': 'Push is not set up on this server (app.push)',
  },
];

/// A bab with no clips yet, for the empty bab page.
final _newBab = babJson(9, 'ikhlas', 'الإخلاص', description: 'للي عايز يعمل الخير لله وحده');

// ---------- Fonts and capture ----------

/// Loads every font the app bundles (from FontManifest.json), so text and icons look as on a phone
/// instead of the test font's boxes.
Future<void> _loadFonts() async {
  final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final family in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(family['family'] as String);
    for (final font in (family['fonts'] as List).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(font['asset'] as String));
    }
    await loader.load();
  }
}

Future<void> _save(WidgetTester tester, String file, double ratio) async {
  final boundary = _frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: ratio);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_out/$file.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(() async {
    WidgetsApp.debugAllowBannerOverride = false; // no "DEBUG" ribbon in the pictures
    await _loadFonts();
  });

  for (final shot in _shots) {
    for (final MapEntry(key: size, value: (screen, ratio)) in _sizes.entries) {
      testWidgets('${shot.name} ($size)', (tester) async {
        useViewport(tester, screen, devicePixelRatio: ratio);
        final backend = _backend = FakeBackend();
        shot.routes.forEach(backend.on);
        shot.setup?.call(backend);
        final session = shot.session == null ? null : await shot.session!();
        await tester.pumpWidget(RepaintBoundary(
          key: _frame,
          child: wrap(shot.build(),
              backend: backend,
              session: session,
              google: FakeGoogle(),
              notifier: shot.reminders ? FakeNotifier(allow: !shot.refused) : null,
              badges: shot.badges,
              themeMode: _dark ? ThemeMode.dark : ThemeMode.light),
        ));
        await tester.pumpAndSettle();
        if (shot.then != null) await shot.then!(tester);
        await tester.pumpAndSettle();
        final error = tester.takeException();
        await _save(tester, '${shot.name}-$size${_dark ? '-dark' : ''}', ratio);
        expect(error, isNull,
            reason: 'the screen reported an error while it was drawn'
                '${error is Error ? '\n${error.stackTrace}' : ''}');
      });
    }
  }
}
