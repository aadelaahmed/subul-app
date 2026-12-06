import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subul/common/messages.dart';
import 'package:subul/common/widgets.dart';
import 'package:subul/core/api_exception.dart';
import 'package:subul/features/account/account_screen.dart';
import 'package:subul/features/admin/clip_editor_screen.dart';
import 'package:subul/features/admin/review_screen.dart';
import 'package:subul/features/clip/clip_screen.dart';
import 'package:subul/features/suggest/suggest_screen.dart';
import 'package:subul/models/models.dart';

import 'helpers.dart';

/// What the user sees when an action fails: a field error under the field, or a snackbar for
/// everything that is not about one field. Plus the two Task 3 follow-ups (opensAtStart, 401 on delete).
void main() {
  // ---------- Suggest form: errors that are not about one field go to a snackbar ----------

  group('suggest form', () {
    Future<FakeBackend> open(WidgetTester tester) async {
      final backend = FakeBackend()..on('GET /api/v1/babs', [babJson(1, 'tawba', 'باب التوبة')]);
      await tester.pumpWidget(
          wrap(const SuggestScreen(initialBabId: 1), backend: backend, session: await signedInSession()));
      await tester.pumpAndSettle();
      return backend;
    }

    Future<void> send(WidgetTester tester) async {
      await tester.enterText(find.widgetWithText(TextFormField, 'رابط الفيديو'), 'https://youtu.be/dQw4w9WgXcQ');
      await tester.enterText(find.widgetWithText(TextFormField, 'لماذا يناسب هذا الباب؟'), 'هذا الجزء يشرح التوبة بوضوح');
      await reveal(tester, find.text('فيديو طويل'));
      await tester.tap(find.text('فيديو طويل'));
      await reveal(tester, find.text('أرسل الاقتراح'));
      await tester.tap(find.text('أرسل الاقتراح'));
      await tester.pumpAndSettle();
    }

    final cases = <String, (int, String?, String)>{
      'the daily limit': (429, null, 'وصلت إلى عدد الاقتراحات المسموح اليوم. حاول غدًا.'),
      'a server error': (500, null, 'حدث خطأ في الخادم (500). حاول بعد قليل.'),
      'a 400 that names no field': (400, null, 'تحقّق من البيانات: Bad request body'),
      'an expired sign-in': (401, null, 'انتهت جلستك. سجّل الدخول مرة أخرى.'),
    };
    cases.forEach((name, c) {
      testWidgets('$name shows a snackbar and keeps what was typed', (tester) async {
        final backend = await open(tester);
        backend.fail('POST /api/v1/submissions', c.$1, detail: 'Bad request body');
        await send(tester);
        expect(backend.count('POST /api/v1/submissions'), 1);
        expect(find.text(c.$3), findsOneWidget);
        if (c.$1 != 401) {
          expect(find.text('https://youtu.be/dQw4w9WgXcQ'), findsOneWidget); // nothing lost
        }
      });
    });

    testWidgets('a bab error from the server is shown under the bab field', (tester) async {
      final backend = await open(tester);
      backend.fail('POST /api/v1/submissions', 400, detail: 'Unknown bab 1', errors: {'babId': 'Unknown bab 1'});
      await send(tester);
      await reveal(tester, find.text(fieldMessage('babId')!));
      expect(find.text(fieldMessage('babId')!), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('when the abwab cannot load, the form says so and retry fills the list', (tester) async {
      final backend = FakeBackend()..fail('GET /api/v1/babs', 500);
      await tester.pumpWidget(
          wrap(const SuggestScreen(initialBabId: 1), backend: backend, session: await signedInSession()));
      await tester.pumpAndSettle();
      expect(find.byType(ErrorView), findsOneWidget);

      backend.on('GET /api/v1/babs', [babJson(1, 'tawba', 'باب التوبة')]);
      await tester.tap(find.text('إعادة المحاولة'));
      await tester.pumpAndSettle();
      expect(find.byType(ErrorView), findsNothing);
      expect(find.text('باب التوبة'), findsWidgets); // preselected in the dropdown
    });
  });

  // ---------- Admin: clip editor and review ----------

  Map<String, dynamic> editedClip() => {
        'clip': {
          'id': 9, 'title': 'معنى التوبة', 'summary': null, 'startSec': 90, 'endSec': null, 'openUrl': 'u',
          'video': {'id': 5, 'platform': 'youtube'}, 'source': null,
        },
        'published': true,
        'babIds': [1],
      };

  Map<String, dynamic> adminBab() =>
      {'id': 1, 'slug': 'tawba', 'name': 'باب التوبة', 'description': null, 'sortOrder': 0, 'published': true, 'clipCount': 1};

  testWidgets('clip editor: a conflict on save is explained in a snackbar and the editor stays open', (tester) async {
    final backend = FakeBackend()
      ..on('GET /api/v1/admin/babs', [adminBab()])
      ..on('GET /api/v1/admin/clips/9', editedClip())
      ..fail('PUT /api/v1/admin/clips/9', 409,
          detail: 'This change conflicts with existing data (duplicate value, or the row is still in use).');
    await tester.pumpWidget(wrap(const ClipEditorScreen(clipId: 9), backend: backend,
        session: await signedInSession(admin: true)));
    await tester.pumpAndSettle();
    await reveal(tester, find.text('حفظ'));
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(find.text(conflictMessage('This change conflicts with existing data')), findsOneWidget); // in Arabic
    expect(find.text('معنى التوبة'), findsOneWidget); // still editing
  });

  testWidgets('clip editor: a failed load shows the reason and retry opens the clip', (tester) async {
    final backend = FakeBackend()
      ..on('GET /api/v1/admin/babs', [adminBab()])
      ..fail('GET /api/v1/admin/clips/9', 503, detail: 'down');
    await tester.pumpWidget(wrap(const ClipEditorScreen(clipId: 9), backend: backend,
        session: await signedInSession(admin: true)));
    await tester.pumpAndSettle();
    expect(find.byType(ErrorView), findsOneWidget);

    backend.on('GET /api/v1/admin/clips/9', editedClip());
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();
    expect(find.byType(ErrorView), findsNothing);
    expect(find.text('معنى التوبة'), findsOneWidget);
  });

  testWidgets('review: rejecting an already reviewed suggestion says why in a snackbar', (tester) async {
    final backend = FakeBackend()
      ..on('GET /api/v1/admin/submissions', [
        {
          'videoKey': 'youtube:dQw4w9WgXcQ', 'count': 1, 'earliestExpiresAt': '2026-12-09T18:00:00Z',
          'existingClips': [],
          'items': [
            {
              'id': 7, 'userId': 2, 'userName': 'سارة', 'url': 'https://youtu.be/dQw4w9WgXcQ',
              'videoKey': 'youtube:dQw4w9WgXcQ', 'babId': 1, 'babName': 'باب الرجاء', 'reason': 'أعاد لي الأمل',
              'status': 'pending', 'createdAt': '2026-12-02T18:00:00Z', 'expiresAt': '2026-12-09T18:00:00Z',
            }
          ],
        }
      ])
      ..fail('POST /api/v1/admin/submissions/7/reject', 409, detail: 'This suggestion is already rejected');
    await tester.pumpWidget(wrap(const ReviewScreen(), backend: backend, session: await signedInSession(admin: true)));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'رفض'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'رفض').last);
    await tester.pumpAndSettle();
    expect(backend.count('POST /api/v1/admin/submissions/7/reject'), 1);
    expect(find.text('رُوجع هذا الاقتراح بالفعل. حدّث القائمة.'), findsOneWidget);
  });

  // ---------- Account deletion (Task 3 follow-up) ----------

  group('deleting the account', () {
    Future<void> deleteIt(WidgetTester tester) async {
      await reveal(tester, find.text('حذف الحساب'));
      await tester.tap(find.text('حذف الحساب'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('احذف حسابي'));
      await tester.pumpAndSettle();
    }

    testWidgets('a 401 (already deleted, or the session ended) signs out cleanly', (tester) async {
      final backend = FakeBackend()..fail('DELETE /api/v1/me', 401, detail: 'User no longer exists');
      final google = FakeGoogle();
      final session = await signedInSession();
      await tester.pumpWidget(wrap(const Scaffold(body: AccountScreen()), backend: backend, session: session, google: google));
      await tester.pumpAndSettle();

      await deleteIt(tester);

      expect(session.isSignedIn, isFalse);
      expect(google.signOuts, 1);
      expect(find.text(AccountScreen.accountGoneMessage), findsOneWidget);
      expect(find.text(errorMessage(const ApiException(statusCode: 401, message: ''))), findsNothing);
      expect(find.text('سجّل الدخول لتقترح مقاطع'), findsOneWidget);
    });

    testWidgets('any other failure keeps the user signed in and says why', (tester) async {
      final backend = FakeBackend()..fail('DELETE /api/v1/me', 500);
      final google = FakeGoogle();
      final session = await signedInSession();
      await tester.pumpWidget(wrap(const Scaffold(body: AccountScreen()), backend: backend, session: session, google: google));
      await tester.pumpAndSettle();

      await deleteIt(tester);

      expect(session.isSignedIn, isTrue);
      expect(google.signOuts, 0);
      expect(find.text('حدث خطأ في الخادم (500). حاول بعد قليل.'), findsOneWidget);
    });
  });

  // ---------- Clip screen: only promise the start minute when the link goes there (Task 3) ----------

  group('clip screen watch button', () {
    final bab = Bab.fromJson(babJson(1, 'tawba', 'باب التوبة', clips: 1));

    Clip clip({required String platform, int start = 90, bool? opensAtStart}) => Clip.fromJson({
          'id': 1, 'title': 'معنى التوبة', 'startSec': start, 'openUrl': 'https://example.com/v',
          'opensAtStart': ?opensAtStart,
          'video': {'id': 2, 'platform': platform},
        });

    Future<void> show(WidgetTester tester, Clip c) async {
      await tester.pumpWidget(wrap(ClipScreen(bab: bab, clips: [c], index: 0), backend: FakeBackend()));
      await tester.pumpAndSettle();
      await reveal(tester, find.byType(FilledButton));
    }

    testWidgets('YouTube opens at the start: the button says the minute', (tester) async {
      await show(tester, clip(platform: 'youtube', opensAtStart: true));
      expect(find.text('شاهد من الدقيقة 1:30'), findsOneWidget);
      expect(find.text('يفتح في يوتيوب عند بداية الجزء المختار'), findsOneWidget);
    });

    testWidgets('a site that cannot jump to a time: no false promise, and how to find the start', (tester) async {
      await show(tester, clip(platform: 'other', opensAtStart: false));
      expect(find.textContaining('شاهد من الدقيقة'), findsNothing);
      expect(find.text('شاهد الفيديو'), findsOneWidget);
      expect(find.text('يفتح الفيديو من أوله. انتقل إلى الدقيقة 1:30 لتبدأ المقطع.'), findsOneWidget);
      expect(find.textContaining('يوتيوب'), findsNothing);
    });

    testWidgets('Vimeo or a media file that opens at the start says so without naming YouTube', (tester) async {
      await show(tester, clip(platform: 'other', opensAtStart: true));
      expect(find.text('شاهد من الدقيقة 1:30'), findsOneWidget);
      expect(find.text('يفتح عند بداية الجزء المختار'), findsOneWidget);
    });

    testWidgets('a clip from the beginning just says watch', (tester) async {
      await show(tester, clip(platform: 'other', start: 0, opensAtStart: false));
      expect(find.text('شاهد المقطع'), findsOneWidget);
      expect(find.textContaining('انتقل إلى الدقيقة'), findsNothing);
    });
  });
}
