import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subul/features/admin/clip_editor_screen.dart';
import 'package:subul/features/admin/review_screen.dart';
import 'package:subul/features/admin/same_video_clips.dart';

import 'helpers.dart';

/// Doc 41 (N16, found on Adel's phone): «قبول» always there and saying what is missing, the clips we already have from
/// the same video compared before deciding, and attaching to a clip found by search or by a similar title.
void main() {
  const reason = 'أعاد لي الأمل';

  Map<String, dynamic> existing(int id, String title, int start, int? end,
          {bool published = true, List<String> babs = const ['الصبر']}) =>
      {
        'videoKey': 'youtube:dQw4w9WgXcQ', 'clipId': id, 'title': title, 'startSec': start, 'endSec': end,
        'published': published, 'babs': babs, 'durationSec': 3600,
      };

  Map<String, dynamic> hit(int id, {String bab = 'الصبر'}) => {
        'clip': clipJson(id, start: 600, end: 900),
        'published': true,
        'babs': [
          {'id': 3, 'name': bab, 'published': true},
        ],
      };

  Future<FakeBackend> open(WidgetTester tester,
      {List<Map<String, dynamic>> clips = const [], String? linkTitle}) async {
    useViewport(tester, const Size(412, 2600));
    final backend = FakeBackend();
    onReview(backend, [submissionJson(7, startSec: 2100, endSec: 2400)], existingClips: clips);
    backend.on('POST /api/v1/admin/submissions/7/accept', {...submissionJson(7, status: 'accepted'), 'clipId': 99});
    if (linkTitle != null) {
      backend.on('POST /api/v1/admin/videos/resolve', {
        'video': {
          'id': 5, 'platform': 'youtube', 'externalId': 'dQw4w9WgXcQ', 'url': 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
          'title': linkTitle, 'channelTitle': null, 'durationSec': 3600, 'thumbnailUrl': null, 'sourceId': null,
          'fetchedAt': '2026-12-09T10:00:00Z',
        },
        'startSecInLink': null,
      });
    }
    await tester.pumpWidget(wrap(const ReviewScreen(), backend: backend, session: await signedInSession(admin: true)));
    await tester.pumpAndSettle();
    await openReview(tester, reason);
    return backend;
  }

  Map<String, dynamic> acceptBody(FakeBackend backend) =>
      jsonDecode(backend.requests.singleWhere((r) => r.url.path.endsWith('/accept')).body) as Map<String, dynamic>;

  Future<void> accept(WidgetTester tester) async {
    await reveal(tester, find.widgetWithText(FilledButton, 'قبول'));
    await tester.tap(find.widgetWithText(FilledButton, 'قبول'));
    await tester.pumpAndSettle();
  }

  testWidgets('no title from the link: the field asks for one; «قبول» marks it and sends nothing', (tester) async {
    final backend = await open(tester); // the link lookup fails (not mocked)
    await reveal(tester, find.text('لم نجد عنوانًا لهذا الرابط، اكتبه.'));

    await accept(tester);
    expect(find.text('اكتب عنوان المقطع.'), findsOneWidget);
    expect(find.text('أكمل الحقول المعلّمة بالأحمر.'), findsOneWidget);
    expect(backend.requests.where((r) => r.url.path.endsWith('/accept')), isEmpty);

    await tester.enterText(find.widgetWithText(TextField, 'عنوان المقطع'), 'الأمل');
    await tester.pumpAndSettle();
    expect(find.text('اكتب عنوان المقطع.'), findsNothing);
    ScaffoldMessenger.of(tester.element(find.text('عنوان المقطع'))).removeCurrentSnackBar();
    await tester.pumpAndSettle();
    await accept(tester);
    expect(acceptBody(backend)['title'], 'الأمل');
  });

  testWidgets('clips from the same video: minutes, abwab and state side by side; the overlap is named; '
      'a clip opens and back keeps the page; attaching sends its id', (tester) async {
    final backend = await open(tester, clips: [
      existing(11, 'إزاي تسيبها على ربنا', 2040, 2460, babs: ['التوكل', 'الصبر']),
      existing(12, 'القلب السليم', 600, 900, published: false, babs: ['التوبة']),
    ]);

    await reveal(tester, find.text('${SameVideoClips.title} (2)'));
    expect(find.text('دقائق الاقتراح تتداخل مع المقطع 1.'), findsOneWidget);
    expect(find.text('34:00 – 41:00 · التوكل، الصبر'), findsOneWidget);
    expect(find.text('10:00 – 15:00 · التوبة · مخفي'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is Semantics && w.properties.label == 'المقطع 2: 10:00 – 15:00'),
        findsOneWidget, reason: 'each lane says what it draws');

    await tester.tap(find.byTooltip(SameVideoClips.openLabel).first);
    await tester.pumpAndSettle();
    expect(find.byType(ClipEditorScreen), findsOneWidget);
    Navigator.of(tester.element(find.byType(ClipEditorScreen))).pop(); // its square back button
    await tester.pumpAndSettle();
    expect(find.text('${SameVideoClips.title} (2)'), findsOneWidget, reason: 'back on the review page');

    await tester.tap(find.text('1. أضِفه إلى: إزاي تسيبها على ربنا'));
    await tester.pumpAndSettle();
    await accept(tester); // no title needed: the clip has one
    expect(acceptBody(backend)['existingClipId'], 11);
  });

  testWidgets('the same episode under another link: found by search, then attached', (tester) async {
    final backend = await open(tester);
    backend.on('GET /api/v1/admin/search',
        {'query': 'القلب', 'abwab': [], 'abwabTotal': 0, 'clips': [hit(21)], 'clipsTotal': 1});

    await reveal(tester, find.text('أضِفه إلى مقطع آخر…'));
    await tester.tap(find.text('أضِفه إلى مقطع آخر…'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'بحث'), 'القلب');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مقطع 21'));
    await tester.pumpAndSettle();

    expect(find.text('أضِفه إلى: مقطع 21'), findsOneWidget);
    await accept(tester);
    expect(acceptBody(backend)['existingClipId'], 21);
  });

  testWidgets('a link titled like a clip we have: «قد يكون هذا المقطع»', (tester) async {
    final backend = FakeBackend();
    // Routes before opening: the similar search runs right after the link is read.
    backend.on('GET /api/v1/admin/search/similar', [hit(31)]);
    useViewport(tester, const Size(412, 2600));
    onReview(backend, [submissionJson(7, startSec: 2100, endSec: 2400)]);
    backend.on('POST /api/v1/admin/videos/resolve', {
      'video': {
        'id': 5, 'platform': 'other', 'externalId': 'https://soundcloud.com/a/b', 'url': 'https://soundcloud.com/a/b',
        'title': 'حلقة القلب السليم', 'channelTitle': null, 'durationSec': null, 'thumbnailUrl': null, 'sourceId': null,
        'fetchedAt': '2026-12-09T10:00:00Z',
      },
      'startSecInLink': null,
    });
    await tester.pumpWidget(wrap(const ReviewScreen(), backend: backend, session: await signedInSession(admin: true)));
    await tester.pumpAndSettle();
    await openReview(tester, reason);

    await reveal(tester, find.text('قد يكون هذا المقطع: مقطع 31'));
    expect(find.widgetWithText(TextField, 'حلقة القلب السليم'), findsOneWidget, reason: 'the title came from the link');
    final similar = backend.requests.singleWhere((r) => r.url.path.endsWith('/search/similar'));
    expect(similar.url.queryParameters['title'], 'حلقة القلب السليم');
  });
}
