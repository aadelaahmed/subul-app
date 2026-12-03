import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subul/common/messages.dart';
import 'package:subul/common/widgets.dart';
import 'package:subul/core/api_exception.dart';
import 'package:subul/core/session.dart';
import 'package:subul/features/abwab/abwab_screen.dart';
import 'package:subul/features/admin/admin_bab_screen.dart';
import 'package:subul/features/admin/dashboard_screen.dart';
import 'package:subul/features/admin/review_screen.dart';
import 'package:subul/features/admin/sources_screen.dart';
import 'package:subul/features/bab/bab_screen.dart';
import 'package:subul/features/suggestions/my_suggestions_screen.dart';
import 'package:subul/models/models.dart';

import 'helpers.dart';

/// Every list screen in its four states: loading, empty, error (with a working retry), populated.
/// One table, so a new screen gets all four checks by adding one entry.

Map<String, dynamic> _adminBab(int id, String name) =>
    {'id': id, 'slug': 'bab-$id', 'name': name, 'description': null, 'sortOrder': 0, 'published': true, 'clipCount': 1};

Map<String, dynamic> _mySuggestion() => {
      'id': 1, 'url': 'https://youtu.be/x', 'babId': 1, 'babName': 'باب الصبر', 'startSec': null, 'endSec': null,
      'reason': 'سبب الاقتراح', 'status': 'pending', 'createdAt': '2026-12-02T18:00:00Z',
      'expiresAt': DateTime.now().toUtc().add(const Duration(days: 3)).toIso8601String(), 'reviewNote': null,
      'clipId': null,
    };

Map<String, dynamic> _reviewGroup() => {
      'videoKey': 'youtube:dQw4w9WgXcQ', 'count': 1, 'earliestExpiresAt': '2026-12-09T18:00:00Z', 'existingClips': [],
      'items': [
        {
          'id': 7, 'userId': 2, 'userName': null, 'url': 'https://youtu.be/dQw4w9WgXcQ',
          'videoKey': 'youtube:dQw4w9WgXcQ', 'babId': 1, 'babName': 'باب الرجاء', 'startSec': null, 'endSec': null,
          'reason': 'أعاد لي الأمل', 'status': 'pending', 'createdAt': '2026-12-02T18:00:00Z',
          'expiresAt': '2026-12-09T18:00:00Z',
        }
      ],
    };

/// One screen and the data that puts it in each state.
class _ScreenCase {
  const _ScreenCase({
    required this.name,
    required this.build,
    required this.route,
    required this.populated,
    required this.populatedText,
    required this.empty,
    required this.emptyText,
    this.signedIn = false,
    this.admin = false,
    this.otherRoutes = const {},
  });

  final String name;
  final Widget Function() build;

  /// The call whose answer decides the state.
  final String route;
  final Object populated;
  final String populatedText;
  final Object empty;
  final String emptyText;
  final bool signedIn;
  final bool admin;

  /// Calls the screen also makes, answered the same way in every state.
  final Map<String, Object> otherRoutes;
}

final _cases = <_ScreenCase>[
  _ScreenCase(
    name: 'home (abwab)',
    build: () => const Scaffold(body: AbwabScreen()),
    route: 'GET /api/v1/babs',
    populated: [babJson(1, 'tawba', 'باب التوبة', clips: 2)],
    populatedText: 'باب التوبة',
    empty: const [],
    emptyText: 'لا توجد أبواب منشورة بعد.',
  ),
  _ScreenCase(
    name: 'bab clips',
    build: () => BabScreen(bab: Bab.fromJson(babJson(1, 'tawba', 'باب التوبة', clips: 1))),
    route: 'GET /api/v1/babs/tawba/clips',
    populated: {'bab': babJson(1, 'tawba', 'باب التوبة', clips: 1), 'items': [clipJson(1)], 'nextCursor': null},
    populatedText: 'مقطع 1',
    empty: {'bab': babJson(1, 'tawba', 'باب التوبة'), 'items': [], 'nextCursor': null},
    emptyText: 'لا توجد مقاطع في هذا الباب بعد. كن أول من يقترح.',
  ),
  _ScreenCase(
    name: 'my suggestions',
    build: () => const Scaffold(body: MySuggestionsScreen()),
    route: 'GET /api/v1/me/submissions',
    populated: {'items': [_mySuggestion()], 'nextCursor': null},
    populatedText: 'قيد المراجعة',
    empty: {'items': [], 'nextCursor': null},
    emptyText: 'لم ترسل اقتراحات بعد. افتح بابًا واقترح مقطعًا نفعك.',
    signedIn: true,
  ),
  _ScreenCase(
    name: 'admin review queue',
    build: () => const ReviewScreen(),
    route: 'GET /api/v1/admin/submissions',
    populated: [_reviewGroup()],
    populatedText: 'أعاد لي الأمل',
    empty: const [],
    emptyText: 'لا توجد اقتراحات هنا.',
    signedIn: true,
    admin: true,
  ),
  _ScreenCase(
    name: 'admin sources',
    build: () => const SourcesScreen(),
    route: 'GET /api/v1/sources',
    populated: [
      {'id': 1, 'name': 'بودكاست وعي', 'url': null, 'imageUrl': null, 'description': null}
    ],
    populatedText: 'بودكاست وعي',
    empty: const [],
    emptyText: 'لا توجد مصادر بعد. أضف البرنامج أو القناة التي تأخذ منها المقاطع، مثل بودكاست وعي.',
    signedIn: true,
    admin: true,
  ),
  _ScreenCase(
    name: 'admin dashboard',
    build: () => const AdminDashboardScreen(),
    route: 'GET /api/v1/admin/babs',
    populated: [_adminBab(1, 'باب التوبة')],
    populatedText: 'باب التوبة',
    empty: const [],
    emptyText: 'لا توجد أبواب بعد. أضف أول باب.',
    signedIn: true,
    admin: true,
    otherRoutes: {'GET /api/v1/admin/submissions': []},
  ),
  _ScreenCase(
    name: 'admin bab items',
    build: () => AdminBabScreen(bab: AdminBab.fromJson(_adminBab(1, 'باب التوبة'))),
    route: 'GET /api/v1/admin/babs/1/clips',
    populated: [
      {'clip': clipJson(1), 'sortKey': 1, 'published': true}
    ],
    populatedText: 'مقطع 1',
    empty: const [],
    emptyText: 'لا مقاطع في هذا الباب بعد. أضف أول مقطع.',
    signedIn: true,
    admin: true,
  ),
];

void main() {
  for (final c in _cases) {
    group(c.name, () {
      FakeBackend backend({Object? answer}) {
        final b = FakeBackend();
        c.otherRoutes.forEach((route, body) => b.on(route, body));
        if (answer != null) b.on(c.route, answer);
        return b;
      }

      Future<void> open(WidgetTester tester, FakeBackend b, {bool settle = true}) async {
        final Session? session = c.signedIn ? await signedInSession(admin: c.admin) : null;
        await tester.pumpWidget(wrap(c.build(), backend: b, session: session));
        if (settle) await tester.pumpAndSettle();
      }

      testWidgets('loading: a spinner while the server answers', (tester) async {
        final b = backend(answer: c.populated)..hold = Completer<void>();
        await open(tester, b, settle: false);
        await tester.pump(); // screens that load after the first frame
        await tester.pump();
        expect(find.byType(LoadingView), findsWidgets);
        expect(find.textContaining(c.populatedText), findsNothing);

        b.hold!.complete();
        await tester.pumpAndSettle();
        expect(find.byType(LoadingView), findsNothing);
        expect(find.textContaining(c.populatedText), findsWidgets);
      });

      testWidgets('empty: says there is nothing yet', (tester) async {
        await open(tester, backend(answer: c.empty));
        expect(find.text(c.emptyText), findsOneWidget);
        expect(find.byType(ErrorView), findsNothing);
      });

      testWidgets('error: the reason in Arabic, and retry loads again', (tester) async {
        final b = backend()..fail(c.route, 500);
        await open(tester, b);
        expect(find.byType(ErrorView), findsOneWidget);
        expect(find.text(errorMessage(const ApiException(statusCode: 500, message: ''))), findsOneWidget);
        expect(find.textContaining(c.populatedText), findsNothing);

        b.on(c.route, c.populated);
        await tester.tap(find.text('إعادة المحاولة'));
        await tester.pumpAndSettle();
        expect(find.byType(ErrorView), findsNothing);
        expect(find.textContaining(c.populatedText), findsWidgets);
        expect(b.count(c.route), 2);
      });

      testWidgets('populated: shows the content, no spinner or error', (tester) async {
        await open(tester, backend(answer: c.populated));
        expect(find.textContaining(c.populatedText), findsWidgets);
        expect(find.byType(LoadingView), findsNothing);
        expect(find.byType(ErrorView), findsNothing);
        expect(find.text(c.emptyText), findsNothing);
        expect(tester.takeException(), isNull);
      });
    });
  }

  testWidgets('review queue shows a suggestion from a user without a name', (tester) async {
    final b = FakeBackend()..on('GET /api/v1/admin/submissions', [_reviewGroup()]);
    await tester.pumpWidget(wrap(const ReviewScreen(), backend: b, session: await signedInSession(admin: true)));
    await tester.pumpAndSettle();
    expect(find.textContaining(unnamedUser), findsOneWidget);
  });
}
