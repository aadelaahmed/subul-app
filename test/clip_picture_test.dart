import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subul/common/widgets.dart';
import 'package:subul/features/admin/clip_editor_screen.dart';
import 'package:subul/features/admin/import/import_screen.dart';
import 'package:subul/features/admin/review_screen.dart';
import 'package:subul/features/bab/bab_screen.dart';
import 'package:subul/models/models.dart';

import 'helpers.dart';

/// «استخدم صورة الفيديو»: a clip shows its link's picture unless the admin switches it off; then Subul's own.
/// The switch is in the editor (with both pictures), the accept dialog and the sheet import.
void main() {
  const picture = 'https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg';

  Map<String, dynamic> clipWithPicture(int id, {bool? use}) => {
        ...clipJson(id),
        'video': {'id': id, 'platform': 'youtube', 'title': 'الحلقة', 'channelTitle': null, 'durationSec': 600,
          'thumbnailUrl': picture},
        'useVideoPicture': ?use,
      };

  group('the clip model', () {
    test('shows the link picture by default, also from servers that do not send the switch', () {
      expect(Clip.fromJson(clipWithPicture(1)).picture, picture);
      expect(Clip.fromJson(clipWithPicture(1)).useVideoPicture, isTrue);
      expect(Clip.fromJson(clipWithPicture(1, use: true)).picture, picture);
    });

    test('switched off: no picture, so Subul\'s own shows', () {
      final clip = Clip.fromJson(clipWithPicture(1, use: false));
      expect(clip.useVideoPicture, isFalse);
      expect(clip.picture, isNull);
      expect(clip.video.thumbnailUrl, picture, reason: 'the admin still has it, to show beside the switch');
    });
  });

  testWidgets('a bab card shows Subul\'s picture for a clip whose switch is off', (tester) async {
    useViewport(tester, const Size(412, 1600));
    final bab = babJson(1, 'tawba', 'باب التوبة', clips: 2);
    final backend = FakeBackend()
      ..on('GET /api/v1/babs/tawba/clips', {
        'bab': bab,
        'items': [clipWithPicture(1), clipWithPicture(2, use: false)],
        'nextCursor': null,
      });
    await tester.pumpWidget(wrap(BabScreen(bab: Bab.fromJson(bab)), backend: backend));
    await tester.pumpAndSettle();
    final thumbs = tester.widgetList<VideoThumb>(find.byType(VideoThumb)).map((t) => t.url).toList();
    expect(thumbs, [picture, null]);
  });

  group('the editor', () {
    Future<FakeBackend> open(WidgetTester tester, {required bool use}) async {
      useViewport(tester, const Size(412, 2400));
      final backend = FakeBackend()
        ..on('GET /api/v1/admin/babs', [
          {'id': 1, 'slug': 'tawba', 'name': 'باب التوبة', 'description': null, 'sortOrder': 0, 'published': true,
            'clipCount': 1}
        ])
        ..on('GET /api/v1/admin/clips/1', {'clip': clipWithPicture(1, use: use), 'published': true, 'babIds': [1]})
        ..on('PUT /api/v1/admin/clips/1', {'clip': clipWithPicture(1, use: !use), 'published': true, 'babIds': [1]});
      await tester.pumpWidget(wrap(const ClipEditorScreen(clipId: 1), backend: backend,
          session: await signedInSession(admin: true)));
      await tester.pumpAndSettle();
      return backend;
    }

    Map putBody(FakeBackend backend) => jsonDecode(backend.requests.singleWhere((r) => r.method == 'PUT').body) as Map;

    testWidgets('shows both pictures with the chosen one marked, and sends the switch', (tester) async {
      final backend = await open(tester, use: true);
      expect(find.text(PictureChoice.label), findsOneWidget);
      expect(tester.getSemantics(find.bySemanticsLabel('صورة الفيديو')), isSemantics(isSelected: true));
      expect(tester.getSemantics(find.bySemanticsLabel('صورة سُبُل')), isSemantics(isSelected: false));

      // Tapping Subul's picture turns the switch off.
      await tester.tap(find.bySemanticsLabel('صورة سُبُل'));
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, PictureChoice.label)).value, isFalse);
      expect(find.text('يرى المستخدمون صورة سُبُل.'), findsOneWidget);

      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(putBody(backend)['useVideoPicture'], false);
    });

    testWidgets('a clip whose switch is off opens with it off, and the switch turns it back on', (tester) async {
      final backend = await open(tester, use: false);
      expect(tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, PictureChoice.label)).value, isFalse);
      await tester.tap(find.widgetWithText(SwitchListTile, PictureChoice.label));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(putBody(backend)['useVideoPicture'], true);
    });
  });

  testWidgets('accepting a suggestion as a new clip can switch the picture off', (tester) async {
    useViewport(tester, const Size(412, 1400));
    final item = {
      'id': 7, 'userId': 2, 'userName': 'سارة', 'url': 'https://youtu.be/dQw4w9WgXcQ', 'audioUrl': null,
      'videoKey': 'youtube:dQw4w9WgXcQ', 'audioKey': null, 'babId': 1, 'babName': 'باب الرجاء', 'startSec': 60,
      'endSec': 600, 'length': 'medium', 'reason': null, 'status': 'pending', 'createdAt': '2026-12-02T18:00:00Z',
      'expiresAt': '2026-12-09T18:00:00Z',
    };
    final backend = FakeBackend()
      ..on('GET /api/v1/admin/submissions', [
        {'videoKey': 'youtube:dQw4w9WgXcQ', 'count': 1, 'earliestExpiresAt': '2026-12-09T18:00:00Z',
          'existingClips': [], 'items': [item]}
      ])
      ..on('POST /api/v1/admin/submissions/7/accept', {...item, 'status': 'accepted', 'clipId': 11});
    await tester.pumpWidget(wrap(const ReviewScreen(), backend: backend, session: await signedInSession(admin: true)));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'قبول'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'عنوان المقطع'), 'الأمل');
    final toggle = find.widgetWithText(SwitchListTile, PictureChoice.label);
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue, reason: 'on by default');
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'قبول').last);
    await tester.pumpAndSettle();

    final body = jsonDecode(backend.requests.singleWhere((r) => r.method == 'POST').body) as Map;
    expect(body['useVideoPicture'], false);
  });

  testWidgets('the sheet import sends the switch with every row', (tester) async {
    useViewport(tester, const Size(412, 1400));
    final backend = FakeBackend()
      ..on('GET /api/v1/admin/babs', [
        {'id': 1, 'slug': 'sabr', 'name': 'باب الصبر', 'description': null, 'sortOrder': 0, 'published': true,
          'clipCount': 0},
      ])
      ..on('POST /api/v1/admin/clips', {'clip': clipJson(1), 'published': true, 'babIds': [1]}, status: 201);
    await tester.pumpWidget(wrap(const ImportScreen(), backend: backend, session: await signedInSession(admin: true)));
    await tester.enterText(find.byType(TextField),
        'الباب\tالرابط\tالعنوان\nباب الصبر\thttps://youtu.be/a\tأولى\nباب الصبر\thttps://youtu.be/b\tثانية\n');
    await tester.tap(find.text('معاينة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(PictureChoice.label));
    await tester.pumpAndSettle();
    await tester.tap(find.text('استورد 2'));
    await tester.pumpAndSettle();

    final sent = backend.requests.where((r) => r.url.path == '/api/v1/admin/clips').map((r) => jsonDecode(r.body));
    expect(sent.map((c) => c['useVideoPicture']).toList(), [false, false]);
  });
}
