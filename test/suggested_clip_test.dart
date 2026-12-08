// NEXT-TASKS N9 (Adel, 8 Dec): in «اقتراحاتي» an accepted suggestion opens its clip, inside its bab ("Inside its
// bab"), so «المقطع التالي» goes on through the bab; on its own when it is not in that bab any more; a message when the
// clip is gone. Pending, rejected and expired suggestions do not open anything.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subul/features/clip/clip_screen.dart';
import 'package:subul/features/suggestions/my_suggestions_screen.dart';
import 'package:subul/features/suggestions/open_suggested_clip.dart';

import 'helpers.dart';

Map<String, dynamic> _suggestion(int id, String status, {int? clipId, int babId = 1}) => {
      'id': id, 'url': 'https://youtu.be/dQw4w9WgXcQ', 'babId': babId, 'babName': 'تزكية النفس', 'startSec': 60,
      'endSec': 300, 'reason': 'سبب $id', 'status': status, 'createdAt': '2026-12-02T18:00:00Z',
      'expiresAt': DateTime.now().toUtc().add(const Duration(days: 3)).toIso8601String(),
      'reviewNote': status == 'rejected' ? 'مكرر' : null, 'clipId': clipId,
    };

final _bab = babJson(1, 'tazkiya', 'تزكية النفس', clips: 3);

FakeBackend _backend({required List<Map<String, dynamic>> mine, List<Map<String, dynamic>>? babClips}) {
  final b = FakeBackend()
    ..on('GET /api/v1/me/submissions', {'items': mine, 'nextCursor': null})
    ..on('GET /api/v1/babs', [_bab]);
  if (babClips != null) b.on('GET /api/v1/babs/tazkiya/clips', {'bab': _bab, 'items': babClips, 'nextCursor': null});
  return b;
}

Future<void> _open(WidgetTester tester, FakeBackend backend, {double textScale = 1.0}) async {
  await tester.pumpWidget(wrap(const Scaffold(body: MySuggestionsScreen()),
      backend: backend, session: await signedInSession(), textScale: textScale));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('an accepted suggestion opens its clip inside its bab, with «المقطع التالي»', (tester) async {
    final backend = _backend(mine: [_suggestion(5, 'accepted', clipId: 12)], babClips: [clipJson(11), clipJson(12), clipJson(13)]);
    await _open(tester, backend);
    expect(find.text('أُضيف إلى الباب. اضغط لتشاهده.'), findsOneWidget);

    await tester.tap(find.text('أُضيف إلى الباب. اضغط لتشاهده.'));
    await tester.pumpAndSettle();

    expect(find.byType(ClipScreen), findsOneWidget);
    expect(find.text('مقطع 12'), findsWidgets);
    expect(find.text('تزكية النفس · 2 من 3'), findsOneWidget);
    final next = tester.widget<ButtonStyleButton>(find.ancestor(of: find.text('المقطع التالي'), matching: find.bySubtype<ButtonStyleButton>()));
    expect(next.onPressed, isNotNull, reason: 'the bab goes on after this clip');
    expect(backend.count('GET /api/v1/clips/12'), 0, reason: 'found in the bab: no need to load it alone');
  });

  testWidgets('a clip the admin put in another bab opens on its own', (tester) async {
    final backend = _backend(mine: [_suggestion(5, 'accepted', clipId: 12)], babClips: [clipJson(11), clipJson(13)])
      ..on('GET /api/v1/clips/12', clipJson(12));
    await _open(tester, backend);
    await tester.tap(find.text('أُضيف إلى الباب. اضغط لتشاهده.'));
    await tester.pumpAndSettle();

    expect(find.byType(ClipScreen), findsOneWidget);
    expect(find.text(suggestedClipCrumb), findsOneWidget);
    final next = tester.widget<ButtonStyleButton>(find.ancestor(of: find.text('المقطع التالي'), matching: find.bySubtype<ButtonStyleButton>()));
    expect(next.onPressed, isNull, reason: 'alone, there is no next clip');
  });

  testWidgets('a suggestion for a bab that is hidden now opens its clip on its own', (tester) async {
    final backend = _backend(mine: [_suggestion(5, 'accepted', clipId: 12, babId: 9)])..on('GET /api/v1/clips/12', clipJson(12));
    await _open(tester, backend);
    await tester.tap(find.text('أُضيف إلى الباب. اضغط لتشاهده.'));
    await tester.pumpAndSettle();

    expect(find.text(suggestedClipCrumb), findsOneWidget);
    expect(backend.count('GET /api/v1/babs/tazkiya/clips'), 0, reason: 'bab 9 is not among the published ones');
  });

  testWidgets('a clip that is gone says so and stays on the list', (tester) async {
    final backend = _backend(mine: [_suggestion(5, 'accepted', clipId: 12)], babClips: [clipJson(11)])
      ..fail('GET /api/v1/clips/12', 404, detail: 'Clip 12 not found');
    await _open(tester, backend);
    await tester.tap(find.text('أُضيف إلى الباب. اضغط لتشاهده.'));
    await tester.pumpAndSettle();

    expect(find.byType(ClipScreen), findsNothing);
    expect(find.text(suggestedClipGone), findsOneWidget);
    expect(find.text('اقتراحاتي'), findsWidgets);
  });

  testWidgets('a network failure shows the usual message', (tester) async {
    final backend = _backend(mine: [_suggestion(5, 'accepted', clipId: 12)])
      ..fail('GET /api/v1/babs', 500);
    await _open(tester, backend);
    await tester.tap(find.text('أُضيف إلى الباب. اضغط لتشاهده.'));
    await tester.pumpAndSettle();

    expect(find.byType(ClipScreen), findsNothing);
    expect(find.textContaining('حدث خطأ في الخادم'), findsOneWidget);
  });

  testWidgets('pending, rejected and expired suggestions open nothing', (tester) async {
    final backend = _backend(mine: [
      _suggestion(1, 'pending'),
      _suggestion(2, 'rejected'),
      _suggestion(3, 'expired'),
      _suggestion(4, 'accepted'), // an old server's answer without the clip: not tappable either
    ]);
    await _open(tester, backend);
    // No card is tappable as a whole (the pending one has its own «عدّل الاقتراح» button, doc 39).
    expect(
        find.byType(InkWell).evaluate().where((e) =>
            (e.widget as InkWell).onTap != null &&
            e.findAncestorWidgetOfExactType<SuggestionCard>() != null &&
            e.findAncestorWidgetOfExactType<OutlinedButton>() == null),
        isEmpty);
    expect(find.text(SuggestionCard.editLabel), findsOneWidget);
    for (final reason in ['سبب 1', 'سبب 2', 'سبب 3', 'سبب 4']) {
      await reveal(tester, find.text(reason));
      await tester.tap(find.text(reason));
      await tester.pumpAndSettle();
    }
    // Accepted without a clip: its clip was deleted since (doc 39), said in words, nothing to tap.
    expect(find.text(SuggestionCard.clipGoneNote), findsOneWidget);
    expect(find.byType(ClipScreen), findsNothing);
    expect(backend.count('GET /api/v1/babs'), 0);
  });

  testWidgets('the accepted card fits a small phone at 200% text', (tester) async {
    useViewport(tester, viewports['small phone 320x568']!);
    final backend = _backend(mine: [_suggestion(5, 'accepted', clipId: 12)], babClips: [clipJson(12)]);
    await _open(tester, backend, textScale: 2.0);
    expect(tester.takeException(), isNull);
    await reveal(tester, find.text('أُضيف إلى الباب. اضغط لتشاهده.'));
    expect(tester.takeException(), isNull);
  });
}
