import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subul/api/subul_api.dart';
import 'package:subul/app/link_sites.dart';
import 'package:subul/common/link_field.dart';
import 'package:subul/common/messages.dart';
import 'package:subul/common/link_icon.dart';
import 'package:subul/core/api_client.dart';
import 'package:subul/features/admin/clip_editor_screen.dart';
import 'package:subul/features/admin/import/clip_import.dart';
import 'package:subul/features/admin/review_screen.dart';
import 'package:subul/features/bab/bab_screen.dart';
import 'package:subul/features/clip/clip_screen.dart';
import 'package:subul/features/suggest/suggest_screen.dart';
import 'package:subul/models/models.dart';

import 'helpers.dart';

/// A clip's two links: a video link (to watch) and an audio link (to listen to), at least one. Which site goes in
/// which field, the suggest form, the clip screen's watch / listen buttons and the note naming the apps, the marks
/// on clip cards, the admin's accept dialog, editor and sheet import.
void main() {
  const soundcloud = 'https://soundcloud.com/show/episode-1';
  const youtube = 'https://youtu.be/dQw4w9WgXcQ';

  Map<String, dynamic> link(String kind, String site, String url, {String? openUrl, bool atStart = true}) =>
      {'kind': kind, 'site': site, 'url': url, 'openUrl': openUrl ?? url, 'opensAtStart': atStart};

  Map<String, dynamic> twoLinkClip({int start = 90, bool audioAtStart = true, String audioSite = 'soundcloud'}) => {
        ...clipJson(1, start: start),
        'opensAtStart': true,
        'links': [
          link('video', 'youtube', 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
              openUrl: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=${start}s'),
          link('audio', audioSite, soundcloud, openUrl: '$soundcloud#t=1:30', atStart: audioAtStart),
        ],
      };

  group('which site goes in which field (the server\'s lists)', () {
    const sites = LinkSites.defaults;

    test('YouTube and the social sites are video; SoundCloud, Spotify and YouTube Music are audio', () {
      expect(sites.kindsOf(youtube), {LinkKind.video});
      expect(sites.kindsOf('https://m.youtube.com/watch?v=x'), {LinkKind.video});
      expect(sites.kindsOf('fb.watch/abc'), {LinkKind.video});
      expect(sites.kindsOf(soundcloud), {LinkKind.audio});
      expect(sites.kindsOf('https://on.soundcloud.com/AbC'), {LinkKind.audio});
      expect(sites.kindsOf('https://spotify.link/x'), {LinkKind.audio});
      // The more specific entry wins: music.youtube.com is audio although youtube.com is video.
      expect(sites.kindsOf('https://music.youtube.com/watch?v=x'), {LinkKind.audio});
    });

    test('a site in neither list is left to the server; "*" stands for any other site', () {
      expect(sites.kindsOf('https://vimeo.com/1'), isEmpty);
      expect(sites.kindsOf('not a link'), isEmpty);
      const any = LinkSites(video: ['*'], audio: ['soundcloud.com']);
      expect(any.kindsOf('https://vimeo.com/1'), {LinkKind.video});
      expect(any.kindsOf(soundcloud), {LinkKind.audio});
    });

    test('a link in the wrong field gets a message naming the site and the right field', () {
      expect(wrongFieldMessage(soundcloud, LinkKind.video, sites),
          'هذا رابط سمعي من ساوند كلاود: ضعه في خانة الرابط السمعي.');
      expect(wrongFieldMessage(youtube, LinkKind.audio, sites), 'هذا رابط فيديو من يوتيوب: ضعه في خانة رابط الفيديو.');
      expect(wrongFieldMessage(youtube, LinkKind.video, sites), isNull);
      expect(wrongFieldMessage('https://vimeo.com/1', LinkKind.video, sites), isNull); // the server decides
    });

    test('the hints name the accepted sites in Arabic, and follow the server', () {
      expect(sitesText(LinkKind.video, sites), 'يوتيوب أو فيسبوك أو إنستغرام أو تيك توك');
      expect(sitesText(LinkKind.audio, sites), 'ساوند كلاود أو سبوتيفاي أو يوتيوب ميوزك');
      expect(sitesText(LinkKind.audio, const LinkSites(video: [], audio: ['*'])), isNull);
      expect(sitesText(LinkKind.audio, const LinkSites(video: [], audio: ['podcasts.apple.com', 'example.org'])),
          'بودكاست آبل أو example.org');
    });

    test('the app takes the lists from the server, and keeps its own when the server cannot answer', () async {
      addTearDown(() => linkSites.value = LinkSites.defaults);
      final backend = FakeBackend()
        ..on('GET /api/v1/link-sites', {'video': ['youtube.com'], 'audio': ['soundcloud.com', 'anghami.com']});
      final api = SubulApi(ApiClient(baseUrl: Uri.parse('http://localhost:8080'), httpClient: backend.client, token: () => null));
      await refreshLinkSites(api);
      expect(linkSites.value.audio, ['soundcloud.com', 'anghami.com']);
      expect(fieldMessage('audioUrl'), 'الرابط السمعي غير مقبول. الصق الرابط كاملًا من ساوند كلاود أو أنغامي.');
      backend.fail('GET /api/v1/link-sites', 500);
      await refreshLinkSites(api);
      expect(linkSites.value.audio, ['soundcloud.com', 'anghami.com']);
    });
  });

  group('models', () {
    test('a clip reads its links, video first', () {
      final clip = Clip.fromJson(twoLinkClip());
      expect(clip.links.map((l) => '${l.kind.name}:${l.site}'), ['video:youtube', 'audio:soundcloud']);
      expect(clip.videoLink!.url, 'https://www.youtube.com/watch?v=dQw4w9WgXcQ');
      expect(clip.audioLink!.openUrl, '$soundcloud#t=1:30');
    });

    test('a clip from an older server (no links) still has one way to open it', () {
      final clip = Clip.fromJson(clipJson(1, start: 90));
      expect(clip.links, isEmpty);
      expect(clip.ways, hasLength(1));
      expect(clip.ways.single.openUrl, clip.openUrl);
      expect(clip.ways.single.site, 'youtube');
      expect(clip.audioLink, isNull);
    });

    test('a suggestion may have only an audio link', () {
      final s = MySubmission.fromJson({
        'id': 1, 'url': null, 'audioUrl': soundcloud, 'babId': 1, 'babName': 'b', 'status': 'pending',
        'createdAt': '2026-12-02T18:00:00Z', 'expiresAt': '2026-12-09T18:00:00Z',
      });
      expect(s.url, isNull);
      expect(s.links, [soundcloud]);
    });
  });

  group('suggest form', () {
    Future<FakeBackend> open(WidgetTester tester) async {
      final backend = FakeBackend()
        ..on('GET /api/v1/babs', [babJson(1, 'tawba', 'باب التوبة')])
        ..on('POST /api/v1/submissions', {
          'id': 9, 'url': null, 'audioUrl': soundcloud, 'babId': 1, 'babName': 'باب التوبة', 'status': 'pending',
          'createdAt': '2026-12-02T18:00:00Z', 'expiresAt': '2026-12-09T18:00:00Z',
        }, status: 201);
      await tester.pumpWidget(
          wrap(const SuggestScreen(initialBabId: 1), backend: backend, session: await signedInSession()));
      await tester.pumpAndSettle();
      return backend;
    }

    Future<void> send(WidgetTester tester, {String video = '', String audio = ''}) async {
      await tester.enterText(find.widgetWithText(TextFormField, 'رابط الفيديو'), video);
      await tester.enterText(find.widgetWithText(TextFormField, 'الرابط السمعي'), audio);
      await reveal(tester, find.text('أرسل الاقتراح'));
      await tester.tap(find.text('أرسل الاقتراح'));
      await tester.pumpAndSettle();
    }

    testWidgets('an audio link alone is enough: it is sent as audioUrl, with no video link', (tester) async {
      final backend = await open(tester);
      expect(find.textContaining('من ساوند كلاود أو'), findsNothing, reason: 'no list of sites up front (N17)');
      await send(tester, audio: '$soundcloud#t=1:30');
      final body = jsonDecode(backend.requests.singleWhere((r) => r.method == 'POST').body) as Map;
      expect(body['url'], isNull);
      expect(body['audioUrl'], '$soundcloud#t=1:30');
      expect(find.text('وصل اقتراحك. يراجعه المشرف خلال أسبوع.'), findsOneWidget);
    });

    testWidgets('no link at all: asks for one and sends nothing', (tester) async {
      final backend = await open(tester);
      await send(tester);
      expect(find.text(needOneLink), findsOneWidget);
      expect(backend.requests.where((r) => r.method == 'POST'), isEmpty);
    });

    testWidgets('a SoundCloud link in the video field: says which field it belongs in, sends nothing', (tester) async {
      final backend = await open(tester);
      await send(tester, video: soundcloud);
      expect(find.text('هذا رابط سمعي من ساوند كلاود: ضعه في خانة الرابط السمعي.'), findsOneWidget);
      expect(backend.requests.where((r) => r.method == 'POST'), isEmpty);
    });

    testWidgets('a time in the audio link is found and used when the video link has none', (tester) async {
      await open(tester);
      await tester.enterText(find.widgetWithText(TextFormField, 'الرابط السمعي'), '$soundcloud#t=1:30');
      await tester.pump();
      expect(find.text('✓ ساوند كلاود · وجدنا وقت البداية في الرابط: 1:30'), findsOneWidget);
    });

    testWidgets('the server refusing the audio link is shown under the audio field', (tester) async {
      final backend = await open(tester);
      backend.fail('POST /api/v1/submissions', 400, detail: 'audioUrl: not accepted',
          errors: {'audioUrl': 'Links from x are not accepted'});
      await send(tester, video: youtube, audio: 'https://open.spotify.com/episode/1');
      expect(find.text(fieldMessage('audioUrl')!), findsOneWidget);
      expect(find.text(fieldMessage('url')!), findsNothing);
    });

    testWidgets('each field shows its icon: watch (play) for the video link, listen (headphones) for the audio one',
        (tester) async {
      await open(tester);
      Finder iconIn(String label, IconData icon) =>
          find.descendant(of: find.widgetWithText(TextFormField, label), matching: find.byIcon(icon));
      expect(iconIn('رابط الفيديو', Icons.play_arrow_rounded), findsOneWidget);
      expect(iconIn('الرابط السمعي', Icons.headphones_rounded), findsOneWidget);
    });
  });

  group('clip screen', () {
    final bab = Bab.fromJson(babJson(1, 'tawba', 'باب التوبة', clips: 1));

    Future<void> show(WidgetTester tester, Map<String, dynamic> json, {double textScale = 1.0}) async {
      await tester.pumpWidget(wrap(ClipScreen(bab: bab, clips: [Clip.fromJson(json)], index: 0),
          backend: FakeBackend(), textScale: textScale));
      await tester.pumpAndSettle();
      await reveal(tester, find.byType(FilledButton));
    }

    testWidgets('two links: watch (filled, play) and listen (outlined, headphones); the note names the apps',
        (tester) async {
      await show(tester, twoLinkClip());
      expect(find.widgetWithText(FilledButton, 'شاهد من الدقيقة 1:30'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'استمع من الدقيقة 1:30'), findsOneWidget);
      expect(find.descendant(of: find.byType(FilledButton), matching: find.byIcon(Icons.play_arrow_rounded)),
          findsOneWidget);
      expect(find.descendant(of: find.byType(OutlinedButton), matching: find.byIcon(Icons.headphones_rounded)),
          findsOneWidget);
      expect(find.text('الفيديو على يوتيوب والصوت على ساوند كلاود، ويفتح كلاهما عند بداية الجزء المختار'),
          findsOneWidget);
      expect(find.bySemanticsLabel('استمع من الدقيقة 1:30، في ساوند كلاود'), findsOneWidget);
    });

    testWidgets('an audio link that cannot jump to the minute says so for that link only', (tester) async {
      await show(tester, twoLinkClip(audioAtStart: false, audioSite: 'spotify'));
      expect(find.widgetWithText(OutlinedButton, 'استمع إلى التسجيل'), findsOneWidget);
      expect(find.text('الفيديو على يوتيوب والصوت على سبوتيفاي. يفتح الرابط السمعي من أوله: انتقل فيه إلى الدقيقة 1:30.'),
          findsOneWidget);
    });

    testWidgets('only an audio link: one listen button, and headphones on the picture', (tester) async {
      await show(tester, {
        ...clipJson(1, start: 0),
        'openUrl': soundcloud,
        'video': {'id': 1, 'platform': 'other'},
        'links': [link('audio', 'soundcloud', soundcloud)],
      });
      expect(find.widgetWithText(FilledButton, 'استمع إلى المقطع'), findsOneWidget);
      expect(find.byType(OutlinedButton), findsNWidgets(2)); // suggest and next only
      // On the picture and on the button.
      expect(find.byIcon(Icons.headphones_rounded), findsNWidgets(2));
      // No watch icon on the button (the blank picture's own placeholder mark sits under the headphones).
      expect(find.descendant(of: find.byType(FilledButton), matching: find.byIcon(Icons.play_arrow_rounded)),
          findsNothing);
      expect(find.text('يفتح في ساوند كلاود عند بداية الجزء المختار'), findsOneWidget);
    });

    testWidgets('a site the app has no Arabic name for is not named', (tester) async {
      await show(tester, {
        ...twoLinkClip(),
        'links': [
          link('video', 'youtube', 'https://www.youtube.com/watch?v=dQw4w9WgXcQ'),
          link('audio', 'example.org', 'https://example.org/a.mp3'),
        ],
      });
      expect(find.widgetWithText(OutlinedButton, 'استمع من الدقيقة 1:30'), findsOneWidget);
      expect(find.bySemanticsLabel('استمع من الدقيقة 1:30'), findsOneWidget);
      expect(find.text('يفتح كلاهما عند بداية الجزء المختار'), findsOneWidget);
    });

    for (final MapEntry(key: name, value: size) in viewports.entries) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('two links fit on $name at text ${scale}x', (tester) async {
          useViewport(tester, size);
          await show(tester, twoLinkClip(audioAtStart: false, audioSite: 'spotify'), textScale: scale);
          expect(tester.takeException(), isNull);
          await reveal(tester, find.byType(OutlinedButton).first);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  testWidgets('a clip card shows small watch and listen icons', (tester) async {
    await tester.pumpWidget(wrap(
        Scaffold(body: ClipCard(clip: Clip.fromJson(twoLinkClip()), onTap: () {})),
        backend: FakeBackend()));
    await tester.pumpAndSettle();
    expect(find.byType(LinkMarks), findsOneWidget);
    expect(find.descendant(of: find.byType(LinkMarks), matching: find.byIcon(Icons.play_arrow_rounded)), findsOneWidget);
    expect(find.descendant(of: find.byType(LinkMarks), matching: find.byIcon(Icons.headphones_rounded)), findsOneWidget);
    // Read out with the rest of the card (the card is one button).
    expect(find.bySemanticsLabel(RegExp('فيديو على يوتيوب، صوت على ساوند كلاود')), findsOneWidget);
  });

  group('admin', () {
    Map<String, dynamic> suggestion({String? url, String? audioUrl}) => {
          ...submissionJson(7, url: url, audioUrl: audioUrl, startSec: 60, endSec: 600, length: 'medium'),
          'videoKey': url == null ? null : 'youtube:dQw4w9WgXcQ',
          'audioKey': audioUrl == null ? null : 'other:$soundcloud',
        };

    // The list, then the review page (doc 39): the decision is taken on the page.
    Future<FakeBackend> openReviewPage(WidgetTester tester, Map<String, dynamic> item) async {
      final backend = FakeBackend()
        ..on('POST /api/v1/admin/submissions/7/accept', {...item, 'status': 'accepted', 'clipId': 11});
      onReview(backend, [item]);
      await tester.pumpWidget(wrap(const ReviewScreen(), backend: backend, session: await signedInSession(admin: true)));
      await tester.pumpAndSettle();
      await openReview(tester, 'أعاد لي الأمل');
      return backend;
    }

    Finder acceptButton() => find.widgetWithText(FilledButton, 'قبول');

    Future<void> typeInto(WidgetTester tester, String label, String text) async {
      await reveal(tester, find.widgetWithText(TextField, label));
      await tester.enterText(find.widgetWithText(TextField, label), text);
      await tester.pumpAndSettle();
    }

    testWidgets('the review page shows an audio-only suggestion\'s link with the listen icon', (tester) async {
      await openReviewPage(tester, suggestion(audioUrl: soundcloud));
      final line = find.byType(LinkLine);
      await reveal(tester, line);
      expect(find.descendant(of: line, matching: find.text(soundcloud)), findsOneWidget);
      expect(find.byTooltip('افتح الرابط السمعي'), findsOneWidget);
      expect(find.descendant(of: line, matching: find.byIcon(Icons.headphones_rounded)), findsOneWidget);
    });

    testWidgets('the admin adds the video link while accepting an audio-only suggestion', (tester) async {
      final backend = await openReviewPage(tester, suggestion(audioUrl: soundcloud));
      await typeInto(tester, 'عنوان المقطع', 'الأمل');
      await typeInto(tester, 'رابط الفيديو', youtube);
      await reveal(tester, acceptButton());
      await tester.tap(acceptButton());
      await tester.pumpAndSettle();

      final body = jsonDecode(
          backend.requests.singleWhere((r) => r.method == 'POST' && r.url.path.endsWith('/accept')).body) as Map;
      expect(body['url'], youtube);
      expect(body['audioUrl'], soundcloud);
    });

    testWidgets('clearing both links (or putting one in the wrong field): «قبول» says so and does not accept', (tester) async {
      final backend = await openReviewPage(tester, suggestion(url: youtube));
      await typeInto(tester, 'عنوان المقطع', 'الأمل');
      await typeInto(tester, 'رابط الفيديو', '');
      await reveal(tester, find.text(needOneLink));
      await reveal(tester, acceptButton());
      // Still active (doc 41): tapping it says what to fix and sends nothing.
      await tester.tap(acceptButton());
      await tester.pumpAndSettle();
      expect(find.text('أكمل الحقول المعلّمة بالأحمر.'), findsOneWidget);
      ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first)).removeCurrentSnackBar();
      await tester.pumpAndSettle();

      await typeInto(tester, 'الرابط السمعي', youtube);
      await reveal(tester, find.text('هذا رابط فيديو من يوتيوب: ضعه في خانة رابط الفيديو.'));
      await reveal(tester, acceptButton());
      // Still active (doc 41): tapping it says what to fix and sends nothing.
      await tester.tap(acceptButton());
      await tester.pumpAndSettle();
      expect(find.text('أكمل الحقول المعلّمة بالأحمر.'), findsOneWidget);
      ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first)).removeCurrentSnackBar();
      await tester.pumpAndSettle();
      expect(backend.requests.where((r) => r.url.path.endsWith('/accept')), isEmpty);
    });

    testWidgets('the editor shows the clip\'s links, and removes one by sending it empty', (tester) async {
      final backend = FakeBackend()
        ..on('GET /api/v1/admin/babs', [
          {'id': 1, 'slug': 'tawba', 'name': 'باب التوبة', 'description': null, 'sortOrder': 0, 'published': true,
            'clipCount': 1}
        ])
        ..on('GET /api/v1/admin/clips/1', {'clip': twoLinkClip(), 'published': true, 'babIds': [1]})
        ..on('PUT /api/v1/admin/clips/1', {'clip': twoLinkClip(), 'published': true, 'babIds': [1]});
      await tester.pumpWidget(wrap(const ClipEditorScreen(clipId: 1), backend: backend,
          session: await signedInSession(admin: true)));
      await tester.pumpAndSettle();
      expect(find.text('https://www.youtube.com/watch?v=dQw4w9WgXcQ'), findsOneWidget);
      expect(find.text(soundcloud), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextFormField, 'رابط الفيديو'), '');
      await reveal(tester, find.text('حفظ'));
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      final body = jsonDecode(backend.requests.singleWhere((r) => r.method == 'PUT').body) as Map;
      expect(body['url'], '');
      expect(body['audioUrl'], soundcloud);
    });
  });

  group('sheet import', () {
    test('an audio column, read with the others; a row may have either link or both', () {
      final sheet = parseImport('الباب\tالرابط\tالرابط السمعي\tالعنوان\n'
          'باب الصبر\t$youtube\t$soundcloud\tالاثنان\n'
          'باب الصبر\t\t$soundcloud#t=1:30\tسمعي فقط\n'
          'باب الصبر\t\t\tبلا رابط\n'
          'باب الصبر\t$soundcloud\t\tفي الخانة الخطأ\n');
      expect(sheet.error, isNull);
      expect(sheet.rows[0].ok, isTrue);
      expect(sheet.rows[0].audioLink, soundcloud);
      expect(sheet.rows[1].link, isNull);
      expect(sheet.rows[1].startSec, 90); // from the audio link
      expect(sheet.rows[2].problems, contains('لا رابط: ضع رابط الفيديو أو الرابط السمعي'));
      expect(sheet.rows[3].problems, contains('هذا رابط سمعي من ساوند كلاود: ضعه في خانة الرابط السمعي.'));
    });

    test('a sheet with only an audio column is fine; one with no link column is not', () {
      expect(parseImport('الباب\tالرابط السمعي\tالعنوان\nباب الصبر\t$soundcloud\tسمعي\n').rows.single.ok, isTrue);
      expect(parseImport('الباب\tالعنوان\nباب الصبر\tبلا رابط\n').error, contains('الرابط أو الرابط السمعي'));
    });
  });

  testWidgets('the link label helper names the field', (tester) async {
    expect(linkLabel(LinkKind.video), 'رابط الفيديو');
    expect(linkLabel(LinkKind.audio), 'الرابط السمعي');
  });

  testWidgets('link hints read left to right in the RTL app (doc 33 screenshots)', (tester) async {
    final video = TextEditingController(), audio = TextEditingController();
    addTearDown(video.dispose);
    addTearDown(audio.dispose);
    await tester.pumpWidget(wrap(
        Scaffold(body: Column(children: [
          LinkField(controller: video, kind: LinkKind.video),
          LinkField(controller: audio, kind: LinkKind.audio),
        ])),
        backend: FakeBackend()));
    for (final hint in ['https://youtu.be/…', 'https://soundcloud.com/…']) {
      expect(tester.widget<Text>(find.text(hint)).textDirection, TextDirection.ltr, reason: hint);
    }
  });
}
