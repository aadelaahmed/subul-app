import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subul/common/playlists.dart';
import 'package:subul/common/sites.dart';
import 'package:subul/common/widgets.dart';
import 'package:subul/features/admin/review_item_screen.dart';
import 'package:subul/features/bab/bab_screen.dart';
import 'package:subul/features/clip/clip_screen.dart';
import 'package:subul/features/suggest/suggest_screen.dart';
import 'package:subul/models/models.dart';

import 'helpers.dart';

/// NEXT-TASKS N17: a playlist link is a whole playlist (no times, «قائمة تشغيل»); under a link field the site found
/// shows («✓ يوتيوب») and the accepted sites only for a refused link; a suggestion may carry the user's clip title.
void main() {
  const playlist = 'https://www.youtube.com/playlist?list=PLOBi4uttOqkM';

  group('which links are playlists (the server\'s rule)', () {
    test('playlists', () {
      for (final url in [
        playlist,
        'youtube.com/playlist?si=x&list=PL1',
        'https://music.youtube.com/playlist?list=OLAK5',
        'https://soundcloud.com/artist/sets/series',
        'https://open.spotify.com/intl-ar/album/4aaw',
        'https://open.spotify.com/show/2MAi',
      ]) {
        expect(isPlaylistLink(url), isTrue, reason: url);
      }
    });

    test('a video inside a playlist, an episode or a bare page is not', () {
      for (final url in [
        'https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=PL1',
        'https://www.youtube.com/playlist',
        'https://soundcloud.com/artist/episode',
        'https://open.spotify.com/episode/4rOo',
      ]) {
        expect(isPlaylistLink(url), isFalse, reason: url);
      }
      expect(mainIsPlaylist('https://youtu.be/dQw4w9WgXcQ', 'https://soundcloud.com/a/sets/b'), isFalse);
      expect(mainIsPlaylist('', 'https://soundcloud.com/a/sets/b'), isTrue);
    });

    test('a playlist counts as long', () {
      expect(const LengthBands(shortUnderMinutes: 8, longOverMinutes: 45).classify(startSec: 0, url: playlist),
          ClipLength.long);
    });
  });

  group('the site under a link field', () {
    const sites = LinkSites.defaults;

    test('the site found, a playlist named as such; nothing while empty', () {
      expect(siteFound('', LinkKind.video, sites), isNull);
      expect(siteFound('https://youtu.be/dQw4w9WgXcQ', LinkKind.video, sites), '✓ يوتيوب');
      expect(siteFound(playlist, LinkKind.video, sites), '✓ قائمة تشغيل من يوتيوب');
      expect(siteFound('https://soundcloud.com/a/b', LinkKind.audio, sites), '✓ ساوند كلاود');
      expect(siteFound('https://soundcloud.com/a/b', LinkKind.video, sites), isNull, reason: 'the other field');
    });

    test('a site we take nowhere lists the ones we take, short', () {
      final message = siteRefusedMessage('https://vimeo.com/123', LinkKind.video, sites)!;
      expect(message, startsWith('لا نأخذ روابط هذا الموقع. نأخذ: يوتيوب، '));
      expect(message, isNot(contains(' أو ')));
      expect(siteRefusedMessage('https://youtu.be/x', LinkKind.video, sites), isNull);
      expect(siteRefusedMessage('https://vimeo.com/1', LinkKind.video, const LinkSites(video: ['*'], audio: [])), isNull,
          reason: 'any site taken: nothing to list');
    });
  });

  group('suggest form', () {
    Future<FakeBackend> open(WidgetTester tester) async {
      final backend = FakeBackend()
        ..on('GET /api/v1/babs', [babJson(1, 'tawba', 'باب التوبة')])
        ..on('POST /api/v1/submissions', {
          'id': 9, 'url': playlist, 'audioUrl': null, 'babId': 1, 'babName': 'باب التوبة', 'status': 'pending',
          'createdAt': '2026-12-02T18:00:00Z', 'expiresAt': '2026-12-09T18:00:00Z',
        }, status: 201);
      await tester.pumpWidget(
          wrap(const SuggestScreen(initialBabId: 1), backend: backend, session: await signedInSession()));
      await tester.pumpAndSettle();
      return backend;
    }

    testWidgets('no list of sites up front; the site found once a link is typed', (tester) async {
      await open(tester);
      expect(find.textContaining('من يوتيوب أو'), findsNothing);
      await tester.enterText(find.widgetWithText(TextFormField, 'رابط الفيديو'), 'https://youtu.be/dQw4w9WgXcQ');
      await tester.pump();
      expect(find.textContaining('✓ يوتيوب'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextFormField, 'رابط الفيديو'), 'https://vimeo.com/123');
      await tester.pump();
      expect(find.textContaining('لا نأخذ روابط هذا الموقع'), findsOneWidget);
    });

    testWidgets('a playlist: no times to give, none sent; the optional title is sent', (tester) async {
      final backend = await open(tester);
      await tester.enterText(find.widgetWithText(TextFormField, 'رابط الفيديو'), playlist);
      await tester.pumpAndSettle();
      expect(find.text('قائمة تشغيل كاملة: لا أوقات لها.'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, 'من (اختياري)'), findsNothing);
      await reveal(tester, find.widgetWithText(TextFormField, 'عنوان المقطع (اختياري)'));
      await tester.enterText(find.widgetWithText(TextFormField, 'عنوان المقطع (اختياري)'), '  سلسلة التوبة ');
      await tester.pumpAndSettle();
      await reveal(tester, find.text('أرسل الاقتراح'));
      await tester.tap(find.text('أرسل الاقتراح'));
      await tester.pumpAndSettle();

      final body = jsonDecode(backend.requests.singleWhere((r) => r.method == 'POST').body) as Map;
      expect(body['url'], playlist);
      expect(body['title'], 'سلسلة التوبة');
      expect(body['startSec'], isNull);
      expect(body['endSec'], isNull);
    });
  });

  testWidgets('a playlist clip in a bab: «قائمة تشغيل» instead of its length and start', (tester) async {
    final bab = babJson(1, 'tawba', 'باب التوبة', clips: 1);
    final backend = FakeBackend()
      ..on('GET /api/v1/babs/tawba/clips', {
        'bab': bab,
        'items': [
          {
            ...clipJson(1, length: 'long'),
            'openUrl': playlist,
            'links': [
              {'kind': 'video', 'site': 'youtube', 'url': playlist, 'openUrl': playlist, 'opensAtStart': true},
            ],
          },
        ],
        'nextCursor': null,
      });
    await tester.pumpWidget(wrap(BabScreen(bab: Bab.fromJson(bab)), backend: backend));
    await tester.pumpAndSettle();
    expect(find.byType(PlaylistTag), findsOneWidget);
    expect(find.byType(LengthTag), findsNothing);
    expect(find.textContaining('قائمة تشغيل كاملة'), findsOneWidget);
    expect(find.textContaining('يبدأ عند'), findsNothing);
  });

  testWidgets('a playlist\'s clip page: «قائمة تشغيل كاملة» and «شاهد القائمة», no times and no length', (tester) async {
    final clip = Clip.fromJson({
      ...clipJson(1, length: 'long'),
      'openUrl': playlist,
      'links': [
        {'kind': 'video', 'site': 'youtube', 'url': playlist, 'openUrl': playlist, 'opensAtStart': true},
      ],
    });
    final bab = Bab.fromJson(babJson(1, 'tawba', 'باب التوبة', clips: 1));
    await tester.pumpWidget(wrap(ClipScreen(bab: bab, clips: [clip], index: 0), backend: FakeBackend()));
    await tester.pumpAndSettle();
    expect(find.text('قائمة تشغيل كاملة'), findsOneWidget);
    expect(find.text('شاهد القائمة'), findsOneWidget);
    expect(find.text('يفتح القائمة كاملة في يوتيوب'), findsOneWidget);
    expect(find.textContaining('يبدأ'), findsNothing);
    expect(find.text(ClipLength.long.choice), findsNothing);
  });

  testWidgets('the review page starts with the user\'s title and marks a playlist', (tester) async {
    useViewport(tester, const Size(412, 1600));
    final backend = FakeBackend();
    onReview(backend, [
      {...submissionJson(7, url: playlist, length: 'long'), 'title': 'سلسلة التوبة'},
    ]);
    backend.on('POST /api/v1/admin/videos/resolve', {'status': 503, 'detail': 'off'}, status: 503);
    await tester.pumpWidget(
        wrap(const ReviewItemScreen(submissionId: 7), backend: backend, session: await signedInSession(admin: true)));
    await tester.pumpAndSettle();
    await reveal(tester, find.widgetWithText(TextField, 'عنوان المقطع'));
    final field = tester.widget<TextField>(find.widgetWithText(TextField, 'عنوان المقطع'));
    expect(field.controller!.text, 'سلسلة التوبة');
    expect(find.byType(PlaylistTag), findsOneWidget);
    await reveal(tester, find.text('قائمة تشغيل كاملة: لا أوقات لها، وتُعدّ طويلة.'));
    expect(find.widgetWithText(TextField, 'إلى (اختياري)'), findsNothing);
  });
}
