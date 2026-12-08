import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:subul/common/picture_picker.dart';
import 'package:subul/common/widgets.dart';
import 'package:subul/core/api_client.dart';
import 'package:subul/features/admin/clip_editor_screen.dart';
import 'package:subul/models/models.dart';

import 'helpers.dart';

/// Pictures the server keeps (NEXT-TASKS N12, doc 38): a clip's own picture, chosen by the admin, and a TikTok,
/// Instagram or Facebook link's picture fetched by the server. Both come as paths on the server.
void main() {
  const own = '/api/v1/clips/1/picture?v=1733670000123';
  const linkCopy = '/api/v1/videos/3/picture?v=1733670000456';
  const youtube = 'https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg';

  Map<String, dynamic> clip(int id, {String? ownPicture, String? thumbnail = youtube, bool? use}) => {
        ...clipJson(id),
        'video': {'id': 3, 'platform': 'other', 'title': null, 'channelTitle': null, 'durationSec': null,
          'thumbnailUrl': thumbnail},
        'useVideoPicture': ?use,
        'ownPicture': ?ownPicture,
      };

  group('the clip model', () {
    test('its own picture comes first, even with the link picture switched off', () {
      expect(Clip.fromJson(clip(1, ownPicture: own)).picture, own);
      expect(Clip.fromJson(clip(1, ownPicture: own, use: false)).picture, own);
      expect(Clip.fromJson(clip(1)).picture, youtube);
      expect(Clip.fromJson(clip(1)).ownPicture, isNull, reason: 'servers before doc 38 do not send it');
    });

    test('a link picture kept on the server is the link picture', () {
      expect(Clip.fromJson(clip(1, thumbnail: linkCopy)).picture, linkCopy);
      expect(Clip.fromJson(clip(1, thumbnail: linkCopy, use: false)).picture, isNull);
    });
  });

  group('addresses', () {
    test('a path on the server gets the API address in front; a full address stays', () {
      final client = ApiClient(baseUrl: Uri.parse('https://api.subul.app/'));
      expect(client.resolve(own).toString(), 'https://api.subul.app/api/v1/clips/1/picture?v=1733670000123');
      expect(client.resolve(youtube).toString(), youtube);
      final under = ApiClient(baseUrl: Uri.parse('https://example.com/subul'));
      expect(under.resolve(linkCopy).toString(), 'https://example.com/subul/api/v1/videos/3/picture?v=1733670000456');
    });

    testWidgets('pictures load from the API address', (tester) async {
      await tester.pumpWidget(wrap(const VideoThumb(url: linkCopy, width: 120, height: 90), backend: FakeBackend()));
      final image = tester.widget<Image>(find.byType(Image)).image as NetworkImage;
      expect(image.url, startsWith('http'));
      expect(image.url, endsWith(linkCopy));
    });

    test('uploads send the file as the body with its type', () async {
      late http.Request sent;
      final backend = FakeBackend();
      backend.routes['PUT /api/v1/admin/clips/1/picture'] = (r) {
        sent = r;
        return FakeBackend.json({'clip': clip(1, ownPicture: own), 'published': true, 'babIds': [1]}, 200);
      };
      final client = ApiClient(baseUrl: Uri.parse('http://localhost:8080'), httpClient: backend.client);
      await client.putBytes('/api/v1/admin/clips/1/picture', [1, 2, 3], 'image/png');
      expect(sent.headers['Content-Type'], 'image/png');
      expect(sent.bodyBytes, [1, 2, 3]);
    });
  });

  group('the editor', () {
    final png = Uint8List.fromList(
        // A 1x1 PNG.
        [137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1, 0, 0, 0, 1, 8, 6, 0, 0, 0, 31, 21, 196,
          137, 0, 0, 0, 13, 73, 68, 65, 84, 120, 156, 99, 248, 15, 4, 0, 9, 251, 3, 253, 227, 85, 242, 156, 0, 0, 0, 0,
          73, 69, 78, 68, 174, 66, 96, 130]);

    setUp(() => PicturePicker.pick = () async => PickedPicture(png, 'image/png'));
    tearDown(() => PicturePicker.pick = () async => null);

    Future<FakeBackend> open(WidgetTester tester, {String? ownPicture, Size size = const Size(412, 2600),
        double textScale = 1.0}) async {
      useViewport(tester, size);
      final backend = FakeBackend()
        ..on('GET /api/v1/admin/babs', [
          {'id': 1, 'slug': 'tawba', 'name': 'باب التوبة', 'description': null, 'sortOrder': 0, 'published': true,
            'clipCount': 1}
        ])
        ..on('GET /api/v1/admin/clips/1', {'clip': clip(1, ownPicture: ownPicture), 'published': true, 'babIds': [1]})
        ..on('PUT /api/v1/admin/clips/1', {'clip': clip(1, ownPicture: ownPicture), 'published': true, 'babIds': [1]})
        ..on('PUT /api/v1/admin/clips/1/picture', {'clip': clip(1, ownPicture: own), 'published': true, 'babIds': [1]})
        ..on('DELETE /api/v1/admin/clips/1/picture', {'clip': clip(1), 'published': true, 'babIds': [1]});
      // Opened from a screen below it, as in the app: the save message shows there after the editor closes.
      await tester.pumpWidget(wrap(
          Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context)
                      .push(MaterialPageRoute<void>(builder: (_) => const ClipEditorScreen(clipId: 1))),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
          backend: backend,
          session: await signedInSession(admin: true),
          textScale: textScale));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return backend;
    }

    Future<void> save(WidgetTester tester) async {
      await reveal(tester, find.text('حفظ'));
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
    }

    testWidgets('a clip without one: «اختر صورة», then the picture goes up after the clip is saved', (tester) async {
      final backend = await open(tester);
      expect(find.text(OwnPictureField.title), findsOneWidget);
      expect(find.text(OwnPictureField.removeLabel), findsNothing);

      await reveal(tester, find.text(OwnPictureField.pickLabel));
      await tester.tap(find.text(OwnPictureField.pickLabel));
      await tester.pumpAndSettle();
      expect(find.text(OwnPictureField.changeLabel), findsOneWidget, reason: 'the picked picture shows, not sent yet');
      expect(backend.count('PUT /api/v1/admin/clips/1/picture'), 0);

      await save(tester);
      final upload = backend.requests.singleWhere((r) => r.url.path == '/api/v1/admin/clips/1/picture');
      expect(upload.method, 'PUT');
      expect(upload.headers['Content-Type'], 'image/png');
      expect(upload.bodyBytes, png);
      final clipSave = backend.requests.indexWhere((r) => r.method == 'PUT' && r.url.path == '/api/v1/admin/clips/1');
      expect(clipSave, lessThan(backend.requests.indexOf(upload)), reason: 'the clip first, then its picture');
      expect(find.text('حُفظ المقطع'), findsOneWidget);
    });

    testWidgets('a clip with one: shown, and «احذف الصورة» takes it away on save', (tester) async {
      final backend = await open(tester, ownPicture: own);
      expect(find.text(OwnPictureField.changeLabel), findsOneWidget);
      await reveal(tester, find.text(OwnPictureField.removeLabel));
      await tester.tap(find.text(OwnPictureField.removeLabel));
      await tester.pumpAndSettle();
      expect(find.text(OwnPictureField.pickLabel), findsOneWidget);

      await save(tester);
      expect(backend.count('DELETE /api/v1/admin/clips/1/picture'), 1);
      expect(backend.count('PUT /api/v1/admin/clips/1/picture'), 0);
    });

    testWidgets('saving without touching the picture sends nothing about it', (tester) async {
      final backend = await open(tester, ownPicture: own);
      await save(tester);
      expect(backend.requests.where((r) => r.url.path.endsWith('/picture')), isEmpty);
    });

    testWidgets('a picture the server cannot read: the clip is saved, and the message says the picture was not',
        (tester) async {
      final backend = await open(tester);
      backend.fail('PUT /api/v1/admin/clips/1/picture', 400,
          detail: 'Not a picture we can read', errors: {'picture': 'Not a picture we can read: send a JPEG or PNG'});
      await reveal(tester, find.text(OwnPictureField.pickLabel));
      await tester.tap(find.text(OwnPictureField.pickLabel));
      await tester.pumpAndSettle();
      await save(tester);
      expect(find.textContaining('حُفظ المقطع، لكن لم تُحفظ الصورة'), findsOneWidget);
    });

    testWidgets('fits a small phone at the largest text, with a picture', (tester) async {
      await open(tester, ownPicture: own, size: const Size(320, 568), textScale: 2.0);
      expect(tester.takeException(), isNull);
      await reveal(tester, find.text(OwnPictureField.removeLabel));
      expect(tester.takeException(), isNull);
    });
  });
}
